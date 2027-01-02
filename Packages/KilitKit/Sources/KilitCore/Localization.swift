import Foundation

/// Uygulamanın dili. Metinlerin aslı Türkçedir; çeviriler `Shared/Localizable.xcstrings` dosyasındadır
/// (uygulama, widget ve kilit ekranı aynı dosyayı kullanır).
public enum AppLanguage {
    /// Uygulamanın o an gösterildiği dil, ör. "tr", "en", "zh-Hans".
    public static let code: String = Bundle.main.preferredLocalizations.first ?? "tr"

    public static var isTurkish: Bool { code.hasPrefix("tr") }

    /// Tarih ve büyük harf için. Rakamlar her dilde 0-9 kalır; saatler ve sayaçlar aynı görünsün.
    public static let locale = Locale(identifier: isTurkish ? "tr_TR" : code + "@numbers=latn")

    /// Geri sayımlar her dilde "16:30" görünür; bazı diller nokta koyar ve saat sanılır.
    public static let timerLocale = Locale(identifier: "en_US_POSIX")

    /// "17:40 – 18:20". Sağdan sola dillerde başlangıç sağda durur.
    public static func timeRange(_ start: String, _ end: String) -> String {
        (code.hasPrefix("ar") || code.hasPrefix("ur") ? "\u{200F}" : "") + "\(start) – \(end)"
    }
}

extension AppLanguage {
    static func pluralForm(_ argument: String, code: String) -> String? {
        guard let n = Int(argument) else { return nil }
        if n == 1 { return "one" }
        guard code.hasPrefix("ar") else { return nil }
        if n == 2 { return "two" }
        return (3...10).contains(n % 100) ? "few" : nil
    }
}

/// Çevrilecek metin: araya giren değerler anahtarda "%@" olur ("\(ad) vakti" → "%@ vakti").
public struct LocalizedText: ExpressibleByStringInterpolation {
    public struct StringInterpolation: StringInterpolationProtocol {
        var key = ""
        var arguments: [String] = []
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { key += literal }
        public mutating func appendInterpolation<T>(_ value: T) {
            key += "%@"
            arguments.append(String(describing: value))
        }
    }

    let key: String
    let arguments: [String]

    public init(stringLiteral value: String) { key = value; arguments = [] }
    public init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.key
        arguments = stringInterpolation.arguments
    }

    /// Çeviri dili sırayı değiştirebilir: "%2$@ … %1$@".
    static func fill(_ format: String, _ arguments: [String]) -> String {
        var result = ""
        var rest = Substring(format)
        var next = 0
        while let mark = rest.firstIndex(of: "%") {
            result += rest[..<mark]
            let tail = rest[rest.index(after: mark)...]
            if tail.first == "@" {
                if next < arguments.count { result += arguments[next] }
                next += 1
                rest = tail.dropFirst()
            } else if let digit = tail.first?.wholeNumberValue, digit > 0, tail.dropFirst().hasPrefix("$@") {
                if digit <= arguments.count { result += arguments[digit - 1] }
                rest = tail.dropFirst(3)
            } else {
                result += "%"
                rest = tail
            }
        }
        return result + rest
    }
}

/// Metni uygulamanın dilinde verir; çeviri yoksa Türkçe aslını.
/// İlk değer 1 ise "anahtar|one", Arapçada 2 ise "|two", 3-10 ise "|few" biçimi (çeviride varsa) kullanılır.
public func L(_ text: LocalizedText) -> String {
    func lookup(_ key: String) -> String? {
        let found = Bundle.main.localizedString(forKey: key, value: "\u{1}", table: nil)
        return found == "\u{1}" ? nil : found
    }
    let form = text.arguments.first.flatMap { AppLanguage.pluralForm($0, code: AppLanguage.code) }
    let format = form.flatMap { lookup(text.key + "|" + $0) } ?? lookup(text.key) ?? text.key
    return text.arguments.isEmpty ? format : LocalizedText.fill(format, text.arguments)
}

extension DateFormatter {
    /// Türkçede verilen kalıbı olduğu gibi, diğer dillerde o dilin sırasıyla kullanır.
    public func setPattern(_ pattern: String) {
        if AppLanguage.isTurkish { dateFormat = pattern } else { setLocalizedDateFormatFromTemplate(pattern) }
    }
}
