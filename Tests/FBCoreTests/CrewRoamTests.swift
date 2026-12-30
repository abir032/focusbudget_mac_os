import XCTest
@testable import FBCore

final class CrewRoamTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private func facts(_ t: Double, _ pace: CrewPace = .sometimes, input: Double = 60, quiet: Bool = false, saving: Bool = false, focusing: Bool = false, seated: Bool = false, laptop: Bool = false) -> RoamFacts {
        RoamFacts(now: start.addingTimeInterval(t), pace: pace, secondsSinceInput: input, quiet: quiet, saving: saving, focusing: focusing, seated: seated, laptop: laptop)
    }
    /// Asks once a second, as the app does.
    private func run(_ hours: Double, _ f: (Double) -> RoamFacts) -> [(t: Double, step: RoamStep)] {
        var e = RoamEngine(), g = SystemRandomNumberGenerator(), out: [(Double, RoamStep)] = []
        for t in 0..<Int(hours * 3600) { if let s = e.next(f(Double(t)), using: &g) { out.append((Double(t), s)) } }
        return out
    }
    private func gaps(_ t: [Double]) -> [Double] { zip(t.dropFirst(), t).map(-) }

    func testIntervalsFollowThePace() {
        for (pace, gesture, move) in [(CrewPace.sometimes, 60.0...181.0, 360.0...721.0), (.often, 30.0...91.0, 120.0...301.0)] {
            let steps = run(12) { facts($0, pace) }, moves = steps.filter { $0.step == .move }.map(\.t)
            XCTAssertFalse(moves.isEmpty)
            XCTAssertTrue(gaps([0] + moves).allSatisfy(move.contains), "\(pace) \(gaps(moves))")
            // A change of place starts the wait for a gesture again.
            for (a, b) in zip(steps, steps.dropFirst()) where b.step != .move { XCTAssertTrue(gesture.contains(b.t - a.t), "\(pace) \(b.t - a.t)") }
        }
        XCTAssertTrue(run(3) { facts($0, .never) }.isEmpty)
    }
    func testKeepsStill() {
        XCTAssertTrue(run(2) { facts($0, .often, input: 4.9) }.isEmpty)
        XCTAssertTrue(run(2) { facts($0, .often, quiet: true) }.isEmpty)
        XCTAssertTrue(run(2) { facts($0, .often, saving: true) }.isEmpty)
        XCTAssertFalse(run(2) { facts($0, .often, input: 5) }.isEmpty)
    }
    func testFocusSessionSettlesOnceAndIsQuiet() {
        let steps = run(3) { facts($0, .often, focusing: true, seated: $0 > 20, laptop: $0 > 20) }.map(\.step)
        XCTAssertEqual(steps.first, .settleToWork)
        XCTAssertEqual(steps.filter { $0 == .settleToWork }.count, 1)
        XCTAssertFalse(steps.contains(.move))
        XCTAssertGreaterThan(steps.count, 10)
        var e = RoamEngine()
        XCTAssertFalse(e.maySpeak(facts(0, .often, focusing: true)))
    }
    func testNeverTheSameGestureTwiceInARow() {
        let g = run(6) { facts($0, .often) }.compactMap { if case .gesture(let i) = $0.step { i } else { nil } }
        XCTAssertFalse(zip(g, g.dropFirst()).contains { $0 == $1 })
        XCTAssertEqual(Set(g), Set(CrewIdle.allCases))
    }
    func testLinesPerHour() {
        for (pace, most) in [(CrewPace.never, 0), (.sometimes, 2), (.often, 4)] {
            var e = RoamEngine()
            XCTAssertEqual((0..<60).filter { e.maySpeak(facts(Double($0) * 59, pace)) }.count, most)
        }
        var e = RoamEngine()
        XCTAssertTrue(e.maySpeak(facts(0))); XCTAssertTrue(e.maySpeak(facts(1))); XCTAssertFalse(e.maySpeak(facts(3599))); XCTAssertTrue(e.maySpeak(facts(3601)))
    }
    func testOpenEdges() {
        XCTAssertEqual(RoamMap.open(0...100, covered: [], atLeast: 10), [0...100])
        XCTAssertEqual(RoamMap.open(0...100, covered: [40...60, 50...70], atLeast: 10), [0...40, 70...100])
        XCTAssertEqual(RoamMap.open(0...100, covered: [-20...95], atLeast: 10), [])
        XCTAssertEqual(RoamMap.open(0...100, covered: [5...50, 200...300], atLeast: 10), [50...100])
    }
    func testLaptopStaysOnTheKnees() {
        for g in CrewGesture.allCases where g.keepsLaptop {
            var p = g.pose(at: 1); p.takeLaptop(during: g, at: 1, onEdge: true)
            XCTAssertTrue(p.laptop && !p.box && p[.thigh] < 0.8, g.rawValue)
        }
        XCTAssertNotEqual(CrewGesture.work.pose(at: 1), CrewGesture.work.pose(at: 1.1))
        XCTAssertEqual(CrewGesture.work.pose(at: 1, still: true)[.ls], CrewGesture.work.pose(at: 5)[.ls])
    }
    func testCommands() {
        let on = CommandFacts(blocks: BlockTemplate.presets, running: false, paused: false, companion: true)
        for (s, c) in [("sit", Command.go(.sit)), ("work next to me", .go(.work)), ("work next", .go(.work)), ("laptop", .go(.work)), ("come here", .go(.come)), ("com", .go(.come)), ("go somewhere else", .go(.elsewhere)),
                       ("stay there", .stay), ("Don’t move", .stay), ("go away", .hide), ("stop", .stop), ("what’s next", .next)] {
            XCTAssertEqual(CommandParser.parse(s, on).first, c, s)
        }
        for s in ["work", "work 1.5h", "meeting"] { if case .block = CommandParser.parse(s, on).first {} else { XCTFail(s) } }
        XCTAssertEqual(CommandParser.parse("sit", CommandFacts(blocks: [], running: false, paused: false)), [])
    }
    func testStrollingBecomesOnScreen() {
        let s = AppSettings.reading(Data(#"{"crewRange":"roam","crewOn":true}"#.utf8))
        XCTAssertEqual(s.crewRange, .perch); XCTAssertEqual(s.crewPace, .sometimes); XCTAssertTrue(s.crewOn)
    }
}
