@testable import ContextWindowGames

/// A stand-in for a person playing Scribble Hop, to check the game's difficulty. It knows only what's drawn: the
/// platforms, bugs and holes in view and the player, all as they were `reaction` s ago, and doesn't
/// know the seed. Every `reaction` s it picks a platform to come down on, aiming somewhere on it, not quite its
/// middle; in between it holds the arrow toward it, or lets go to glide in, judging from what it saw. Every press and
/// release lands late by a random part of `jitter`, so it overshoots now and then. It shoots at a bug it sees overhead.
struct ScribbleHopHumanPlayer {
    struct Skill {
        /// Seconds between something happening on screen and acting on it.
        var reaction: Double
        /// Up to this many seconds more before a press or a release takes effect.
        var jitter: Double
        /// It aims up to this far from the middle of the platform it picks, but never past a third of its width.
        var aimError: Double
        /// How far it thinks it can get sideways in the air, as a share of the most it really can.
        var confidence: Double
        /// The chance a look picks some other platform in reach, not the one it should.
        var distraction: Double
        /// How much it would rather go for a platform near it sideways than a higher one: height given up per unit
        /// of sideways distance.
        var caution: Double
        /// How much of what happened while it wasn't seeing yet it allows for (0...1): the arrows it was holding
        /// meanwhile, and a moving platform's slide.
        var anticipation: Double

        /// The chance it notices, on each look, that a bug, a hole or a burning fuse spoils the way it means to go.
        var wariness: Double

        static let novice = Skill(reaction: 0.3, jitter: 0.12, aimError: 12, confidence: 1.1, distraction: 0.2,
                                  caution: 1, anticipation: 0.5, wariness: 0.7)
        static let decent = Skill(reaction: 0.2, jitter: 0.06, aimError: 6, confidence: 0.9, distraction: 0.05,
                                  caution: 0.3, anticipation: 0.8, wariness: 0.9)
        /// Someone who's played a lot of games like it.
        static let skilled = Skill(reaction: 0.16, jitter: 0.03, aimError: 4, confidence: 0.9, distraction: 0.01,
                                   caution: 0.2, anticipation: 0.95, wariness: 0.97)
    }

    /// What it sees in one frame: the drawn platforms (screen coordinates) and the player.
    struct Sight {
        var platforms: [(x: Double, top: Double, w: Double, spring: Double?, left: Double)]
        /// The bugs and holes: center, bottom, half width and height.
        var bugs: [(x: Double, y: Double)], holes: [ScribbleHop.Hole]
        var x, y, vx, vy: Double
        /// How far the view has scrolled, as the ruled lines show it.
        var scroll: Double
    }

    let skill: Skill
    private var rng: SplitMix64
    private var seen: [Sight] = []
    /// The arrow it held in each of those frames: it knows what its own fingers did.
    private var pressed: [Int] = []
    private var time = 0.0, nextLook = 0.0
    /// The platform it's going for, by the height of its top in the world (it scrolls on screen), and where on it
    /// (nil: the spring).
    private(set) var target: (top: Double, offset: Double?)?
    /// The arrow held (-1, 0, +1), and the one it means to hold from `changeAt`.
    private var holding = 0, wanted = 0
    private var changeAt = 0.0

    init(skill: Skill, seed: UInt64) {
        self.skill = skill
        rng = SplitMix64(seed: seed &* 7919 &+ 17)
    }

    /// What's drawn in the view: whole platforms (a fuse with the seconds it has left, as its burning ends show), bugs
    /// and holes. It never takes a cracked platform for a whole one.
    static func sight(of g: ScribbleHop) -> Sight {
        let bottom = g.cameraY, inView = bottom...(bottom + ScribbleHop.viewHeight)
        let platforms = g.platforms.filter { $0.kind != .breaking && $0.broken == nil && inView.contains($0.y) }.map { p in
            (x: p.x, top: p.y - bottom, w: p.w, spring: p.spring.map { p.x + $0 },
             left: p.wear == .fuse ? ScribbleHop.burnTime(at: p.y) - (p.burned ?? 0) : .infinity)
        }
        let bugs = g.bugs.filter { $0.squashed == nil && inView.contains($0.y) }.map { (x: $0.x, y: $0.y - bottom) }
        let holes = g.holes.filter { inView.contains($0.y) }.map { ScribbleHop.Hole(x: $0.x, y: $0.y - bottom) }
        return Sight(platforms: platforms, bugs: bugs, holes: holes, x: g.x, y: g.y - bottom, vx: g.vx, vy: g.vy, scroll: bottom)
    }

    /// Whether the way to `aim`, `t` s off, looks clear of bugs (going on as they were between `before` and `now`)
    /// and holes.
    private func looksClear(_ now: Sight, before: Sight, from: (x: Double, y: Double, vy: Double), to aim: Double, in t: Double) -> Bool {
        let bugs = now.bugs.map { b -> (x: Double, y: Double, v: Double) in
            let was = before.bugs.first { abs($0.y + before.scroll - b.y - now.scroll) < 0.5 }
            let v = was.map { (b.x - $0.x) / 0.1 } ?? 0
            return (b.x + v * skill.reaction * skill.anticipation, b.y, v)
        }
        let way = ScribbleHop.shortest(aim - from.x)
        var time = 0.0
        while time < t {
            time += 0.04
            let x = from.x + (way > 0 ? 1 : -1) * min(abs(way), ScribbleHop.topSpeed * time)
            let vy = from.vy - ScribbleHop.gravity * time
            let y = from.y + from.vy * time - ScribbleHop.gravity * time * time / 2
            for b in bugs where ScribbleHop.touches(bugX: b.x + b.v * time, bugY: b.y, x: x, y: y) {
                return vy < 0 && y > b.y + ScribbleHop.bugH / 2
            }
            if now.holes.contains(where: { ScribbleHop.touches(hole: $0, x: x, y: y) }) { return false }
        }
        return true
    }

    /// Call before each step of `dt`.
    mutating func play(_ g: inout ScribbleHop, dt: Double) {
        time += dt
        guard !g.isOver else { return }
        guard g.isStarted else { return g.press() }
        seen.append(Self.sight(of: g))
        pressed.append(holding)
        let lag = Int((skill.reaction / dt).rounded())
        if seen.count > lag + 8 {
            seen.removeFirst(seen.count - lag - 8)
            pressed.removeFirst(pressed.count - lag - 8)
        }
        guard seen.count > lag + 6 else { return }
        var now = seen[seen.count - 1 - lag]
        let before = seen[seen.count - 1 - lag - 6]
        // Where its own presses since then have taken the player sideways, as well as it can tell.
        var x = now.x, vx = now.vx
        for p in pressed.suffix(lag) {
            let target = Double(p) * ScribbleHop.topSpeed, rate = p == 0 ? ScribbleHop.easeOff : ScribbleHop.steerAcceleration
            vx = abs(target - vx) <= rate * dt ? target : vx + (target > vx ? rate : -rate) * dt
            x += vx * dt
        }
        now.x = ScribbleHop.wrap(now.x + (x - now.x) * skill.anticipation)
        now.vx += (vx - now.vx) * skill.anticipation

        if time >= nextLook {
            pick(now, before: before)
            // Overhead when last seen, about: by the time it presses, the bug may have moved on.
            if now.bugs.contains(where: { $0.y > now.y + ScribbleHop.playerH && ScribbleHop.distance($0.x, now.x) < ScribbleHop.bugW }),
               Double.random(in: 0..<1, using: &rng) < skill.wariness { g.press() }
            nextLook = time + skill.reaction
        }
        let want = steer(now, before: before, dt: 6 * dt)
        if want != wanted {
            wanted = want
            changeAt = time + Double.random(in: 0...skill.jitter, using: &rng)
        }
        if holding != wanted, time >= changeAt { set(&g, wanted) }
    }

    /// Where the player is heading, as seen: (x, feet, vertical speed). About to come down on a platform, it counts
    /// on the bounce.
    private func heading(_ now: Sight) -> (x: Double, y: Double, vy: Double) {
        let x = now.x
        if now.vy < 0, let under = now.platforms.filter({
            $0.top <= now.y && ScribbleHop.distance(now.x, $0.x) < ($0.w + ScribbleHop.playerW) / 2
        }).max(by: { $0.top < $1.top }), now.y - under.top < -now.vy * skill.reaction {
            let spring = under.spring.map {
                ScribbleHop.distance(now.x, $0) < (ScribbleHop.springW + ScribbleHop.playerW) / 2
            } ?? false
            return (x, under.top, spring ? ScribbleHop.springVelocity : ScribbleHop.bounceVelocity)
        }
        return (x, now.y, now.vy)
    }

    /// Picks the platform to go for: a spring if it thinks it can make it, otherwise the highest it thinks it can,
    /// now and then another one. It keeps the one it has while that's still the one it would pick.
    private mutating func pick(_ now: Sight, before: Sight) {
        let G = ScribbleHop.gravity
        let (x, y, vy) = heading(now)
        let peak = vy > 0 ? y + vy * vy / (2 * G) : y
        let wary = Double.random(in: 0..<1, using: &rng) < skill.wariness
        var options: [(top: Double, w: Double, value: Double, spring: Bool)] = []
        for p in now.platforms where p.top <= peak - 2 && p.top > 0 {
            let d = vy * vy + 2 * G * (y - p.top)
            guard d >= 0 else { continue }
            let t = max(0, (vy + d.squareRoot()) / G - skill.reaction)
            if wary, p.left < t + skill.reaction || !looksClear(now, before: before, from: (x, y, vy), to: p.x, in: t + skill.reaction) { continue }
            let reach = skill.confidence * ScribbleHop.sideways(in: t) + 10
            let apart = max(0, ScribbleHop.distance(x, p.x) - p.w / 2)
            if apart <= reach { options.append((p.top + now.scroll, p.w, p.top - skill.caution * apart, false)) }
            if let s = p.spring, ScribbleHop.distance(x, s) <= reach {
                options.append((p.top + now.scroll, p.w, p.top + 1000 - skill.caution * ScribbleHop.distance(x, s), true))
            }
        }
        guard var choice = options.max(by: { $0.value < $1.value }) else { target = nil; return }
        // Between two ways up it sticks with the one it's on its way to, unless the other gets it a good deal higher.
        if let t = target, now.vy < 0 || vy < ScribbleHop.bounceVelocity * 0.8,
           let same = options.first(where: { abs($0.top - t.top) < 0.5 && $0.spring == (t.offset == nil) }),
           choice.value < same.value + 25 { choice = same }
        if Double.random(in: 0..<1, using: &rng) < skill.distraction {
            choice = options[Int.random(in: 0..<options.count, using: &rng)]
        }
        // Nothing higher than where it bounced from looks in reach: head under the nearest one above anyway, as on
        // the floor at the start.
        let from = peak - ScribbleHop.bounceHeight
        if choice.top - now.scroll < from + 2,
           let next = now.platforms.filter({ $0.top > from + 2 && $0.top <= peak - 2 && (!wary || $0.left > 0.6
               && looksClear(now, before: before, from: (x, y, vy), to: $0.x, in: 0.8)) })
            .min(by: { ScribbleHop.distance(x, $0.x) < ScribbleHop.distance(x, $1.x) }) {
            choice = (next.top + now.scroll, next.w, next.top, false)
        }
        if let t = target, abs(choice.top - t.top) < 0.5, (t.offset == nil) == choice.spring { return }
        let off = min(skill.aimError, choice.w / 3)
        target = (choice.top, choice.spring ? nil : Double.random(in: -off...off, using: &rng))
    }

    /// The arrow to hold, from what it saw.
    private func steer(_ now: Sight, before: Sight, dt: Double) -> Int {
        guard let target, let p = now.platforms.first(where: { abs($0.top + now.scroll - target.top) < 0.5 })
        else { return 0 }
        let moved = before.platforms.first { abs($0.top + before.scroll - target.top) < 0.5 }.map { p.x - $0.x } ?? 0
        let lead = moved / dt * skill.reaction * skill.anticipation
        let aim = (target.offset.map { p.x + $0 } ?? p.spring ?? p.x) + lead
        let x = now.x
        let delta = ScribbleHop.shortest(aim - x)
        if abs(delta) < 3 { return 0 }
        if now.vx * delta > 0, now.vx * now.vx / (2 * ScribbleHop.easeOff) >= abs(delta) { return 0 }
        return delta > 0 ? 1 : -1
    }

    private mutating func set(_ g: inout ScribbleHop, _ direction: Int) {
        holding = direction
        if direction < 0 { g.arrow(.left) } else { g.arrowReleased(.left) }
        if direction > 0 { g.arrow(.right) } else { g.arrowReleased(.right) }
    }
}

/// How long (s) a run lasts with `player` before each step, up to `limit`, and its score.
func playRun(seed: UInt64, limit: Double, _ player: (inout ScribbleHop, Double) -> Void) -> (seconds: Double, score: Int) {
    var g = ScribbleHop(seed: seed)
    let dt = 1.0 / 60
    var t = 0.0
    while t < limit, !g.isOver {
        player(&g, dt)
        g.step(dt: dt)
        t += dt
    }
    return (t, g.score)
}
