import Foundation

/// User settings from config.json. Missing file, bad JSON, or missing keys fall back to defaults.
public struct Config: Codable, Equatable, Sendable {
    public var popupDelaySeconds: Double = 4
    public var hotKeyCode: UInt32 = 49
    /// Allowed values: control, option, command, shift.
    public var hotKeyModifiers: [String] = ["control", "option"]
    /// bottomRight | bottomLeft | topRight | topLeft (anything else reads as bottomRight).
    public var corner: Corner = .bottomRight
    /// Bare Space grabs the game while it's showing and the keyboard is idle.
    public var spaceToPlay: Bool = true
    /// always | whenReady | off (anything else reads as always).
    public var glance: GlanceSetting = .always

    public enum CodingKeys: String, CodingKey {
        case popupDelaySeconds, hotKeyCode, hotKeyModifiers, corner, spaceToPlay, glance
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config()
        popupDelaySeconds = try c.decodeIfPresent(Double.self, forKey: .popupDelaySeconds) ?? d.popupDelaySeconds
        hotKeyCode = try c.decodeIfPresent(UInt32.self, forKey: .hotKeyCode) ?? d.hotKeyCode
        hotKeyModifiers = try c.decodeIfPresent([String].self, forKey: .hotKeyModifiers) ?? d.hotKeyModifiers
        corner = (try? c.decodeIfPresent(Corner.self, forKey: .corner)) ?? d.corner
        spaceToPlay = try c.decodeIfPresent(Bool.self, forKey: .spaceToPlay) ?? d.spaceToPlay
        glance = (try? c.decodeIfPresent(GlanceSetting.self, forKey: .glance)) ?? d.glance
    }

    /// config.json with one key set to `value`, keeping every other key (including ones this version
    /// doesn't know) as it was. A missing or unreadable file starts from an empty object.
    public static func setting(_ key: CodingKeys, to value: Any, in existing: Data?) throws -> Data {
        var object = existing.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        object[key.stringValue] = value
        return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    }

    public static func load(from url: URL) -> Config {
        guard let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(Config.self, from: data)
        else { return Config() }
        return config
    }
}
