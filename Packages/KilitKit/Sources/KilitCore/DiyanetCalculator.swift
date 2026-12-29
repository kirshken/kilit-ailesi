import Foundation

/// Diyanet'in yayınladığı vakitlerle örtüşen astronomik vakit hesabı.
///
/// Diyanet; imsak için güneşin ufkun 18° altında, yatsı için 17° altında olduğu anı,
/// ikindi için gölge boyunun bir katını (asr-ı evvel) esas alır ve "temkin" denen
/// güvenlik payları ekler: güneş doğuşundan 7 dakika önce "Güneş", batıştan 7 dakika
/// sonra "Akşam" vakti yazılır. Aşağıdaki paylar Diyanet'in sitesinde yayımlanan
/// İstanbul ve Ankara vakitleriyle karşılaştırılarak ayarlandı; fark en fazla 1 dakikadır.
///
/// Hesap tamamen cihazda yapılır: internet gerekmez, konum hiçbir yere gönderilmez.
public struct DiyanetCalculator: Sendable {
    // Not: adı tarihî; artık her yöntemi hesaplar (`PrayerCalculator`).
    public var fajrAngle: Double = 18
    public var ishaAngle: Double = 17
    /// Güneşin görünen doğuş/batışı için ufuk düzeltmesi (kırılma + yarıçap).
    public var horizon: Double = -0.833
    /// Dakika cinsinden temkin payları.
    public var imsakOffset: Double = 0
    public var gunesOffset: Double = -7
    public var ogleOffset: Double = 4.5
    public var ikindiOffset: Double = 3.5
    public var aksamOffset: Double = 6.5
    public var yatsiOffset: Double = -0.5
    /// İkindi için gölge katsayısı: 1 standart (Şafii, Mâlikî, Hanbelî; Diyanet), 2 Hanefi.
    public var asrShadowFactor: Double = 1
    /// Yatsı açı yerine akşamdan sonra sabit dakikayla (ör. Ümmülkurâ 90 dk).
    public var ishaMinutesAfterMaghrib: Double? = nil
    /// Ramazan'da yatsıya eklenen dakika (Ümmülkurâ: 30).
    public var ramadanIshaExtra: Double = 0
    /// Yüksek enlemlerde imsak ve yatsı için kural.
    public var highLatitude: HighLatitudeRule = .none

    public init() {}

    /// Seçilen yöntem, ikindi görüşü, yüksek enlem kuralı ve kullanıcının dakika ayarlarıyla hesaplayıcı.
    public init(method: CalculationMethod, asr: AsrMethod = .standard,
                highLatitude: HighLatitudeRule = .none, adjustments: PrayerAdjustments = PrayerAdjustments()) {
        let p = method.parameters
        fajrAngle = p.fajrAngle
        ishaAngle = p.ishaAngle ?? 0
        ishaMinutesAfterMaghrib = p.ishaMinutes
        ramadanIshaExtra = p.ramadanIshaExtra
        imsakOffset = p.offsets.imsak + Double(adjustments.imsak)
        gunesOffset = p.offsets.gunes + Double(adjustments.gunes)
        ogleOffset = p.offsets.ogle + Double(adjustments.ogle)
        ikindiOffset = p.offsets.ikindi + Double(adjustments.ikindi)
        aksamOffset = p.offsets.aksam + Double(adjustments.aksam)
        yatsiOffset = p.offsets.yatsi + Double(adjustments.yatsi)
        asrShadowFactor = asr == .hanafi ? 2 : 1
        self.highLatitude = highLatitude
    }

    /// Bir günün vakitleri. Saatler dakikaya yuvarlanır (Diyanet'in yayınladığı gibi).
    public func times(for day: DayKey, at location: PrayerLocation) -> DailyPrayerTimes? {
        guard let midnightUTC = Self.utcMidnight(day) else { return nil }
        let raw = rawMinutesUTC(day: day, latitude: location.latitude, longitude: location.longitude)
        func date(_ minutes: Double, _ offset: Double) -> Date {
            let rounded = (minutes + offset + 0.5).rounded(.down)
            return midnightUTC.addingTimeInterval(rounded * 60)
        }
        return DailyPrayerTimes(
            day: day,
            imsak: date(raw.fajr, imsakOffset),
            gunes: date(raw.sunrise, gunesOffset),
            ogle: date(raw.dhuhr, ogleOffset),
            ikindi: date(raw.asr, ikindiOffset),
            aksam: date(raw.sunset, aksamOffset),
            yatsi: date(raw.isha, yatsiOffset)
        )
    }

    /// `start` gününden başlayarak `days` günün vakitleri.
    public func times(from start: DayKey, days: Int, at location: PrayerLocation, calendar: Calendar) -> [DailyPrayerTimes] {
        (0..<max(0, days)).compactMap { offset in
            start.adding(days: offset, calendar: calendar).flatMap { times(for: $0, at: location) }
        }
    }

    // MARK: - Astronomi

    struct RawTimes {
        var fajr, sunrise, dhuhr, asr, sunset, isha: Double
    }

    /// Vakitlerin UTC gece yarısından itibaren dakika cinsinden ham değerleri.
    func rawMinutesUTC(day: DayKey, latitude lat: Double, longitude lng: Double) -> RawTimes {
        let j0 = Self.julianDay(year: day.year, month: day.month, day: day.day)

        func noon(at minutes: Double) -> Double {
            let s = Self.solar(j0 + minutes / 1440)
            return 720 - 4 * lng - s.equationOfTime
        }

        /// Güneş bu yüksekliğe hiç ulaşmıyorsa (yüksek enlem yazı) `nil`.
        func reachable(altitude: Double, at t: Double) -> Bool {
            let s = Self.solar(j0 + t / 1440)
            let x = (sin(rad(altitude)) - sin(rad(lat)) * sin(rad(s.declination)))
                / (cos(rad(lat)) * cos(rad(s.declination)))
            return x >= -1 && x <= 1
        }

        func time(altitude: Double, afterNoon: Bool, guess: Double) -> Double {
            var t = guess
            for _ in 0..<3 {
                let s = Self.solar(j0 + t / 1440)
                let n = 720 - 4 * lng - s.equationOfTime
                let x = (sin(rad(altitude)) - sin(rad(lat)) * sin(rad(s.declination)))
                    / (cos(rad(lat)) * cos(rad(s.declination)))
                let h = deg(acos(min(1, max(-1, x))))
                t = n + (afterNoon ? 4 * h : -4 * h)
            }
            return t
        }

        var n = noon(at: 720)
        n = noon(at: n)

        var asr = n + 180
        for _ in 0..<3 {
            let s = Self.solar(j0 + asr / 1440)
            let altitude = deg(atan(1 / (asrShadowFactor + tan(rad(abs(lat - s.declination))))))
            asr = time(altitude: altitude, afterNoon: true, guess: asr)
        }

        let sunrise = time(altitude: horizon, afterNoon: false, guess: n - 300)
        let sunset = time(altitude: horizon, afterNoon: true, guess: n + 300)
        var fajr: Double? = reachable(altitude: -fajrAngle, at: n - 360)
            ? time(altitude: -fajrAngle, afterNoon: false, guess: n - 300) : nil
        var isha: Double?
        if let minutes = ishaMinutesAfterMaghrib {
            let ramadan = HijriDate(day)?.month == 9
            isha = sunset + minutes + (ramadan ? ramadanIshaExtra : 0)
        } else {
            isha = reachable(altitude: -ishaAngle, at: n + 360)
                ? time(altitude: -ishaAngle, afterNoon: true, guess: n + 360) : nil
        }

        // Yüksek enlem: gece süresinin bir payıyla sınırla (ya da ulaşılamayan açıyı yerine koy).
        let night = 1440 - (sunset - sunrise)
        let rule = highLatitude == .none ? HighLatitudeRule.angleBased : highLatitude
        let fajrSafe = sunrise - rule.portion(angle: fajrAngle) * night
        if fajr == nil || (highLatitude != .none && fajr! < fajrSafe) { fajr = fajrSafe }
        if ishaMinutesAfterMaghrib == nil {
            let ishaSafe = sunset + rule.portion(angle: ishaAngle) * night
            if isha == nil || (highLatitude != .none && isha! > ishaSafe) { isha = ishaSafe }
        }

        return RawTimes(fajr: fajr!, sunrise: sunrise, dhuhr: n, asr: asr, sunset: sunset, isha: isha!)
    }

    /// Güneşin deklinasyonu (derece) ve zaman denklemi (dakika). NOAA/Meeus yaklaşımı.
    static func solar(_ jd: Double) -> (declination: Double, equationOfTime: Double) {
        let t = (jd - 2451545.0) / 36525
        let l0 = (280.46646 + 36000.76983 * t + 0.0003032 * t * t).truncatingRemainder(dividingBy: 360)
        let m = (357.52911 + 35999.05029 * t - 0.0001537 * t * t).truncatingRemainder(dividingBy: 360)
        let e = 0.016708634 - 0.000042037 * t - 0.0000001267 * t * t
        let c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(rad(m))
            + (0.019993 - 0.000101 * t) * sin(rad(2 * m))
            + 0.000289 * sin(rad(3 * m))
        let omega = 125.04 - 1934.136 * t
        let lambda = l0 + c - 0.00569 - 0.00478 * sin(rad(omega))
        let eps0 = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
        let eps = eps0 + 0.00256 * cos(rad(omega))
        let declination = deg(asin(sin(rad(eps)) * sin(rad(lambda))))
        let y = pow(tan(rad(eps / 2)), 2)
        let eq = y * sin(2 * rad(l0)) - 2 * e * sin(rad(m))
            + 4 * e * y * sin(rad(m)) * cos(2 * rad(l0))
            - 0.5 * y * y * sin(4 * rad(l0))
            - 1.25 * e * e * sin(2 * rad(m))
        return (declination, 4 * deg(eq))
    }

    /// Verilen tarihin UTC 00:00 anına ait Jülyen günü.
    static func julianDay(year: Int, month: Int, day: Int) -> Double {
        var y = year, m = month
        if m <= 2 { y -= 1; m += 12 }
        let a = y / 100
        let b = 2 - a + a / 4
        return Double(Int(365.25 * Double(y + 4716))) + Double(Int(30.6001 * Double(m + 1))) + Double(day + b) - 1524.5
    }

    static func utcMidnight(_ day: DayKey) -> Date? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    }
}

private func rad(_ d: Double) -> Double { d * .pi / 180 }
private func deg(_ r: Double) -> Double { r * 180 / .pi }

/// Tüm yöntemler için ortak hesaplayıcı adı.
public typealias PrayerCalculator = DiyanetCalculator
