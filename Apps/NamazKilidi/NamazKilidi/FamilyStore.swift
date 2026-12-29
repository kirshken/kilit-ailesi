import Foundation
import SwiftUI
import UIKit
import CloudKit
import KilitCore
import KilitBlocking

/// Aile modunun ekran durumu: aile kurma, davet, katılma, çocuk planları, hatim, iftar sofrası.
@MainActor
final class FamilyStore: ObservableObject {
    /// Davet bağlantısı ve sessiz bildirim için (uygulama temsilcisi buradan ulaşır).
    static weak var current: FamilyStore?

    @Published private(set) var membership: FamilyMembership?
    @Published private(set) var snapshot = FamilySnapshot()
    @Published private(set) var isBusy = false
    @Published var errorMessage: String?

    private let model: AppModel
    private let state = AppConfig.makeState()
    private var cloud: FamilyCloud { FamilyCloud.shared }

    init(model: AppModel) {
        self.model = model
        membership = state.family
        Self.current = self
        if let pending = PendingShare.take() {
            Task { await accept(pending) }
        }
    }

    // MARK: Durum

    var isEnabled: Bool { AppConfig.familyFeatureEnabled }
    /// Davet kabul edildi ama kişi henüz adını ve rolünü seçmedi.
    var needsJoinSetup: Bool { membership?.displayName.isEmpty == true }
    var role: FamilyRole? { needsJoinSetup ? nil : membership?.role }
    var myName: String { membership?.displayName ?? "" }
    var familyName: String { snapshot.info?.name ?? L("Ailem") }
    /// Katılan kişinin seçebileceği çocuk kayıtları (henüz bir telefona bağlanmamış olanlar).
    var openChildSlots: [ChildLockPlan] {
        let taken = Set(snapshot.members.compactMap(\.childKey))
        return snapshot.childPlans.filter { !taken.contains($0.childKey) }
    }
    var hatimNames: [String] {
        Array(Set(snapshot.members.map(\.name))).sorted()
    }

    func member(forChild key: String) -> FamilyMember? {
        snapshot.members.first { $0.childKey == key }
    }

    // MARK: Davet bağlantısı

    /// Sahne temsilcisi davet bağlantısını buraya verir.
    static func receive(_ metadata: CKShare.Metadata) {
        if let current {
            Task { await current.accept(metadata) }
        } else {
            PendingShare.put(metadata)
        }
    }

    func accept(_ metadata: CKShare.Metadata) async {
        guard isEnabled else { return }
        if let existing = membership, !existing.displayName.isEmpty,
           existing.zoneOwner == metadata.share.recordID.zoneID.ownerName {
            await refresh()
            return
        }
        guard membership == nil || needsJoinSetup else {
            errorMessage = L("Bu telefon zaten bir aileye bağlı. Yeni aileye katılmak için önce Aile ekranından ayrılın.")
            return
        }
        await run {
            let joined = try await self.cloud.accept(metadata)
            self.store(joined)
            await self.refresh()
        }
    }

    // MARK: Okuma

    /// Aileyi iCloud'dan okur ve bu telefona uygular. Kilit ayarı değiştiyse `true` döner.
    @discardableResult
    func refresh() async -> Bool {
        guard isEnabled, let membership else { return false }
        do {
            let fresh = try await cloud.fetch(membership)
            snapshot = fresh
            errorMessage = nil
            guard !needsJoinSetup else { return false }
            let changed = FamilySync.apply(fresh, to: state)
            self.membership = state.family
            if changed { model.reloadFromStore() }
            await reportChildStatusIfNeeded()
            return changed
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
            // Aile kapatıldı ya da bu kişi aileden çıkarıldı.
            clearLocalFamily()
            errorMessage = L("Aile artık yok ya da bu telefon aileden çıkarıldı.")
            return true
        } catch {
            errorMessage = Self.describe(error)
            return false
        }
    }

    // MARK: Aileyi kurmak

    func createFamily(name: String, myName: String) async {
        await run {
            let membership = try await self.cloud.createFamily(name: name.trimmed, myName: myName.trimmed)
            self.store(membership)
            await self.cloud.subscribe(membership)
            UIApplication.shared.registerForRemoteNotifications()
            await self.refresh()
        }
    }

    /// Apple'ın paylaşım ekranını açar: Mesajlar, Mail ya da bağlantı ile davet.
    func presentInvite() async {
        guard let membership, membership.role == .organizer else { return }
        await run {
            let share = try await self.cloud.share(for: membership)
            SharePresenter.present(share: share, container: self.cloud.container)
        }
    }

    /// Davetle katılan kişi adını ve rolünü seçer.
    func completeJoin(name: String, childSlot: ChildLockPlan?) async {
        guard var m = membership else { return }
        m.displayName = name.trimmed
        m.role = childSlot == nil ? .member : .child
        m.childKey = childSlot?.childKey
        let joined = m
        await run {
            let me = FamilyMember(memberID: joined.memberID, name: joined.displayName, role: joined.role,
                                  childKey: joined.childKey)
            try await self.cloud.saveMember(me, membership: joined)
            self.store(joined)
            await self.cloud.subscribe(joined)
            UIApplication.shared.registerForRemoteNotifications()
            await self.refresh()
        }
    }

    // MARK: Çocuk

    /// Çocuk telefonunda Ekran Süresi ebeveyn onayı: ebeveyn kendi Apple hesabıyla onaylar.
    func approveChildLock() async {
        guard var m = membership, m.role == .child else { return }
        do {
            try await KilitAuthorization.requestForChild()
            m.childAuthorizationApproved = KilitAuthorization.isApproved
            store(m)
            model.refresh()
            await reportChildStatusIfNeeded(force: true)
        } catch {
            m.childAuthorizationApproved = KilitAuthorization.isApproved
            store(m)
            errorMessage = L("Ebeveyn onayı alınamadı. Bu Apple hesabı Aile Paylaşımı'nda çocuk hesabı olmalı ve ebeveyn bu telefonda kendi Apple hesabıyla onay vermeli. (\(error.localizedDescription))")
        }
    }

    private var lastReportedReady: Bool?

    /// Çocuk telefonu ebeveyne yalnız "kilit kuruldu mu" bilgisini yazar.
    private func reportChildStatusIfNeeded(force: Bool = false) async {
        guard let m = membership, m.role == .child, !m.displayName.isEmpty else { return }
        let ready = m.childAuthorizationApproved && model.isLockReady
        guard force || ready != lastReportedReady else { return }
        let existing = snapshot.members.first { $0.memberID == m.memberID }
        guard force || existing?.lockReady != ready else { lastReportedReady = ready; return }
        let me = FamilyMember(memberID: m.memberID, name: m.displayName, role: .child, childKey: m.childKey,
                              lockReady: ready)
        if (try? await cloud.saveMember(me, membership: m)) != nil { lastReportedReady = ready }
    }

    /// Uygulama seçimi değişince ebeveyne durumu bildir.
    func selectionChanged() {
        Task { await reportChildStatusIfNeeded() }
    }

    /// Çocuk telefonunda uygulama seçimi değiştirilebilir mi (ilk kurulumda hep evet).
    var canChangeSelection: Bool {
        guard let m = membership, m.role == .child else { return true }
        if !model.hasSelection { return true }
        return state.appliedChildPlan?.allowSelectionChange ?? true
    }

    // MARK: Ebeveyn: çocuk planları

    func addChild(name: String) async -> ChildLockPlan? {
        guard let membership, membership.role == .organizer else { return nil }
        let plan = ChildLockPlan(name: name.trimmed, settings: LockSettings(maxLockMinutes: 30))
        errorMessage = nil
        await run {
            try await self.cloud.saveChildPlan(plan, membership: membership)
            await self.refresh()
        }
        return errorMessage == nil ? plan : nil
    }

    func saveChildPlan(_ plan: ChildLockPlan) async {
        guard let membership, membership.role == .organizer else { return }
        var updated = plan
        updated.updatedAt = Date()
        let toSave = updated
        await run {
            try await self.cloud.saveChildPlan(toSave, membership: membership)
            await self.refresh()
        }
    }

    func removeChild(_ plan: ChildLockPlan) async {
        guard let membership, membership.role == .organizer else { return }
        await run {
            try await self.cloud.deleteChildPlan(plan, membership: membership)
            await self.refresh()
        }
    }

    // MARK: İftar sofrası

    /// Kurucu: aileye iftar sofrası kilidi önerir (çocuklarda kendiliğinden açılır).
    func saveFamilyIftar(_ iftar: IftarTableSettings) async {
        guard let membership, membership.role == .organizer else { return }
        var info = snapshot.info ?? FamilyInfo(name: familyName)
        info.iftarTable = iftar
        info.updatedAt = Date()
        let toSave = info
        await run {
            try await self.cloud.saveInfo(toSave, membership: membership)
            await self.refresh()
        }
    }

    /// Yetişkin üye: ailenin iftar sofrası kilidine kendi telefonunda katılır ya da çıkar.
    func setIftarOptIn(_ on: Bool) {
        let family = snapshot.info?.iftarTable ?? IftarTableSettings()
        model.iftarTable = on && family.isEnabled ? family : IftarTableSettings(isEnabled: false)
    }

    // MARK: Hatim

    func createHatim(title: String, targetDate: Date?) async {
        guard let membership, !needsJoinSetup else { return }
        let hatim = Hatim(title: title.trimmed.isEmpty ? L("Aile hatmi") : title.trimmed, targetDate: targetDate)
        await run {
            try await self.cloud.saveHatimHeader(hatim, membership: membership)
            await self.refresh()
        }
    }

    /// Hatimde değişiklik: önce ekranda gösterir, sonra yalnız değişen cüzleri yazar.
    func updateHatim(_ id: String, _ change: (inout Hatim) -> [HatimCuz]) async {
        guard let membership, let index = snapshot.hatims.firstIndex(where: { $0.id == id }) else { return }
        var hatim = snapshot.hatims[index]
        let changed = change(&hatim)
        guard !changed.isEmpty else { return }
        snapshot.hatims[index] = hatim
        await run {
            try await self.cloud.saveCuzler(changed, hatimID: id, membership: membership)
        }
    }

    func deleteHatim(_ hatim: Hatim) async {
        guard let membership else { return }
        await run {
            try await self.cloud.deleteHatim(hatim, membership: membership)
            await self.refresh()
        }
    }

    // MARK: Ayrılmak

    /// Kurucu aileyi kapatır; diğerleri aileden ayrılır. Hatimdeki okunmamış cüzleri boşa çıkarır.
    func leave() async {
        guard let membership else { return }
        await run {
            if membership.role != .organizer, !membership.displayName.isEmpty {
                for hatim in self.snapshot.hatims {
                    var h = hatim
                    let released = h.release(name: membership.displayName)
                    try? await self.cloud.saveCuzler(released, hatimID: h.id, membership: membership)
                }
            }
            try await self.cloud.leave(membership)
            self.clearLocalFamily()
        }
    }

    /// "Verilerimi sil" için: iCloud'daki kendi aile kayıtlarını siler, paylaşımdan çıkar
    /// (kurucuysa aileyi kapatır). Hata olursa açıklamasını döndürür.
    func eraseCloudData() async -> String? {
        guard let membership else { return nil }
        do {
            if membership.role != .organizer, !membership.displayName.isEmpty {
                for hatim in snapshot.hatims {
                    var h = hatim
                    let released = h.release(name: membership.displayName)
                    try? await cloud.saveCuzler(released, hatimID: h.id, membership: membership)
                }
            }
            try await cloud.leave(membership)
            clearLocalFamily()
            return nil
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
            clearLocalFamily()
            return nil
        } catch {
            return Self.describe(error)
        }
    }

    private func clearLocalFamily() {
        state.family = nil
        state.appliedChildPlan = nil
        if state.iftarTable.isEnabled { state.iftarTable = IftarTableSettings(isEnabled: false) }
        membership = nil
        snapshot = FamilySnapshot()
        model.reloadFromStore()
    }

    // MARK: Yardımcılar

    private func store(_ m: FamilyMembership) {
        state.family = m
        membership = m
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await work()
        } catch {
            errorMessage = Self.describe(error)
        }
    }

    static func describe(_ error: Error) -> String {
        if let e = error as? FamilyCloudError { return e.localizedDescription }
        if let ck = error as? CKError {
            switch ck.code {
            case .notAuthenticated:
                return FamilyCloudError.noAccount.localizedDescription
            case .networkUnavailable, .networkFailure:
                return L("İnternet bağlantısı yok. Bağlanınca tekrar deneyin.")
            case .quotaExceeded:
                return L("Aileyi kuranın iCloud alanı dolu.")
            case .participantMayNeedVerification:
                return L("Daveti açmak için iCloud hesabınızı doğrulamanız gerekiyor.")
            default:
                break
            }
        }
        return L("iCloud ile eşitlenemedi: \(error.localizedDescription)")
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - Davet bağlantısı ve sessiz bildirim

/// Uygulama ekranı hazır olmadan gelen davet bağlantısı.
@MainActor
enum PendingShare {
    private static var metadata: CKShare.Metadata?
    static func put(_ m: CKShare.Metadata) { metadata = m }
    static func take() -> CKShare.Metadata? {
        defer { metadata = nil }
        return metadata
    }
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if AppConfig.familyFeatureEnabled, AppConfig.makeState().family != nil {
            application.registerForRemoteNotifications()
        }
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    /// iCloud'daki aile verisi değişti (sessiz bildirim): eşitle ve kilitleri yeniden planla.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        Task { @MainActor in
            let changed: Bool
            if let store = FamilyStore.current {
                changed = await store.refresh()
            } else {
                changed = await FamilySync.syncInBackground()
            }
            completionHandler(changed ? .newData : .noData)
        }
    }
}

@MainActor
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            FamilyStore.receive(metadata)
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        FamilyStore.receive(cloudKitShareMetadata)
    }
}

/// Apple'ın iCloud paylaşım ekranı (UICloudSharingController).
@MainActor
enum SharePresenter {
    static func present(share: CKShare, container: CKContainer) {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite]
        controller.modalPresentationStyle = .formSheet
        topViewController()?.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
