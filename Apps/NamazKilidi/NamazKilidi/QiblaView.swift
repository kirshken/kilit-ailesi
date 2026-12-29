import SwiftUI
import CoreLocation
import CoreMotion
import MapKit
import UIKit
import KilitCore
import KilitDesign

/// Telefonun baktığı yönü ve konumu verir. Yalnızca gerçek kuzey kullanılır: manyetik kuzey
/// Türkiye'de birkaç derece sapar, o yüzden gerçek kuzey bilinmiyorsa yön hiç gösterilmez.
@MainActor
final class CompassModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Status: Equatable { case waiting, noSensor, denied, needsCalibration, disturbed, approximate, ready }

    /// Pusuladan bağımsız bir kaynakla karşılaştırma. Pusulanın yerine geçmez; uyuşup uyuşmadığını söyler.
    struct Check: Equatable {
        enum Source { case sun, map }
        let source: Source
        /// Kaynağın yönü ile pusula arasındaki fark (derece, işaretsiz).
        let difference: Double
        let date: Date
        var agrees: Bool { difference <= CompassHealth.agreement }
    }

    @Published private(set) var status: Status = .waiting
    /// Gerçek kuzeye göre yön (0...360).
    @Published private(set) var heading: Double?
    /// Pusulanın bildirdiği olası sapma (derece).
    @Published private(set) var accuracy: Double?
    @Published private(set) var coordinate: CLLocationCoordinate2D?

    /// Telefon pusula için fazla dik tutuluyor.
    @Published private(set) var isTilted = false

    /// Bundan eski konum (telefonun sakladığı son yer) kullanılmaz.
    private static let maximumLocationAge: TimeInterval = 120
    private var locatedAt: Date?
    /// Son pusula ölçümü: gerçek kuzeye göre yön ve olası sapma.
    private var measured: (north: Double, error: Double)?

    /// Son kontrolün sonucu; ortam değişebileceği için bir süre sonra düşer.
    @Published private(set) var check: Check?
    private static let checkLifetime: TimeInterval = 600

    /// Jiroskopun rastgele başlangıcına göre telefonun yönü ve yukarının telefon eksenlerindeki yeri.
    private var yaw: Double?
    private var up: [Double]?
    private var rotation: [[Double]]?
    private var solver = MagneticNorthSolver()
    /// Pusula ile jiroskop arasındaki farkın son 20 saniyesi.
    private var offsets: [(date: Date, value: Double)] = []
    private var isDisturbed = false
    /// Denetimin sonucu değişmeye başladığı an; anlık sıçrama ekranı değiştirmesin.
    private var changingSince: Date?
    private var hasJudged = false

    private let manager = CLLocationManager()
    private let motion = CMMotionManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 10
        // Denetim telefon dururken de sürsün diye her ölçüm alınır.
        manager.headingFilter = kCLHeadingFilterNone
        manager.headingOrientation = .portrait
    }

    func start() {
        #if DEBUG
        // Simülatörde pusula yok; ekranı denemek için: KIBLE_YON=120 KIBLE_KONUM=41.0,28.9
        let environment = ProcessInfo.processInfo.environment
        if let test = environment["KIBLE_YON"].flatMap(Double.init) {
            let place = (environment["KIBLE_KONUM"] ?? "").split(separator: ",").compactMap { Double($0) }
            if place.count == 2 { coordinate = CLLocationCoordinate2D(latitude: place[0], longitude: place[1]) }
            isDisturbed = environment["KIBLE_BOZUK"] != nil
            check = environment["KIBLE_FARK"].flatMap(Double.init).map { Check(source: environment["KIBLE_HARITA"] == nil ? .sun : .map, difference: $0, date: Date()) }
            measured = (test, environment["KIBLE_SAPMA"].flatMap(Double.init) ?? 5)
            isTilted = environment["KIBLE_EGIM"].flatMap(Double.init).map { Qibla.isTooTilted($0, wasTilted: false) } ?? false
            update()
            return
        }
        #endif
        if let locatedAt, Date().timeIntervalSince(locatedAt) > Self.maximumLocationAge { coordinate = nil }
        let hasCompass = CLLocationManager.headingAvailable()
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
            status = hasCompass ? .waiting : .noSensor
        case .denied, .restricted:
            coordinate = nil
            measured = nil
            heading = nil
            status = hasCompass ? .denied : .noSensor
        default:
            manager.startUpdatingLocation()
            startMotion()
            if hasCompass { manager.startUpdatingHeading() }
            update()
        }
    }

    /// Yön yalnızca güncel konum ve geçerli pusula ölçümü birlikte varsa gösterilir;
    /// kayıtlı şehre göre hesaplanan açı canlı pusulayla karıştırılmaz.
    private func update() {
        if let check, Date().timeIntervalSince(check.date) > Self.checkLifetime { self.check = nil }
        #if DEBUG
        let hasCompass = CLLocationManager.headingAvailable() || measured != nil
        #else
        let hasCompass = CLLocationManager.headingAvailable()
        #endif
        guard hasCompass else { return show(.noSensor) }
        guard coordinate != nil, let measured else { return show(.waiting) }
        let error = measured.error >= 0 ? measured.error : nil
        switch Qibla.quality(error: measured.error) {
        case .unusable: show(.needsCalibration, error: error)
        case _ where isDisturbed: show(.disturbed, error: error)
        case .approximate: show(.approximate, heading: measured.north, error: error)
        case .precise: show(.ready, heading: measured.north, error: error)
        }
    }

    /// Yalnızca değişeni yayımlar; pusula saniyede onlarca ölçüm verir.
    private func show(_ new: Status, heading north: Double? = nil, error: Double? = nil) {
        if status != new { status = new }
        if accuracy != error { accuracy = error }
        if let north, let heading, abs(Qibla.turn(heading: heading, bearing: north)) < 0.5 { return }
        if heading != north { heading = north }
    }

    /// iOS'un bildirdiği sapma tek başına yetmiyor: alan buraya uyuyor mu, kuzey yerinde duruyor mu?
    private func judge(field: [Double], north: Double) {
        guard let coordinate, let up, let yaw, !isTilted else { return }
        let now = Date()
        if offsets.last.map({ now.timeIntervalSince($0.date) >= 0.5 }) ?? true {
            offsets.append((now, Qibla.normalized(north - yaw)))
            offsets.removeAll { now.timeIntervalSince($0.date) > 20 }
            let expected = MagneticModel.field(latitude: coordinate.latitude, longitude: coordinate.longitude, date: now)
            let solution = solver.solve().flatMap { CompassHealth.isUsable($0) ? $0 : nil }
            let solved = solution.map { (Qibla.normalized(yaw - $0.northYaw + expected.declination), $0.horizontal) }
            var problem = CompassHealth.problem(heading: north, field: field, up: up, expected: expected,
                                                solved: solved, wasBad: isDisturbed)
            if problem == nil, !CompassHealth.isSteady(offsets: offsets.map(\.value)) { problem = .unsteady }
            #if DEBUG
            CompassLog.write(north: north, error: measured?.error, yaw: yaw, field: field, up: up, expected: expected,
                             solution: solution, solved: solved?.0, problem: problem, shown: isDisturbed)
            #endif
            #if DEBUG
            if let raw = motion.magnetometerData?.magneticField {
                CompassLog.put("VEK " + (field + [raw.x, raw.y, raw.z] + up).map { String(format: "%.2f", $0) }.joined(separator: " "))
            }
            #endif
            if (problem != nil) == isDisturbed {
                changingSince = nil
            } else if !hasJudged || now.timeIntervalSince(changingSince ?? now) >= 1.5 {
                isDisturbed.toggle()
                changingSince = nil
                // Bozuk alanda yapılan ya da öncesinden kalan kontrol artık geçerli değil.
                if isDisturbed { check = nil }
            } else if changingSince == nil {
                changingSince = now
            }
            hasJudged = true
        }
    }

    /// Karşılaştırma için canlı pusula ve yere paralel telefon gerekir.
    var canCheck: Bool { coordinate != nil && heading != nil && !isTilted }

    /// Telefon şu an başka kaynağa göre `trueHeading` yönüne bakıyor.
    func compare(_ source: Check.Source, trueHeading: Double) {
        guard let heading else { return }
        check = Check(source: source, difference: abs(Qibla.turn(heading: heading, bearing: trueHeading)), date: Date())
        #if DEBUG
        CompassLog.put("KONTROL \(source) kaynak=\(Int(trueHeading.rounded())) pusula=\(Int(heading.rounded())) fark=\(Int(check!.difference.rounded()))")
        #endif
    }

    var sun: (azimuth: Double, altitude: Double)? {
        coordinate.map { SunPosition.at(Date(), latitude: $0.latitude, longitude: $0.longitude) }
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.05
        // Manyetik alanı hiç kullanmayan başlangıç çerçevesi.
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] data, _ in
            guard let data else { return }
            let g = data.gravity, z = g.z, m = data.attitude.rotationMatrix
            let rows = [[m.m11, m.m12, m.m13], [m.m21, m.m22, m.m23], [m.m31, m.m32, m.m33]]
            let yaw = Qibla.yaw(m21: m.m21, m22: m.m22)
            MainActor.assumeIsolated {
                guard let self else { return }
                let tilted = Qibla.isTooTilted(Qibla.tilt(gravityZ: z), wasTilted: self.isTilted)
                if tilted != self.isTilted { self.isTilted = tilted }
                self.yaw = yaw
                self.up = [-g.x, -g.y, -g.z]
                self.rotation = rows
            }
        }
        // iOS'un pusula ayarından bağımsız ikinci hesap için ham ölçüm.
        guard motion.isMagnetometerAvailable else { return }
        motion.magnetometerUpdateInterval = 0.1
        motion.startMagnetometerUpdates(to: .main) { [weak self] data, _ in
            guard let b = data?.magneticField else { return }
            MainActor.assumeIsolated {
                guard let self, let rotation = self.rotation else { return }
                self.solver.add(rotation: rotation, field: [b.x, b.y, b.z])
            }
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        motion.stopMagnetometerUpdates()
        isTilted = false
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        // Geri dönünce eski yön bir an bile görünmesin.
        measured = nil
        yaw = nil
        up = nil
        rotation = nil
        solver.reset()
        offsets = []
        isDisturbed = false
        changingSince = nil
        hasJudged = false
        check = nil
        heading = nil
        if status != .noSensor && status != .denied { status = .waiting }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if self.manager.authorizationStatus != .notDetermined { self.start() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let place = locations.last, place.horizontalAccuracy >= 0 else { return }
        Task { @MainActor in
            guard Date().timeIntervalSince(place.timestamp) <= Self.maximumLocationAge else { return }
            self.coordinate = place.coordinate
            self.locatedAt = place.timestamp
            self.update()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let north = newHeading.trueHeading, error = newHeading.headingAccuracy
        let field = [newHeading.x, newHeading.y, newHeading.z]
        Task { @MainActor in
            // trueHeading eksi ise gerçek kuzey henüz bilinmiyor.
            self.measured = north >= 0 ? (north, error) : nil
            if north >= 0, error >= 0 { self.judge(field: field, north: north) }
            self.update()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { false } // kendi yönlendirmemiz var
}

/// Kıble sekmesi: telefonla birlikte dönen pusula ya da çevrenizin haritasında kıble çizgisi.
struct QiblaView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.kilitTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var compass = CompassModel()
    @State private var mode = Mode.compass
    @State private var isAligned = false
    @State private var comparing: CompassModel.Check.Source?
    /// Kadranın dönüşü; 359° → 0° geçişinde geri sarmasın diye sınırsız birikir.
    @State private var dialRotation = 0.0

    enum Mode: Hashable { case compass, map }

    /// Bu kadar yakınsa telefon kıbleye bakıyor sayılır.
    private static let tolerance = 3.0

    private var latitude: Double { compass.coordinate?.latitude ?? model.location.latitude }
    private var longitude: Double { compass.coordinate?.longitude ?? model.location.longitude }
    private var bearing: Double { Qibla.bearing(latitude: latitude, longitude: longitude) }
    private var turn: Double? { compass.heading.map { Qibla.turn(heading: $0, bearing: bearing) } }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                Picker(L("Gösterim"), selection: $mode) {
                    Text(L("Pusula")).tag(Mode.compass)
                    Text(L("Harita")).tag(Mode.map)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Spacing.m)

                switch mode {
                case .compass: compassPage
                case .map: mapPage
                }
            }
            .padding(.top, Spacing.s)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(L("Kıble"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: Binding(get: { comparing != nil }, set: { if !$0 { comparing = nil } })) {
            if comparing == .map { QiblaVerifyView(compass: compass) } else { SunCheckView(compass: compass) }
        }
        .onAppear { compass.start(); follow(compass.heading) }
        .onDisappear { compass.stop() }
        .onChange(of: scenePhase) { if $0 == .active { compass.start() } else if $0 == .background { compass.stop() } }
        .onChange(of: compass.heading) { follow($0) }
        .onChange(of: bearing) { _ in follow(compass.heading) }
        .onChange(of: compass.status) { _ in follow(compass.heading) }
        .onChange(of: compass.isTilted) { _ in follow(compass.heading) }
        .onChange(of: compass.check) { _ in follow(compass.heading) }
    }

    private var errorText: String { String(Int((compass.accuracy ?? 0).rounded(.up))) }
    private var pointsAtQibla: Bool { turn.map { abs($0) <= Self.tolerance } == true }
    private var isTrusted: Bool { !compass.isTilted && compass.check?.agrees != false && [.ready, .approximate].contains(compass.status) }

    /// Güneş uygunsa ve yön daha doğrulanmadıysa kontrol öne çıkar.
    private var offersSun: Bool {
        compass.heading != nil && compass.check?.agrees != true
            && compass.sun.map { SunPosition.isUsable(altitude: $0.altitude) } == true
    }

    private func follow(_ heading: Double?) {
        withAnimation(.easeOut(duration: 0.2)) {
            dialRotation += Qibla.turn(heading: dialRotation, bearing: -(heading ?? 0))
        }
        let aligned = compass.check?.agrees == true && isTrusted && pointsAtQibla
        if aligned && !isAligned { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        isAligned = aligned
    }

    // MARK: Pusula

    private var compassPage: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                instruction
                if offersSun {
                    PrimaryButton(L("Güneş'le kontrol et")) { comparing = .sun }
                }
                if compass.status == .needsCalibration || compass.status == .disturbed {
                    CalibrationGuide(error: compass.status == .disturbed ? nil : compass.accuracy)
                        .frame(maxWidth: 320)
                } else {
                    CompassDial(rotation: dialRotation, bearing: bearing, isLive: compass.heading != nil,
                                showsQibla: compass.status != .waiting && compass.status != .denied,
                                isTrusted: isTrusted, isAligned: isAligned)
                        .frame(maxWidth: 320)
                        .padding(.horizontal, Spacing.l)
                }
                details
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.l)
        }
    }

    @ViewBuilder private var instruction: some View {
        VStack(spacing: Spacing.xs) {
            if compass.status == .waiting {
                HStack(spacing: Spacing.s) {
                    ProgressView()
                    Text(L("Yön bekleniyor")).font(.title2.bold())
                }
            } else if compass.status == .needsCalibration {
                Label(L("Pusulayı ayarlayın"), systemImage: "exclamationmark.triangle.fill").font(.title2.bold())
            } else if compass.status == .disturbed {
                Label(L("Pusula burada güvenilir değil"), systemImage: "exclamationmark.triangle.fill").font(.title2.bold())
            } else if compass.status == .denied {
                Label(L("Konum izni kapalı"), systemImage: "location.slash.fill").font(.title2.bold())
            } else if let turn {
                if compass.isTilted {
                    Label(L("Telefonu yatırın"), systemImage: "iphone.gen3.landscape")
                        .font(.title2.bold())
                } else if compass.check?.agrees == false {
                    Label(L("Yön doğrulanamadı"), systemImage: "exclamationmark.triangle.fill").font(.title2.bold())
                } else if isAligned {
                    Label(L("Kıbleye dönüksünüz"), systemImage: "checkmark.circle.fill")
                        .font(.title2.bold()).foregroundStyle(theme.accent)
                } else if pointsAtQibla {
                    Label(L("Kıble yaklaşık bu yönde"), systemImage: "arrow.up").font(.title2.bold())
                } else {
                    let degrees = max(1, Int(abs(turn).rounded()))
                    Label(turn > 0 ? L("\(degrees)° sağa dönün") : L("\(degrees)° sola dönün"),
                          systemImage: turn > 0 ? "arrow.turn.up.right" : "arrow.turn.up.left")
                        .font(.title2.bold()).monospacedDigit()
                }
                if compass.check?.agrees != false {
                    Text(L("Telefonu yere paralel tutun. Ok tam yukarıyı gösterince karşınız kıbledir."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Text(L("Kıble, kuzeyden \(Int(bearing.rounded()))°")).font(.title2.bold())
                Text(L("Telefonunuzun yönü bilinmediği için kadranın üstü kuzey kabul edildi."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(minHeight: 76)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func checkResult(_ check: CompassModel.Check) -> some View {
        let degrees = Int(check.difference.rounded())
        switch (check.source, check.agrees) {
        case (.sun, true):
            InfoRow(systemImage: "sun.max.fill", title: L("Güneş'le doğrulandı"),
                    message: L("Pusula ile Güneş arasında \(degrees)° fark var. Yer değiştirirseniz yeniden kontrol edin."))
        case (.map, true):
            InfoRow(systemImage: "map.fill", title: L("Pusula haritayla uyuşuyor"),
                    message: L("Aralarında \(degrees)° fark var. Yer değiştirirseniz yeniden kontrol edin."))
        case (.sun, false):
            InfoRow(systemImage: "exclamationmark.triangle.fill", title: L("Pusula Güneş'le uyuşmuyor"),
                    message: L("Aralarında \(degrees)° fark var. Metalden uzaklaşıp yeniden deneyin. Sonuç aynıysa bu oka güvenmeyin, Harita bölümünü kullanın."))
        case (.map, false):
            InfoRow(systemImage: "exclamationmark.triangle.fill", title: L("Pusula haritayla uyuşmuyor"),
                    message: L("Aralarında \(degrees)° fark var. Pusula şaşmış ya da harita ters eşleşmiş olabilir. Güneş'le kontrol edin."))
        }
    }

    private var details: some View {
        Card {
            switch compass.status {
            case .ready, .approximate:
                if let check = compass.check { checkResult(check) } else if compass.status == .ready {
                    InfoRow(systemImage: "safari", title: L("Pusula hazır"),
                            message: L("Olası sapma ±\(errorText)°. Manyetik alan burada beklenen değerde. Kesin sonuç için Güneş'le kontrol edin."))
                } else {
                    InfoRow(systemImage: "scope", title: L("Pusula yaklaşık gösteriyor"),
                            message: L("Olası sapma ±\(errorText)°. Daha kesin sonuç için telefonu havada birkaç kez 8 çizerek döndürün."))
                }
            case .disturbed:
                InfoRow(systemImage: "exclamationmark.triangle.fill", title: L("Manyetik alan bozuk"),
                        message: L("Yanlış yön göstermemek için ok gizlendi. Kılıfı çıkarın, metal eşyadan, bilgisayardan ve araçtan birkaç metre uzaklaşın, telefonu havada 8 çizerek döndürün. Yönü Harita bölümünden de bulabilirsiniz."))
            case .needsCalibration:
                InfoRow(systemImage: "exclamationmark.triangle.fill", title: L("Pusulayı ayarlayın"),
                        message: L("Ölçüm şu an güvenilir değil. Mıknatıslı kılıfı çıkarın, metalden uzaklaşın ve telefonu havada birkaç kez 8 çizerek döndürün."))
            case .waiting:
                InfoRow(systemImage: "location.circle", title: L("Yön bekleniyor"),
                        message: L("Gerçek kuzeyi bulmak için konumunuz gerekiyor. Birkaç saniye sürebilir."))
            case .denied:
                InfoRow(systemImage: "location.slash.fill", title: L("Konum izni kapalı"),
                        message: L("Canlı pusula için konum iznini açın. Konumunuz kıble hesabı için telefonda kullanılır."))
                SecondaryButton(L("Ayarlar'ı aç")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            case .noSensor:
                InfoRow(systemImage: "iphone.slash", title: L("Bu cihazda pusula yok"),
                        message: L("Kadranın üstünü kuzeye çevirirseniz ok kıbleyi gösterir."))
            }
            if compass.heading != nil {
                if !offersSun {
                    SecondaryButton(L("Güneş'le kontrol et")) { comparing = .sun }
                }
                SecondaryButton(L("Haritayla karşılaştır")) { comparing = .map }
            }
            Divider()
            HStack {
                Text(compass.coordinate == nil ? L("\(model.location.name) merkezine göre") : L("Bulunduğunuz yere göre"))
                Spacer()
                Text(L("\(Int(bearing.rounded()))° · \(Int((Qibla.distanceKm(latitude: latitude, longitude: longitude) / 10).rounded() * 10).formatted()) km"))
                    .monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: Harita

    private var mapPage: some View {
        VStack(spacing: Spacing.m) {
            QiblaMap(latitude: latitude, longitude: longitude, bearing: bearing,
                     isPrecise: compass.coordinate != nil, lineColor: UIColor(theme.accent))
                .clipShape(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
            Text(compass.coordinate != nil
                 ? L("Çizgi bulunduğunuz yerden kıbleye gider. Çevrenizdeki sokak ve binalara göre yönünüzü bulabilirsiniz.")
                 : L("Konum alınamadığı için çizgi \(model.location.name) merkezinden başlıyor."))
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, Spacing.m)
        .padding(.bottom, Spacing.m)
    }
}

/// Dönen kadran: K/D/G/B harfleri, Kâbe simgesi ve ortada Kâbe'yi gösteren ok.
/// Üstteki sabit işaret telefonun baktığı yöndür.
struct CompassDial: View {
    let rotation: Double
    let bearing: Double
    let isLive: Bool
    let showsQibla: Bool
    let isTrusted: Bool
    let isAligned: Bool
    @Environment(\.kilitTheme) private var theme

    private var directions: [(String, Double)] { [(L("K"), 0), (L("D"), 90), (L("G"), 180), (L("B"), 270)] }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let r = size / 2
            ZStack {
                Circle().fill(isAligned ? theme.accentSoft : theme.card)
                Circle().strokeBorder(isAligned ? theme.accent : theme.track, lineWidth: isAligned ? 5 : 2)

                ZStack {
                    ForEach(0..<72, id: \.self) { i in
                        Capsule()
                            .fill(i % 18 == 0 ? Color.primary : Color.secondary.opacity(0.45))
                            .frame(width: i % 18 == 0 ? 3 : 1.5, height: i % 6 == 0 ? 12 : 6)
                            .offset(y: -(r - 16))
                            .rotationEffect(.degrees(Double(i) * 5))
                    }
                    ForEach(directions, id: \.1) { name, angle in
                        upright(angle, radius: r - 40) {
                            Text(name)
                                .font(.headline)
                                .foregroundStyle(angle == 0 ? Color.red : Color.secondary)
                        }
                    }
                    if showsQibla {
                        QiblaNeedle()
                            .fill(theme.accent)
                            .frame(width: 34, height: 2 * (r - 108))
                            .rotationEffect(.degrees(bearing))
                        upright(bearing, radius: r - 76) { KaabaMark().frame(width: 46, height: 46) }
                    }
                }
                .rotationEffect(.degrees(rotation))
                .opacity(!showsQibla || (isLive && !isTrusted) ? 0.45 : 1)

                // Telefonun baktığı yön
                Image(systemName: "arrowtriangle.down.fill")
                    .font(.title2)
                    .foregroundStyle(isAligned ? theme.accent : Color.primary)
                    .offset(y: -(r + 12))
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(.top, Spacing.l)
        .accessibilityHidden(true)
    }

    /// Kadranla birlikte yer değiştirir ama hep dik durur.
    private func upright(_ angle: Double, radius: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        content()
            .rotationEffect(.degrees(-angle - rotation))
            .offset(y: -radius)
            .rotationEffect(.degrees(angle))
    }
}

/// Güneş'in yönü saat ve konumdan bilinir, mıknatıstan etkilenmez. Telefon ona çevrilince pusula sınanır.
struct SunCheckView: View {
    @ObservedObject var compass: CompassModel
    @Environment(\.kilitTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                let sun = compass.sun
                let isUsable = sun.map { SunPosition.isUsable(altitude: $0.altitude) } == true
                ScrollView {
                    VStack(spacing: Spacing.l) {
                        if isUsable {
                            SunGuide().frame(height: 250)
                            Text(L("Telefonu yere paralel tutun ve üst kenarını Güneş'in olduğu yöne çevirin. Kendi gölgeniz tam arkanıza düşmeli."))
                                .multilineTextAlignment(.center)
                            Label(L("Güneş'e doğrudan bakmayın, gölgeden yararlanın."), systemImage: "eye.slash.fill")
                                .font(.footnote).foregroundStyle(.secondary)
                            if compass.isTilted {
                                Label(L("Telefonu yatırın"), systemImage: "iphone.gen3.landscape").font(.headline)
                            }
                            PrimaryButton(L("Güneş'e dönüğüm")) {
                                if let now = compass.sun { compass.compare(.sun, trueHeading: now.azimuth) }
                                dismiss()
                            }
                            .disabled(!compass.canCheck)
                        } else {
                            Image(systemName: "sun.horizon.fill").font(.system(size: 64)).foregroundStyle(.secondary)
                                .padding(.top, Spacing.l)
                            Text((sun?.altitude ?? 0) > 60
                                 ? L("Güneş şu an çok yüksekte, yönü gölgeden seçilemez. Birkaç saat sonra yeniden deneyin.")
                                 : L("Güneş şu an yeterince yüksekte değil. Gündüz, gölgeniz belirginken yeniden deneyin."))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(Spacing.m)
                }
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(L("Güneş'le kontrol"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } } }
        }
    }
}

/// Üstte Güneş, ortada telefon, altta gölge.
struct SunGuide: View {
    @Environment(\.kilitTheme) private var theme

    var body: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "sun.max.fill").font(.system(size: 54)).foregroundStyle(KilitTheme.gold)
            Image(systemName: "arrow.up").font(.title.bold()).foregroundStyle(theme.accent)
            Image(systemName: "iphone").font(.system(size: 72)).foregroundStyle(theme.accent)
            Capsule()
                .fill(LinearGradient(colors: [.primary.opacity(0.35), .primary.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: 26, height: 60)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// Kullanıcı uydu haritasını çevresindeki sokak ve binalarla eşleştirir; sonuç pusulayla karşılaştırılır.
/// Harita pusula yönüyle değil kuzeyle açılır, yoksa pusulanın hatası eşleştirmeye taşınır.
struct QiblaVerifyView: View {
    @ObservedObject var compass: CompassModel
    @Environment(\.kilitTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var mapHeading = 0.0

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                Text(L("Telefonu yere paralel tutun. Haritadaki sokak ve binalar çevrenizdekilerle aynı yöne bakana kadar dönün ya da haritayı iki parmakla çevirin."))
                    .font(.subheadline).multilineTextAlignment(.center)
                if let here = compass.coordinate {
                    VerifyMap(center: here, startHeading: 0, heading: $mapHeading)
                        .clipShape(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
                }
                if compass.isTilted {
                    Label(L("Telefonu yatırın"), systemImage: "iphone.gen3.landscape").font(.headline)
                }
                PrimaryButton(L("Eşleşti")) {
                    compass.compare(.map, trueHeading: mapHeading)
                    dismiss()
                }
                .disabled(!compass.canCheck)
            }
            .padding(Spacing.m)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(L("Haritayla karşılaştır"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } } }
        }
        .interactiveDismissDisabled()
    }
}

/// Elle çevrilen uydu haritası; yönünü bildirir.
struct VerifyMap: UIViewRepresentable {
    let center: CLLocationCoordinate2D
    let startHeading: Double
    @Binding var heading: Double

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.mapType = .hybrid
        map.isPitchEnabled = false
        map.showsCompass = true
        map.setCamera(MKMapCamera(lookingAtCenter: center, fromDistance: 350, pitch: 0, heading: startHeading), animated: false)
        let me = MKPointAnnotation()
        me.coordinate = center
        me.title = L("Siz")
        map.addAnnotation(me)
        map.delegate = context.coordinator
        DispatchQueue.main.async { heading = startHeading }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) { context.coordinator.parent = self }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: VerifyMap
        init(_ parent: VerifyMap) { self.parent = parent }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            let heading = mapView.camera.heading
            DispatchQueue.main.async { self.parent.heading = heading }
        }
    }
}

/// Pusula ayarı: telefonun havada çizeceği 8'i gösterir. Ölçüm düzelince ekran kendiliğinden kadrana döner.
struct CalibrationGuide: View {
    let error: Double?
    @Environment(\.kilitTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Spacing.m) {
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let t = reduceMotion ? 0.6 : timeline.date.timeIntervalSinceReferenceDate * 2
                GeometryReader { geo in
                    ZStack {
                        Path { path in
                            for i in 0...120 {
                                let point = Self.point(Double(i) / 120 * 2 * .pi, in: geo.size)
                                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                            }
                        }
                        .stroke(theme.track, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                        Image(systemName: "iphone")
                            .font(.system(size: 52))
                            .foregroundStyle(theme.accent)
                            .rotationEffect(.degrees(35 * sin(t)))
                            .rotation3DEffect(.degrees(40 * cos(t)), axis: (x: 0, y: 1, z: 0))
                            .position(Self.point(t, in: geo.size))
                    }
                }
            }
            .frame(height: 190)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)

            if let error {
                Text(L("Şu anki sapma ±\(Int(error.rounded(.up)))°"))
                    .font(.headline).monospacedDigit()
            }
        }
        .padding(.vertical, Spacing.m)
    }

    /// Yatık 8 üzerindeki nokta.
    private static func point(_ t: Double, in size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 + sin(t) * (size.width / 2 - 36),
                y: size.height / 2 + sin(2 * t) * (size.height / 2 - 40))
    }
}

/// Tek ucu sivri ince ok: yukarı bakar, ortası kadranın merkezidir.
struct QiblaNeedle: Shape {
    func path(in rect: CGRect) -> Path {
        let shaft = 7.0, head = min(30, rect.height / 2)
        var path = Path()
        path.addRoundedRect(in: CGRect(x: rect.midX - shaft / 2, y: rect.minY + head - 1,
                                       width: shaft, height: rect.height - head + 1),
                            cornerSize: CGSize(width: shaft / 2, height: shaft / 2))
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + head))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + head))
        path.closeSubpath()
        return path
    }
}

/// Küçük Kâbe çizimi: köşeden görünen siyah küp, altın kuşak ve kapı.
struct KaabaMark: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            func face(_ points: [(Double, Double)]) -> Path {
                var path = Path()
                path.addLines(points.map { CGPoint(x: $0.0 * s, y: $0.1 * s) })
                path.closeSubpath()
                return path
            }
            context.fill(face([(0.5, 0.02), (0.94, 0.22), (0.94, 0.76), (0.5, 0.98), (0.06, 0.76), (0.06, 0.22)]),
                         with: .color(Color(white: 0.07)))
            context.fill(face([(0.5, 0.02), (0.94, 0.22), (0.5, 0.43), (0.06, 0.22)]), with: .color(Color(white: 0.42)))
            context.fill(face([(0.5, 0.43), (0.94, 0.22), (0.94, 0.76), (0.5, 0.98)]), with: .color(Color(white: 0.17)))
            let gold = GraphicsContext.Shading.color(KilitTheme.gold)
            context.fill(face([(0.06, 0.32), (0.5, 0.53), (0.94, 0.32), (0.94, 0.42), (0.5, 0.63), (0.06, 0.42)]), with: gold)
            context.fill(face([(0.62, 0.68), (0.76, 0.61), (0.76, 0.85), (0.62, 0.92)]), with: gold)
        }
    }
}

/// Harita: konum kesinse yakın çevre ve kıble çizgisi, değilse Kâbe'ye kadar bütün yol.
struct QiblaMap: UIViewRepresentable {
    let latitude: Double
    let longitude: Double
    let bearing: Double
    let isPrecise: Bool
    let lineColor: UIColor

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.mapType = .hybrid
        map.showsCompass = true
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        // Pusula her döndüğünde haritayı baştan kurma: yalnızca konum ya da renk değişince.
        let key = "\(latitude),\(longitude),\(isPrecise),\(lineColor.resolvedColor(with: map.traitCollection))"
        guard context.coordinator.key != key else { return }
        context.coordinator.key = key
        context.coordinator.lineColor = lineColor
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations)

        let here = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let me = MKPointAnnotation()
        me.coordinate = here
        me.title = isPrecise ? L("Siz") : L("Şehir merkezi")
        map.addAnnotation(me)

        if isPrecise {
            // Harita açıyı koruduğundan kısa çizgi gerçek kıble açısıyla görünür.
            let km = 5.0, b = bearing * .pi / 180
            let far = CLLocationCoordinate2D(
                latitude: latitude + km * cos(b) / 111.32,
                longitude: longitude + km * sin(b) / (111.32 * cos(latitude * .pi / 180)))
            map.addOverlay(MKPolyline(coordinates: [here, far], count: 2))
            map.setRegion(MKCoordinateRegion(center: here, latitudinalMeters: 500, longitudinalMeters: 500), animated: false)
        } else {
            let kaaba = CLLocationCoordinate2D(latitude: Qibla.kaabaLatitude, longitude: Qibla.kaabaLongitude)
            let k = MKPointAnnotation()
            k.coordinate = kaaba
            k.title = L("Kâbe")
            map.addAnnotation(k)
            let line = MKGeodesicPolyline(coordinates: [here, kaaba], count: 2)
            map.addOverlay(line)
            map.setVisibleMapRect(line.boundingMapRect,
                                  edgePadding: UIEdgeInsets(top: 70, left: 50, bottom: 50, right: 50), animated: false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(lineColor: lineColor) }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var key = ""
        var lineColor: UIColor
        init(lineColor: UIColor) { self.lineColor = lineColor }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let r = MKPolylineRenderer(overlay: overlay)
            r.strokeColor = lineColor
            r.lineWidth = 6
            r.lineCap = .round
            return r
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: "pin")
            if (annotation.title ?? nil) == L("Kâbe") {
                view.glyphImage = UIImage(systemName: "cube.fill")
                view.markerTintColor = .black
            } else {
                view.glyphImage = UIImage(systemName: "person.fill")
                view.markerTintColor = lineColor
            }
            view.titleVisibility = .visible
            return view
        }
    }
}

#if DEBUG
/// `KIBLE_GUNLUK=1` ile açılınca pusula denetimini Documents/kible-gunluk.txt dosyasına yazar. Konum yazılmaz.
@MainActor
enum CompassLog {
    private static let file: FileHandle? = {
        guard ProcessInfo.processInfo.environment["KIBLE_GUNLUK"] != nil else { return nil }
        let url = URL.documentsDirectory.appendingPathComponent("kible-gunluk.txt")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        return try? FileHandle(forWritingTo: url)
    }()

    static func put(_ line: String) {
        file?.write(Data((Date().formatted(date: .omitted, time: .standard) + " " + line + "\n").utf8))
    }

    static func write(north: Double, error: Double?, yaw: Double, field: [Double], up: [Double], expected: MagneticModel.Field,
                      solution: MagneticNorthSolver.Solution?, solved: Double?, problem: CompassHealth.Problem?, shown: Bool) {
        guard file != nil else { return }
        func f(_ x: Double?) -> String { x.map { String(format: "%.1f", $0) } ?? "-" }
        let m = CompassHealth.measure(field: field, up: up)
        put(["pusula=\(f(north)) sapma=\(f(error)) jiro=\(f(yaw))",
             "alandan=\(f(m.map { Qibla.normalized($0.heading + expected.declination) })) alan=\(f(m?.total))/\(f(expected.total)) egim=\(f(m?.inclination))/\(f(expected.inclination))",
             "ham=\(f(solved)) yatay=\(f(solution?.horizontal))/\(f(expected.horizontal))",
             "sorun=\(problem.map { "\($0)" } ?? "yok") gizli=\(shown)"].joined(separator: " | "))
    }
}
#endif
