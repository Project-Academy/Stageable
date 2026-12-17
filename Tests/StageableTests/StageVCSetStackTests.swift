//
//  StageVCSetStackTests.swift
//  Stageable
//
//  `setStack` on the stage: one entrance for the new top, nothing for the screens beneath it until they are
//  uncovered, and Back down through them as though each had been pushed.
//

import XCTest
@testable import Stageable

private final class Screen: UIViewController, Stageable {
    let prop = UIView(frame: CGRect(x: 50, y: 100, width: 100, height: 100))
    var props: [Prop] { [Prop(prop, from: .bottom)] }
    var log: [String] = []
    override func viewDidLoad() { super.viewDidLoad(); view.addSubview(prop); log.append("load") }
    func willEnter() { log.append("willEnter") }
    func didEnter() { log.append("didEnter") }
    func willExit(_ exit: Exit) { log.append("willExit.\(exit)") }
    func didExit(_ exit: Exit) { log.append("didExit.\(exit)") }
}

@MainActor
final class StageVCSetStackTests: XCTestCase {

    private var stage = StageVC()
    private var held: [() -> Void] = []

    private final class Watcher: StageObserver {
        var began: [Phase] = []
        func stageWillBegin(_ phase: Phase, from: (any Stageable)?, to: (any Stageable)?) { began.append(phase) }
    }

    override func setUp() {
        super.setUp()
        stage = StageVC()
        stage.view.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        held = []
        stage.animate = { [self] _, _, _, animations, completion in
            animations()
            held.append(completion)
        }
    }

    private func settle() { while !held.isEmpty { let pending = held; held = []; pending.forEach { $0() } } }

    func testOneEntranceAndNothingForTheScreensBeneath() {
        let home = Screen(), topic = Screen(), reader = Screen(), pane = Screen()
        stage.push(home)
        settle()
        home.log = []
        let watcher = Watcher()
        stage.addObserver(watcher)

        var outcome: Outcome?
        stage.setStack([home, topic, reader, pane]) { outcome = $0 }
        settle()

        if case .performed? = outcome {} else { XCTFail("expected .performed") }
        XCTAssertEqual(watcher.began, [.exit, .enter], "one transition: one exit, one entrance")
        XCTAssertEqual(home.log, ["willExit.covered", "didExit.covered"])
        XCTAssertEqual(pane.log, ["load", "willEnter", "didEnter"])
        XCTAssertEqual(topic.log, [], "buried: not loaded, not told anything")
        XCTAssertEqual(reader.log, [])
        XCTAssertTrue(topic.parent === stage && reader.parent === stage, "adopted at once")
        XCTAssertEqual(stage.depth, 4)
        XCTAssertTrue(stage.view.subviews.contains(pane.view))
    }

    func testBackWalksDownThroughTheBuriedScreens() {
        let home = Screen(), topic = Screen(), reader = Screen()
        stage.push(home)
        settle()
        stage.setStack([home, topic, reader])
        settle()

        stage.pop()
        settle()
        XCTAssertEqual(topic.log, ["load", "willEnter", "didEnter"], "uncovered: enters as a covered screen coming back")
        XCTAssertTrue(stage.top === topic)
        XCTAssertNil(reader.parent, "popped: gone")
        XCTAssertEqual(topic.prop.transform, .identity)

        stage.pop()
        settle()
        XCTAssertTrue(stage.top === home)
        XCTAssertEqual(home.prop.transform, .identity, "its parked props are put back")
    }

    func testABuriedScreenThatNeverCameOnIsReleasedWithoutLoading() {
        let home = Screen(), topic = Screen(), reader = Screen()
        stage.push(home)
        settle()
        stage.setStack([home, topic, reader])
        settle()

        stage.popToRoot()
        settle()
        XCTAssertFalse(topic.isViewLoaded, "leaving for good never builds a screen nobody saw")
        XCTAssertEqual(topic.log, ["willExit.removed", "didExit.removed"])
        XCTAssertNil(topic.parent)
        XCTAssertTrue(stage.top === home)
    }

    func testTheTopAlreadyShowingBuriesWithoutMoving() {
        let home = Screen(), reader = Screen(), topic = Screen()
        stage.push(home)
        stage.push(reader)
        settle()
        reader.log = []
        let watcher = Watcher()
        stage.addObserver(watcher)

        stage.setStack([home, topic, reader])
        settle()
        XCTAssertEqual(watcher.began, [], "nothing on screen changes")
        XCTAssertEqual(reader.log, [])
        XCTAssertTrue(topic.parent === stage)

        stage.pop()
        settle()
        XCTAssertTrue(stage.top === topic)
    }
}
