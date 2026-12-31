/// Logical game space. y points up, origin at bottom-left. A game can show more height (`MiniGame.viewHeight`).
public enum GameWorld {
    public static let width = 320.0
    public static let height = 140.0
}

public struct GameShape: Equatable, Sendable {
    public enum Kind: Sendable {
        case player, hazard, ground, block, accent
        /// The shaded face of a block, darker than `block` (a train's front in Railway Runners).
        case blockFace
        /// Something to climb, and its shaded side (a ramp in Railway Runners, the hills in Little Feathers).
        case path, pathFace
        /// Something to pick up (a coin in Railway Runners).
        case pickup
        /// Light on the ground, see-through: headlights in Railway Runners. Layers add up.
        case glow
        /// Wood: logs in Jaywalk Avenue, platforms that break in Scribble Hop.
        case wood
        /// Metal: springs in Scribble Hop.
        case metal
        /// Water: rivers in Jaywalk Avenue.
        case water
        /// The night's sky, the hills under it and its bright edge, in Little Feathers.
        case night, nightHill, nightEdge
        /// Flames: burning platforms in Scribble Hop.
        case fire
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

/// A one-button game (Railway Runners also uses the arrows). Frozen until the first `press()`; `press()` after game
/// over restarts at once.
public protocol MiniGame {
    static var title: String { get }
    /// The game's own keys, shown centered under the game.
    var keyHints: [KeyHint] { get }
    var score: Int { get }
    var isStarted: Bool { get }
    var isOver: Bool { get }
    /// How much height it shows: `GameWorld.height`, or more for a game that goes up. The panel grows to fit.
    static var viewHeight: Double { get }
    mutating func press()
    /// The action key was let go. Games that don't care about holding ignore it.
    mutating func release()
    /// Whether the arrow keys do something in this game. Games that don't use them leave the arrows alone.
    var usesArrows: Bool { get }
    /// An arrow key went down, for games that use them.
    mutating func arrow(_ key: ArrowKey)
    /// An arrow key was let go, for games that act while one is held. Also sent for every arrow when the game is
    /// left (another game, or the panel loses the keyboard), so nothing stays held.
    mutating func arrowReleased(_ key: ArrowKey)
    mutating func step(dt: Double)
    func shapes() -> [GameShape]
}

extension MiniGame {
    public static var viewHeight: Double { GameWorld.height }
    public mutating func release() {}
    public var usesArrows: Bool { false }
    public mutating func arrow(_ key: ArrowKey) {}
    public mutating func arrowReleased(_ key: ArrowKey) {}
}

public enum ArrowKey: Equatable, Sendable, CaseIterable {
    case left, right, up, down
}

/// The arcade games' keys other than Space.
public enum MiniGameKeys {
    public static func arrow(keyCode: UInt16) -> ArrowKey? {
        switch keyCode {
        case 123: .left
        case 124: .right
        case 125: .down
        case 126: .up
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
