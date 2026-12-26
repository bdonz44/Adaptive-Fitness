import Foundation

/// Switches for the v2 adaptive layer (spec: "New adaptive features").
/// Each piece ships behind its own switch so it can be turned off.
public struct AdaptiveSettings: Codable, Equatable, Sendable {
    /// 1. Effort-based progression: the Easy / Solid / Grinder call on a lift
    /// (stored as reps in reserve) changes how far the weight moves next time.
    public var effortProgression: Bool
    /// 2. Time-boxed sessions: the "Time today" picker trims the session to fit.
    public var timeBox: Bool
    /// 4. Missed-day re-entry: lighter first sessions back after 7+ days off.
    public var reEntry: Bool
    /// 8. The Sunday evening weekly review notification.
    public var weeklyReview: Bool
    /// 6. Nutrition numbers: protein target and calorie calls from the weight trend.
    public var nutrition: Bool
    /// Plateau breaker: a stuck main lift gets 3 sessions of heavy triples instead of a 5% drop.
    public var plateauBreaker: Bool
    /// Interval paces (treadmill speed and incline) progress like lift weights.
    public var intervalPace: Bool
    /// Red WHOOP recovery moves a hard day back and puts an easier one first.
    public var recoveryPicksDay: Bool
    /// Muscles under 10 hard sets this week get an extra set on today's accessories.
    public var muscleBalance: Bool
    /// The round timer follows live heart rate: rest ends once you've recovered.
    public var heartIntervals: Bool
    /// The coach's weight change after a set goes straight onto the remaining sets (with Undo).
    public var liveAdjust: Bool
    /// The whole workout on the Lock Screen: next set and a Done button.
    public var lockScreenWorkout: Bool
    /// Three taps at the start of each week: a rough week trims accessories, a great one adds a main set.
    public var weeklyCheckIn: Bool
    /// Rest after a set follows how it went (and heart rate, for accessories).
    public var smartRest: Bool
    /// The finisher grows or shrinks with how hard the session has been (live heart rate).
    public var loadFinisher: Bool
    /// Accessory volume follows the weight trend (fewer sets losing fast, more when holding/gaining).
    public var trendVolume: Bool
    /// Jumps before lifting on the first two leg days, and "drive up fast" on main lifts.
    public var powerPrimer: Bool
    /// Weeks 3, 7 and 11: the last main-lift set is as many reps as possible.
    public var amrapTopSets: Bool
    /// A skipped session's main lift comes back as 2 sets in the next session.
    public var missedRescue: Bool
    /// Raise max heart rate when you go past it (zones follow).
    public var learnMaxHR: Bool
    /// A warm-up list fitted to the day, the time and any sore spot.
    public var smartWarmup: Bool
    /// A low jump test takes a main set off today.
    public var jumpReadiness: Bool
    /// Cold garage: longer warm-up. Hot: shorter finisher (local weather).
    public var garageWeather: Bool
    /// Accessories you clearly dislike are swapped for ones you like.
    public var tasteLearning: Bool
    /// Plateau detective, injury warnings and tomorrow's recovery forecast.
    public var smartInsights: Bool

    public init(effortProgression: Bool = false, timeBox: Bool = false, reEntry: Bool = false, weeklyReview: Bool = false,
                nutrition: Bool = false, plateauBreaker: Bool = false, intervalPace: Bool = false,
                recoveryPicksDay: Bool = false, muscleBalance: Bool = false, heartIntervals: Bool = false,
                liveAdjust: Bool = false, lockScreenWorkout: Bool = false, weeklyCheckIn: Bool = false,
                smartRest: Bool = false, loadFinisher: Bool = false, trendVolume: Bool = false,
                powerPrimer: Bool = false, amrapTopSets: Bool = false, missedRescue: Bool = false,
                learnMaxHR: Bool = false, smartWarmup: Bool = false, jumpReadiness: Bool = false,
                garageWeather: Bool = false, tasteLearning: Bool = false, smartInsights: Bool = false) {
        self.jumpReadiness = jumpReadiness
        self.garageWeather = garageWeather
        self.tasteLearning = tasteLearning
        self.smartInsights = smartInsights
        self.powerPrimer = powerPrimer
        self.amrapTopSets = amrapTopSets
        self.missedRescue = missedRescue
        self.learnMaxHR = learnMaxHR
        self.smartWarmup = smartWarmup
        self.loadFinisher = loadFinisher
        self.trendVolume = trendVolume
        self.weeklyCheckIn = weeklyCheckIn
        self.smartRest = smartRest
        self.liveAdjust = liveAdjust
        self.lockScreenWorkout = lockScreenWorkout
        self.intervalPace = intervalPace
        self.recoveryPicksDay = recoveryPicksDay
        self.muscleBalance = muscleBalance
        self.heartIntervals = heartIntervals
        self.nutrition = nutrition
        self.plateauBreaker = plateauBreaker
        self.effortProgression = effortProgression
        self.timeBox = timeBox
        self.reEntry = reEntry
        self.weeklyReview = weeklyReview
    }

    /// A switch missing from older saved settings takes its starting value.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AdaptiveSettings.starting
        effortProgression = try c.decodeIfPresent(Bool.self, forKey: .effortProgression) ?? d.effortProgression
        timeBox = try c.decodeIfPresent(Bool.self, forKey: .timeBox) ?? d.timeBox
        reEntry = try c.decodeIfPresent(Bool.self, forKey: .reEntry) ?? d.reEntry
        weeklyReview = try c.decodeIfPresent(Bool.self, forKey: .weeklyReview) ?? d.weeklyReview
        nutrition = try c.decodeIfPresent(Bool.self, forKey: .nutrition) ?? d.nutrition
        plateauBreaker = try c.decodeIfPresent(Bool.self, forKey: .plateauBreaker) ?? d.plateauBreaker
        intervalPace = try c.decodeIfPresent(Bool.self, forKey: .intervalPace) ?? d.intervalPace
        recoveryPicksDay = try c.decodeIfPresent(Bool.self, forKey: .recoveryPicksDay) ?? d.recoveryPicksDay
        muscleBalance = try c.decodeIfPresent(Bool.self, forKey: .muscleBalance) ?? d.muscleBalance
        heartIntervals = try c.decodeIfPresent(Bool.self, forKey: .heartIntervals) ?? d.heartIntervals
        liveAdjust = try c.decodeIfPresent(Bool.self, forKey: .liveAdjust) ?? d.liveAdjust
        lockScreenWorkout = try c.decodeIfPresent(Bool.self, forKey: .lockScreenWorkout) ?? d.lockScreenWorkout
        weeklyCheckIn = try c.decodeIfPresent(Bool.self, forKey: .weeklyCheckIn) ?? d.weeklyCheckIn
        smartRest = try c.decodeIfPresent(Bool.self, forKey: .smartRest) ?? d.smartRest
        loadFinisher = try c.decodeIfPresent(Bool.self, forKey: .loadFinisher) ?? d.loadFinisher
        trendVolume = try c.decodeIfPresent(Bool.self, forKey: .trendVolume) ?? d.trendVolume
        powerPrimer = try c.decodeIfPresent(Bool.self, forKey: .powerPrimer) ?? d.powerPrimer
        amrapTopSets = try c.decodeIfPresent(Bool.self, forKey: .amrapTopSets) ?? d.amrapTopSets
        missedRescue = try c.decodeIfPresent(Bool.self, forKey: .missedRescue) ?? d.missedRescue
        learnMaxHR = try c.decodeIfPresent(Bool.self, forKey: .learnMaxHR) ?? d.learnMaxHR
        smartWarmup = try c.decodeIfPresent(Bool.self, forKey: .smartWarmup) ?? d.smartWarmup
        jumpReadiness = try c.decodeIfPresent(Bool.self, forKey: .jumpReadiness) ?? d.jumpReadiness
        garageWeather = try c.decodeIfPresent(Bool.self, forKey: .garageWeather) ?? d.garageWeather
        tasteLearning = try c.decodeIfPresent(Bool.self, forKey: .tasteLearning) ?? d.tasteLearning
        smartInsights = try c.decodeIfPresent(Bool.self, forKey: .smartInsights) ?? d.smartInsights
    }

    /// Everything off: the web app's rules exactly.
    public static let off = AdaptiveSettings()
    /// What a new install starts with.
    public static let starting = AdaptiveSettings(effortProgression: true, timeBox: true, reEntry: true, weeklyReview: true,
                                                     nutrition: true, plateauBreaker: true, intervalPace: true,
                                                     recoveryPicksDay: true, muscleBalance: true, heartIntervals: true,
                                                     liveAdjust: true, lockScreenWorkout: true, weeklyCheckIn: true,
                                                     smartRest: true, loadFinisher: true, trendVolume: true,
                                                     powerPrimer: true, amrapTopSets: true, missedRescue: true,
                                                     learnMaxHR: true, smartWarmup: true, jumpReadiness: true,
                                                     garageWeather: true, tasteLearning: true, smartInsights: true)
}

/// Effort-based progression (RIR) rules.
public enum EffortRules {
    /// What a finished lift's effort does to next time's weight.
    public enum Step: Equatable, Sendable {
        /// Existing rules: no effort logged, setting off, or a miss.
        case normal
        /// Top of the range with 3+ reps left: twice the usual jump.
        case double
        /// Top of the range but a grinder (0 left): same weight.
        case hold
        /// In range (not the top) with 3+ left: the usual jump anyway.
        case bump
    }

    public static func step(reading: SetReading, rir: Int?) -> Step {
        guard let rir, !reading.miss else { return .normal }
        if reading.hitAll {
            if rir >= 3 { return .double }
            if rir == 0 { return .hold }
            return .normal
        }
        return rir >= 3 ? .bump : .normal
    }

    /// Reps a logged set had left in it, counted toward the estimated max (capped at 3).
    public static func extraReps(_ rir: Int?) -> Int { min(max(rir ?? 0, 0), 3) }

    public static let doubleNote = "Top reps with plenty left. Double jump."
    public static let holdNote = "You ground out the top reps. Same weight: own it before it goes up."
    public static let bumpNote = "Easy in range. Going up anyway."
}
