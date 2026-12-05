/// A needle sweeps back and forth across a gauge; stop it inside the target zone.
/// Each hit scores, and the next zone is narrower and the needle faster. A miss ends the run.
public struct Meter: MiniGame {
    public static let title = "Meter"
    public var keyHints: [KeyHint] { [KeyHint("space", "stop")] }

    static let trackX = 20.0, trackWidth = 280.0, trackY = 58.0, trackHeight = 14.0
    static let needleWidth = 3.0, needleHeight = 34.0
    /// Zone width and needle speed are fractions of the gauge (speed per second).
    static let startZone = 0.24, zoneShrink = 0.88, minZone = 0.06
    static let startSpeed = 0.55, speedGrowth = 1.06, maxSpeed = 1.6
    /// A new zone sits at least this far from where the needle stopped, so no round is a free hit.
    static let minJump = 0.25

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public private(set) var score = 0

    /// Needle position, 0 (left end) ... 1 (right end).
    var needle = 0.0
    var direction = 1.0
    var zoneCenter = 0.0
    var zoneWidth = startZone
    var speed = startSpeed
    private var rng: SplitMix64
    private let seed: UInt64

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        zoneCenter = nextZoneCenter()
    }

    public mutating func press() {
        if isOver {
            self = Meter(seed: seed &+ 1)
            isStarted = true
            return
        }
        guard isStarted else {
            isStarted = true
            return
        }
        stop()
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        needle += direction * speed * min(dt, maxStep)
        if needle <= 0 {
            needle = 0
            direction = 1
        } else if needle >= 1 {
            needle = 1
            direction = -1
        }
    }

    var inZone: Bool { abs(needle - zoneCenter) <= zoneWidth / 2 }

    private mutating func stop() {
        guard inZone else {
            isOver = true
            return
        }
        score += 1
        zoneWidth = max(Self.minZone, zoneWidth * Self.zoneShrink)
        speed = min(Self.maxSpeed, speed * Self.speedGrowth)
        zoneCenter = nextZoneCenter()
    }

    /// Uniform over the places a zone fits, minus the stretch within `minJump` of the needle.
    private mutating func nextZoneCenter() -> Double {
        let lo = zoneWidth / 2, hi = 1 - zoneWidth / 2
        let left = max(0, min(needle - Self.minJump, hi) - lo)    // length of lo...(needle - minJump)
        let right = max(0, hi - max(needle + Self.minJump, lo))   // length of (needle + minJump)...hi
        let pick = Double.random(in: 0...(left + right), using: &rng)
        return pick <= left ? lo + pick : hi - (pick - left)
    }

    public func shapes() -> [GameShape] {
        let zoneX = Self.trackX + (zoneCenter - zoneWidth / 2) * Self.trackWidth
        let needleX = Self.trackX + needle * Self.trackWidth - Self.needleWidth / 2
        return [
            GameShape(.ground, x: Self.trackX, y: Self.trackY, w: Self.trackWidth, h: Self.trackHeight),
            GameShape(.accent, x: zoneX, y: Self.trackY, w: zoneWidth * Self.trackWidth, h: Self.trackHeight),
            GameShape(.player, x: needleX, y: Self.trackY + Self.trackHeight / 2 - Self.needleHeight / 2,
                      w: Self.needleWidth, h: Self.needleHeight),
        ]
    }
}
