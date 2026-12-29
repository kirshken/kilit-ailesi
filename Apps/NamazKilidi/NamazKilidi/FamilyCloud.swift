import Foundation
import CloudKit
import KilitCore
import KilitBlocking

/// Aile modunun iCloud tarafı. Veri Apple'ın CloudKit paylaşımıyla taşınır:
/// aileyi kuranın iCloud'unda "Aile" adlı bir bölge açılır ve bölge davetle paylaşılır.
/// Geliştiricinin sunucusu yoktur; geliştirici bu veriyi göremez.
///
/// Kayıtlar (her biri tek bir "json" alanı taşır):
/// - Aile        "aile"            FamilyInfo (ad, iftar sofrası önerisi)
/// - Uye         <memberID>        FamilyMember (ad, rol, çocukta "kilit kuruldu")
/// - CocukPlani  <childKey>        ChildLockPlan (ebeveynin belirlediği kilit zamanları)
/// - Hatim       <hatimID>         Hatim başlığı ve hedef tarihi
/// - HatimCuz    <hatimID>.<n>     HatimCuz (kime verildi, okundu mu)
struct FamilySnapshot: Equatable {
    var info: FamilyInfo?
    var members: [FamilyMember] = []
    var childPlans: [ChildLockPlan] = []
    var hatims: [Hatim] = []
}

enum FamilyCloudError: LocalizedError {
    case noAccount
    case notInFamily

    var errorDescription: String? {
        switch self {
        case .noAccount:
            return L("Bu telefonda iCloud'a giriş yapılmamış ya da iCloud Drive kapalı. Ayarlar > [adınız] > iCloud'dan açabilirsiniz.")
        case .notInFamily:
            return L("Bu telefon bir aileye bağlı değil.")
        }
    }
}

final class FamilyCloud {
    static let shared = FamilyCloud()

    /// Tembel: kilitsiz sürümde iCloud yetkisi yok, kap hiç açılmamalı.
    lazy var container = CKContainer(identifier: AppConfig.cloudContainer)

    enum RecordType {
        static let info = "Aile"
        static let member = "Uye"
        static let childPlan = "CocukPlani"
        static let hatim = "Hatim"
        static let cuz = "HatimCuz"
    }

    static let infoRecordName = "aile"
    private static let jsonKey = "json"

    // MARK: Hesap ve bölge

    func isAccountAvailable() async -> Bool {
        (try? await container.accountStatus()) == .available
    }

    func database(for membership: FamilyMembership) -> CKDatabase {
        membership.role == .organizer ? container.privateCloudDatabase : container.sharedCloudDatabase
    }

    func zoneID(for membership: FamilyMembership) -> CKRecordZone.ID {
        CKRecordZone.ID(zoneName: membership.zoneName, ownerName: membership.zoneOwner)
    }

    // MARK: Aileyi kurmak ve davet

    /// Kurucunun iCloud'unda aile bölgesini ve paylaşımını açar, ilk kayıtları yazar.
    func createFamily(name: String, myName: String) async throws -> FamilyMembership {
        guard await isAccountAvailable() else { throw FamilyCloudError.noAccount }
        let db = container.privateCloudDatabase
        let zone = CKRecordZone(zoneName: FamilyMembership.defaultZoneName)
        let result = try await db.modifyRecordZones(saving: [zone], deleting: [])
        for value in result.saveResults.values { _ = try value.get() }

        let membership = FamilyMembership(role: .organizer, displayName: myName, zoneOwner: CKCurrentUserDefaultName)
        let share = CKShare(recordZoneID: zone.zoneID)
        share[CKShare.SystemFieldKey.title] = L("\(name) · Vakit Geldi") as CKRecordValue
        share.publicPermission = .none

        let me = FamilyMember(memberID: membership.memberID, name: myName, role: .organizer)
        try await save([
            share,
            try record(FamilyInfo(name: name), type: RecordType.info, name: Self.infoRecordName, zone: zone.zoneID),
            try record(me, type: RecordType.member, name: me.memberID, zone: zone.zoneID),
        ], in: db)
        return membership
    }

    /// Aile bölgesinin paylaşımı (davet için). Yoksa yeniden açar.
    func share(for membership: FamilyMembership) async throws -> CKShare {
        let db = container.privateCloudDatabase
        let zoneID = zoneID(for: membership)
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        do {
            if let share = try await db.record(for: shareID) as? CKShare { return share }
        } catch let error as CKError where error.code == .unknownItem {
            // Paylaşım silinmiş; aşağıda yeniden açılır.
        }
        let share = CKShare(recordZoneID: zoneID)
        share.publicPermission = .none
        try await save([share], in: db)
        return share
    }

    /// Davet bağlantısına dokunulunca: paylaşımı kabul eder. Üyelik henüz adsızdır; kişi rolünü seçince tamamlanır.
    func accept(_ metadata: CKShare.Metadata) async throws -> FamilyMembership {
        _ = try await container.accept(metadata)
        let zoneID = metadata.share.recordID.zoneID
        return FamilyMembership(role: .member, displayName: "", zoneName: zoneID.zoneName, zoneOwner: zoneID.ownerName)
    }

    // MARK: Okuma

    /// Aile bölgesindeki bütün kayıtları okur.
    func fetch(_ membership: FamilyMembership) async throws -> FamilySnapshot {
        let records = try await fetchAllRecords(in: zoneID(for: membership), db: database(for: membership))
        var snapshot = FamilySnapshot()
        var hatimHeaders: [String: Hatim] = [:]
        var cuzByHatim: [String: [HatimCuz]] = [:]
        for record in records {
            switch record.recordType {
            case RecordType.info:
                snapshot.info = decode(FamilyInfo.self, from: record)
            case RecordType.member:
                if let m = decode(FamilyMember.self, from: record) { snapshot.members.append(m) }
            case RecordType.childPlan:
                if let p = decode(ChildLockPlan.self, from: record) { snapshot.childPlans.append(p) }
            case RecordType.hatim:
                if let h = decode(Hatim.self, from: record) { hatimHeaders[h.id] = h }
            case RecordType.cuz:
                let hatimID = String(record.recordID.recordName.split(separator: ".").first ?? "")
                if let c = decode(HatimCuz.self, from: record) { cuzByHatim[hatimID, default: []].append(c) }
            default:
                break
            }
        }
        snapshot.hatims = hatimHeaders.values.map { header in
            var hatim = header
            for cuz in cuzByHatim[header.id] ?? [] { hatim.merge(cuz) }
            return hatim
        }.sorted { $0.createdAt > $1.createdAt }
        snapshot.members.sort { ($0.role.sortOrder, $0.name) < ($1.role.sortOrder, $1.name) }
        snapshot.childPlans.sort { $0.name < $1.name }
        return snapshot
    }

    // MARK: Yazma

    func saveInfo(_ info: FamilyInfo, membership: FamilyMembership) async throws {
        try await save(info, type: RecordType.info, name: Self.infoRecordName, membership: membership)
    }

    func saveMember(_ member: FamilyMember, membership: FamilyMembership) async throws {
        try await save(member, type: RecordType.member, name: member.memberID, membership: membership)
    }

    func saveChildPlan(_ plan: ChildLockPlan, membership: FamilyMembership) async throws {
        try await save(plan, type: RecordType.childPlan, name: plan.childKey, membership: membership)
    }

    func deleteChildPlan(_ plan: ChildLockPlan, membership: FamilyMembership) async throws {
        try await delete([CKRecord.ID(recordName: plan.childKey, zoneID: zoneID(for: membership))], membership: membership)
    }

    /// Yeni hatim: başlık kaydı (cüzler ilk değiştiklerinde yazılır).
    func saveHatimHeader(_ hatim: Hatim, membership: FamilyMembership) async throws {
        // Başlık kaydına cüzler yazılmaz; her cüz kendi kaydında.
        let header = Hatim(id: hatim.id, title: hatim.title, createdAt: hatim.createdAt, targetDate: hatim.targetDate)
        try await save(header, type: RecordType.hatim, name: hatim.id, membership: membership)
    }

    func saveCuzler(_ cuzler: [HatimCuz], hatimID: String, membership: FamilyMembership) async throws {
        guard !cuzler.isEmpty else { return }
        let zone = zoneID(for: membership)
        let records = try cuzler.map { try record($0, type: RecordType.cuz, name: "\(hatimID).\($0.number)", zone: zone) }
        try await save(records, in: database(for: membership))
    }

    func deleteHatim(_ hatim: Hatim, membership: FamilyMembership) async throws {
        let zone = zoneID(for: membership)
        let ids = [CKRecord.ID(recordName: hatim.id, zoneID: zone)]
            + (1...Hatim.cuzCount).map { CKRecord.ID(recordName: "\(hatim.id).\($0)", zoneID: zone) }
        try await delete(ids, membership: membership)
    }

    // MARK: Ayrılmak

    /// Kurucu: aile bölgesini siler (paylaşım ve bütün aile verisi kalkar).
    /// Diğerleri: kendi üye kaydını siler ve paylaşımdan çıkar.
    func leave(_ membership: FamilyMembership) async throws {
        let zone = zoneID(for: membership)
        if membership.role == .organizer {
            _ = try await container.privateCloudDatabase.deleteRecordZone(withID: zone)
        } else {
            try? await delete([CKRecord.ID(recordName: membership.memberID, zoneID: zone)], membership: membership)
            _ = try await container.sharedCloudDatabase.deleteRecordZone(withID: zone)
        }
    }

    // MARK: Değişiklik bildirimi

    /// Aile verisi değişince sessiz bildirim gelsin (kilit planı uygulama kapalıyken de tazelensin).
    func subscribe(_ membership: FamilyMembership) async {
        let id = membership.role == .organizer ? "aile-ozel" : "aile-paylasilan"
        let subscription = CKDatabaseSubscription(subscriptionID: id)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try? await database(for: membership).save(subscription)
    }

    // MARK: Yardımcılar

    private func record<T: Encodable>(_ value: T, type: String, name: String, zone: CKRecordZone.ID) throws -> CKRecord {
        let record = CKRecord(recordType: type, recordID: CKRecord.ID(recordName: name, zoneID: zone))
        record[Self.jsonKey] = try JSONEncoder().encode(value) as NSData
        return record
    }

    private func decode<T: Decodable>(_ type: T.Type, from record: CKRecord) -> T? {
        guard let data = record[Self.jsonKey] as? Data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, type: String, name: String, membership: FamilyMembership) async throws {
        let r = try record(value, type: type, name: name, zone: zoneID(for: membership))
        try await save([r], in: database(for: membership))
    }

    /// Kayıtları yazar; son yazan kazanır. Kayıtlardan biri yazılamazsa hata verir.
    private func save(_ records: [CKRecord], in db: CKDatabase) async throws {
        let result = try await db.modifyRecords(saving: records, deleting: [], savePolicy: .allKeys, atomically: false)
        for value in result.saveResults.values { _ = try value.get() }
    }

    private func delete(_ ids: [CKRecord.ID], membership: FamilyMembership) async throws {
        let result = try await database(for: membership).modifyRecords(saving: [], deleting: ids, savePolicy: .allKeys,
                                                                       atomically: false)
        for value in result.deleteResults.values {
            do { try value.get() } catch let error as CKError where error.code == .unknownItem { continue }
        }
    }

    private func fetchAllRecords(in zoneID: CKRecordZone.ID, db: CKDatabase) async throws -> [CKRecord] {
        try await withCheckedThrowingContinuation { continuation in
            var records: [CKRecord] = []
            let operation = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: CKFetchRecordZoneChangesOperation.ZoneConfiguration()]
            )
            operation.recordWasChangedBlock = { _, result in
                if case .success(let record) = result { records.append(record) }
            }
            operation.fetchRecordZoneChangesResultBlock = { result in
                switch result {
                case .success: continuation.resume(returning: records)
                case .failure(let error): continuation.resume(throwing: error)
                }
            }
            operation.qualityOfService = .userInitiated
            db.add(operation)
        }
    }
}

private extension FamilyRole {
    var sortOrder: Int {
        switch self {
        case .organizer: return 0
        case .member: return 1
        case .child: return 2
        }
    }
}

// MARK: - Uygulama kapalıyken eşitleme

/// Aile verisini bu telefonun kilit ayarlarına uygular. Sessiz bildirimde ve arka plan yenilemesinde de çalışır.
enum FamilySync {
    /// Çocukta: ebeveynin planını ve iftar sofrasını uygular. Yetişkinde: iftar sofrasına katıldıysa
    /// ailenin dakikalarını alır, aile kapattıysa kapatır. Bir şey değiştiyse `true` döner.
    @discardableResult
    static func apply(_ snapshot: FamilySnapshot, to state: KilitState) -> Bool {
        guard let membership = state.family, !membership.displayName.isEmpty else { return false }
        let familyIftar = snapshot.info?.iftarTable ?? IftarTableSettings()
        switch membership.role {
        case .child:
            guard let key = membership.childKey,
                  let plan = snapshot.childPlans.first(where: { $0.childKey == key }) else {
                // Ebeveyn çocuk kaydını sildi: kilit ayarları bu telefonda kalır ama artık çocuk yönetir.
                if state.appliedChildPlan != nil {
                    state.appliedChildPlan = nil
                    var m = membership
                    m.role = .member
                    m.childKey = nil
                    state.family = m
                    return true
                }
                return false
            }
            return state.apply(childPlan: plan, iftar: familyIftar)
        case .member:
            let mine = state.iftarTable
            guard mine.isEnabled else { return false }
            let updated = familyIftar.isEnabled ? familyIftar : IftarTableSettings(isEnabled: false)
            guard updated != mine else { return false }
            state.iftarTable = updated
            return true
        case .organizer:
            guard familyIftar != state.iftarTable, snapshot.info != nil else { return false }
            state.iftarTable = familyIftar
            return true
        }
    }

    /// Uygulama arayüzü açık değilken: aileyi okur, uygular ve gerekiyorsa kilitleri yeniden planlar.
    @MainActor
    static func syncInBackground() async -> Bool {
        guard AppConfig.familyFeatureEnabled else { return false }
        let state = AppConfig.makeState()
        guard let membership = state.family, !membership.displayName.isEmpty,
              let snapshot = try? await FamilyCloud.shared.fetch(membership) else { return false }
        guard apply(snapshot, to: state) else { return false }
        if KilitAuthorization.isApproved {
            LockScheduler.planAhead(state: state, calendar: AppConfig.calendar)
        }
        return true
    }
}
