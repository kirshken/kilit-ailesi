import Foundation

// MARK: - Vakit bildirimleri

/// Bildirim kurulabilen altı vakit (Güneş dahil).
public enum NotifySlot: String, CaseIterable, Codable, Hashable, Sendable {
    case imsak, gunes, ogle, ikindi, aksam, yatsi

    public var title: String {
        switch self {
        case .imsak: return L("İmsak")
        case .gunes: return L("Güneş")
        case .ogle: return L("Öğle")
        case .ikindi: return L("İkindi")
        case .aksam: return L("Akşam")
        case .yatsi: return L("Yatsı")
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
        case nil: return L("Kapalı")
        case 0?: return L("Vaktinde")
        case let m?: return L("\(m) dk önce")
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
                    title = before == 0 ? L("Güneş doğdu") : L("Güneşin doğmasına \(before) dakika")
                    body = before == 0 ? L("Sabah namazı vakti çıktı.") : L("Sabah namazı vakti çıkmak üzere.")
                } else if before == 0 {
                    title = L("\(slot.title) vakti girdi")
                    body = L("Hayırlı ibadetler.")
                } else {
                    title = L("\(slot.title) vaktine \(before) dakika")
                    body = L("Hazırlanmak için güzel bir an.")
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
                                                      body: L("Vakit bildirimlerinin sürmesi için uygulamayı bir kez açın."),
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
            case .sabah: return L("Sabah")
            case .ogle: return L("Öğle")
            case .ikindi: return L("İkindi")
            case .aksam: return L("Akşam")
            case .yatsi: return L("Yatsı")
            case .vitir: return L("Vitir")
            case .oruc: return L("Oruç")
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
        Zikir(id: "subhanallah", name: L("Sübhânallah"), target: 33),
        Zikir(id: "elhamdulillah", name: L("Elhamdülillah"), target: 33),
        Zikir(id: "allahuekber", name: L("Allâhu ekber"), target: 33),
        Zikir(id: "lailaheillallah", name: L("Lâ ilâhe illallah"), target: 100),
        Zikir(id: "estagfirullah", name: L("Estağfirullah"), target: 100),
        Zikir(id: "salavat", name: L("Salavat"), target: 100),
        Zikir(id: "serbest", name: L("Serbest sayaç"), target: 0),
    ]
}

public struct ZikirState: Codable, Hashable, Sendable {
    public var selectedID: String
    public private(set) var counts: [String: Int]
    /// Tamamlanan tesbih (hedefe ulaşma) sayısı.
    public private(set) var rounds: [String: Int]

    public init(selectedID: String = Zikir.presets[0].id, counts: [String: Int] = [:], rounds: [String: Int] = [:]) {
        self.selectedID = selectedID
        self.counts = counts
        self.rounds = rounds
    }

    /// Kullanıcının eklediği zikirler. Eski kayıtlarda bulunmaz.
    private var added: [Zikir]?

    public var custom: [Zikir] { added ?? [] }
    public var all: [Zikir] { Zikir.presets + custom }
    public var selected: Zikir { all.first { $0.id == selectedID } ?? Zikir.presets[0] }

    /// Kendi zikrini ekler ve seçer. `target` 0 ise serbest sayaç.
    @discardableResult
    public mutating func addCustom(name: String, target: Int) -> Zikir? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let zikir = Zikir(id: UUID().uuidString, name: name, target: min(max(0, target), Self.maximumEntry))
        added = custom + [zikir]
        selectedID = zikir.id
        return zikir
    }

    public mutating func removeCustom(_ id: String) {
        added?.removeAll { $0.id == id }
        counts[id] = nil
        rounds[id] = nil
        if selectedID == id { selectedID = Zikir.presets[0].id }
    }

    /// Son sayımı geri alır; geri alınacak sayı yoksa `false`.
    @discardableResult
    public mutating func undo() -> Bool {
        let z = selected
        if count(z.id) > 0 {
            counts[z.id] = count(z.id) - 1
        } else if z.target > 0, let done = rounds[z.id], done > 0 {
            rounds[z.id] = done - 1
            counts[z.id] = z.target - 1
        } else {
            return false
        }
        return true
    }

    public func count(_ id: String) -> Int { counts[id] ?? 0 }

    /// Bir sayar. Hedef tamamlanırsa `true` döner ve tamamlanan tesbih bir artıp sayaç sıfırlanır.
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

    /// Elle girilebilen en büyük sayı.
    public static let maximumEntry = 9_999

    /// Seçili zikrin sayılarını elle ayarlar (ör. yanlışlıkla sıfırlanınca). Sayaç hedefin altında kalır.
    public mutating func set(count: Int, rounds: Int) {
        let z = selected
        let limit = z.target > 0 ? z.target - 1 : Self.maximumEntry
        counts[z.id] = min(max(0, count), limit)
        self.rounds[z.id] = z.target > 0 ? min(max(0, rounds), Self.maximumEntry) : 0
    }

    public static let storageKey = "kilit.zikir"
}

// MARK: - Kur'an

/// Sure adları (Diyanet yazımı) ve ayet sayıları.
public enum Surahs {
    /// Sure adı uygulamanın dilinde: Türkçede Diyanet yazımı, Arapça ve Urducada Arapçası, diğer dillerde yaygın Latin yazımı.
    public static let names: [String] = {
        if AppLanguage.isTurkish { return turkishNames }
        return AppLanguage.code.hasPrefix("ar") || AppLanguage.code.hasPrefix("ur") ? arabicNames : latinNames
    }()

    static let turkishNames: [String] = [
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

    static let latinNames: [String] = [
        "Al-Fatihah", "Al-Baqarah", "Ali 'Imran", "An-Nisa", "Al-Ma'idah", "Al-An'am", "Al-A'raf", "Al-Anfal",
        "At-Tawbah", "Yunus", "Hud", "Yusuf", "Ar-Ra'd", "Ibrahim", "Al-Hijr", "An-Nahl",
        "Al-Isra", "Al-Kahf", "Maryam", "Ta-Ha", "Al-Anbiya", "Al-Hajj", "Al-Mu'minun", "An-Nur",
        "Al-Furqan", "Ash-Shu'ara", "An-Naml", "Al-Qasas", "Al-'Ankabut", "Ar-Rum", "Luqman", "As-Sajdah",
        "Al-Ahzab", "Saba", "Fatir", "Ya-Sin", "As-Saffat", "Sad", "Az-Zumar", "Ghafir",
        "Fussilat", "Ash-Shura", "Az-Zukhruf", "Ad-Dukhan", "Al-Jathiyah", "Al-Ahqaf", "Muhammad", "Al-Fath",
        "Al-Hujurat", "Qaf", "Adh-Dhariyat", "At-Tur", "An-Najm", "Al-Qamar", "Ar-Rahman", "Al-Waqi'ah",
        "Al-Hadid", "Al-Mujadila", "Al-Hashr", "Al-Mumtahanah", "As-Saff", "Al-Jumu'ah", "Al-Munafiqun", "At-Taghabun",
        "At-Talaq", "At-Tahrim", "Al-Mulk", "Al-Qalam", "Al-Haqqah", "Al-Ma'arij", "Nuh", "Al-Jinn",
        "Al-Muzzammil", "Al-Muddaththir", "Al-Qiyamah", "Al-Insan", "Al-Mursalat", "An-Naba", "An-Nazi'at", "'Abasa",
        "At-Takwir", "Al-Infitar", "Al-Mutaffifin", "Al-Inshiqaq", "Al-Buruj", "At-Tariq", "Al-A'la", "Al-Ghashiyah",
        "Al-Fajr", "Al-Balad", "Ash-Shams", "Al-Layl", "Ad-Duha", "Ash-Sharh", "At-Tin", "Al-'Alaq",
        "Al-Qadr", "Al-Bayyinah", "Az-Zalzalah", "Al-'Adiyat", "Al-Qari'ah", "At-Takathur", "Al-'Asr", "Al-Humazah",
        "Al-Fil", "Quraysh", "Al-Ma'un", "Al-Kawthar", "Al-Kafirun", "An-Nasr", "Al-Masad", "Al-Ikhlas",
        "Al-Falaq", "An-Nas",
    ]

    static let arabicNames: [String] = [
        "الفاتحة", "البقرة", "آل عمران", "النساء", "المائدة", "الأنعام", "الأعراف", "الأنفال",
        "التوبة", "يونس", "هود", "يوسف", "الرعد", "إبراهيم", "الحجر", "النحل",
        "الإسراء", "الكهف", "مريم", "طه", "الأنبياء", "الحج", "المؤمنون", "النور",
        "الفرقان", "الشعراء", "النمل", "القصص", "العنكبوت", "الروم", "لقمان", "السجدة",
        "الأحزاب", "سبأ", "فاطر", "يس", "الصافات", "ص", "الزمر", "غافر",
        "فصلت", "الشورى", "الزخرف", "الدخان", "الجاثية", "الأحقاف", "محمد", "الفتح",
        "الحجرات", "ق", "الذاريات", "الطور", "النجم", "القمر", "الرحمن", "الواقعة",
        "الحديد", "المجادلة", "الحشر", "الممتحنة", "الصف", "الجمعة", "المنافقون", "التغابن",
        "الطلاق", "التحريم", "الملك", "القلم", "الحاقة", "المعارج", "نوح", "الجن",
        "المزمل", "المدثر", "القيامة", "الإنسان", "المرسلات", "النبأ", "النازعات", "عبس",
        "التكوير", "الانفطار", "المطففين", "الانشقاق", "البروج", "الطارق", "الأعلى", "الغاشية",
        "الفجر", "البلد", "الشمس", "الليل", "الضحى", "الشرح", "التين", "العلق",
        "القدر", "البينة", "الزلزلة", "العاديات", "القارعة", "التكاثر", "العصر", "الهمزة",
        "الفيل", "قريش", "الماعون", "الكوثر", "الكافرون", "النصر", "المسد", "الإخلاص",
        "الفلق", "الناس",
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
    /// Günün ayeti için elle seçilmiş (sure, ayet) listesi: tek başına okununca anlamı bozulmayanlar.
    /// Mealleriyle birlikte: `Apps/NamazKilidi/Yayin/gunun-ayeti-listesi.md`.
    public static let curated: [(surah: Int, number: Int)] = [
        (2, 45), (2, 153), (6, 162), (7, 204), (11, 114), (20, 14), (22, 77), (29, 45),
        (33, 56), (2, 152), (2, 186), (7, 55), (13, 28), (33, 41), (63, 9), (2, 201),
        (3, 8), (14, 40), (14, 41), (17, 24), (18, 10), (23, 118), (25, 74), (59, 10),
        (3, 139), (3, 160), (8, 2), (9, 51), (10, 62), (11, 6), (11, 115), (39, 10),
        (39, 53), (41, 30), (42, 43), (50, 16), (94, 5), (2, 261), (2, 263), (3, 92),
        (3, 134), (16, 90), (16, 97), (41, 34), (55, 60), (64, 16), (99, 7), (4, 58),
        (4, 86), (7, 31), (7, 199), (17, 23), (17, 36), (17, 37), (30, 21), (31, 17),
        (31, 18), (33, 70), (49, 10), (18, 46), (21, 35), (21, 107), (28, 77), (53, 39),
        (59, 18), (67, 2),
    ]

    /// Gün için sabit bir ayet sırası (0..<toplam). Aynı gün hep aynı ayet gelir;
    /// liste bitmeden hiçbir ayet yinelenmez ve art arda günler farklı konulardan gelir.
    public static func index(for day: DayKey, total: Int) -> Int {
        guard total > 1 else { return 0 }
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        var step = max(1, total * 3 / 8)
        while gcd(step, total) != 1 { step += 1 }
        return (ordinal(day) % total) * step % total
    }

    /// Miladi günün sıra numarası (ardışık günlerde bir artar).
    private static func ordinal(_ day: DayKey) -> Int {
        let a = (14 - day.month) / 12, y = day.year + 4800 - a, m = day.month + 12 * a - 3
        return day.day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400
    }
}
