import WidgetKit
import Foundation
import SwiftUI
import UserNotifications
import BackgroundTasks
import WeatherKit
import CoreLocation
import KilitCore

// MARK: - Bildirimler

/// Vakit bildirimlerini iOS'a kaydeder. Ezan sesi için uygulama paketinde `ezan.caf`
/// (en fazla 30 saniye) bulunmalı; yoksa varsayılan bildirim sesi çalar.
enum NotificationScheduler {
    static let prefix = "kilit.bildirim."

    static var hasEzanSound: Bool { Bundle.main.url(forResource: "ezan", withExtension: "caf") != nil }

    static func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func isAuthorized() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }

    static func schedule(_ plan: [PlannedNotification], calendar: Calendar) async {
        let center = UNUserNotificationCenter.current()
        // Aynı kimlikli bildirim eklenince eskisinin yerine geçer; yalnızca artık istenmeyenleri sil.
        // Böylece iş yarıda kesilirse mevcut bildirimler kaybolmaz.
        let wanted = Set(plan.map(\.id))
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier)
            .filter { $0.hasPrefix(prefix) && !wanted.contains($0) })
        guard await isAuthorized() else { return }
        for item in plan {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = item.ezan && hasEzanSound ? UNNotificationSound(named: UNNotificationSoundName("ezan.caf")) : .default
            let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: item.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
    }
}

/// Uygulama açılmasa da vakit bildirimlerini yeniler. Ne zaman çalışacağına iOS karar verir;
/// hiç çalışmazsa son bildirim kullanıcıdan uygulamayı açmasını ister (`NotificationPlanner`).
enum BackgroundRefresh {
    static let identifier = "com.saglam.namazkilidi.refresh"

    static func scheduleNext() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 12 * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("Arka plan yenilemesi kaydedilemedi: \(error)")
        }
    }

    static func run() async {
        scheduleNext()
        let state = AppConfig.makeState()
        guard state.hasCompletedOnboarding else { return }
        let calendar = AppConfig.calendar
        let now = Date()
        let times = PrayerTimeUpdater(state: state).update(today: DayKey(now, calendar: calendar), calendar: calendar)
        await NotificationScheduler.schedule(CombinedNotificationPlanner.plan(times: times, prayer: state.notifications,
                                                                              ramadan: state.ramadanNotifications, now: now, calendar: calendar),
                                             calendar: calendar)
        // Aile modunda: ebeveynin planı ya da iftar sofrası değiştiyse uygula (sessiz bildirim gelmese de).
        _ = await FamilySync.syncInBackground()
    }
}

// MARK: - Hava durumu

/// Apple'ın hava durumu servisi. Geliştirici hesabında WeatherKit açık olmalı;
/// değilse (App ID > App Services > WeatherKit) hata verir ve ekranda alınamadığı yazar.
@MainActor
final class WeatherModel: ObservableObject {
    struct Snapshot {
        let temperature: Int
        let feelsLike: Int
        let symbol: String
        let condition: String
    }

    @Published private(set) var current: Snapshot?
    /// Son deneme başarısız oldu; ekranda gizlenmek yerine söylenir.
    @Published private(set) var failed = false
    @Published private(set) var attributionLogoLight: URL?
    @Published private(set) var attributionLogoDark: URL?
    @Published private(set) var attributionLegal: URL?

    private var lastFetch: Date?
    private var lastLocation: PrayerLocation?

    func refresh(for location: PrayerLocation) async {
        if let lastFetch, lastLocation == location, Date().timeIntervalSince(lastFetch) < 30 * 60, current != nil { return }
        do {
            let service = WeatherService.shared
            let now = try await service.weather(for: CLLocation(latitude: location.latitude, longitude: location.longitude),
                                                including: .current)
            current = Snapshot(
                temperature: Int(now.temperature.converted(to: UnitTemperature(forLocale: .current)).value.rounded()),
                feelsLike: Int(now.apparentTemperature.converted(to: UnitTemperature(forLocale: .current)).value.rounded()),
                symbol: now.symbolName,
                condition: now.condition.description
            )
            failed = false
            lastFetch = Date()
            lastLocation = location
            // Kaynak bilgisi gelmezse hava bilgisi yine gösterilir.
            if let attribution = try? await service.attribution {
                attributionLogoLight = attribution.combinedMarkLightURL
                attributionLogoDark = attribution.combinedMarkDarkURL
                attributionLegal = attribution.legalPageURL
            }
        } catch is CancellationError {
            return
        } catch {
            print("Hava durumu alınamadı: \(error)")
            current = nil
            failed = true
        }
    }
}

// MARK: - Kur'an

/// Kur'an metni ve meal. İlk açılışta indirilir, sonra telefonda saklanır ve internetsiz çalışır.
/// Arapça metin: Tanzil Projesi (Uthmani), değiştirilmeden ve kaynak gösterilerek kullanılır.
/// Mealler: QuranEnc.com metinleri, değiştirilmeden, kaynak ve sürüm numarasıyla gösterilir.
/// Yalnızca kullanıcı isteyince uygulamanın GitHub Pages sayfasından iner (`docs/meal`,
/// `Araclar/meal_guncelle.py` hazırlar). Meal seçilmezse yalnızca Arapça gösterilir.
@MainActor
final class QuranStore: ObservableObject {
    enum State: Equatable { case notDownloaded, downloading, ready, failed(String) }

    @Published private(set) var state: State = .notDownloaded
    @Published private(set) var ayahs: [Ayah] = []

    static let arabicURL = URL(string: "https://api.alquran.cloud/v1/quran/quran-uthmani")!
    // MARK: İndirilebilir mealler (GitHub Pages)

    /// Bir meal paketi. Liste ve dosyalar uygulamanın herkese açık sayfasından iner.
    struct MealPack: Codable, Identifiable, Hashable {
        let id: String          // ör. "turkish-shahin"
        let language: String    // ör. "tr"
        let name: String        // çevirmen, kendi dilinde
        let note: String?       // yayıncı notu, mealin dilinde
        let source: String      // ör. "QuranEnc.com"
        let version: String     // kaynağın sürüm numarası, ör. "1.0.1"
        let file: String        // ör. "turkish-shahin.json" (`MealFile`)
        let bytes: Int?

        /// Kaynağın istediği künye: kaynak adı ve sürüm numarası.
        var credit: String { L("Kaynak: \(source), sürüm \(version)") }
        var isRightToLeft: Bool { ["ar", "ur"].contains(language) }
    }

    /// İnen dosya: 6236 satır ve "sure:ayet" anahtarlı dipnotlar.
    struct MealFile: Codable {
        let lines: [String]
        let notes: [String: String]
    }

    static let mealBaseURL = URL(string: "https://kirshken.github.io/kilit-ailesi/meal/")!
    static let selectedMealKey = "kilit.meal.selected"
    private static let catalogKey = "kilit.meal.catalog"
    private static let versionsKey = "kilit.meal.versions"

    /// Son bilinen liste saklanır; künye internetsiz de gösterilir.
    @Published private(set) var catalog: [MealPack] = UserDefaults.standard.data(forKey: QuranStore.catalogKey)
        .flatMap { try? JSONDecoder().decode([MealPack].self, from: $0) } ?? []
    @Published private(set) var mealNotes: [String: String] = [:]
    @Published private(set) var installedVersions = UserDefaults.standard.dictionary(forKey: QuranStore.versionsKey) as? [String: String] ?? [:]
    @Published private(set) var installed: Set<String> = []
    @Published private(set) var selectedMeal: String? = UserDefaults.standard.string(forKey: QuranStore.selectedMealKey)
    @Published private(set) var mealBusy: String?
    @Published var mealError: String?

    private var mealDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("meal", isDirectory: true)
    }

    private func mealFile(_ id: String) -> URL { mealDir.appendingPathComponent("\(id).json") }

    /// Seçili mealin künyesi; meal gösterilen her yerde kaynağıyla birlikte yazılır.
    var selectedPack: MealPack? { catalog.first { $0.id == selectedMeal } }

    func hasUpdate(_ pack: MealPack) -> Bool {
        installed.contains(pack.id) && installedVersions[pack.id] != pack.version
    }

    func note(for ayah: Ayah) -> String? { mealNotes["\(ayah.surah):\(ayah.number)"] }

    func refreshCatalog() async {
        installed = Set(((try? FileManager.default.contentsOfDirectory(atPath: mealDir.path)) ?? [])
            .filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) })
        guard let (data, response) = try? await URLSession.shared.data(from: Self.mealBaseURL.appendingPathComponent("index.json")),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let packs = try? JSONDecoder().decode([MealPack].self, from: data) else { return }
        // Uygulamanın dilindeki meal en üstte.
        let own = packs.filter { AppLanguage.code.hasPrefix($0.language) }
        catalog = own + packs.filter { !own.contains($0) }
        UserDefaults.standard.set(try? JSONEncoder().encode(catalog), forKey: Self.catalogKey)
    }

    func install(_ pack: MealPack) async {
        mealBusy = pack.id
        mealError = nil
        defer { mealBusy = nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: Self.mealBaseURL.appendingPathComponent(pack.file))
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let file = try? JSONDecoder().decode(MealFile.self, from: data), file.lines.count == 6236 else {
                throw URLError(.cannotParseResponse)
            }
            try FileManager.default.createDirectory(at: mealDir, withIntermediateDirectories: true)
            try data.write(to: mealFile(pack.id), options: .atomic)
            installed.insert(pack.id)
            installedVersions[pack.id] = pack.version
            UserDefaults.standard.set(installedVersions, forKey: Self.versionsKey)
            selectMeal(pack.id)
        } catch {
            mealError = L("Meal indirilemedi. İnternet bağlantınızı kontrol edip tekrar deneyin.")
        }
    }

    func removeMeal(_ id: String) {
        try? FileManager.default.removeItem(at: mealFile(id))
        installed.remove(id)
        if selectedMeal == id { selectMeal(nil) }
    }

    /// Seçili meali ayetlere uygular; `nil` mealsiz (yalnızca Arapça).
    func selectMeal(_ id: String?) {
        selectedMeal = id
        UserDefaults.standard.set(id, forKey: Self.selectedMealKey)
        applySelectedMeal()
    }

    private func applySelectedMeal() {
        guard !ayahs.isEmpty else { return }
        let file = selectedMeal.flatMap { try? Data(contentsOf: mealFile($0)) }
            .flatMap { try? JSONDecoder().decode(MealFile.self, from: $0) }
            .flatMap { $0.lines.count == ayahs.count ? $0 : nil }
        mealNotes = file?.notes ?? [:]
        ayahs = ayahs.enumerated().map { i, a in
            Ayah(surah: a.surah, number: a.number, arabic: a.arabic, meal: file?.lines[i])
        }
        verseCache = nil
        publishWidgetVerses()
    }

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        // v2: Diyanet meali kaldırıldı; eski indirme yok sayılır.
        return dir.appendingPathComponent("kuran-v2.json")
    }

    /// Uygulama paketindeki Arapça metin (Tanzil "sure|ayet|metin" biçimi), varsa.
    static var bundledArabic: [(surah: Int, number: Int, text: String)]? {
        guard let url = Bundle.main.url(forResource: "quran-uthmani", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let rows: [(Int, Int, String)] = text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, let s = Int(parts[0]), let a = Int(parts[1]) else { return nil }
            return (s, a, String(parts[2]))
        }
        return rows.count == 6236 ? rows.map { (surah: $0.0, number: $0.1, text: $0.2) } : nil
    }

    init() {
        // Arapça metin uygulamayla geliyorsa indirme gerekmez; meal ayrıca seçilir.
        if let arabic = Self.bundledArabic {
            ayahs = arabic.map { Ayah(surah: $0.surah, number: $0.number, arabic: $0.text, meal: nil) }
            state = .ready
            applySelectedMeal()
            return
        }
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Ayah].self, from: data), saved.count == 6236 {
            ayahs = saved
            state = .ready
            applySelectedMeal()
        } else {
            publishWidgetVerses()
        }
    }

    func ayahs(of surah: Int) -> ArraySlice<Ayah> {
        let start = Surahs.ayahCounts.prefix(surah - 1).reduce(0, +)
        let count = Surahs.ayahCounts[surah - 1]
        guard ayahs.count >= start + count else { return [] }
        return ayahs[start..<(start + count)]
    }

    private var verseCache: (day: DayKey, ayah: Ayah?)?

    /// Günün ayeti Kur'an metni ya da meal indirilmeden de anlamıyla görünür.
    func dailyVerse(for day: DayKey) -> Ayah? {
        if let verseCache, verseCache.day == day { return verseCache.ayah }
        let candidates = dailyCandidates
        let ayah = candidates.isEmpty ? nil : candidates[DailyVerse.index(for: day, total: candidates.count)]
        verseCache = (day, ayah)
        return ayah
    }

    /// Günün ayetinde kullanılan mealin künyesi (seçili meal ya da uygulamayla gelen).
    var dailyPack: MealPack? { hasOwnMeal ? selectedPack : Self.bundledVerses?.meal?.pack }

    private var hasOwnMeal: Bool { selectedPack != nil && ayahs.first?.meal != nil }

    /// Uygulamayla gelen seçki: `Araclar/gunun_ayetleri.py` hazırlar.
    private struct BundledVerses: Decodable {
        struct Meal: Decodable {
            let pack: MealPack
            let lines: [String: String]
            let noted: Set<String>
        }
        let arabic: [String: String]
        let meals: [Meal]
        /// Uygulamanın dilindeki meal; Arapçada gerekmez.
        var meal: Meal? { meals.first { AppLanguage.code.hasPrefix($0.pack.language) } }
    }

    private static let bundledVerses: BundledVerses? = Bundle.main.url(forResource: "gunun-ayetleri", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(BundledVerses.self, from: $0) }

    /// Elle seçilmiş ayetler. Kartta ve widget'ta dipnot gösterilemediği için dipnotsuzlar
    /// yeterliyse yalnızca onlar kullanılır.
    private var dailyCandidates: [Ayah] {
        let all: [Ayah], noted: Set<String>
        if hasOwnMeal {
            all = DailyVerse.curated.compactMap { v in ayahs(of: v.surah).first { $0.number == v.number } }
            noted = Set(mealNotes.keys)
        } else if let bundle = Self.bundledVerses {
            let meal = bundle.meal
            all = DailyVerse.curated.compactMap { v in
                let key = "\(v.surah):\(v.number)"
                return bundle.arabic[key].map { Ayah(surah: v.surah, number: v.number, arabic: $0, meal: meal?.lines[key]) }
            }
            noted = meal?.noted ?? []
        } else {
            return []
        }
        let plain = all.filter { !noted.contains("\($0.surah):\($0.number)") }
        return plain.count >= 20 ? plain : all
    }

    /// Widget Kur'an dosyasını okuyamaz; önümüzdeki haftanın ayetleri ortak alana yazılır.
    private func publishWidgetVerses() {
        let calendar = AppConfig.calendar
        let today = DayKey(Date(), calendar: calendar)
        let candidates = dailyCandidates
        guard !candidates.isEmpty else { return }
        let verses: [WidgetVerse] = (0..<7).compactMap { offset in
            guard let day = today.adding(days: offset, calendar: calendar) else { return nil }
            let a = candidates[DailyVerse.index(for: day, total: candidates.count)]
            return WidgetVerse(day: day, surah: a.surah, number: a.number, arabic: a.arabic, meal: a.meal)
        }
        let state = AppConfig.makeState()
        guard state.widgetVerses != verses else { return }
        state.widgetVerses = verses
        WidgetCenter.shared.reloadTimelines(ofKind: "GununAyeti")
    }

    func download() async {
        guard state != .downloading else { return }
        state = .downloading
        do {
            let a = try await Self.fetch(Self.arabicURL)
            guard a.count == 6236 else { throw URLError(.cannotParseResponse) }
            let merged = a.map { Ayah(surah: $0.surah, number: $0.number, arabic: $0.text, meal: nil) }
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(merged).write(to: fileURL, options: .atomic)
            ayahs = merged
            state = .ready
            applySelectedMeal()
        } catch {
            state = .failed(L("İndirilemedi. İnternet bağlantınızı kontrol edip tekrar deneyin."))
        }
    }

    private struct Row { let surah: Int; let number: Int; let text: String }

    private struct Response: Decodable {
        struct DataBody: Decodable { let surahs: [Surah] }
        struct Surah: Decodable { let number: Int; let ayahs: [A] }
        struct A: Decodable { let numberInSurah: Int; let text: String }
        let data: DataBody
    }

    private static func fetch(_ url: URL) async throws -> [Row] {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        return decoded.data.surahs.flatMap { s in s.ayahs.map { Row(surah: s.number, number: $0.numberInSurah, text: $0.text) } }
    }
}
