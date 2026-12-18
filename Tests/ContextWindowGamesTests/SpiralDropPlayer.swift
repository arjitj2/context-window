@testable import ContextWindowGames

/// A stand-in for a person playing Spiral Drop, to check the game's difficulty. It knows only what's on screen,
/// sees it `reaction` seconds late, and knows which arrow it's holding (so it can tell roughly how far the tower
/// has turned since). It turns toward the nearest gap and, when it sees the ball would come down on orange if it
/// kept turning, lets go and waits for the next bounce. Its key presses land up to `2 × jitter` late (it lets go a
/// little early to make up for that), it sometimes holds a key too long, and it misjudges the bounce's timing and
/// how far it has turned by a few percent.
struct SimulatedPlayer {
    struct Skill {
        var reaction: Double
        var jitter: Double
        var overshootChance: Double
        /// How wrong its sense of how far it has turned, and of when the ball lands, can be (fraction).
        var misjudge: Double

        static let novice = Skill(reaction: 0.3, jitter: 0.06, overshootChance: 0.3, misjudge: 0.3)
        static let decent = Skill(reaction: 0.2, jitter: 0.04, overshootChance: 0.1, misjudge: 0.12)
    }

    let skill: Skill
    private var rng: SplitMix64
    /// What was on screen, one per step, oldest first: the first is what it's reacting to now.
    private var seen: [SpiralDrop] = []
    /// Changes to the arrow it holds (-1 ←, 0 none, +1 →), as they'll happen.
    private var pending: [(at: Double, turn: Int)] = []
    private var intended = 0
    private var held = 0
    private var time = 0.0

    init(_ skill: Skill, seed: UInt64) {
        self.skill = skill
        rng = SplitMix64(seed: seed &* 7919 &+ 17)
    }

    private mutating func random(_ range: ClosedRange<Double>) -> Double { Double.random(in: range, using: &rng) }

    /// Plays one step: looks, decides, and presses or lets go of arrows.
    mutating func act(_ game: inout SpiralDrop, dt: Double) {
        time += dt
        if !game.isStarted {
            if time > 0.5 { game.press() }
            return
        }
        seen.append(game)
        let delay = max(Int((skill.reaction / dt).rounded()), 1)
        if seen.count > delay + 1 { seen.removeFirst(seen.count - delay - 1) }

        while let change = pending.first, change.at <= time {
            pending.removeFirst()
            if change.turn != held {
                if held > 0 { game.arrowReleased(.right) } else if held < 0 { game.arrowReleased(.left) }
                if change.turn > 0 { game.arrow(.right) } else if change.turn < 0 { game.arrow(.left) }
                held = change.turn
            }
        }

        let want = decide(now: game)
        guard want != intended else { return }
        intended = want
        var at = time + random(0...(2 * skill.jitter))
        if want == 0, random(0...1) < skill.overshootChance { at += random(0.06...0.15) }
        pending.append((max(at, pending.last?.at ?? 0), want))
    }

    private mutating func decide(now game: SpiralDrop) -> Int {
        let view = seen[0]
        let cells = view.levels[view.next].cells
        func cell(_ s: Int) -> SpiralDrop.Cell { cells[SpiralDrop.index(s)] }
        // Where the tower is now, by what it saw plus how far it thinks its own turning has taken it since.
        let turned = SpiralDrop.signed(game.rotation - view.rotation)
        let here = SpiralDrop.wrap(view.rotation + turned * (1 + random(-skill.misjudge...skill.misjudge)))
        // When the ball lands next, from where it saw it.
        let bounce = SpiralDropAutopilot.timeToLand(y: 0, vy: SpiralDrop.bounceVelocity, surface: 0)
        var land = SpiralDropAutopilot.timeToLand(y: view.y, vy: view.vy, surface: SpiralDrop.levelY(view.next)) - skill.reaction
        while land < 0 { land += bounce }
        land *= 1 + random(-skill.misjudge...skill.misjudge)

        // The gap nearest the ball, by the middle of its run of cells.
        var bestGap: (middle: Double, half: Double)?
        for run in SpiralDrop.runs(cells) where run.cell == .gap {
            let middle = SpiralDrop.angle(ofSlot: run.start) - SpiralDrop.slotAngle / 2 + Double(run.count) * SpiralDrop.slotAngle / 2
            if bestGap == nil || abs(SpiralDrop.signed(middle - here)) < abs(SpiralDrop.signed(bestGap!.middle - here)) {
                bestGap = (middle, Double(run.count) * SpiralDrop.slotAngle / 2)
            }
        }
        guard let gap = bestGap else { return 0 }
        let toGap = SpiralDrop.signed(gap.middle - here)
        // Let go a little early, as letting go lands late.
        let lead = SpiralDrop.turnSpeed * skill.jitter
        if abs(toGap) < min(gap.half - SpiralDrop.slotAngle * 1.5, lead + SpiralDrop.slotAngle) || abs(toGap) < lead {
            return 0
        }
        // → turns the angle under the ball down.
        let turn = toGap > 0 ? -1 : 1
        // Where the ball would come down if it kept turning (it would stop at the gap).
        let travel = min(SpiralDrop.turnSpeed * land, abs(toGap))
        let landing = here + (toGap > 0 ? travel : -travel)
        if cell(SpiralDrop.slot(at: landing)) == .hazard, cell(SpiralDrop.slot(at: here)) != .hazard {
            return 0
        }
        return turn
    }
}

/// How a run went: levels passed, and seconds played.
struct PlayedRun {
    var levels: Int
    var seconds: Double
}

/// Plays Spiral Drop from `seed` until the run ends (or `limit` seconds), with `act` pressing the keys each step.
func playSpiralDrop(seed: UInt64, limit: Double = 120, act: (inout SpiralDrop, Double) -> Void) -> PlayedRun {
    var game = SpiralDrop(seed: seed)
    let dt = 1.0 / 60
    var t = 0.0
    while t < limit, !game.isOver {
        act(&game, dt)
        game.step(dt: dt)
        if game.isStarted { t += dt }
    }
    return PlayedRun(levels: game.score, seconds: t)
}
