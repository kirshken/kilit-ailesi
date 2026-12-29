import SwiftUI
import CoreLocation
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
            message = "Konum izni kapalı. Listeden şehrinizi seçebilirsiniz."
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
                self.message = "Konum izni verilmedi. Listeden şehrinizi seçebilirsiniz."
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
            let province = TurkeyProvinces.nearest(latitude: lat, longitude: lng)
            self.isSearching = false
            self.completion?(PrayerLocation(name: "\(province.name) · konumum", latitude: lat, longitude: lng))
            self.completion = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.isSearching = false
            self.message = "Konum bulunamadı. Listeden şehrinizi seçebilirsiniz."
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
                            Label("Konumumu kullan", systemImage: "location.fill")
                            Spacer()
                            if finder.isSearching { ProgressView() }
                        }
                    }
                } footer: {
                    Text(finder.message ?? "Konumunuz yalnızca vakitleri hesaplamak için kullanılır ve telefonda kalır.")
                }

                Section("İller") {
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
            .searchable(text: $query, prompt: "İl ara")
            .navigationTitle("Şehir seçin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
    }
}
