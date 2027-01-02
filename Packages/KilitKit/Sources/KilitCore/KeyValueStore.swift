import Foundation

/// Uygulama ile Ekran Süresi eklentileri arasında paylaşılan basit depo.
/// iOS'ta App Group'a bağlı UserDefaults kullanılır. Veri cihazdan çıkmaz.
public protocol KeyValueStore: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
}

public extension KeyValueStore {
    func decode<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    func encode<T: Encodable>(_ value: T?, forKey key: String) {
        guard let value else { set(nil, forKey: key); return }
        set(try? JSONEncoder().encode(value), forKey: key)
    }
}

/// UserDefaults tabanlı depo. `suiteName` App Group kimliği olmalı
/// (örnek: "group.com.saglam.kilit").
public final class UserDefaultsStore: KeyValueStore {
    private let defaults: UserDefaults

    public init?(suiteName: String) {
        guard let d = UserDefaults(suiteName: suiteName) else { return nil }
        self.defaults = d
    }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func data(forKey key: String) -> Data? { defaults.data(forKey: key) }

    public func set(_ data: Data?, forKey key: String) {
        if let data { defaults.set(data, forKey: key) } else { defaults.removeObject(forKey: key) }
    }
}

/// Testler için bellek içi depo.
public final class InMemoryStore: KeyValueStore {
    private var values: [String: Data] = [:]
    public init() {}
    public func data(forKey key: String) -> Data? { values[key] }
    public func set(_ data: Data?, forKey key: String) { values[key] = data }
}
