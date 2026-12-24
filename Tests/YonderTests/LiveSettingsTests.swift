import AppKit
import XCTest
@testable import Yonder

/// The settings path end to end, in this test process's own defaults:
/// the window's fields show the timings, and a change reaches the schedule
/// at once.
@MainActor
final class LiveSettingsTests: XCTestCase {
    override func setUp() {
        _ = NSApplication.shared
        clear()
        Timings.register()
    }

    override func tearDown() {
        clear()
    }

    private func clear() {
        for key in Timings.keys { UserDefaults.standard.removeObject(forKey: key) }
    }

    /// Lets notifications and bindings catch up.
    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }

    func testANewPaceAppliesAtOnceAndStartsAFreshStretch() {
        let breaks = BreakController()
        breaks.start()
        XCTAssertEqual(breaks.nextBreakIn, 20 * 60, accuracy: 2)
        UserDefaults.standard.set(25, forKey: Timings.everyKey)
        settle()
        XCTAssertEqual(breaks.nextBreakIn, 25 * 60, accuracy: 2)
        UserDefaults.standard.set(30, forKey: Timings.lengthKey)
        settle()
        XCTAssertEqual(breaks.breakLength, 30)
    }

    func testTheWindowShowsTheTimingsAndFollowsChanges() throws {
        let controller = SettingsWindowController()
        let content = try XCTUnwrap(controller.window?.contentView)
        settle()
        XCTAssertEqual(fields(in: content).map(\.stringValue), ["20", "15", "5"])

        UserDefaults.standard.set(45, forKey: Timings.everyKey)
        settle()
        XCTAssertEqual(fields(in: content).first?.stringValue, "45")

        // A stepper click, through the stepper's own action, moves it one
        // step (performClick happens to press the down arrow).
        let stepper = try XCTUnwrap(steppers(in: content).first)
        stepper.performClick(nil)
        settle()
        XCTAssertEqual(abs(UserDefaults.standard.integer(forKey: Timings.everyKey) - 45), 1)

        // A picture of the window's contents, when asked for (for the README
        // or a look): YONDER_TEST_SNAPSHOT=<file.png> swift test
        if let path = ProcessInfo.processInfo.environment["YONDER_TEST_SNAPSHOT"] {
            clear()
            settle()
            content.layoutSubtreeIfNeeded()
            let rep = try XCTUnwrap(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: rep)
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path))
        }
    }

    func testTheChimeIsOffAndTheCheckboxTurnsItOn() throws {
        let breaks = BreakController()
        breaks.start()
        let window = try XCTUnwrap(SettingsWindowController().window)
        let box = try XCTUnwrap(all(in: XCTUnwrap(window.contentView))
            .compactMap { $0 as? NSButton }.first { $0.title == "Play a chime" })
        settle()
        XCTAssertEqual(box.state, .off)
        XCTAssertFalse(breaks.chime)

        box.performClick(nil)
        settle()
        XCTAssertTrue(UserDefaults.standard.bool(forKey: Timings.chimeKey))
        XCTAssertTrue(breaks.chime)

        (window as? SettingsWindow)?.restoreDefaults()
        settle()
        XCTAssertEqual(box.state, .off)
        XCTAssertFalse(breaks.chime)
    }

    /// A break doesn't tell you to wait for a chime that won't come.
    func testTheCoverSpeaksOfTheChimeOnlyWhenItIsOn() {
        func text(chime: Bool) -> String {
            let view = BreakView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), length: 15, chime: chime)
            return all(in: view).compactMap { ($0 as? NSTextField)?.stringValue }.joined(separator: " ")
        }
        XCTAssertTrue(text(chime: true).contains("until you hear the chime."))
        XCTAssertTrue(text(chime: false).contains("until your screen comes back."))
        XCTAssertFalse(text(chime: false).contains("chime"))
    }

    /// Types into a field, as if from the keyboard, without Return or Tab.
    private func type(_ text: String, into field: NSTextField, in window: NSWindow) throws {
        XCTAssertTrue(window.makeFirstResponder(field))
        let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
        editor.selectAll(nil)
        editor.insertText(text, replacementRange: editor.selectedRange())
    }

    func testANumberTypedCountsWhenTheWindowCloses() throws {
        let window = try XCTUnwrap(SettingsWindowController().window)
        let field = try XCTUnwrap(fields(in: XCTUnwrap(window.contentView)).first)
        let every = { UserDefaults.standard.integer(forKey: Timings.everyKey) }

        try type("30", into: field, in: window)
        window.close()
        settle()
        XCTAssertEqual(every(), 30, "closed with ⌘W or the red button")

        // Esc is for never mind.
        try type("40", into: field, in: window)
        window.cancelOperation(nil)
        settle()
        XCTAssertEqual(every(), 30)
        XCTAssertEqual(field.stringValue, "30", "it shows what counts when it opens again")

        // One that can't be used doesn't keep the window open or stay in it.
        try type("500", into: field, in: window)
        window.close()
        settle()
        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(every(), 30)
        XCTAssertEqual(field.stringValue, "30")

        try type("500", into: field, in: window)
        (window as? SettingsWindow)?.restoreDefaults()
        settle()
        XCTAssertEqual(every(), 20)
        XCTAssertEqual(field.stringValue, "20")
    }

    private func fields(in view: NSView) -> [NSTextField] {
        all(in: view).compactMap { $0 as? NSTextField }.filter { $0.formatter != nil }
    }

    private func steppers(in view: NSView) -> [NSStepper] {
        all(in: view).compactMap { $0 as? NSStepper }
    }

    private func all(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { all(in: $0) }
    }
}
