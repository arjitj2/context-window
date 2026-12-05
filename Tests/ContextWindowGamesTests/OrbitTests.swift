import Testing
@testable import ContextWindowGames

private func advance(_ g: inout Orbit, seconds: Double) {
    var t = 0.0
    while t < seconds, !g.isOver { g.step(dt: 1.0 / 60); t += 1.0 / 60 }
}

@Test func orbitFrozenUntilFirstPress() {
    var g = Orbit(seed: 4)
    let a = g.angle
    g.step(dt: 1)
    #expect(!g.isStarted)
    #expect(g.angle == a)
    #expect(g.obstacles.isEmpty)
}

@Test func orbitFirstPressStartsThenPressReverses() {
    var g = Orbit(seed: 4)
    g.press()
    #expect(g.isStarted)
    #expect(g.direction == 1)
    let a = g.angle
    g.step(dt: 1.0 / 60)
    #expect(g.angle > a)
    g.press()
    #expect(g.direction == -1)
    let b = g.angle
    g.step(dt: 1.0 / 60)
    #expect(g.angle < b)
}

@Test func orbitDeadlyObstacleEndsRun() {
    var g = Orbit(seed: 4)
    g.press()
    g.obstacles = [Orbit.Obstacle(angle: g.angle + 0.05, age: Orbit.warning)]
    g.step(dt: 1.0 / 60)
    #expect(g.isOver)
}

@Test func orbitWarningObstacleIsHarmless() {
    var g = Orbit(seed: 4)
    g.press()
    g.obstacles = [Orbit.Obstacle(angle: g.angle, age: 0)]
    g.step(dt: 1.0 / 60)
    #expect(!g.isOver)
}

@Test func orbitPressAfterGameOverRestarts() {
    var g = Orbit(seed: 4)
    g.press()
    g.obstacles = [Orbit.Obstacle(angle: g.angle, age: 1)]
    g.step(dt: 1.0 / 60)
    #expect(g.isOver)
    g.press()
    #expect(!g.isOver)
    #expect(g.isStarted)
    #expect(g.score == 0)
    #expect(g.obstacles.isEmpty)
}

@Test func orbitScoresEachObstacleDodged() {
    var g = Orbit(seed: 4)
    g.press()
    g.obstacles = [Orbit.Obstacle(angle: g.angle + .pi, age: Orbit.lifetime - 0.01),
                   Orbit.Obstacle(angle: g.angle + .pi / 2, age: Orbit.lifetime - 0.01)]
    g.step(dt: 1.0 / 60)
    #expect(!g.isOver)
    #expect(g.score == 2)
}

/// Every obstacle that appears in the first 20 s of seeded runs, with the dot's angle at that moment.
private func spawns(seeds: ClosedRange<UInt64>, pressEvery: Int? = nil) -> [(obstacle: Double, dot: Double, others: [Double])] {
    var out: [(Double, Double, [Double])] = []
    for seed in seeds {
        var g = Orbit(seed: seed)
        g.press()
        for frame in 0..<1200 {
            if let n = pressEvery, frame % n == 0 { g.press() }
            let before = g.obstacles.map(\.angle)
            g.step(dt: 1.0 / 60)
            if g.isOver { break }
            if let new = g.obstacles.last, new.age < 1.0 / 60 + 1e-9, !before.contains(new.angle) {
                out.append((new.angle, g.angle, g.obstacles.dropLast().map(\.angle)))
            }
        }
    }
    return out
}

@Test func orbitAimsAboutHalfTheObstaclesAtTheDot() {
    let all = spawns(seeds: 1...40)
    let near = all.filter { Orbit.distance($0.obstacle, $0.dot) <= Orbit.aimArc + 0.05 }
    #expect(all.count > 60)
    #expect(Double(near.count) / Double(all.count) > 0.4)
}

@Test func orbitObstaclesLandWellApart() {
    for s in spawns(seeds: 1...40) {
        for other in s.others { #expect(Orbit.distance(s.obstacle, other) >= Orbit.minSpacing - 1e-9) }
    }
}

@Test func orbitStayingPutByReversingEndsTheRun() {
    // Pressing every 4 frames keeps the dot jittering in one spot: obstacles still find it.
    var caught = 0
    for seed in UInt64(1)...20 {
        var g = Orbit(seed: seed)
        g.press()
        for frame in 0..<(60 * 60) where !g.isOver {
            if frame % 4 == 0 { g.press() }
            g.step(dt: 1.0 / 60)
        }
        if g.isOver { caught += 1 }
    }
    #expect(caught == 20)
}

/// How close the dot comes to a deadly obstacle over the next `horizon` s, going in `direction`.
private func danger(_ g: Orbit, direction: Double, horizon: Double = 0.25) -> Bool {
    (0...10).contains { k in
        let dt = horizon * Double(k) / 10
        let a = g.angle + direction * g.speed * dt
        return g.obstacles.contains { o in
            o.age + dt >= Orbit.warning && o.age + dt < Orbit.lifetime && Orbit.distance(o.angle, a) < Orbit.hitArc + 0.04
        }
    }
}

@Test func orbitALookAheadPlayerSurvivesAWhile() {
    // Reverses when going on would hit something soon and turning around wouldn't.
    var survived = 0.0
    for seed in UInt64(1)...20 {
        var g = Orbit(seed: seed)
        g.press()
        var t = 0.0
        while t < 60, !g.isOver {
            if danger(g, direction: g.direction), !danger(g, direction: -g.direction) { g.press() }
            g.step(dt: 1.0 / 60)
            t += 1.0 / 60
        }
        survived += t
    }
    #expect(survived / 20 > 25)
}

@Test func orbitGetsFasterAndBusier() {
    var g = Orbit(seed: 4)
    g.press()
    let speed = g.speed, interval = g.spawnInterval
    // Keep the ring clear so the run survives long enough to measure.
    for _ in 0..<(30 * 60) {
        g.obstacles = []
        g.step(dt: 1.0 / 60)
    }
    #expect(!g.isOver)
    #expect(g.speed > speed)
    #expect(g.spawnInterval < interval)
    for _ in 0..<(60 * 60) { g.obstacles = []; g.step(dt: 1.0 / 60) }
    #expect(g.speed == Orbit.maxSpeed)
    #expect(g.spawnInterval == Orbit.minInterval)
}

@Test func orbitSpawnsObstaclesOverTime() {
    var g = Orbit(seed: 4)
    g.press()
    advance(&g, seconds: 1)
    #expect(!g.obstacles.isEmpty)
    #expect(g.shapes().contains { $0.kind == .player })
}
