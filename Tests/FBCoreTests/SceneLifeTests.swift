import XCTest
@testable import FBCore

final class SceneLifeTests: XCTestCase {
    private let dt = 1.0 / 30
    private func scene(_ mood: SceneMood = .day, waterOnly: Bool = false, seed: UInt64 = 7) -> SceneLife {
        var s = SceneLife(mood: mood, zones: [.init(x: 0.1...0.9, y: 0.8...0.9)], waterOnly: waterOnly, seed: seed)
        s.layout(width: 800, height: 400, horizon: 250)
        return s
    }
    private func run(_ s: inout SceneLife, seconds: Double, each: (SceneLife, Double) -> Void) {
        for i in 0..<Int(seconds / dt) { s.step(dt); each(s, Double(i) * dt) }
    }

    func testLightFollowsTheClock() {
        XCTAssertEqual([4, 5, 9, 17, 20, 23].map { SceneMood.at(T.at($0), calendar: T.cal) }, [.night, .dawn, .day, .dusk, .night, .night])
    }

    func testMotionRules() {
        func m(_ reduce: Bool = false, _ low: Bool = false, _ front: Bool = true, _ prod: Bool = false) -> SceneMotion {
            .resolve(reduceMotion: reduce, lowPower: low, inFront: front, productiveMode: prod)
        }
        XCTAssertEqual(m(), .lively)
        XCTAssertEqual(m(false, false, true, true), .waterOnly)
        XCTAssertEqual(m(false, false, false, true), .frozen)
        XCTAssertEqual(m(true), .still)
        XCTAssertEqual(m(false, true, false), .still)
    }

    func testNearWaterMovesMoreThanFarWater() {
        var s = scene(waterOnly: true)
        var far = 0.0, near = 0.0
        run(&s, seconds: 20) { s, _ in far = max(far, abs(s.waterShift(y: 260).dx)); near = max(near, abs(s.waterShift(y: 395).dx)) }
        XCTAssertGreaterThan(far, 0)
        XCTAssertGreaterThan(near, far * 5)
    }

    func testProductiveModeMovesOnlyWater() {
        var s = scene(waterOnly: true)
        let before = s.waterShift(y: 380).dx
        s.stir(x: 100, y: 350); s.stir(x: 300, y: 350); s.tap(x: 200, y: 350)
        run(&s, seconds: 60) { s, _ in
            XCTAssertTrue(s.rings.isEmpty && s.drops.isEmpty && s.leaves.isEmpty)
            XCTAssertNil(s.fish); XCTAssertNil(s.flock); XCTAssertEqual(s.gust, 0)
        }
        XCTAssertNotEqual(before, s.waterShift(y: 380).dx)
    }

    func testTurningProductiveModeOnClearsTheSceneAtOnce() {
        var s = scene()
        s.tap(x: 200, y: 350)
        run(&s, seconds: 8) { _, _ in }
        s.setWaterOnly(true)
        XCTAssertTrue(s.rings.isEmpty && s.leaves.isEmpty)
        XCTAssertNil(s.flock); XCTAssertNil(s.fish)
    }

    /// Waits between events, over several seeds, stay inside the ranges in the change note.
    func testWaitsBetweenEvents() {
        for seed in 1...5 as ClosedRange<UInt64> {
            var s = scene(seed: seed)
            var hadFish = false, hadFlock = false, fishEnd: Double?, flockEnd: Double?, lastGust: Double?, prevAge: Double?
            var fishWaits: [Double] = [], flockWaits: [Double] = [], gustWaits: [Double] = []
            run(&s, seconds: 240) { s, t in
                if s.fish != nil, !hadFish, let e = fishEnd { fishWaits.append(t - e) }
                if s.fish == nil, hadFish { fishEnd = t }
                if s.flock != nil, !hadFlock, let e = flockEnd { flockWaits.append(t - e) }
                if s.flock == nil, hadFlock { flockEnd = t }
                if let a = s.gustAge, prevAge == nil { if let l = lastGust { gustWaits.append(t - l) }; lastGust = t; _ = a }
                hadFish = s.fish != nil; hadFlock = s.flock != nil; prevAge = s.gustAge
            }
            for (waits, range) in [(fishWaits, SceneTiming.fish), (flockWaits, SceneTiming.flock), (gustWaits, SceneTiming.gust)] {
                XCTAssertFalse(waits.isEmpty)
                for w in waits { XCTAssertTrue(w > range.lowerBound - 0.1 && w < range.upperBound + 0.1, "\(w) outside \(range)") }
            }
        }
    }

    func testNightHasAStarInsteadOfBirdsAndLeaves() {
        var s = scene(.night)
        var stars = 0
        run(&s, seconds: 60) { s, _ in
            XCTAssertNil(s.flock); XCTAssertTrue(s.leaves.isEmpty)
            if s.star != nil { stars += 1 }
        }
        XCTAssertGreaterThan(stars, 0)
        XCTAssertEqual(s.fireflies.count, 9)
    }

    func testClickBringsTheFishSooner() {
        var s = scene()
        var jumped = false
        // Let the first fish finish, so the next one is at least 8 s away.
        while !(jumped && s.fish == nil) { s.step(dt); if s.fish != nil { jumped = true } }
        s.tap(x: 200, y: 350)
        XCTAssertFalse(s.rings.isEmpty); XCTAssertFalse(s.drops.isEmpty)
        var waited = 0.0
        while s.fish == nil, waited < 5 { s.step(dt); waited += dt }
        XCTAssertLessThan(waited, 2.4)
        XCTAssertNotNil(s.fishPosition)
    }

    func testCursorLeavesRingsOnWaterOnly() {
        var s = scene()
        s.stir(x: 100, y: 100); s.stir(x: 300, y: 100)
        XCTAssertTrue(s.rings.isEmpty, "the sky does not ripple")
        s.stir(x: 100, y: 350); s.stir(x: 300, y: 350)
        XCTAssertEqual(s.rings.count, 1)
    }
}
