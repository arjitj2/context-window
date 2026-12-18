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
        case var g as RailwayRunners: RailwayRunnersAutopilot.drive(&g); game = g
        case var g as JaywalkAvenue: JaywalkAvenueAutopilot.drive(&g); game = g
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

/// Moves off a track when a train on it is getting close, to the track whose next train is furthest off,
/// jumps hurdles so they pass under the middle of the jump, and rolls under gates. It takes every roof run:
/// lines up with the ramp, then steps across or jumps from roof to roof until the run ends.
public enum RailwayRunnersAutopilot {
    /// Change tracks when the train ahead is this close (s), and treat a track as safe to cross when its
    /// train is at least `crossTime` s away.
    static let react = 0.75, crossTime = 0.3
    /// How far into a jump (s) the hurdle should be right under the player: a jump lasts 0.5 s.
    static let aimTime = 0.25
    /// Roll when a gate is this close (s); a roll lasts 0.55 s.
    static let rollLead = 0.15

    /// How far off (depth) the next train on `lane` is: 0 if one is alongside the player now, infinity if none.
    static func trainAhead(_ game: RailwayRunners, lane: Int) -> Double {
        game.obstacles.filter { $0.kind == .train && $0.lane == lane && $0.z + $0.depth > -4 }
            .map { max(0, $0.z - RailwayRunners.playerDepth) }.min() ?? .infinity
    }

    /// The direction to move now (-1 left, +1 right), or nil to stay.
    public static func steer(_ game: RailwayRunners) -> Int? {
        let here = trainAhead(game, lane: game.lane)
        guard here < game.speed * react else { return nil }
        var best: (lane: Int, ahead: Double)?
        for lane in 0..<RailwayRunners.lanes where lane != game.lane {
            // Two tracks over means crossing the middle one, which has to be clear for a moment.
            if abs(lane - game.lane) == 2, trainAhead(game, lane: 1) < game.speed * crossTime { continue }
            let ahead = trainAhead(game, lane: lane)
            if ahead > here, ahead > best?.ahead ?? -1 { best = (lane, ahead) }
        }
        return best.map { $0.lane > game.lane ? 1 : -1 }
    }

    /// The next obstacle of `kind` the player is heading into: on their track, or one they're crossing.
    private static func inTheWay(_ game: RailwayRunners, _ kind: RailwayRunners.Kind) -> [RailwayRunners.Obstacle] {
        game.obstacles.filter { o in
            o.kind == kind && o.z + o.depth > 0
                && (o.lane == game.lane || abs(game.x - RailwayRunners.laneX(o.lane)) < (game.width + o.width) / 2)
        }
    }

    public static func shouldJump(_ game: RailwayRunners) -> Bool {
        guard game.isOnSurface else { return false }
        return inTheWay(game, .hurdle).contains { o in
            let middle = o.z - RailwayRunners.playerDepth + (o.depth + RailwayRunners.playerDepth) / 2
            return middle <= game.speed * aimTime
        }
    }

    public static func shouldRoll(_ game: RailwayRunners) -> Bool {
        guard !game.isRolling else { return false }
        return inTheWay(game, .gate).contains { $0.z - RailwayRunners.playerDepth <= game.speed * rollLead }
    }

    /// Head for a ramp once its foot is this close (s).
    static let rampLead = 1.2
    /// On a roof, jump this long (s) before its end when the next train is in the same lane.
    static let roofJumpLead = 0.06

    /// The ramp of a roof run that's under the player or coming up, when no other train stands in the way: on the
    /// lanes between the player and the ramp, before the ramp's foot.
    static func rampAhead(_ game: RailwayRunners) -> RailwayRunners.Obstacle? {
        guard let ramp = game.obstacles.first(where: {
            $0.ramp && $0.z > 0
                && $0.z - RailwayRunners.rampLength - RailwayRunners.playerDepth < game.speed * rampLead
        }) else { return nil }
        let foot = ramp.z - RailwayRunners.rampLength
        let lanes = min(game.lane, ramp.lane)...max(game.lane, ramp.lane)
        let blocked = game.obstacles.contains {
            $0.kind == .train && $0.chain == 0 && lanes.contains($0.lane) && $0.z < foot && $0.z + $0.depth > -4
        }
        return blocked ? nil : ramp
    }

    /// Up at roof height (above any jump from the track): ride the roof run. Returns false on the ground.
    static func rideRoofs(_ game: inout RailwayRunners) -> Bool {
        guard game.y >= RailwayRunners.trainH - RailwayRunners.step - 1 else { return false }
        guard game.isOnSurface else { return true }   // jumping a gap: wait to land
        let mid = RailwayRunners.playerDepth / 2
        let trains = game.obstacles.filter { $0.chain > 0 }.sorted { $0.z < $1.z }
        guard let here = trains.first(where: { $0.lane == game.lane && $0.z <= mid && mid <= $0.z + $0.depth })
        else { return true }
        let next = trains.first { $0.chain == here.chain && $0.z > here.z }
        if let next, next.lane != here.lane, next.z <= mid {
            game.arrow(next.lane > game.lane ? .right : .left)
        } else if let next, next.lane == here.lane, here.z + here.depth - mid < game.speed * roofJumpLead {
            game.press()
        }
        return true
    }

    public static func drive(_ game: inout RailwayRunners) {
        guard !game.isOver else { return }
        guard game.isStarted else { return game.press() }
        if rideRoofs(&game) { return }
        if let ramp = rampAhead(game) {
            // Line up with the ramp one lane at a time, while the lane moved into has no train close by.
            if ramp.lane != game.lane {
                let toward = ramp.lane > game.lane ? 1 : -1
                if trainAhead(game, lane: game.lane + toward) > game.speed * crossTime {
                    game.arrow(toward > 0 ? .right : .left)
                } else if let direction = steer(game) {
                    game.arrow(direction > 0 ? .right : .left)
                }
            }
        } else if let direction = steer(game) {
            game.arrow(direction > 0 ? .right : .left)
        }
        if shouldRoll(game) {
            game.arrow(.down)
        } else if shouldJump(game) {
            game.press()
        }
    }
}

/// Looks a few hops ahead on copies of the game, which predict every car, log and train exactly, and takes the
/// first move of the best plan: the one that gets furthest, soonest, and ends somewhere it can stand for a moment.
/// It prefers hopping forward, then up or down, then waiting, then hopping back.
public enum JaywalkAvenueAutopilot {
    enum Move: Equatable {
        case hop(ArrowKey), wait
    }

    static let moves: [Move] = [.hop(.right), .hop(.up), .hop(.down), .wait, .hop(.left)]
    /// Moves planned ahead, how long a wait lasts (s), and how long the end of a plan has to be safe to stand on (s).
    static let depth = 3, waitTime = 0.1, settleTime = 0.25
    static let dt = 1.0 / 60

    /// `game` after `move`, or nil if the hop is refused or the run ends during it.
    static func after(_ game: JaywalkAvenue, _ move: Move) -> JaywalkAvenue? {
        var g = game
        switch move {
        case .hop(let key):
            g.arrow(key)
            guard g.hop != nil else { return nil }
            while g.hop != nil, !g.isOver { g.step(dt: dt) }
        case .wait:
            for _ in 0..<Int((waitTime / dt).rounded()) where !g.isOver { g.step(dt: dt) }
        }
        return g.isOver ? nil : g
    }

    /// How good a plan's end is: how far it got, less what it risks by standing there.
    static func standing(_ game: JaywalkAvenue) -> Double {
        var value = Double(game.column) * 10
        var g = game
        for _ in 0..<Int((settleTime / dt).rounded()) where !g.isOver { g.step(dt: dt) }
        if g.isOver { value -= 200 }
        let col = game.columns.indices.contains(game.column) ? game.columns[game.column] : nil
        if let col, col.isWarning(at: game.time) { value -= 15 }
        if col?.terrain == .river {
            let center = game.py + JaywalkAvenue.cell / 2
            let room = col!.speed > 0 ? GameWorld.height - center : center
            if room < 40 { value -= (40 - room) / 2 }
        }
        let behind = game.px + JaywalkAvenue.cell / 2 - game.scroll
        if behind < 50 { value -= (50 - behind) }
        value -= 8 * Double(rowsToWayOn(game))
        return value
    }

    /// How many rows up or down the player has to go before the next column lets them on, and lets them on
    /// to an open cell after it (trees can make dead ends two columns deep). `rows` if there's no way on.
    static func rowsToWayOn(_ game: JaywalkAvenue) -> Int {
        let c = game.column, rows = JaywalkAvenue.rows
        let row = min(max(Int((game.py / JaywalkAvenue.cell).rounded()), 0), rows - 1)
        /// The rows of column `c` reachable along it from `r` (all of them off grass).
        func run(_ c: Int, from r: Int) -> ClosedRange<Int> {
            guard game.terrain(c) == .grass else { return 0...(rows - 1) }
            var lo = r, hi = r
            while lo > 0, !game.isBlocked(column: c, row: lo - 1) { lo -= 1 }
            while hi < rows - 1, !game.isBlocked(column: c, row: hi + 1) { hi += 1 }
            return lo...hi
        }
        let here = run(c, from: row)
        var best = rows
        for r in here where !game.isBlocked(column: c + 1, row: r) {
            guard run(c + 1, from: r).contains(where: { !game.isBlocked(column: c + 2, row: $0) }) else { continue }
            best = min(best, abs(r - row))
        }
        return best
    }

    /// The best value reachable from `game` in `depth` more moves. Being further along earlier counts a little.
    static func value(_ game: JaywalkAvenue, depth: Int) -> Double {
        guard depth > 0 else { return standing(game) }
        var best = -Double.infinity
        for move in moves {
            if let next = after(game, move) { best = max(best, value(next, depth: depth - 1)) }
        }
        // No move survives: doomed, but later is better than sooner.
        if best == -.infinity { best = Double(game.column) * 10 - 1000 }
        return best + Double(game.column)
    }

    /// Right after landing, it waits a beat unless waiting costs more than `beatCost`, so it hops at a steady
    /// person's pace rather than as fast as the keys allow.
    static let beat = 0.22, beatCost = 12.0

    /// The move to make now, or nil to wait.
    public static func choose(_ game: JaywalkAvenue) -> ArrowKey? {
        var best: (move: Move, value: Double)?
        var waiting = -Double.infinity
        for move in moves {
            guard let next = after(game, move) else { continue }
            let v = value(next, depth: depth - 1)
            if move == .wait { waiting = v }
            if v > best?.value ?? -.infinity { best = (move, v) }
        }
        guard let best, case .hop(let key) = best.move else { return nil }
        if game.standingFor < beat, waiting >= best.value - beatCost { return nil }
        return key
    }

    public static func drive(_ game: inout JaywalkAvenue) {
        guard !game.isOver else { return }
        guard game.isStarted else { return game.press() }
        guard game.hop == nil, let key = choose(game) else { return }
        game.arrow(key)
    }
}
