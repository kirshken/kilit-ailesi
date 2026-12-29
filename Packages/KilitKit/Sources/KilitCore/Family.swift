import Foundation

// MARK: - Aile modu
//
// Aile verisi Apple'ın iCloud paylaşımıyla (CloudKit) aile üyeleri arasında taşınır;
// geliştiricinin sunucusu yoktur. Bu dosyadaki türler yalnızca veri ve kurallardır;
// iCloud ile konuşan kod uygulama hedefindedir. Ayrıntı: Apps/NamazKilidi/Yayin/aile-modu.md

/// Ailedeki rolünüz.
public enum FamilyRole: String, Codable, Hashable, Sendable, CaseIterable {
    /// Aileyi kuran ve davet eden yetişkin. Çocukların kilit planını yönetir.
    case organizer
    /// Davetle katılan yetişkin (eş, büyük kardeş). Hatme ve iftar sofrasına katılır.
    case member
    /// 13-17 yaş arası, Apple Aile Paylaşımı'nda çocuk hesabı olan üye. Kilit planı ebeveynden gelir.
    case child

    public var displayName: String {
        switch self {
        case .organizer: return L("Aileyi kuran")
        case .member: return L("Yetişkin üye")
        case .child: return L("Çocuk")
        }
    }
}

/// Bu telefonun ailedeki yeri. Yalnız bu telefonda saklanır.
public struct FamilyMembership: Codable, Hashable, Sendable {
    public var role: FamilyRole
    /// Aile içinde görünen ad ("Annem", "Ali").
    public var displayName: String
    /// Bu telefonu temsil eden üye kaydının kimliği (rastgele).
    public var memberID: String
    /// Çocuk rolünde, ebeveynin oluşturduğu çocuk kaydının kimliği.
    public var childKey: String?
    /// Ortak bölgenin adı ve sahibi (iCloud).
    public var zoneName: String
    public var zoneOwner: String
    /// Çocuk rolünde Ekran Süresi ebeveyn onayı verildi mi.
    public var childAuthorizationApproved: Bool

    public init(role: FamilyRole, displayName: String, memberID: String = UUID().uuidString,
                childKey: String? = nil, zoneName: String = FamilyMembership.defaultZoneName,
                zoneOwner: String, childAuthorizationApproved: Bool = false) {
        self.role = role
        self.displayName = displayName
        self.memberID = memberID
        self.childKey = childKey
        self.zoneName = zoneName
        self.zoneOwner = zoneOwner
        self.childAuthorizationApproved = childAuthorizationApproved
    }

    public static let defaultZoneName = "Aile"
    public static let storageKey = "kilit.aile"
}

/// Ebeveynin bir çocuk için belirlediği kilit planı. Çocuğun telefonu bu planı uygular.
/// Seçilen uygulamalar planda yoktur: Apple bunları yalnız çocuğun telefonunda şifreli belirteç olarak tutar.
public struct ChildLockPlan: Codable, Hashable, Sendable, Identifiable {
    public var childKey: String
    public var name: String
    public var settings: LockSettings
    /// Çocuk, kilitlenecek uygulamaları kendi telefonunda değiştirebilir mi.
    public var allowSelectionChange: Bool
    public var updatedAt: Date

    public var id: String { childKey }

    public init(childKey: String = UUID().uuidString, name: String, settings: LockSettings = LockSettings(),
                allowSelectionChange: Bool = true, updatedAt: Date = Date()) {
        self.childKey = childKey
        self.name = name
        self.settings = settings
        self.allowSelectionChange = allowSelectionChange
        self.updatedAt = updatedAt
    }

    public static let appliedKey = "kilit.aile.uygulananPlan"
}

/// İftar sofrası kilidi: Ramazan'da iftardan biraz önce başlar, sofradan sonra biter.
/// Ailenin kurucusu önerir; yetişkinler kendi telefonlarında katılmayı seçer, çocuklarda ebeveyn açar.
public struct IftarTableSettings: Codable, Hashable, Sendable {
    public var isEnabled: Bool
    public var minutesBefore: Int
    public var minutesAfter: Int

    public init(isEnabled: Bool = false, minutesBefore: Int = 10, minutesAfter: Int = 45) {
        self.isEnabled = isEnabled
        self.minutesBefore = min(max(minutesBefore, 0), 60)
        // Ekran Süresi 15 dakikadan kısa pencereyi kabul etmez.
        self.minutesAfter = min(max(minutesAfter, LockPlanner.minimumMinutes - self.minutesBefore, 0), 120)
    }

    public static let beforeOptions = [0, 5, 10, 15, 30]
    public static let afterOptions = [15, 30, 45, 60, 90]
    public static let storageKey = "kilit.iftarSofrasi"
}

/// Aile kaydı: ailenin adı ve önerilen iftar sofrası ayarı.
public struct FamilyInfo: Codable, Hashable, Sendable {
    public var name: String
    public var iftarTable: IftarTableSettings
    public var updatedAt: Date

    public init(name: String, iftarTable: IftarTableSettings = IftarTableSettings(), updatedAt: Date = Date()) {
        self.name = name
        self.iftarTable = iftarTable
        self.updatedAt = updatedAt
    }
}

/// Aile listesinde görünen üye. Her telefon kendi kaydını yazar.
public struct FamilyMember: Codable, Hashable, Sendable, Identifiable {
    public var memberID: String
    public var name: String
    public var role: FamilyRole
    public var childKey: String?
    /// Çocuk telefonunda kilit kuruldu mu (ebeveyn onayı ve uygulama seçimi). Ebeveyne yalnız bu görünür.
    public var lockReady: Bool
    public var updatedAt: Date

    public var id: String { memberID }

    public init(memberID: String, name: String, role: FamilyRole, childKey: String? = nil,
                lockReady: Bool = false, updatedAt: Date = Date()) {
        self.memberID = memberID
        self.name = name
        self.role = role
        self.childKey = childKey
        self.lockReady = lockReady
        self.updatedAt = updatedAt
    }
}

// MARK: - Aile hatmi

/// Hatimdeki bir cüz. Her cüz ayrı kayıttır; iki kişi aynı anda farklı cüzleri işaretlerse çakışmaz.
public struct HatimCuz: Codable, Hashable, Sendable, Identifiable {
    public let number: Int
    public var assignee: String?
    public var isDone: Bool
    public var updatedAt: Date

    public var id: Int { number }

    public init(number: Int, assignee: String? = nil, isDone: Bool = false, updatedAt: Date = .distantPast) {
        self.number = number
        self.assignee = assignee
        self.isDone = isDone
        self.updatedAt = updatedAt
    }
}

/// Aile hatmi: 30 cüz aile üyelerine dağıtılır, okunanlar işaretlenir.
public struct Hatim: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public var title: String
    public var createdAt: Date
    /// Bitirme hedefi (ör. Kadir Gecesi). İsteğe bağlı.
    public var targetDate: Date?
    public private(set) var cuzler: [HatimCuz]

    public static let cuzCount = 30

    public init(id: String = UUID().uuidString, title: String, createdAt: Date = Date(), targetDate: Date? = nil,
                cuzler: [HatimCuz]? = nil) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.targetDate = targetDate
        let given = Dictionary((cuzler ?? []).map { ($0.number, $0) }, uniquingKeysWith: { a, b in a.updatedAt >= b.updatedAt ? a : b })
        self.cuzler = (1...Self.cuzCount).map { given[$0] ?? HatimCuz(number: $0) }
    }

    public var doneCount: Int { cuzler.filter(\.isDone).count }
    public var isComplete: Bool { doneCount == Self.cuzCount }
    public var unassigned: [HatimCuz] { cuzler.filter { $0.assignee == nil && !$0.isDone } }

    public func cuz(_ number: Int) -> HatimCuz? {
        guard (1...Self.cuzCount).contains(number) else { return nil }
        return cuzler[number - 1]
    }

    public func assigned(to name: String) -> [HatimCuz] { cuzler.filter { $0.assignee == name } }

    /// Cüzü birine verir (`nil`: boşa çıkarır). Değişen cüzü döndürür.
    @discardableResult
    public mutating func assign(_ number: Int, to name: String?, at date: Date = Date()) -> HatimCuz? {
        guard (1...Self.cuzCount).contains(number) else { return nil }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        cuzler[number - 1].assignee = (trimmed?.isEmpty ?? true) ? nil : trimmed
        cuzler[number - 1].updatedAt = date
        return cuzler[number - 1]
    }

    /// Cüzün okundu işaretini değiştirir. Değişen cüzü döndürür.
    @discardableResult
    public mutating func setDone(_ number: Int, _ done: Bool, at date: Date = Date()) -> HatimCuz? {
        guard (1...Self.cuzCount).contains(number) else { return nil }
        cuzler[number - 1].isDone = done
        cuzler[number - 1].updatedAt = date
        return cuzler[number - 1]
    }

    /// Boştaki ilk cüzü verilen kişiye verir.
    @discardableResult
    public mutating func takeNext(for name: String, at date: Date = Date()) -> HatimCuz? {
        guard let next = unassigned.first else { return nil }
        return assign(next.number, to: name, at: date)
    }

    /// Boştaki cüzleri sırayla kişiler arasında paylaştırır. Değişen cüzleri döndürür.
    @discardableResult
    public mutating func distribute(among names: [String], at date: Date = Date()) -> [HatimCuz] {
        let people = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !people.isEmpty else { return [] }
        var changed: [HatimCuz] = []
        for (i, cuz) in unassigned.enumerated() {
            if let c = assign(cuz.number, to: people[i % people.count], at: date) { changed.append(c) }
        }
        return changed
    }

    /// Bir cüzün daha yeni hâlini alır (son yazan kazanır).
    public mutating func merge(_ incoming: HatimCuz) {
        guard (1...Self.cuzCount).contains(incoming.number) else { return }
        if incoming.updatedAt >= cuzler[incoming.number - 1].updatedAt {
            cuzler[incoming.number - 1] = incoming
        }
    }

    /// Bir kişi aileden ayrılırken: okumadığı cüzleri boşa çıkarır. Değişen cüzleri döndürür.
    @discardableResult
    public mutating func release(name: String, at date: Date = Date()) -> [HatimCuz] {
        cuzler.filter { $0.assignee == name && !$0.isDone }.compactMap { assign($0.number, to: nil, at: date) }
    }
}
