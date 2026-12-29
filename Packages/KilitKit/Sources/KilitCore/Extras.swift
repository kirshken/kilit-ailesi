import Foundation

// MARK: - Vakit bildirimleri

/// Bildirim kurulabilen altı vakit (Güneş dahil).
public enum NotifySlot: String, CaseIterable, Codable, Hashable, Sendable {
    case imsak, gunes, ogle, ikindi, aksam, yatsi

    public var title: String {
        switch self {
        case .imsak: return "İmsak"
        case .gunes: return "Güneş"
        case .ogle: return "Öğle"
        case .ikindi: return "İkindi"
        case .aksam: return "Akşam"
        case .yatsi: return "Yatsı"
        }
    }

    public func date(in t: DailyPrayerTimes) -> Date {
        switch self {
        case .imsak: return t.imsak
        case .gunes: return t.gunes
        case .ogle: return t.ogle
        case .ikindi: return t.ikindi
        case .aksam: return t.aksam
        case .yatsi: return t.yatsi
        }
    }
}

/// Her vakit için bildirim tercihi.
public struct NotificationPreference: Codable, Hashable, Sendable {
    /// Vakitten kaç dakika önce; `nil` kapalı, 0 vaktinde.
    public var minutesBefore: Int?
    /// Vaktinde ezan sesi çalsın mı (yalnızca vaktinde bildirimde).
    public var ezan: Bool

    public init(minutesBefore: Int? = 0, ezan: Bool = false) {
        self.minutesBefore = minutesBefore
        self.ezan = ezan
    }

    public static let choices: [Int?] = [nil, 0, 5, 10, 15, 30, 45]

    public static func label(_ minutes: Int?) -> String {
        switch minutes {
        case nil: return "Kapalı"
        case 0?: return "Vaktinde"
        case let m?: return "\(m) dk önce"
        }
    }
}

public struct NotificationSettings: Codable, Hashable, Sendable {
    public var preferences: [NotifySlot: NotificationPreference]

    public init(preferences: [NotifySlot: NotificationPreference]? = nil) {
        self.preferences = preferences ?? [
            .imsak: NotificationPreference(minutesBefore: 0),
            .gunes: NotificationPreference(minutesBefore: nil),
            .ogle: NotificationPreference(minutesBefore: 0),
            .ikindi: NotificationPreference(minutesBefore: 0),
            .aksam: NotificationPreference(minutesBefore: 0),
            .yatsi: NotificationPreference(minutesBefore: 0),
        ]
    }

    public subscript(slot: NotifySlot) -> NotificationPreference {
        get { preferences[slot] ?? NotificationPreference(minutesBefore: nil) }
        set { preferences[slot] = newValue }
    }

    public var isAnyOn: Bool { preferences.values.contains { $0.minutesBefore != nil } }

    public static let storageKey = "kilit.notifications"
}

/// Planlanacak tek bir bildirim.
public struct PlannedNotification: Hashable, Sendable {
    public let id: String
    public let date: Date
    public let title: String
    public let body: String
    public let ezan: Bool
}

/// Önümüzdeki vakitler için bildirimleri üretir. iOS en fazla 64 bekleyen bildirime izin verir.
public struct NotificationPlanner: Sendable {
    public static let defaultLimit = 60

    public init() {}

    public func plan(times: [DailyPrayerTimes], settings: NotificationSettings, now: Date,
                     limit: Int = NotificationPlanner.defaultLimit) -> [PlannedNotification] {
        var result: [PlannedNotification] = []
        for day in times.sorted(by: { $0.day < $1.day }) {
            for slot in NotifySlot.allCases {
                let pref = settings[slot]
                guard let before = pref.minutesBefore else { continue }
                let at = slot.date(in: day).addingTimeInterval(TimeInterval(-before * 60))
                guard at > now else { continue }
                let title: String
                let body: String
                if slot == .gunes {
                    title = before == 0 ? "Güneş doğdu" : "Güneşin doğmasına \(before) dakika"
                    body = "Sabah namazı vakti \(before == 0 ? "çıktı" : "çıkmak üzere")."
                } else if before == 0 {
                    title = "\(slot.title) vakti girdi"
                    body = "Hayırlı ibadetler."
                } else {
                    title = "\(slot.title) vaktine \(before) dakika"
                    body = "Hazırlanmak için güzel bir an."
                }
                result.append(PlannedNotification(id: "kilit.bildirim.\(slot.rawValue).\(day.day.description)",
                                                  date: at, title: title, body: body,
                                                  ezan: pref.ezan && before == 0 && slot != .gunes))
                if result.count > limit { return closing(Array(result.prefix(limit))) }
            }
        }
        return result
    }

    /// Sığmayan bildirim varsa sonuncusu haber verir: telefon arka planda yenileyememişse
    /// bildirimler sessizce kesilmesin.
    private func closing(_ plan: [PlannedNotification]) -> [PlannedNotification] {
        guard let last = plan.last else { return plan }
        return plan.dropLast() + [PlannedNotification(id: last.id, date: last.date, title: last.title,
                                                      body: "Vakit bildirimlerinin sürmesi için uygulamayı bir kez açın.",
                                                      ezan: last.ezan)]
    }
}

// MARK: - Kaza takibi

/// Kaza namazı sayaçları. Sadece cihazda tutulur.
public struct KazaLog: Codable, Hashable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable {
        case sabah, ogle, ikindi, aksam, yatsi, vitir, oruc
        /// Namaz sayaçları (oruç hariç).
        public static let namaz: [Kind] = [.sabah, .ogle, .ikindi, .aksam, .yatsi, .vitir]
        public var title: String {
            switch self {
            case .sabah: return "Sabah"
            case .ogle: return "Öğle"
            case .ikindi: return "İkindi"
            case .aksam: return "Akşam"
            case .yatsi: return "Yatsı"
            case .vitir: return "Vitir"
            case .oruc: return "Oruç"
            }
        }
    }

    public private(set) var counts: [Kind: Int]

    public init(counts: [Kind: Int] = [:]) { self.counts = counts }

    public subscript(kind: Kind) -> Int { counts[kind] ?? 0 }

    public var total: Int { counts.values.reduce(0, +) }

    /// Borç ekler (kılınamayan namaz).
    public mutating func add(_ kind: Kind, _ amount: Int = 1) {
        counts[kind] = max(0, self[kind] + amount)
    }

    /// Kaza kılındı: borçtan düşer, sıfırın altına inmez.
    public mutating func pray(_ kind: Kind, _ amount: Int = 1) {
        counts[kind] = max(0, self[kind] - amount)
    }

    /// Tekerlekle girilebilen en büyük sayı.
    public static let maximumEntry = 99_999

    /// Borcu doğrudan verilen sayıya getirir.
    public mutating func set(_ kind: Kind, to value: Int) {
        counts[kind] = max(0, value)
    }

    /// Bütün vakitleri sıfırlar.
    public mutating func reset() { counts = [:] }

    /// Gün sayısı kadar her vakti (vitir dahil) ekler; oruca dokunmaz.
    public mutating func addDays(_ days: Int) {
        for k in Kind.namaz { add(k, days) }
    }

    public static let storageKey = "kilit.kaza"
}

// MARK: - Zikirmatik

public struct Zikir: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let target: Int

    public static let presets: [Zikir] = [
        Zikir(id: "subhanallah", name: "Sübhânallah", target: 33),
        Zikir(id: "elhamdulillah", name: "Elhamdülillah", target: 33),
        Zikir(id: "allahuekber", name: "Allâhu ekber", target: 33),
        Zikir(id: "lailaheillallah", name: "Lâ ilâhe illallah", target: 100),
        Zikir(id: "estagfirullah", name: "Estağfirullah", target: 100),
        Zikir(id: "salavat", name: "Salavat", target: 100),
        Zikir(id: "serbest", name: "Serbest sayaç", target: 0),
    ]
}

public struct ZikirState: Codable, Hashable, Sendable {
    public var selectedID: String
    public private(set) var counts: [String: Int]
    /// Toplam tur (hedef tamamlama) sayısı.
    public private(set) var rounds: [String: Int]

    public init(selectedID: String = Zikir.presets[0].id, counts: [String: Int] = [:], rounds: [String: Int] = [:]) {
        self.selectedID = selectedID
        self.counts = counts
        self.rounds = rounds
    }

    public var selected: Zikir { Zikir.presets.first { $0.id == selectedID } ?? Zikir.presets[0] }

    public func count(_ id: String) -> Int { counts[id] ?? 0 }

    /// Bir sayar. Hedef tamamlanırsa `true` döner ve sayaç tura eklenip sıfırlanır.
    @discardableResult
    public mutating func increment() -> Bool {
        let z = selected
        let next = count(z.id) + 1
        if z.target > 0 && next >= z.target {
            counts[z.id] = 0
            rounds[z.id, default: 0] += 1
            return true
        }
        counts[z.id] = next
        return false
    }

    public mutating func reset() {
        counts[selectedID] = 0
        rounds[selectedID] = 0
    }

    public static let storageKey = "kilit.zikir"
}

// MARK: - Kur'an

/// Sure adları (Diyanet yazımı) ve ayet sayıları.
public enum Surahs {
    public static let names: [String] = [
        "Fâtiha", "Bakara", "Âl-i İmrân", "Nisâ", "Mâide", "En'âm", "A'râf", "Enfâl", "Tevbe", "Yûnus",
        "Hûd", "Yûsuf", "Ra'd", "İbrâhîm", "Hicr", "Nahl", "İsrâ", "Kehf", "Meryem", "Tâhâ",
        "Enbiyâ", "Hac", "Mü'minûn", "Nûr", "Furkân", "Şuarâ", "Neml", "Kasas", "Ankebût", "Rûm",
        "Lokmân", "Secde", "Ahzâb", "Sebe'", "Fâtır", "Yâsîn", "Sâffât", "Sâd", "Zümer", "Mü'min",
        "Fussılet", "Şûrâ", "Zuhruf", "Duhân", "Câsiye", "Ahkâf", "Muhammed", "Fetih", "Hucurât", "Kâf",
        "Zâriyât", "Tûr", "Necm", "Kamer", "Rahmân", "Vâkıa", "Hadîd", "Mücâdele", "Haşr", "Mümtehine",
        "Saf", "Cuma", "Münâfikûn", "Teğâbün", "Talâk", "Tahrîm", "Mülk", "Kalem", "Hâkka", "Meâric",
        "Nûh", "Cin", "Müzzemmil", "Müddessir", "Kıyâme", "İnsân", "Mürselât", "Nebe'", "Nâziât", "Abese",
        "Tekvîr", "İnfitâr", "Mutaffifîn", "İnşikâk", "Bürûc", "Târık", "A'lâ", "Gâşiye", "Fecr", "Beled",
        "Şems", "Leyl", "Duhâ", "İnşirâh", "Tîn", "Alak", "Kadr", "Beyyine", "Zilzâl", "Âdiyât",
        "Kâria", "Tekâsür", "Asr", "Hümeze", "Fîl", "Kureyş", "Mâûn", "Kevser", "Kâfirûn", "Nasr",
        "Tebbet", "İhlâs", "Felak", "Nâs",
    ]

    public static let ayahCounts: [Int] = [
        7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128, 111, 110, 98, 135,
        112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73, 54, 45, 83, 182, 88, 75, 85,
        54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96, 29, 22, 24, 13,
        14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42,
        29, 19, 36, 25, 22, 17, 19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11,
        11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6,
    ]
}

/// Bir ayet: Arapça metin ve (varsa) meal.
public struct Ayah: Codable, Hashable, Sendable {
    public let surah: Int
    public let number: Int
    public let arabic: String
    public let meal: String?

    public init(surah: Int, number: Int, arabic: String, meal: String?) {
        self.surah = surah
        self.number = number
        self.arabic = arabic
        self.meal = meal
    }
}

public enum DailyVerse {
    /// Gün için sabit bir ayet sırası (0..<toplam). Aynı gün hep aynı ayet gelir.
    public static func index(for day: DayKey, total: Int) -> Int {
        guard total > 0 else { return 0 }
        let seed = day.year * 372 + day.month * 31 + day.day
        return (seed &* 2654435761 & 0x7fffffff) % total
    }
}
