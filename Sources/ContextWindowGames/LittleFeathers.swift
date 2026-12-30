import Foundation

/// Hold Space to dive: a small bird slides along endless rolling hills, seen from the side, while nightfall chases
/// it from the left. Held, the bird is heavy: it presses into the hill (it never leaves the ground) and falls faster
/// in the air. Let go, it's light: a hill curving away under it fast enough throws it into the air. Diving down a
/// slope and letting go on the way up gains speed on every hill; a flight that lands along a downslope gains more,
/// and one that lands on an upslope or steeply against the hill loses some. The run ends when the night reaches it.
public struct LittleFeathers: MiniGame {
    public static let title = "Little Feathers"
    public var keyHints: [KeyHint] { [KeyHint("space", "hold to dive")] }

    /// Half a cosine wave from (`x0`, `y0`) to (`x1`, `y1`): flat at both ends, so joined humps make smooth hills.
    struct Hump: Equatable {
        var x0, x1, y0, y1: Double

        func height(_ x: Double) -> Double {
            let u = (x - x0) / (x1 - x0)
            return y0 + (y1 - y0) * (1 - cos(.pi * u)) / 2
        }

        func slope(_ x: Double) -> Double {
            let l = x1 - x0, u = (x - x0) / l
            return (y1 - y0) * .pi / (2 * l) * sin(.pi * u)
        }

        func bend(_ x: Double) -> Double {
            let l = x1 - x0, u = (x - x0) / l
            return (y1 - y0) * .pi * .pi / (2 * l * l) * cos(.pi * u)
        }
    }

    /// Where the bird is drawn across the game area; the hills scroll past it.
    static let birdScreenX = 96.0
    static let birdW = 11.0, birdH = 9.0
    /// Diving, the bird is flatter and longer.
    static let diveW = 14.0, diveH = 6.0
    /// Light (let go) and heavy (held) gravity on the hills. In the air the bird glides at `airGravity`, or dives
    /// at `diveGravity` while held.
    static let lightGravity = 210.0, heavyGravity = 480.0, airGravity = 170.0, diveGravity = 900.0
    /// Air slows the bird on the ground by `drag` × speed² px/s². Held on the way up, it presses into the hill and
    /// brakes by `upBrake` px/s² more, so a dive has to end at the bottom of each slope.
    static let drag = 0.00025, upBrake = 220.0
    /// Speeds along the hill (px/s): the bird starts at `startSpeed` and never crawls slower than `minSpeed`.
    static let startSpeed = 90.0, minSpeed = 80.0, maxSpeed = 440.0
    /// A flight shorter than `minFlight` s lands quietly. A longer one landing on a downslope (steeper than
    /// `slopeLimit`) within `smoothAngle` radians of the hill's surface is a smooth landing: × `landingBoost`. One
    /// landing on an upslope, or more than `hardAngle` radians into the hill, is a hard one: it keeps
    /// `landingPenalty` of its speed. Anything else keeps the speed along the hill.
    static let minFlight = 0.25, slopeLimit = 0.15, smoothAngle = 0.45, hardAngle = 1.0
    static let landingBoost = 1.2, landingPenalty = 0.8
    /// The hills: humps from a valley `valley` high to a peak `peak` high, each `startLength` long at first. They
    /// stretch to `endLength` over the first `stretchDistance` px, as the bird gets faster.
    static let valley = 4.0...22.0, peak = 70.0...112.0
    static let startLength = 110.0...190.0, endLength = 150.0...250.0, stretchDistance = 12000.0
    /// The camera pulls back as the bird climbs, so it stays in view up to `minZoom` (and the marker shows above
    /// that). It pulls back at once and comes back in at `zoomInRate` per second.
    static let minZoom = 0.3, zoomInRate = 2.5, zoomHeadroom = 14.0
    /// Nightfall starts `nightStart` px behind the bird at `nightSpeed` px/s, gaining `nightAcceleration` px/s every
    /// second (as fast as the bird can go after 70 s), and is never more than `nightLeash` px behind it.
    static let nightStart = 220.0, nightSpeed = 115.0, nightAcceleration = 4.0, nightLeash = 240.0
    /// The night's edge is always in view, drawn between `nightFarX` (as far behind as it gets) and the bird's tail
    /// by how much of the lead is left, however far the camera has pulled back. With less than `nightClose` of the
    /// lead left, the edge is thicker and orange.
    static let nightFarX = 10.0, nightClose = 0.35
    /// The hills are drawn as strips this wide, with a cap `capHeight` thick along the top.
    static let strip = 3.0, capHeight = 3.0
    /// How long the gold trail after a smooth landing, and the puff after a hard one, show (s).
    static let flashTime = 0.45

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public var score: Int { Int(distance / 10) }

    /// The bird's position in the world: `x` grows to the right, `y` is the height of its feet.
    var x = 0.0
    var y = 0.0
    /// On the ground: speed along the hill. In the air: `vx`, `vy`.
    var speed = startSpeed
    var vx = 0.0, vy = 0.0
    var onGround = true
    /// Seconds since the bird left the ground.
    var flight = 0.0
    var holding = false
    /// The night's edge, in world x.
    var nightX: Double
    private(set) var time = 0.0
    var humps: [Hump] = []
    /// Seconds left of the gold trail (a smooth landing) and of the puff (a hard one).
    private(set) var boosted = 0.0, bumped = 0.0
    /// How far the camera has pulled back (1: not at all).
    private(set) var zoom = 1.0
    /// The last landing's kind, for tests.
    private(set) var lastLanding: Landing?
    private var rng: SplitMix64
    private let seed: UInt64

    enum Landing: Equatable {
        case quiet, smooth, hard
    }

    public init(seed: UInt64) {
        self.seed = seed
        rng = SplitMix64(seed: seed)
        // The bird starts on a peak, with the first downslope ahead.
        humps = [Hump(x0: -240, x1: 0, y0: 18, y1: 72)]
        nightX = -Self.nightStart
        extend()
        y = height(at: 0)
    }

    var distance: Double { x }
    /// The night's speed right now.
    var nightPace: Double { Self.nightSpeed + Self.nightAcceleration * time }
    var gravity: Double { holding ? Self.heavyGravity : Self.lightGravity }

    /// The first press only starts the run; after that, holding Space dives.
    public mutating func press() {
        if isOver {
            self = LittleFeathers(seed: seed &+ 1)
            isStarted = true
            return
        }
        guard isStarted else {
            isStarted = true
            return
        }
        holding = true
    }

    public mutating func release() {
        holding = false
    }

    // MARK: The hills

    func hump(at x: Double) -> Hump {
        humps.first { x < $0.x1 } ?? humps[humps.count - 1]
    }

    func height(at x: Double) -> Double { hump(at: x).height(x) }
    func slope(at x: Double) -> Double { hump(at: x).slope(x) }

    /// Signed curvature of the hill at `x`: negative where it curves away under the bird (toward a peak).
    func curvature(at x: Double) -> Double {
        let h = hump(at: x), s = h.slope(x)
        return h.bend(x) / pow(1 + s * s, 1.5)
    }

    /// How long a hump starting at `x` can be.
    static func humpLength(at x: Double) -> ClosedRange<Double> {
        let f = min(max(x / stretchDistance, 0), 1)
        let lo = startLength.lowerBound + (endLength.lowerBound - startLength.lowerBound) * f
        let hi = startLength.upperBound + (endLength.upperBound - startLength.upperBound) * f
        return lo...hi
    }

    /// Adds humps until the hills reach well past the right edge of the game area, and drops those behind it.
    private mutating func extend() {
        let left = x - Self.birdScreenX / Self.minZoom, right = x + (GameWorld.width - Self.birdScreenX) / Self.minZoom + 200
        while let last = humps.last, last.x1 < right {
            let up = last.y1 < last.y0
            let target = up ? Double.random(in: Self.peak, using: &rng) : Double.random(in: Self.valley, using: &rng)
            let length = Double.random(in: Self.humpLength(at: last.x1), using: &rng)
            humps.append(Hump(x0: last.x1, x1: last.x1 + length, y0: last.y1, y1: target))
        }
        humps.removeAll { $0.x1 < left - 20 }
    }

    // MARK: Playing

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        let dt = min(dt, maxStep)
        time += dt
        boosted = max(0, boosted - dt)
        bumped = max(0, bumped - dt)
        // Small substeps keep the bird on fast, tight hills.
        let parts = 4
        for _ in 0..<parts { move(dt / Double(parts)) }
        extend()
        let wanted = Self.zoom(forTop: y + Self.birdH)
        zoom = wanted < zoom ? wanted : zoom + (wanted - zoom) * min(1, Self.zoomInRate * dt)
        nightX = max(nightX + nightPace * dt, x - Self.nightLeash)
        if nightX >= x - Self.birdW / 2 { isOver = true }
    }

    private mutating func move(_ dt: Double) {
        if onGround {
            let s = slope(at: x), angle = atan(s)
            let brake = holding && s > 0 ? Self.upBrake : 0
            speed += (-gravity * sin(angle) - Self.drag * speed * speed - brake) * dt
            speed = min(max(speed, Self.minSpeed), Self.maxSpeed)
            x += speed * cos(angle) * dt
            y = height(at: x)
            // Light, the bird is thrown off where the hill curves away faster than gravity can bend its path.
            let after = atan(slope(at: x)), k = curvature(at: x)
            if !holding, k < 0, speed * speed * -k > Self.airGravity * cos(after) {
                onGround = false
                flight = 0
                vx = speed * cos(after)
                vy = speed * sin(after)
            }
        } else {
            flight += dt
            // Exact for constant gravity, so a bird thrown off a hill leaves it on the path the launch test assumes.
            let g = holding ? Self.diveGravity : Self.airGravity
            x += vx * dt
            y += vy * dt - g * dt * dt / 2
            vy -= g * dt
            let ground = height(at: x)
            if y <= ground {
                y = ground
                land()
            }
        }
    }

    /// Back on the hill: keep the speed along it, more for a smooth landing, less for a hard one.
    private mutating func land() {
        onGround = true
        let s = slope(at: x), hill = atan(s)
        let v = (vx * vx + vy * vy).squareRoot()
        // How far the bird's path points into the hill (radians).
        let into = hill - atan2(vy, vx)
        var along = v * cos(into)
        let landing: Landing
        if flight < Self.minFlight {
            landing = .quiet
        } else if s < -Self.slopeLimit, abs(into) <= Self.smoothAngle {
            landing = .smooth
            along *= Self.landingBoost
            boosted = Self.flashTime
        } else if s > Self.slopeLimit || into > Self.hardAngle {
            landing = .hard
            along = v * Self.landingPenalty
            bumped = Self.flashTime
        } else {
            landing = .quiet
        }
        lastLanding = landing
        speed = min(max(along, Self.minSpeed), Self.maxSpeed)
    }

    // MARK: Drawing

    /// How far the camera pulls back for a bird whose top is `top` high: enough to keep `zoomHeadroom` above it.
    static func zoom(forTop top: Double) -> Double {
        min(1, max(minZoom, (GameWorld.height - zoomHeadroom) / max(top, 1)))
    }

    /// How much of the lead on the night is left: 1 as far ahead as it gets, 0 caught.
    var lead: Double {
        let caught = Self.birdW / 2
        return min(max((x - nightX - caught) / (Self.nightLeash - caught), 0), 1)
    }

    /// Where the night's edge is drawn across the game area.
    var nightScreenX: Double {
        let tail = Self.birdScreenX - Self.birdW / 2
        return tail - (tail - Self.nightFarX) * lead
    }

    /// The world's right edge as drawn right now.
    var visibleRight: Double { x + (GameWorld.width - Self.birdScreenX) / zoom }

    public func shapes() -> [GameShape] {
        var out: [GameShape] = []
        let z = zoom
        // World x to the game area's x: the bird stays at `birdScreenX`, everything scales about it.
        func sx(_ wx: Double) -> Double { Self.birdScreenX + (wx - x) * z }
        let left = x - Self.birdScreenX / z, right = visibleRight
        let night = nightScreenX
        out.append(GameShape(.night, x: 0, y: 0, w: night, h: GameWorld.height))

        // Strips locked to the world, so the hills slide by without shimmering; pulled back, they're wider in the
        // world so they stay about as wide on screen. Each overlaps the next, so their rounded corners join into one
        // smooth hill. Under the night they're dark, with stars over them.
        let strip = Self.strip * pow(2, max(0, (log2(1 / z)).rounded(.down)))
        var wx = (left / strip).rounded(.down) * strip
        while wx < right {
            let x0 = sx(wx), w = strip * z + 2, mid = wx + strip / 2
            let h = height(at: mid)
            if x0 + strip * z / 2 < night {
                out.append(GameShape(.nightHill, x: x0, y: 0, w: w, h: h * z))
                // A star every so often, fixed to the world.
                let n = Int((wx / Self.strip).rounded())
                if n % 7 == 0 {
                    let sy = 70 + Double((n * 37) % 61)
                    if sy * z > h * z + 10 { out.append(GameShape(.ground, x: x0, y: sy * z, w: 2, h: 2)) }
                }
            } else {
                // The cap is taller on a steep slope, so it stays a continuous line.
                let cap = Self.capHeight + abs(slope(at: mid)) * strip * z
                out.append(GameShape(.pathFace, x: x0, y: 0, w: w, h: max(h * z - cap, 0)))
                out.append(GameShape(.path, x: x0, y: max(h * z - cap, 0), w: w, h: min(cap, h * z)))
            }
            wx += strip
        }
        // The night's edge: a line down the whole game area.
        let close = lead < Self.nightClose, edge = close ? 3.0 : 2.0
        out.append(GameShape(close ? .hazard : .nightEdge, x: night - edge, y: 0, w: edge, h: GameWorld.height))

        // The bird shrinks less than the hills, so it stays easy to see.
        let size = max(z, 0.6)
        let w = (holding ? Self.diveW : Self.birdW) * size, h = (holding ? Self.diveH : Self.birdH) * size
        let bx = Self.birdScreenX - w / 2, by = y * z
        if boosted > 0 {
            for i in 0..<3 {
                let d = Double(i + 1) * 6
                out.append(GameShape(.pickup, x: bx - d - 1, y: by + 2 + Double(i % 2) * 2, w: 3, h: 3))
            }
        }
        if bumped > 0 {
            out.append(GameShape(.hazard, x: bx - 4, y: by, w: 3, h: 3))
            out.append(GameShape(.hazard, x: bx + w + 1, y: by, w: 3, h: 3))
        }
        if by + 2 >= GameWorld.height {
            // Above the top even pulled all the way back: a small marker just under the top edge, under the bird.
            out.append(GameShape(.player, x: Self.birdScreenX - 3, y: GameWorld.height - 6, w: 6, h: 3))
        } else {
            out.append(GameShape(.player, x: bx, y: by, w: w, h: h))
            out.append(GameShape(.hazard, x: bx + w - 1, y: by + h - 5 * size, w: 4 * size, h: 3 * size))   // the beak
        }
        return out.compactMap(Self.clipped)
    }

    /// `s` cut to the game area, or nil if nothing of it is left.
    private static func clipped(_ s: GameShape) -> GameShape? {
        let x0 = max(s.x, 0), x1 = min(s.x + s.w, GameWorld.width)
        let y0 = max(s.y, 0), y1 = min(s.y + s.h, GameWorld.height)
        guard x1 - x0 > 0.01, y1 - y0 > 0.01 else { return nil }
        return GameShape(s.kind, x: x0, y: y0, w: x1 - x0, h: y1 - y0)
    }
}
