import Foundation

/// How often breaks come and how long they last, as set in Settings. Kept
/// in the app's defaults (`~/Library/Preferences/app.yonder.breaks.plist`);
/// a value outside its range is brought back into it.
struct Timings: Equatable {
    static let everyKey = "everyMinutes"
    static let lengthKey = "breakSeconds"
    static let awayKey = "awayMinutes"

    /// Minutes of screen time between breaks.
    static let everyRange = 1...240
    /// Seconds a break lasts.
    static let lengthRange = 5...300
    /// Minutes without keyboard or mouse that count as away.
    static let awayRange = 1...120

    /// The 20-20-20 rule, with the 20 seconds rounded down to 15.
    static let standard: [String: Int] = [everyKey: 20, lengthKey: 15, awayKey: 5]

    /// All in seconds.
    var every: TimeInterval
    var length: TimeInterval
    var awayAfter: TimeInterval

    /// Makes the standard values the ones shown (and used) until changed.
    static func register(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: standard)
    }

    init(_ defaults: UserDefaults = .standard) {
        func value(_ key: String, _ range: ClosedRange<Int>) -> Int {
            let set = (defaults.object(forKey: key) as? NSNumber)?.intValue ?? Self.standard[key]!
            return min(max(set, range.lowerBound), range.upperBound)
        }
        every = TimeInterval(value(Self.everyKey, Self.everyRange) * 60)
        length = TimeInterval(value(Self.lengthKey, Self.lengthRange))
        awayAfter = TimeInterval(value(Self.awayKey, Self.awayRange) * 60)
    }
}
