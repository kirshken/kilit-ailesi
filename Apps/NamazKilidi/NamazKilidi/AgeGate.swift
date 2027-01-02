import DeclaredAgeRange
import KilitCore
import KilitDesign
import SwiftUI

/// Yaş kontrolü. Uygulama yaş ya da doğum tarihi sormaz; yasanın gerektirdiği yerlerde
/// Apple'dan yalnızca "13 yaş ve üzeri mi" bilgisini ister. Diğer yerlerde hiçbir şey sorulmaz.
@MainActor
final class AgeGate: ObservableObject {
    @Published private(set) var isTooYoung: Bool
    @Published private(set) var isChecking = false

    /// Telefonda yalnızca sonuç durur: "uygun", "kucuk" ya da paylaşılmadıysa o anki sürüm.
    private static let key = "yasKontrolu"
    private static let oldEnough = "uygun", tooYoung = "kucuk"

    private var stored: String? { UserDefaults.standard.string(forKey: Self.key) }
    private var version: String { "paylasilmadi-" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") }

    init() {
        isTooYoung = UserDefaults.standard.string(forKey: Self.key) == Self.tooYoung
    }

    /// `again`: kişi "Yeniden kontrol et"e dokundu.
    func check(again: Bool = false) async {
        // Uygun çıkan kişiye bir daha sorulmaz; paylaşmayana aynı sürümde yeniden sorulmaz.
        guard !isChecking, again || (stored != Self.oldEnough && stored != version) else { return }
        guard #available(iOS 26.2, *) else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            guard try await isRequired() else { return save(nil) }
            guard let host = Self.topController else { return }
            switch try await AgeRangeService.shared.requestAgeRange(ageGates: AgeLimit.minimum, in: host) {
            case .declinedSharing:
                // Küçük olduğu bilinen hesap paylaşımı kapatarak geçemez.
                if !isTooYoung { save(version) }
            case .sharing(let range):
                switch AgeLimit.evaluate(lower: range.lowerBound, upper: range.upperBound) {
                case .oldEnough: save(Self.oldEnough)
                case .tooYoung: save(Self.tooYoung)
                case .unknown: break
                }
            @unknown default: break
            }
        } catch {
            // Hizmet yoksa ya da internet yoksa önceki sonuç kalır; sonraki açılışta yeniden denenir.
        }
    }

    @available(iOS 26.2, *)
    private func isRequired() async throws -> Bool {
        if #available(iOS 26.4, *) { return try await !AgeRangeService.shared.requiredRegulatoryFeatures.isEmpty }
        return try await AgeRangeService.shared.isEligibleForAgeFeatures
    }

    private func save(_ value: String?) {
        UserDefaults.standard.set(value, forKey: Self.key)
        isTooYoung = stored == Self.tooYoung
    }

    private static var topController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

/// Apple hesabındaki yaş 13'ün altındaysa uygulamanın yerine görünür.
struct TooYoungView: View {
    @EnvironmentObject private var age: AgeGate

    var body: some View {
        IntroPage(slot: .imsak, showsProgress: false, title: L("Bu uygulama 13 yaş ve üzeri içindir"),
                  message: L("Apple hesabınıza göre 13 yaşından küçüksünüz. Bu yüzden uygulamayı şimdilik kullanamazsınız.")) {
            IntroPoint(title: L("Bir yanlışlık mı var?"),
                       text: L("Yaş bilgisi Apple hesabınızdan gelir. Ebeveyniniz hesabınızdaki doğum tarihini kontrol edebilir."))
            IntroPoint(title: L("Ne biliyoruz?"),
                       text: L("Doğum tarihinizi görmeyiz. Apple yalnızca 13 yaşından küçük olup olmadığınızı söyler; bu bilgi telefonda kalır."))
        } footer: {
            IntroButton(L("Yeniden kontrol et"), .imsak) { Task { await age.check(again: true) } }
                .disabled(age.isChecking)
        }
    }
}
