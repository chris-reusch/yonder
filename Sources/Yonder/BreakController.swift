import AppKit

/// Runs the schedule: looks every few seconds whether a break is due, and
/// shows it. While the screen is locked or the displays are off, nothing
/// counts, and after sleep the count starts over.
@MainActor
final class BreakController: NSObject {
    /// How long a break lasts; the timings come from Settings (`Timings`).
    private(set) var breakLength: TimeInterval
    /// Whether a chime sounds when a break ends.
    private(set) var chime: Bool
    /// How often the schedule is checked; a break starts up to this late.
    private let checkEvery: TimeInterval
    private var schedule: Schedule
    private var timer: Timer?
    private var overlay: BreakOverlay?
    private var wasPaused = false
    /// Debug builds can set the timings in seconds, over Settings:
    /// YONDER_DEV_EVERY, YONDER_DEV_BREAK and YONDER_DEV_AWAY.
    private let devEvery: TimeInterval?, devLength: TimeInterval?, devAway: TimeInterval?

    /// Called when a break starts or ends, when breaks pause or resume, and
    /// when the timings change.
    var onChange: (() -> Void)?

    override init() {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        devEvery = env["YONDER_DEV_EVERY"].flatMap(TimeInterval.init)
        devLength = env["YONDER_DEV_BREAK"].flatMap(TimeInterval.init)
        devAway = env["YONDER_DEV_AWAY"].flatMap(TimeInterval.init)
        #else
        devEvery = nil
        devLength = nil
        devAway = nil
        #endif
        let timings = Timings()
        breakLength = devLength ?? timings.length
        chime = timings.chime
        checkEvery = devEvery == nil ? 5 : 0.5
        schedule = Schedule(every: devEvery ?? timings.every, awayAfter: devAway ?? timings.awayAfter, now: Self.now)
        super.init()
    }

    /// Settings changed something: the next break follows the new timings.
    /// A new pace starts a fresh stretch, counted from now.
    @objc private func timingsChanged(_ note: Notification) {
        let timings = Timings()
        let every = devEvery ?? timings.every
        if every != schedule.every {
            schedule.every = every
            schedule.restart(at: Self.now)
        }
        schedule.awayAfter = devAway ?? timings.awayAfter
        breakLength = devLength ?? timings.length
        chime = timings.chime
        Log.write("timings: a \(Int(breakLength)) s break every \(Int(schedule.every)) s, away after \(Int(schedule.awayAfter)) s, chime \(chime ? "on" : "off")")
        onChange?()
    }

    /// Wall-clock seconds, so a pause ends at the time the menu shows even
    /// if the Mac sleeps in between.
    static var now: TimeInterval { Date().timeIntervalSinceReferenceDate }

    func start() {
        let timer = Timer(timeInterval: checkEvery, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = min(1, checkEvery / 2)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Sleep rests your eyes as well as a break does.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(timingsChanged), name: UserDefaults.didChangeNotification, object: nil)
        Log.write("started: a \(Int(breakLength)) s break every \(Int(schedule.every)) s")
    }

    @objc private func didWake(_ note: Notification) {
        overlay?.end(completed: false)
        schedule.restart(at: Self.now)
    }

    private func check() {
        let now = Self.now
        if Self.isAway {
            // Nobody's looking: no break, and the count starts when you're back.
            overlay?.end(completed: false)
            schedule.restart(at: now)
            return
        }
        guard overlay == nil else { return }
        if schedule.isDue(now: now, idle: Self.idle) {
            takeBreak()
        }
        let paused = schedule.isPaused(at: now)
        if paused != wasPaused {
            wasPaused = paused
            onChange?()
        }
    }

    /// Seconds since the last keyboard, mouse or trackpad input.
    private static var idle: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// The screen is locked, the displays are asleep, or another user's
    /// session is in front.
    private static var isAway: Bool {
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { return true }
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return session["CGSSessionScreenIsLocked"] as? Bool == true
            || session["kCGSSessionOnConsoleKey"] as? Bool == false
    }

    /// Starts a break now (the menu can, even while breaks are paused).
    func takeBreak() {
        guard overlay == nil else { return }
        let overlay = BreakOverlay(length: breakLength, chime: chime)
        overlay.onEnd = { [weak self] completed in
            guard let self else { return }
            self.overlay = nil
            self.schedule.restart(at: Self.now)
            Log.write(completed ? "break: done" : "break: skipped")
            self.onChange?()
        }
        self.overlay = overlay
        Log.write("break: start")
        overlay.show()
        onChange?()
    }

    func pause(for seconds: TimeInterval) {
        schedule.pause(until: Self.now + seconds)
        wasPaused = true
        onChange?()
    }

    func resume() {
        schedule.resume(at: Self.now)
        wasPaused = false
        onChange?()
    }

    var isOnBreak: Bool { overlay != nil }

    /// When breaks come back on; nil while they're on.
    var pausedUntil: Date? {
        guard let until = schedule.pausedUntil, schedule.isPaused(at: Self.now) else { return nil }
        return Date(timeIntervalSinceReferenceDate: until)
    }

    /// Screen time left before the next break.
    var nextBreakIn: TimeInterval { schedule.remaining(at: Self.now) }
}

/// Debug builds say what happens on stderr (the test script reads it).
/// Release builds log nothing.
enum Log {
    static func write(_ message: @autoclosure () -> String) {
        #if DEBUG
        FileHandle.standardError.write(Data("yonder: \(message())\n".utf8))
        #endif
    }
}
