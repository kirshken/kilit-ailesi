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
            if country == nil || country == "TR" {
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

/// 81 il listesi ve "Konumumu kullan" satırı.
struct LocationPickerView: View {
    @Environment(\.kilitTheme) private var theme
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

    private var provinces: [PrayerLocation] {
        let tr = Locale(identifier: "tr_TR")
        let sorted = TurkeyProvinces.all.sorted { $0.name.compare($1.name, locale: tr) == .orderedAscending }
        guard !query.isEmpty else { return sorted }
        return sorted.filter { $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: tr) != nil }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        finder.find { location in
                            model.setLocation(location)
                            dismiss()
                        }
                    } label: {
                        HStack {
                            Label(L("Konumumu kullan"), systemImage: "location.fill")
                            Spacer()
                            if finder.isSearching { ProgressView() }
                        }
                    }
                } footer: {
                    Text(finder.message ?? L("Konumunuz yalnızca vakitleri hesaplamak için kullanılır ve telefonda kalır."))
                }

                if !worldResults.isEmpty {
                    Section(L("Dünya şehirleri")) {
                        ForEach(worldResults) { place in
                            Button {
                                model.setLocation(place)
                                dismiss()
                            } label: {
                                Text(place.name).foregroundStyle(.primary)
                            }
                        }
                    }
                }

                Section(L("Türkiye'nin illeri")) {
                    ForEach(provinces) { province in
                        Button {
                            model.setLocation(province)
                            dismiss()
                        } label: {
                            HStack {
                                Text(province.name).foregroundStyle(.primary)
                                Spacer()
                                if province == model.location {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background.ignoresSafeArea())
            .searchable(text: $query, prompt: L("Şehir ara (dünya genelinde)"))
            .task(id: query) { await searchWorld() }
            .navigationTitle(L("Şehir seçin"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Kapat")) { dismiss() }
                }
            }
        }
    }
}
