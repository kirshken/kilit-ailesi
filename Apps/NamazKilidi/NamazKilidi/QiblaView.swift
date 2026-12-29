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
    enum Status: Equatable { case waiting, noSensor, denied, needsCalibration, approximate, ready, verified }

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

    /// Jiroskop kendi başına yavaşça kayar; haritayla eşleştirme bu süre geçerli.
    private static let referenceLifetime: TimeInterval = 600
    /// Jiroskopun rastgele başlangıcına göre telefonun yönü.
    private var yaw: Double?
    /// Haritayla eşleştirmeden: gerçek kuzeye göre yön = yaw + offset. Pusula kullanılmaz.
    private var reference: (offset: Double, date: Date)?

    private let manager = CLLocationManager()
    private let motion = CMMotionManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 10
        manager.headingFilter = 1
        manager.headingOrientation = .portrait
    }

    func start() {
        #if DEBUG
        // Simülatörde pusula yok; ekranı denemek için: KIBLE_YON=120 KIBLE_KONUM=41.0,28.9
        let environment = ProcessInfo.processInfo.environment
        if let test = environment["KIBLE_YON"].flatMap(Double.init) {
            let place = (environment["KIBLE_KONUM"] ?? "").split(separator: ",").compactMap { Double($0) }
            if place.count == 2 { coordinate = CLLocationCoordinate2D(latitude: place[0], longitude: place[1]) }
            yaw = test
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
        if let reference, let yaw, coordinate != nil {
            if Date().timeIntervalSince(reference.date) <= Self.referenceLifetime {
                accuracy = nil
                if status != .verified { status = .verified }
                let north = Qibla.normalized(yaw + reference.offset)
                if heading.map({ abs(Qibla.turn(heading: $0, bearing: north)) >= 0.5 }) ?? true { heading = north }
                return
            }
            self.reference = nil
        }
        #if DEBUG
        let hasCompass = CLLocationManager.headingAvailable() || measured != nil
        #else
        let hasCompass = CLLocationManager.headingAvailable()
        #endif
        guard hasCompass else { heading = nil; accuracy = nil; status = .noSensor; return }
        guard coordinate != nil, let measured else { heading = nil; accuracy = nil; status = .waiting; return }
        accuracy = measured.error >= 0 ? measured.error : nil
        status = Self.status(error: measured.error)
        heading = status == .needsCalibration ? nil : measured.north
    }

    /// Haritayla eşleştirme için konum ve jiroskop gerekir.
    var canVerify: Bool { coordinate != nil && yaw != nil }

    /// Eşleştirme ekranının başlangıç yönü; güvenilmez de olsa pusulanın son değeri.
    var roughHeading: Double { heading ?? measured?.north ?? 0 }

    /// Kullanıcı haritayı çevresiyle eşleştirdi: telefon şu an `trueHeading` yönüne bakıyor.
    func verify(trueHeading: Double) {
        guard let yaw else { return }
        reference = (Qibla.normalized(trueHeading - yaw), Date())
        update()
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 0.05
        // Manyetik alanı hiç kullanmayan başlangıç çerçevesi.
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] data, _ in
            guard let data else { return }
            let z = data.gravity.z, m = data.attitude.rotationMatrix
            let yaw = Qibla.yaw(m21: m.m21, m22: m.m22)
            MainActor.assumeIsolated {
                guard let self else { return }
                let tilted = Qibla.isTooTilted(Qibla.tilt(gravityZ: z), wasTilted: self.isTilted)
                if tilted != self.isTilted { self.isTilted = tilted }
                self.yaw = yaw
                if self.reference != nil { self.update() }
            }
        }
    }

    private static func status(error: Double) -> Status {
        switch Qibla.quality(error: error) {
        case .precise: return .ready
        case .approximate: return .approximate
        case .unusable: return .needsCalibration
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        isTilted = false
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        // Geri dönünce eski yön bir an bile görünmesin.
        measured = nil
        yaw = nil
        reference = nil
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
        Task { @MainActor in
            // trueHeading eksi ise gerçek kuzey henüz bilinmiyor.
            self.measured = north >= 0 ? (north, error) : nil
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
    @State private var isVerifying = false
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
        .sheet(isPresented: $isVerifying) { QiblaVerifyView(compass: compass, bearing: bearing) }
        .onAppear { compass.start(); follow(compass.heading) }
        .onDisappear { compass.stop() }
        .onChange(of: scenePhase) { if $0 == .active { compass.start() } else if $0 == .background { compass.stop() } }
        .onChange(of: compass.heading) { follow($0) }
        .onChange(of: bearing) { _ in follow(compass.heading) }
        .onChange(of: compass.status) { _ in follow(compass.heading) }
        .onChange(of: compass.isTilted) { _ in follow(compass.heading) }
    }

    private var errorText: String { String(Int((compass.accuracy ?? 0).rounded(.up))) }
    private var pointsAtQibla: Bool { turn.map { abs($0) <= Self.tolerance } == true }
    private var isTrusted: Bool { !compass.isTilted && [.verified, .ready, .approximate].contains(compass.status) }

    private func follow(_ heading: Double?) {
        withAnimation(.easeOut(duration: 0.2)) {
            dialRotation += Qibla.turn(heading: dialRotation, bearing: -(heading ?? 0))
        }
        let aligned = compass.status == .verified && !compass.isTilted && pointsAtQibla
        if aligned && !isAligned { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        isAligned = aligned
    }

    // MARK: Pusula

    private var compassPage: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                instruction
                if compass.canVerify && compass.status != .verified {
                    VStack(spacing: Spacing.s) {
                        Text(L("Pusula yanılabilir. Kesin yön için haritayla doğrulayın."))
                            .font(.footnote).multilineTextAlignment(.center)
                        PrimaryButton(L("Haritayla doğrula")) { isVerifying = true }
                    }
                }
                if compass.status == .needsCalibration {
                    CalibrationGuide(error: compass.accuracy)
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
            } else if compass.status == .denied {
                Label(L("Konum izni kapalı"), systemImage: "location.slash.fill").font(.title2.bold())
            } else if let turn {
                if compass.isTilted {
                    Label(L("Telefonu yatırın"), systemImage: "iphone.gen3.landscape")
                        .font(.title2.bold())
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
                Text(L("Telefonu yere paralel tutun. Ok tam yukarıyı gösterince karşınız kıbledir."))
                    .font(.footnote).foregroundStyle(.secondary)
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

    private var details: some View {
        Card {
            switch compass.status {
            case .verified:
                InfoRow(systemImage: "checkmark.seal.fill", title: L("Haritayla doğrulandı"),
                        message: L("Yön artık pusuladan değil, eşleştirdiğiniz haritadan hesaplanıyor. Bu ekrandan çıkana kadar, en çok 10 dakika geçerli."))
            case .ready:
                InfoRow(systemImage: "safari", title: L("Pusula hazır"),
                        message: L("Olası sapma ±\(errorText)°. Metal eşya, mıknatıslı kılıf ve araç içi pusulayı saptırır."))
            case .approximate:
                InfoRow(systemImage: "scope", title: L("Pusula yaklaşık gösteriyor"),
                        message: L("Olası sapma ±\(errorText)°. Daha kesin sonuç için telefonu havada birkaç kez 8 çizerek döndürün."))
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
            if compass.canVerify && compass.status == .verified {
                SecondaryButton(L("Yeniden doğrula")) { isVerifying = true }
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

/// Pusulasız doğrulama: kullanıcı uydu haritasını çevresindeki sokak ve binalarla eşleştirir.
/// O andaki harita yönü telefonun gerçek yönüdür; sonrasını jiroskop takip eder.
struct QiblaVerifyView: View {
    @ObservedObject var compass: CompassModel
    let bearing: Double
    @Environment(\.kilitTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var mapHeading = 0.0

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                Text(L("Telefonu yere paralel tutun. Haritadaki sokak ve binalar çevrenizdekilerle aynı yöne bakana kadar dönün ya da haritayı iki parmakla çevirin."))
                    .font(.subheadline).multilineTextAlignment(.center)
                if let here = compass.coordinate {
                    VerifyMap(center: here, startHeading: compass.roughHeading, heading: $mapHeading)
                        .clipShape(RoundedRectangle(cornerRadius: Spacing.radius, style: .continuous))
                }
                if compass.isTilted {
                    Label(L("Telefonu yatırın"), systemImage: "iphone.gen3.landscape").font(.headline)
                }
                PrimaryButton(L("Eşleşti")) {
                    compass.verify(trueHeading: mapHeading)
                    dismiss()
                }
                .disabled(compass.isTilted || !compass.canVerify)
            }
            .padding(Spacing.m)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(L("Haritayla doğrula"))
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
