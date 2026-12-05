/// A block slides back and forth; press to drop it on the tower. Overhang is trimmed.
public struct Stacker: MiniGame {
    public static let title = "Stacker"
    public var keyHints: [KeyHint] { [KeyHint("space", "drop")] }

    struct Layer: Equatable {
        var x, width: Double
    }

    static let layerHeight = 10.0, baseWidth = 120.0, perfectTolerance = 2.0, visibleLayers = 10

    public private(set) var isStarted = false
    public private(set) var isOver = false
    public private(set) var score = 0

    var tower = [Layer(x: (GameWorld.width - baseWidth) / 2, width: baseWidth)]
    var slider = Layer(x: 0, width: baseWidth)
    private var direction = 1.0

    public init() {}

    /// Speeds up gently and caps, so later difficulty comes from the narrowing block, not raw reflexes.
    static let startSpeed = 120.0, speedPerLayer = 6.0, maxSpeed = 220.0
    var speed: Double { min(Self.startSpeed + Self.speedPerLayer * Double(tower.count - 1), Self.maxSpeed) }

    public mutating func press() {
        if isOver {
            self = Stacker()
            isStarted = true
            return
        }
        guard isStarted else {
            isStarted = true
            return
        }
        drop()
    }

    public mutating func step(dt: Double) {
        guard isStarted, !isOver else { return }
        slider.x += direction * speed * min(dt, maxStep)
        let maxX = GameWorld.width - slider.width
        if slider.x <= 0 {
            slider.x = 0
            direction = 1
        } else if slider.x >= maxX {
            slider.x = maxX
            direction = -1
        }
    }

    private mutating func drop() {
        let top = tower[tower.count - 1]
        let placed: Layer
        if abs(slider.x - top.x) <= Self.perfectTolerance, slider.width == top.width {
            placed = top
        } else {
            let lo = max(slider.x, top.x), hi = min(slider.x + slider.width, top.x + top.width)
            guard hi - lo > 0 else {
                isOver = true
                return
            }
            placed = Layer(x: lo, width: hi - lo)
        }
        tower.append(placed)
        score += 1
        slider = Layer(x: direction > 0 ? 0 : GameWorld.width - placed.width, width: placed.width)
    }

    public func shapes() -> [GameShape] {
        let first = max(0, tower.count - Self.visibleLayers)
        var out: [GameShape] = []
        for (row, layer) in tower[first...].enumerated() {
            out.append(GameShape(.block, x: layer.x, y: Double(row) * Self.layerHeight, w: layer.width, h: Self.layerHeight))
        }
        let sliderRow = Double(tower.count - first)
        out.append(GameShape(.player, x: slider.x, y: sliderRow * Self.layerHeight, w: slider.width, h: Self.layerHeight))
        return out
    }
}
