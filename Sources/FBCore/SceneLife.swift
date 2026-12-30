import Foundation

// The living place (0.11). Pure simulation: no drawing, no statistics.
// Nothing here may take a score, a budget or a coin count: the scene is never a reward and never a sign of how the day went.

public enum SceneMood: String, CaseIterable, Sendable {
    case dawn, day, dusk, night

    /// The light follows the real clock. The hours are starting values.
    public static func at(_ date: Date, calendar: Calendar = .current) -> SceneMood {
        switch calendar.component(.hour, from: date) {
        case 5..<9: .dawn
        case 9..<17: .day
        case 17..<20: .dusk
        default: .night
        }
    }

    /// The light to show, or nil when the scene is off. Dark mode always uses night (spec PL2 and PL5).
    public static func light(_ choice: SceneChoice, at date: Date, dark: Bool, calendar: Calendar = .current) -> SceneMood? {
        switch choice {
        case .off: nil
        case .daytime: dark ? .night : .day
        case .clock: dark ? .night : at(date, calendar: calendar)
        }
    }
}

/// How much may move right now.
public enum SceneMotion: Equatable, Sendable {
    case still      // Reduce Motion or Low Power Mode: a plain picture
    case frozen     // window not in front: the last frame stays
    case waterOnly  // Productive Mode: only the slow water
    case lively

    public static func resolve(reduceMotion: Bool, lowPower: Bool, inFront: Bool, productiveMode: Bool) -> SceneMotion {
        if reduceMotion || lowPower { return .still }
        if !inFront { return .frozen }
        return productiveMode ? .waterOnly : .lively
    }
}

/// Waits in seconds. Starting values, to be tuned.
public enum SceneTiming {
    public static let gust = 9.0...18.0
    public static let flock = 7.0...17.0
    public static let fish = 8.0...18.0
    public static let star = 13.0...27.0
    public static let fishAfterClick = 1.2...2.2
    public static let ringLife = 2.6
    public static let fishJump = 1.05
    static let firstGust = 4.0...7.0
    static let firstFlock = 0.6...1.6
    static let firstFish = 2.2...4.2
    static let firstStar = 5.0...11.0
}

/// SplitMix64, so a seed always gives the same scene in tests and snapshots.
public struct SceneRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

public struct SceneLife: Sendable {
    public struct Ring: Sendable { public var x, y, power, age: Double }
    public struct Drop: Sendable { public var x, y, vx, vy, floor, radius: Double }
    public struct Leaf: Sendable { public var x, y, phase, speed, radius: Double }
    public struct Bird: Sendable { public var dx, dy, phase, radius: Double }
    public struct Flock: Sendable { public var direction, x, y, speed: Double; public var birds: [Bird] }
    public struct Star: Sendable { public var x, y, age: Double }
    public struct Firefly: Sendable { public var x, y, phase, rate: Double }
    public struct Fish: Sendable {
        public var x, y, direction, age, width, height, length: Double
        public var progress: Double { min(1, age / SceneTiming.fishJump) }
        public var position: (x: Double, y: Double) {
            let q = progress
            return (x + direction * width * (q - 0.5), y - 4 * height * q * (1 - q))
        }
        public var angle: Double { atan2(-4 * height * (1 - 2 * progress), direction * width) }
    }
    /// Part of the water where a fish may jump, as fractions of the view.
    public struct FishZone: Equatable, Sendable {
        public var x: ClosedRange<Double>, y: ClosedRange<Double>
        public init(x: ClosedRange<Double>, y: ClosedRange<Double>) { self.x = x; self.y = y }
    }

    public private(set) var width = 0.0
    public private(set) var height = 0.0
    /// Where the water starts, in points from the top.
    public private(set) var horizon = 0.0
    /// Size of things relative to the amount of water in view.
    public private(set) var unit = 1.0
    public private(set) var mood: SceneMood
    public private(set) var waterOnly: Bool

    public private(set) var time: Double
    /// 0 to 1. The Play character leans with this.
    public private(set) var gust = 0.0
    public private(set) var gustAge: Double?
    public private(set) var rings: [Ring] = []
    public private(set) var drops: [Drop] = []
    public private(set) var leaves: [Leaf] = []
    public private(set) var flock: Flock?
    public private(set) var fish: Fish?
    public private(set) var star: Star?
    public private(set) var fireflies: [Firefly] = []

    private let zones: [FishZone]
    private let busy: Double
    private var random: SceneRandom
    private var nextGust = 0.0, nextFlock = 0.0, nextFish = 0.0, nextStar = 0.0
    private var cursor: (x: Double, y: Double)?

    public init(mood: SceneMood, zones: [FishZone], busy: Double = 1, waterOnly: Bool = false, seed: UInt64) {
        self.mood = mood; self.zones = zones; self.busy = max(0.1, busy); self.waterOnly = waterOnly
        random = SceneRandom(seed: seed)
        time = Double.random(in: 0...50, using: &random)
        fireflies = (0..<9).map { _ in
            Firefly(x: .random(in: 0...1, using: &random), y: .random(in: 0...1, using: &random),
                    phase: .random(in: 0...(2 * .pi), using: &random), rate: .random(in: 0.5...1.5, using: &random))
        }
        scheduleFirst()
    }

    /// Where the character should look, while a fish is in the air.
    public var fishPosition: (x: Double, y: Double)? { fish?.position }
    public var hasWater: Bool { width > 0 && horizon < height }

    /// 0 at the horizon, 1 at the near edge.
    public func depth(_ y: Double) -> Double {
        guard height > horizon else { return 0 }
        return max(0, min(1, (y - horizon) / (height - horizon)))
    }

    public mutating func layout(width: Double, height: Double, horizon: Double) {
        guard width != self.width || height != self.height || horizon != self.horizon else { return }
        self.width = width; self.height = height; self.horizon = max(0, horizon)
        unit = max(0.42, min(1.25, (height - self.horizon) / 330))
        clearEvents()
    }

    public mutating func setMood(_ m: SceneMood) {
        guard m != mood else { return }
        mood = m
        clearEvents()
    }

    public mutating func setWaterOnly(_ on: Bool) {
        guard on != waterOnly else { return }
        waterOnly = on
        clearEvents()
        if !on { scheduleFirst() }
    }

    // MARK: Water

    /// How far a row of water is moved. Near water moves more than far water, and a gust makes it rougher.
    public func waterShift(y: Double) -> (dx: Double, dy: Double) {
        let q = depth(y), t = time, f = 1 / (0.25 + q * 1.5)
        let a = (q * 7.5 + q * q * 7) * unit * (1 + gust * 1.5)
        let dx = a * (sin(y * 0.34 * f + t * 2.1) * 0.5 + sin(y * 0.19 * f - t * 1.35 + 1.7) * 0.38 + sin(y * 0.067 * f + t * 0.7) * 0.3)
        return (dx, q * 1.9 * unit * sin(y * 0.11 * f + t * 1.9))
    }

    // MARK: Pointer

    /// The cursor leaves rings on the water, one for every short distance moved.
    public mutating func stir(x: Double, y: Double) {
        guard touchable(y) else { return }
        guard let c = cursor else { cursor = (x, y); return }
        if hypot(x - c.x, y - c.y) > 46 * unit { addRing(x, y, 0.72); cursor = (x, y) }
    }

    public mutating func pointerLeft() { cursor = nil }

    /// A click splashes and brings the next fish sooner.
    public mutating func tap(x: Double, y: Double) {
        guard touchable(y) else { return }
        splash(x, y, 1)
        nextFish = min(nextFish, .random(in: SceneTiming.fishAfterClick, using: &random))
    }

    private func touchable(_ y: Double) -> Bool { !waterOnly && hasWater && y > horizon + 8 && y <= height }

    // MARK: Time

    public mutating func step(_ dt: Double) {
        guard hasWater, dt > 0 else { return }
        time += dt
        guard !waterOnly else { return }
        stepWind(dt)
        if mood == .night { stepStar(dt) } else { stepFlock(dt) }
        stepFish(dt)
        for i in drops.indices {
            drops[i].vy += 330 * dt * unit
            drops[i].x += drops[i].vx * dt
            drops[i].y += drops[i].vy * dt
        }
        drops.removeAll { $0.y > $0.floor + 1 }
        for i in rings.indices { rings[i].age += dt }
        rings.removeAll { $0.age >= SceneTiming.ringLife }
    }

    private mutating func stepWind(_ dt: Double) {
        nextGust -= dt
        if nextGust < 0 {
            nextGust = wait(SceneTiming.gust)
            gustAge = 0
            if mood != .night {
                for _ in 0..<4 {
                    leaves.append(Leaf(x: -20 - .random(in: 0...(width * 0.3), using: &random),
                                       y: horizon * .random(in: 0.35...0.95, using: &random),
                                       phase: .random(in: 0...(2 * .pi), using: &random),
                                       speed: .random(in: 70...130, using: &random),
                                       radius: .random(in: 2.2...4, using: &random) * unit))
                }
            }
        }
        if let age = gustAge {
            let a = age + dt
            gustAge = a > 5 ? nil : a
            gust = a > 5 ? 0 : exp(-pow((a - 1.7) / 1.05, 2))
        }
        for i in leaves.indices {
            leaves[i].phase += dt * 4
            leaves[i].x += (leaves[i].speed + gust * 150) * dt * unit
            leaves[i].y += (sin(leaves[i].phase) * 26 + 9) * dt * unit
        }
        leaves.removeAll { $0.x >= width + 30 }
    }

    private mutating func stepFlock(_ dt: Double) {
        guard var f = flock else {
            nextFlock -= dt
            if nextFlock < 0 { flock = makeFlock() }
            return
        }
        f.x += f.direction * f.speed * dt
        for i in f.birds.indices {
            // Flap, flap, glide.
            let gliding = sin(time * 0.55 + f.birds[i].phase) > 0.25
            f.birds[i].phase += dt * (gliding ? 1.1 : 8.5)
        }
        let gone = f.direction > 0 ? f.x > width + 190 : f.x < -190
        if gone { nextFlock = wait(SceneTiming.flock) }
        flock = gone ? nil : f
    }

    private mutating func makeFlock() -> Flock {
        let direction: Double = Bool.random(using: &random) ? 1 : -1
        let birds = (0..<Int.random(in: 3...6, using: &random)).map { i in
            let rank = (Double(i) / 2).rounded(.up)
            return Bird(dx: -rank * .random(in: 34...43, using: &random) * unit,
                        dy: (i % 2 == 1 ? 1 : -1) * rank * .random(in: 12...18, using: &random) * unit,
                        phase: .random(in: 0...(2 * .pi), using: &random),
                        radius: .random(in: 8.4...11.4, using: &random) * unit)
        }
        return Flock(direction: direction, x: direction > 0 ? -60 : width + 60,
                     y: horizon * .random(in: 0.2...0.52, using: &random),
                     speed: .random(in: 26...40, using: &random) * max(0.7, unit), birds: birds)
    }

    private mutating func stepStar(_ dt: Double) {
        nextStar -= dt
        if nextStar < 0 {
            nextStar = wait(SceneTiming.star)
            star = Star(x: width * .random(in: 0.1...0.6, using: &random), y: horizon * .random(in: 0.08...0.33, using: &random), age: 0)
        }
        if var s = star { s.age += dt; star = s.age > 0.9 ? nil : s }
    }

    private mutating func stepFish(_ dt: Double) {
        if var f = fish {
            f.age += dt
            if f.age >= SceneTiming.fishJump {
                fish = nil
                splash(f.x + f.direction * f.width / 2, f.y, 1.15)
                nextFish = wait(SceneTiming.fish)
            } else { fish = f }
            return
        }
        nextFish -= dt
        guard nextFish < 0, let z = zones.randomElement(using: &random) else { return }
        let y = max(horizon, .random(in: z.y, using: &random) * height), q = (0.45 + depth(y) * 0.85) * unit
        let f = Fish(x: .random(in: z.x, using: &random) * width, y: y, direction: Bool.random(using: &random) ? 1 : -1,
                     age: 0, width: 104 * q, height: 98 * q, length: 54 * q)
        fish = f
        splash(f.x - f.direction * f.width / 2, y, 0.75)
    }

    private mutating func addRing(_ x: Double, _ y: Double, _ power: Double) {
        if rings.count < 26 { rings.append(Ring(x: x, y: y, power: power, age: 0)) }
    }

    private mutating func splash(_ x: Double, _ y: Double, _ power: Double) {
        addRing(x, y, power); addRing(x, y, power * 0.55)
        let z = (0.35 + depth(y)) * unit
        for _ in 0..<7 {
            drops.append(Drop(x: x, y: y, vx: .random(in: -45...45, using: &random) * z, vy: -.random(in: 50...145, using: &random) * z,
                              floor: y, radius: .random(in: 1...2.5, using: &random) * z))
        }
    }

    private mutating func wait(_ r: ClosedRange<Double>) -> Double { .random(in: r, using: &random) / busy }

    private mutating func scheduleFirst() {
        nextGust = .random(in: SceneTiming.firstGust, using: &random)
        nextFlock = .random(in: SceneTiming.firstFlock, using: &random)
        nextFish = .random(in: SceneTiming.firstFish, using: &random)
        nextStar = .random(in: SceneTiming.firstStar, using: &random)
    }

    private mutating func clearEvents() {
        gust = 0; gustAge = nil; rings = []; drops = []; leaves = []; flock = nil; fish = nil; star = nil; cursor = nil
    }
}
