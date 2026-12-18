import Foundation
@testable import ContextWindowGames

/// A simulated person playing Little Feathers. It sees only what's on screen (the hills up to the right edge of
/// the game area, the bird, or the marker when the bird is above the top) and decides from that, and its hand is
/// late: every press and release lands `reaction` s after it decides, give or take `jitter` s. It looks ahead by
/// `anticipation` s of travel to make up for some of that delay, and misjudges where the hill turns by up to
/// `misjudge` px (a new guess every half second).
struct LittleFeathersPlayer {
    var reaction: Double
    var jitter: Double
    var anticipation: Double
    var misjudge: Double
    /// Whether it dives in the air to come down on a downslope. A novice hasn't learned that yet: it only dives on
    /// the hills, and lets the bird glide wherever it's thrown.
    var divesInAir = true

    static let novice = LittleFeathersPlayer(reaction: 0.3, jitter: 0.1, anticipation: 0.15, misjudge: 25, divesInAir: false)
    static let decent = LittleFeathersPlayer(reaction: 0.2, jitter: 0.06, anticipation: 0.2, misjudge: 10)

    /// Plays one run on `seed` (the player's own randomness is seeded from it too): how long it lasted (s) and
    /// its score.
    func play(seed: UInt64, limit: Double = 300) -> (seconds: Double, score: Int) {
        var game = LittleFeathers(seed: seed)
        var rng = SplitMix64(seed: seed &* 7919 &+ 17)
        game.press()   // starts the run
        let dt = 1.0 / 60
        var t = 0.0
        var wanted = false
        var pending: [(at: Double, hold: Bool)] = []
        var guess = 0.0, guessAge = 1.0
        while !game.isOver, t < limit {
            guessAge += dt
            if guessAge > 0.5 {
                guess = Double.random(in: -misjudge...misjudge, using: &rng)
                guessAge = 0
            }
            let decision = decide(game, guess: guess)
            if decision != wanted {
                wanted = decision
                let at = t + reaction + Double.random(in: -jitter...jitter, using: &rng)
                pending.append((max(at, (pending.last?.at ?? 0) + 0.02), decision))
            }
            while let next = pending.first, next.at <= t {
                pending.removeFirst()
                if next.hold, !game.holding { game.press() } else if !next.hold, game.holding { game.release() }
            }
            game.step(dt: dt)
            t += dt
        }
        return (t, game.score)
    }

    /// What a person watching the screen wants right now: dive down slopes and let go on the way up; in the air,
    /// dive while over a downslope and glide over a valley or an upslope.
    func decide(_ g: LittleFeathers, guess: Double) -> Bool {
        let visibleRight = g.x + GameWorld.width - LittleFeathers.birdScreenX
        func slope(_ x: Double) -> Double { g.slope(at: min(x + guess, visibleRight)) }
        if g.onGround { return slope(g.x + g.speed * anticipation) < 0 }
        // Above the top only the marker shows: glide until the bird is back in sight.
        if !divesInAir || g.y >= GameWorld.height { return false }
        return slope(g.x + g.vx * anticipation) < -0.1
    }
}
