import KilitCore
import SwiftUI
import KilitDesign

/// Yaş sınırı: uygulama 13 yaş ve üzeri içindir. Yalnızca sonuç saklanır, doğum tarihi saklanmaz.
enum AgeGate {
    static let storageKey = "kilit.ageGate"
    static let minimumAge = 13

    enum Result: String { case unknown, allowed, under }

    static func age(birthYear: Int, birthMonth: Int, now: Date = Date(), calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month], from: now)
        var age = (c.year ?? 0) - birthYear
        if (c.month ?? 1) < birthMonth { age -= 1 }
        return age
    }
}

struct AgeGateView: View {
    @AppStorage(AgeGate.storageKey) private var result = AgeGate.Result.unknown.rawValue
    @State private var year: Int? = nil
    @State private var month = 1

    private let currentYear = Calendar.current.component(.year, from: Date())
    private let months: [String] = {
        let f = DateFormatter()
        f.locale = AppLanguage.locale
        return f.standaloneMonthSymbols
    }()

    var body: some View {
        if result == AgeGate.Result.under.rawValue {
            IntroPage(slot: .gunes, title: L("Vakit Geldi 13 yaş ve üzeri içindir"),
                      message: L("Girdiğiniz tarihe göre şu an bu uygulamayı kullanamazsınız. Tarihi yanlış seçtiyseniz düzeltebilirsiniz.")) {
                EmptyView()
            } footer: {
                IntroButton(L("Doğum tarihini düzelt"), .gunes) {
                    year = nil
                    month = 1
                    result = AgeGate.Result.unknown.rawValue
                }
            }
        } else {
            IntroPage(slot: .gunes, title: L("Doğum tarihiniz"),
                      message: L("Vakit Geldi 13 yaş ve üzeri içindir. Doğum tarihiniz saklanmaz, yalnızca yaş sınırı için sorulur.")) {
                HStack(spacing: 0) {
                    Picker(L("Ay"), selection: $month) {
                        ForEach(1...12, id: \.self) { Text(months[$0 - 1]).tag($0) }
                    }
                    .pickerStyle(.wheel)
                    Picker(L("Yıl"), selection: $year) {
                        Text(L("Yıl")).tag(Int?.none)
                        ForEach((currentYear - 100...currentYear).reversed(), id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                    }
                    .pickerStyle(.wheel)
                }
                .frame(height: 210)
                .padding(.horizontal, 22)
                .padding(.top, 20)
            } footer: {
                IntroButton(year == nil ? L("Doğum yılınızı seçin") : L("Devam"), .gunes) {
                    guard let year else { return }
                    let age = AgeGate.age(birthYear: year, birthMonth: month)
                    result = (age >= AgeGate.minimumAge ? AgeGate.Result.allowed : .under).rawValue
                }
                .disabled(year == nil)
            }
        }
    }
}
