import Foundation

/// Plays any of the arcade games by itself, for the demo recording and the site's game clips
/// (`ContextWindow --demo --demo-still <game> --autopilot 1`). Call before each step; it presses and lets go
/// of Space as a steady player would. Each game's autopilot is deterministic and reads the game's own state.
public enum Autopilot {
    /// Starts the game if it hasn't started, then presses or lets go of Space when the game's autopilot says so.
    /// A game that has ended is left as it is.
    public static func drive(_ game: inout any MiniGame) {
        switch game {
        case var g as Runner: RunnerAutopilot.drive(&g); game = g
        case var g as Stacker: StackerAutopilot.drive(&g); game = g
        case var g as Flap: FlapAutopilot.drive(&g); game = g
        case var g as Cave: CaveAutopilot.drive(&g); game = g
        case var g as Orbit: OrbitAutopilot.drive(&g); game = g
        case var g as Meter: MeterAutopilot.drive(&g); game = g
        case var g as Flip: FlipAutopilot.drive(&g); game = g
        default: break
        }
    }
}

/// Drops the block as it lines up with the tower, aiming a little off now and then so the tower
/// narrows the way it does for a person.
public enum StackerAutopilot {
    /// How far off the top layer each drop aims, in turn (px). A drop within `perfectTolerance` keeps the width.
    static let aims: [Double] = [0, 4, 0, -3, 0, 0, 5, 0, -4, 0]
    /// The drop happens on the first step the slider is within this distance of its aim.
    static let reach = 2.0

    public static func shouldDrop(_ game: Stacker) -> Bool {
        let top = game.tower[game.tower.count - 1]
        let aim = top.x + aims[(game.tower.count - 1) % aims.count]
        return abs(game.slider.x - aim) <= reach
    }

    public static func drive(_ game: inout Stacker) {
        guard !game.isOver else { return }
        if !game.isStarted || shouldDrop(game) { game.press() }
    }
}

/// Flaps whenever the bird sinks to just above the bottom of the next gap.
public enum FlapAutopilot {
    /// Height above the gap's bottom edge at which the bird flaps. A flap rises 260² / (2 × 900) ≈ 38 px,
    /// so the bird stays inside the 72 px gap.
    static let floor = 8.0

    /// The pipe the bird has to get through next: the first one not yet behind it.
    static func nextPipe(_ game: Flap) -> Flap.Pipe? {
        game.pipes.first { $0.x + Flap.pipeWidth >= Flap.birdX }
    }

    public static func shouldFlap(_ game: Flap) -> Bool {
        guard game.vy <= 0 else { return false }
        let target = nextPipe(game).map { $0.gapY - Flap.gap / 2 } ?? (GameWorld.height / 2 - Flap.gap / 2)
        return game.y <= target + floor
    }

    public static func drive(_ game: inout Flap) {
        guard !game.isOver else { return }
        if !game.isStarted || shouldFlap(game) { game.press() }
    }
}

/// Holds Space while the ship is below the middle of the tunnel a little ahead, allowing for its speed.
public enum CaveAutopilot {
    /// How far ahead of the ship to read the tunnel's middle (px), and how much the vertical speed counts
    /// (s): holding starts before the ship falls under the middle, so it doesn't swing past it.
    static let lookAhead = 24.0, damping = 0.12

    public static func shouldHold(_ game: Cave) -> Bool {
        let x = Cave.playerX + Cave.playerSize / 2 + lookAhead
        let column = game.columns.first { $0.x + Cave.columnWidth > x } ?? game.columns.last
        let middle = column?.center ?? GameWorld.height / 2
        let predicted = game.y + Cave.playerSize / 2 + game.vy * damping
        return predicted < middle
    }

    public static func drive(_ game: inout Cave) {
        guard !game.isOver else { return }
        let hold = shouldHold(game)
        if !game.isStarted || (hold && !game.holding) {
            game.press()
            if !hold { game.release() }
        } else if !hold, game.holding {
            game.release()
        }
    }
}

/// Reverses when an obstacle that will be deadly as the dot gets there is just ahead, and the way back is clearer.
public enum OrbitAutopilot {
    /// How close (radians, beyond touching) a threat ahead has to be before the dot turns around.
    static let margin = 0.25

    /// Angular distance to the nearest obstacle ahead in `direction` that will be deadly when the dot reaches it;
    /// `.infinity` if none.
    static func threat(_ game: Orbit, direction: Double) -> Double {
        var nearest = Double.infinity
        for o in game.obstacles {
            let ahead = Orbit.wrap((o.angle - game.angle) * direction)
            // An obstacle touching the dot right now counts as straight ahead either way.
            let d = Orbit.distance(o.angle, game.angle) < Orbit.hitArc ? 0 : ahead
            let arrive = max(0, d - Orbit.hitArc) / game.speed
            let leave = (d + Orbit.hitArc) / game.speed
            let deadlyWhilePassing = o.age + leave >= Orbit.warning && o.age + arrive < Orbit.lifetime
            if deadlyWhilePassing { nearest = min(nearest, d) }
        }
        return nearest
    }

    public static func shouldReverse(_ game: Orbit) -> Bool {
        let ahead = threat(game, direction: game.direction)
        guard ahead < Orbit.hitArc + margin else { return false }
        return threat(game, direction: -game.direction) > ahead
    }

    public static func drive(_ game: inout Orbit) {
        guard !game.isOver else { return }
        if !game.isStarted || shouldReverse(game) { game.press() }
    }
}

/// Stops the needle as it crosses the middle of the zone.
public enum MeterAutopilot {
    public static func shouldStop(_ game: Meter) -> Bool {
        game.inZone && (game.needle - game.zoneCenter) * game.direction >= 0
    }

    public static func drive(_ game: inout Meter) {
        guard !game.isOver else { return }
        if !game.isStarted || shouldStop(game) { game.press() }
    }
}

/// Flips just in time to clear the next obstacle on the surface the runner is on.
public enum FlipAutopilot {
    /// Extra time (s) on top of what a flip needs to rise clear of the obstacle.
    static let margin = 0.06

    public static func shouldFlip(_ game: Flip) -> Bool {
        guard game.onSurface else { return false }
        let front = Flip.playerX + Flip.playerW
        guard let next = game.obstacles.first(where: { $0.onCeiling == game.upsideDown && $0.x + $0.w > Flip.playerX })
        else { return false }
        // Leaving the surface from rest, the runner is `h` px away after √(2h / g) s.
        let clear = (2 * (next.h + 1) / Flip.gravity).squareRoot() + margin
        return next.x - front <= game.speed * clear
    }

    public static func drive(_ game: inout Flip) {
        guard !game.isOver else { return }
        if !game.isStarted || shouldFlip(game) { game.press() }
    }
}
