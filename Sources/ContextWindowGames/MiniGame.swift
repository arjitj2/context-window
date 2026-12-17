/// Logical game space. y points up, origin at bottom-left.
public enum GameWorld {
    public static let width = 320.0
    public static let height = 140.0
}

public struct GameShape: Equatable, Sendable {
    public enum Kind: Sendable {
        case player, hazard, ground, block, accent
    }

    public var kind: Kind
    public var x, y, w, h: Double

    public init(_ kind: Kind, x: Double, y: Double, w: Double, h: Double) {
        self.kind = kind
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    func intersects(_ other: GameShape) -> Bool {
        x < other.x + other.w && other.x < x + w && y < other.y + other.h && other.y < y + h
    }
}

/// One entry of a game's keys line, e.g. "space" + "drop" → **space** drop.
public struct KeyHint: Equatable, Sendable {
    public let key: String
    public let words: String

    public init(_ key: String, _ words: String) {
        self.key = key
        self.words = words
    }
}

/// A one-button game (Rails also steers with ←/→). Frozen until the first `press()`; `press()` after game over
/// restarts at once.
public protocol MiniGame {
    static var title: String { get }
    /// The game's own keys, shown centered under the game.
    var keyHints: [KeyHint] { get }
    var score: Int { get }
    var isStarted: Bool { get }
    var isOver: Bool { get }
    mutating func press()
    /// The action key was let go. Games that don't care about holding ignore it.
    mutating func release()
    /// Whether ←/→ do something in this game. Games that don't steer leave the arrows alone.
    var steers: Bool { get }
    /// ←/→ (-1 left, +1 right), for games that steer.
    mutating func steer(_ direction: Int)
    mutating func step(dt: Double)
    func shapes() -> [GameShape]
}

extension MiniGame {
    public mutating func release() {}
    public var steers: Bool { false }
    public mutating func steer(_ direction: Int) {}
}

/// The arcade games' keys other than Space.
public enum MiniGameKeys {
    /// ← is -1, → is +1, anything else nil.
    public static func steer(keyCode: UInt16) -> Int? {
        switch keyCode {
        case 123: -1
        case 124: 1
        default: nil
        }
    }
}

/// Small deterministic RNG so games are reproducible in tests.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Upper bound on a single step, so a hitch never tunnels the player through a hazard.
let maxStep = 1.0 / 30
