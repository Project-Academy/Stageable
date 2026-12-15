//
//  StageTimingTests.swift
//  Stageable
//
//  A screen can set how long its transitions take: the one pushed, or the one leaving for good, decides;
//  every other transition keeps the stage's own.
//

import XCTest
@testable import Stageable

private final class TimedScreen: UIViewController, Stageable {
    let timing: StageTiming?
    let propView = UIView(frame: CGRect(x: 50, y: 100, width: 100, height: 100))
    init(_ timing: StageTiming?) { self.timing = timing; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() { super.viewDidLoad(); view.addSubview(propView) }
    var props: [Prop] { [Prop(propView, from: .bottom)] }
    var stageTiming: StageTiming? { timing }
}

@MainActor
final class StageTimingTests: XCTestCase {

    private var stage = StageVC()
    /// Each animator's duration and whether it bounced (an entrance) — the stub runs them at once.
    private var ran: [(duration: TimeInterval, enter: Bool)] = []

    override func setUp() {
        super.setUp()
        stage = StageVC()
        stage.view.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
        ran = []
        stage.animate = { [self] duration, _, bounce, animations, completion in
            ran.append((duration, bounce != 0))
            animations()
            completion()
        }
    }

    private func pushed(_ screen: TimedScreen) -> [(duration: TimeInterval, enter: Bool)] {
        ran = []
        stage.push(screen)
        return ran
    }

    func testAPushedScreenSetsBothPhases() {
        _ = pushed(TimedScreen(nil))
        let quick = StageTiming(exit: 0.2, enter: 0.3)
        let runs = pushed(TimedScreen(quick))
        XCTAssertEqual(runs.filter { !$0.enter }.map(\.duration), [0.2], "the screen beneath leaves on the pushed one's exit")
        XCTAssertEqual(runs.filter { $0.enter }.map(\.duration), [0.3])
    }

    func testPoppingItKeepsItsTiming() {
        _ = pushed(TimedScreen(nil))
        _ = pushed(TimedScreen(StageTiming(exit: 0.2, enter: 0.3)))
        ran = []
        stage.pop()
        XCTAssertEqual(ran.filter { !$0.enter }.map(\.duration), [0.2])
        XCTAssertEqual(ran.filter { $0.enter }.map(\.duration), [0.3], "the screen beneath comes back on the popped one's entrance")
    }

    func testAPlainScreenOverItKeepsTheStages() {
        _ = pushed(TimedScreen(nil))
        _ = pushed(TimedScreen(StageTiming(exit: 0.2, enter: 0.3)))
        let runs = pushed(TimedScreen(nil))
        XCTAssertEqual(runs.filter { !$0.enter }.map(\.duration), [stage.exitDuration])
        XCTAssertEqual(runs.filter { $0.enter }.map(\.duration), [stage.enterDuration])
    }
}
