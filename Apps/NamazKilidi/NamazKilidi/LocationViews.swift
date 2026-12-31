import SwiftUI
import CoreLocation
import MapKit
import KilitCore
import KilitDesign

/// Konumu bir kez alır, vakit hesabı için kullanır. Konum hiçbir yere gönderilmez;
/// yaklaşık 1 km'ye yuvarlanarak yalnızca telefonda saklanır.
@MainActor
final class LocationFinder: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isSearching = false
    @Published var message: String?

    private let manager = CLLocationManager()
    private var completion: ((PrayerLocation) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func find(_ completion: @escaping (PrayerLocation) -> Void) {
        self.completion = completion
        message = nil
        isSearching = true
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            isSearching = false
            message = L("Konum izni kapalı. Listeden şehrinizi seçebilirsiniz.")
        default:
            manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard self.isSearching else { return }
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                manager.requestLocation()
            case .denied, .restricted:
                self.isSearching = false
                self.message = L("Konum izni verilmedi. Listeden şehrinizi seçebilirsiniz.")
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in
            let lat = (c.latitude * 100).rounded() / 100
            let lng = (c.longitude * 100).rounded() / 100
            // Ülke ve şehir adı için Apple'ın adres servisi (yöntemin ülkeye göre seçilmesi için).
            let placemark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lng)).first
            let country = placemark?.isoCountryCode
            let name: String
            // Adres bulunamazsa sınırlara bakılır; yurt dışında Türkiye ili yazılmasın.
            let code = PrayerLocation(name: "", latitude: lat, longitude: lng, countryCode: country).resolvedCountryCode
            if code == "TR" {
                name = L("\(TurkeyProvinces.nearest(latitude: lat, longitude: lng).name) · konumum")
            } else {
                name = L("\(placemark?.locality ?? placemark?.name ?? L("Konumum")) · konumum")
            }
            self.isSearching = false
            self.completion?(PrayerLocation(name: name, latitude: lat, longitude: lng, countryCode: country))
            self.completion = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.isSearching = false
            self.message = L("Konum bulunamadı. Listeden şehrinizi seçebilirsiniz.")
        }
    }
}

/// Ülkenin şehirleri, dünya araması ve "Konumumu kullan".
struct LocationPickerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var finder = LocationFinder()
    @State private var query = ""

    @State private var worldResults: [PrayerLocation] = []

    /// Dünya genelinde şehir araması (Apple Haritalar). Yazmayı bırakınca çalışır.
    private func searchWorld() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 3 else { worldResults = []; return }
        try? await Task.sleep(nanoseconds: 400_000_000)
        guard !Task.isCancelled else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = .address
        guard let response = try? await MKLocalSearch(request: request).start() else { worldResults = []; return }
        var seen = Set<String>()
        worldResults = response.mapItems.compactMap { item -> PrayerLocation? in
            let p = item.placemark
            let city = p.locality ?? p.administrativeArea ?? item.name ?? ""
            guard !city.isEmpty else { return nil }
            let name = [city, p.country].compactMap { $0 }.joined(separator: ", ")
            guard seen.insert(name).inserted else { return nil }
            let c = p.coordinate
            return PrayerLocation(name: name, latitude: (c.latitude * 100).rounded() / 100,
                                  longitude: (c.longitude * 100).rounded() / 100, countryCode: p.isoCountryCode)
        }
        .prefix(8)
        .map { $0 }
    }

    /// Listesi gösterilen ülke; seçilene kadar kayıtlı şehrin, o da yoksa telefonun bölgesinin ülkesi.
    @State private var pickedCountry: String?

    private var country: String {
        pickedCountry ?? (model.hasChosenLocation ? model.location.resolvedCountryCode : nil)
            ?? Locale.current.region?.identifier ?? "TR"
    }

    private var cities: [PrayerLocation] {
        let all = WorldCities.cities(in: country, language: AppLanguage.code)
        guard !query.isEmpty else { return all }
        let locale = Locale(identifier: country == "TR" ? "tr_TR" : AppLanguage.code)
        return all.filter { $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil }
    }

    private func countryName(_ code: String) -> String { AppLanguage.locale.localizedString(forRegionCode: code) ?? code }

    private var countries: [String] {
        WorldCities.countries.sorted { countryName($0).compare(countryName($1), locale: AppLanguage.locale) == .orderedAscending }
    }

    /// Ülke adı ve değiştirme menüsü.
    private var countryHeader: some View {
        HStack {
            Text(countryName(country))
            Spacer()
            Menu {
                Picker(L("Ülke"), selection: Binding(get: { country }, set: { pickedCountry = $0 })) {
                    ForEach(countries, id: \.self) { Text(countryName($0)).tag($0) }
                }
            } label: {
                Text(L("Ülkeyi değiştir")).underline().frame(minHeight: 44).contentShape(Rectangle())
            }
            .tint(.primary)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        VStack(alignment: .leading, spacing: 12) {
                            IntroButton(finder.isSearching ? L("Konum bulunuyor…") : L("Konumumu kullan"), .ogle) {
                                finder.find { choose($0) }
                            }
                            .disabled(finder.isSearching)
                            Text(finder.message ?? L("Konumunuz yalnızca vakitleri hesaplamak için kullanılır ve telefonda kalır."))
                                .font(.sky(14, relativeTo: .footnote))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 20)
                    }
                    if !worldResults.isEmpty {
                        Section { ForEach(worldResults) { row($0) } } header: { header { Text(L("Dünya şehirleri")).frame(minHeight: 44) } }
                    }
                    Section {
                        ForEach(cities) { row($0) }
                        if cities.isEmpty, query.isEmpty {
                            Text(L("Bu ülke için hazır liste yok. Şehrinizi arama kutusuna yazın."))
                                .font(.sky(17))
                                .foregroundStyle(.secondary)
                                .padding(22)
                        }
                    } header: { header { countryHeader } }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Sky.paper)
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .searchable(text: $query, prompt: L("Şehir ara (dünya genelinde)"))
            .task(id: query) { await searchWorld() }
            .skySheet(L("Şehir seçin"), color: Sky.day)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Kapat")) { dismiss() }
                }
            }
        }
    }

    private func choose(_ place: PrayerLocation) {
        model.setLocation(place)
        dismiss()
    }

    private func header(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .font(.sky(16, .bold, relativeTo: .callout))
            .foregroundStyle(Color.primary)
            .textCase(nil)
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sky.paper)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary).frame(height: 2) }
            .listRowInsets(EdgeInsets())
    }

    /// Seçili şehir sarı şeritle ayrılır.
    private func row(_ place: PrayerLocation) -> some View {
        let on = place == model.location
        return Button { choose(place) } label: {
            HStack {
                Text(place.name).font(.sky(19, on ? .heavy : .medium, relativeTo: .title3))
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.body.weight(.bold)) }
            }
            .foregroundStyle(on ? Sky.ink : Color.primary)
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(on ? Sky.amber : Color.clear)
            .overlay(alignment: .bottom) { Rectangle().fill(Sky.line).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
