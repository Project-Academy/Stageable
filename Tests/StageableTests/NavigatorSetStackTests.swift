//
//  NavigatorSetStackTests.swift
//  Stageable
//
//  `setStack`: the whole stack in one plan — one transition to the new top, the rest buried or struck.
//

import XCTest
@testable import Stageable

private final class Screen: UIViewController, Stageable {
    var props: [Prop] { [] }
}

@MainActor
final class NavigatorSetStackTests: XCTestCase {

    private var nav = Navigator()
    private let a = Screen(), b = Screen(), c = Screen(), d = Screen()

    override func setUp() {
        super.setUp()
        nav = Navigator()
    }

    private func run(_ command: Command) -> (plan: Plan?, settled: [(Command, Outcome)]) {
        _ = nav.enqueue(command)
        return nav.next()
    }

    private func ids(_ screens: [any Stageable]) -> [ObjectIdentifier] { screens.map { ObjectIdentifier($0) } }

    func testFromEmptyBuriesAllButTheTop() throws {
        let (plan, _) = run(.setStack([a, b, c], completion: nil))
        guard case .transition(let outgoing, let incoming, let exit, let alsoLeaving, let buried, _)? = plan
        else { return XCTFail("expected a transition") }
        XCTAssertNil(outgoing)
        XCTAssertTrue(incoming === c)
        XCTAssertEqual(exit, .removed)
        XCTAssertTrue(alsoLeaving.isEmpty)
        XCTAssertEqual(ids(buried), ids([a, b]))
        XCTAssertEqual(ids(nav.stack), ids([a, b, c]))
    }

    func testFromTheRootIsOneTransitionThatCoversIt() throws {
        _ = run(.push(a, completion: nil))
        let (plan, _) = run(.setStack([a, b, c, d], completion: nil))
        guard case .transition(let outgoing, let incoming, let exit, let alsoLeaving, let buried, _)? = plan
        else { return XCTFail("expected a transition") }
        XCTAssertTrue(outgoing === a)
        XCTAssertTrue(incoming === d)
        XCTAssertEqual(exit, .covered, "the root stays: Back comes down to it")
        XCTAssertTrue(alsoLeaving.isEmpty)
        XCTAssertEqual(ids(buried), ids([b, c]))
        XCTAssertEqual(nav.depth, 4)
    }

    func testTheScreenShowingLeavesWhenTheStackDropsIt() throws {
        _ = run(.push(a, completion: nil))
        _ = run(.push(b, completion: nil))
        _ = run(.push(c, completion: nil))
        let (plan, _) = run(.setStack([a, d], completion: nil))
        guard case .transition(let outgoing, let incoming, let exit, let alsoLeaving, let buried, _)? = plan
        else { return XCTFail("expected a transition") }
        XCTAssertTrue(outgoing === c)
        XCTAssertTrue(incoming === d)
        XCTAssertEqual(exit, .removed)
        XCTAssertEqual(ids(alsoLeaving), ids([b]), "a screen under the old top that the new stack drops leaves too")
        XCTAssertTrue(buried.isEmpty, "the root is kept, not adopted again")
        XCTAssertEqual(ids(nav.stack), ids([a, d]))
    }

    func testAKeptScreenUnderTheTopIsNeitherBuriedNorStruck() throws {
        _ = run(.push(a, completion: nil))
        _ = run(.push(b, completion: nil))
        let (plan, _) = run(.setStack([a, b, c], completion: nil))
        guard case .transition(let outgoing, _, let exit, let alsoLeaving, let buried, _)? = plan
        else { return XCTFail("expected a transition") }
        XCTAssertTrue(outgoing === b)
        XCTAssertEqual(exit, .covered)
        XCTAssertTrue(alsoLeaving.isEmpty)
        XCTAssertTrue(buried.isEmpty)
    }

    func testANewTopThatWasStackedComesBackAsAPopWould() throws {
        _ = run(.push(a, completion: nil))
        _ = run(.push(b, completion: nil))
        _ = run(.push(c, completion: nil))
        let (plan, _) = run(.setStack([a, b], completion: nil))
        guard case .transition(let outgoing, let incoming, let exit, let alsoLeaving, let buried, _)? = plan
        else { return XCTFail("expected a transition") }
        XCTAssertTrue(outgoing === c)
        XCTAssertTrue(incoming === b)
        XCTAssertEqual(exit, .removed)
        XCTAssertTrue(alsoLeaving.isEmpty)
        XCTAssertTrue(buried.isEmpty)
    }

    func testTheTopAlreadyShowingStrikesAndBuriesWithoutATransition() throws {
        _ = run(.push(a, completion: nil))
        _ = run(.push(b, completion: nil))
        _ = run(.push(c, completion: nil))
        let (plan, _) = run(.setStack([a, d, c], completion: nil))
        guard case .strike(let screens, let buried, _)? = plan else { return XCTFail("expected a strike") }
        XCTAssertEqual(ids(screens), ids([b]))
        XCTAssertEqual(ids(buried), ids([d]))
        XCTAssertEqual(ids(nav.stack), ids([a, d, c]))
    }

    func testTheSameStackIsANoop() {
        _ = run(.push(a, completion: nil))
        _ = run(.push(b, completion: nil))
        let (plan, settled) = run(.setStack([a, b], completion: nil))
        XCTAssertNil(plan)
        XCTAssertEqual(settled.count, 1)
        if case .noop? = settled.first?.1 {} else { XCTFail("expected .noop") }
    }

    func testEmptyOrRepeatedIsDiscarded() {
        _ = run(.push(a, completion: nil))
        for screens in [[], [b, c, b]] as [[any Stageable]] {
            let (plan, settled) = run(.setStack(screens, completion: nil))
            XCTAssertNil(plan)
            if case .discarded? = settled.first?.1 {} else { XCTFail("expected .discarded") }
        }
        XCTAssertEqual(ids(nav.stack), ids([a]), "nothing changed")
    }

    func testItSupersedesTheQueue() {
        _ = run(.push(a, completion: nil))
        _ = nav.enqueue(.push(b, completion: nil))
        let voided = nav.enqueue(.setStack([a, c], completion: nil))
        XCTAssertEqual(voided.count, 1)
        if case .discarded? = voided.first?.1 {} else { XCTFail("expected .discarded") }
    }
}
