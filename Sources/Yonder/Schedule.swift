import Foundation

/// When the next break is due. Bookkeeping only, with no timers or clock of
/// its own, so it can be tested: every call passes the time (in seconds) and
/// how long the keyboard and mouse have been idle.
///
/// Only time at the Mac counts toward a break. Time away rests your eyes, so
/// after a long idle the count starts over. (BreakController also starts it
/// over after sleep, and while the screen is locked or the displays are off.)
struct Schedule {
    /// Screen time between two breaks.
    var every: TimeInterval
    /// No keyboard or mouse input for this long means you've stepped away.
    /// Less than that (reading, say) still counts as screen time.
    var awayAfter: TimeInterval

    /// When the current stretch of screen time began.
    private(set) var since: TimeInterval
    /// Breaks are off until this time; nil while they're on.
    private(set) var pausedUntil: TimeInterval?

    init(every: TimeInterval, awayAfter: TimeInterval, now: TimeInterval) {
        self.every = every
        self.awayAfter = awayAfter
        since = now
    }

    /// Starts a fresh stretch: after a break, a skipped one, or time away.
    mutating func restart(at now: TimeInterval) {
        since = now
    }

    mutating func pause(until time: TimeInterval) {
        pausedUntil = time
    }

    /// Breaks back on, with a full stretch before the next one.
    mutating func resume(at now: TimeInterval) {
        pausedUntil = nil
        since = now
    }

    func isPaused(at now: TimeInterval) -> Bool {
        guard let pausedUntil else { return false }
        return now < pausedUntil
    }

    /// Whether a break is due. Keeps the books as well: paused time and time
    /// away don't count, and a pause that has run out ends here.
    mutating func isDue(now: TimeInterval, idle: TimeInterval) -> Bool {
        // The clock was set back: count on from here, or the next break would
        // be that much later.
        if now < since { since = now }
        if let pausedUntil {
            if now < pausedUntil {
                since = now
            } else {
                resume(at: now)
            }
            return false
        }
        if idle >= awayAfter {
            since = now
            return false
        }
        return now - since >= every
    }

    /// Screen time left before the next break.
    func remaining(at now: TimeInterval) -> TimeInterval {
        max(0, every - (now - since))
    }
}
