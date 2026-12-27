import Foundation

// Plan finder (Dec 27): a long question list → the best program, days, length and session time,
// tailored (time cap, priority muscles, joint care, event), with the runners-up and why.
// Pure functions; the screen asks the questions and applies the result.

public enum PlanFinder {
    // MARK: Questions

    public enum Aim: String, Codable, CaseIterable, Sendable, Identifiable {
        case loseFat, buildMuscle, stronger, endurance, athletic, health, specificLift, event, look, duty
        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .loseFat: return "Lose fat"
            case .buildMuscle: return "Build muscle"
            case .stronger: return "Get stronger"
            case .endurance: return "Better cardio / VO2 max"
            case .athletic: return "Jump higher, move faster"
            case .health: return "Health and longevity"
            case .specificLift: return "Raise one lift"
            case .event: return "Train for an event"
            case .look: return "Look good on camera"
            case .duty: return "Fit for duty / fight shape"
            }
        }
    }

    public enum Lift: String, Codable, CaseIterable, Sendable, Identifiable {
        case squat, bench, deadlift, olympic
        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .squat: return "Squat"
            case .bench: return "Bench press"
            case .deadlift: return "Deadlift"
            case .olympic: return "Cleans and snatches"
            }
        }
    }

    public enum Experience: Int, Codable, CaseIterable, Sendable, Identifiable {
        case new, some, experienced, veteran
        public var id: Int { rawValue }
        public var name: String {
            switch self {
            case .new: return "New (under 6 months)"
            case .some: return "Some (6 months to 2 years)"
            case .experienced: return "Experienced (2 to 5 years)"
            case .veteran: return "Veteran (5+ years)"
            }
        }
    }

    public enum Recent: Int, Codable, CaseIterable, Sendable, Identifiable {
        case none, light, regular
        public var id: Int { rawValue }
        public var name: String {
            switch self {
            case .none: return "Hardly at all"
            case .light: return "1-2 times a week"
            case .regular: return "3+ times a week"
            }
        }
    }

    public enum Style: String, Codable, CaseIterable, Sendable, Identifiable {
        case barbell, dumbbellsKB, circuits, boxing, running, bodyweight, olympic
        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .barbell: return "Heavy barbell lifts"
            case .dumbbellsKB: return "Dumbbells and kettlebells"
            case .circuits: return "Fast circuits"
            case .boxing: return "Heavy bag / boxing"
            case .running: return "Running / treadmill"
            case .bodyweight: return "Bodyweight and TRX"
            case .olympic: return "Cleans and snatches"
            }
        }
    }

    public enum Level: Int, Codable, CaseIterable, Sendable, Identifiable {
        case low, medium, high
        public var id: Int { rawValue }
    }

    public enum Place: String, Codable, CaseIterable, Sendable, Identifiable {
        case gym, minimal, none
        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .gym: return "My home gym (as set in Equipment)"
            case .minimal: return "A few dumbbells or kettlebells"
            case .none: return "No equipment / travelling"
            }
        }
    }

    public enum Weight: String, Codable, CaseIterable, Sendable, Identifiable {
        case lose, keep, gain
        public var id: String { rawValue }
        public var name: String {
            switch self {
            case .lose: return "Lose weight"
            case .keep: return "Stay about the same"
            case .gain: return "Gain (muscle)"
            }
        }
    }

    public enum AgeBand: Int, Codable, CaseIterable, Sendable, Identifiable {
        case under30, thirties, forties, fifties, sixtyPlus
        public var id: Int { rawValue }
        public var name: String { ["Under 30", "30-39", "40-49", "50-59", "60+"][rawValue] }
    }

    public struct Answers: Codable, Equatable, Sendable {
        public var aim: Aim = .loseFat
        public var secondAim: Aim? = nil
        public var lift: Lift? = nil
        public var event: RaceEvent.Kind? = nil
        public var eventDate: Date? = nil
        public var experience: Experience = .some
        public var recent: Recent = .light
        public var age: AgeBand = .forties
        public var days: Int = 4
        public var minutes: Int = 45
        /// Weeks to commit (4-12), or nil = "you pick".
        public var weeks: Int? = nil
        public var styles: Set<Style> = []
        public var dislikes: Set<Style> = []
        /// How much conditioning you want (low: minimal, high: lots).
        public var cardio: Level = .medium
        /// How hard (low: easy-going, high: "I want to grind").
        public var intensity: Level = .medium
        public var joints: Set<BodyArea> = []
        public var sleep: Level = .medium
        public var stress: Level = .medium
        public var weight: Weight = .lose
        public var place: Place = .gym
        /// Same lifts every week to track progress (true) or lots of variety (false).
        public var sameLifts: Bool = true
        public var priority: Set<Muscle> = []
        public init() {}
    }

    // MARK: Program profiles

    struct Profile {
        var aims: [Aim: Double]
        var styles: Set<Style>
        /// 0 none, 1 some, 2 a lot.
        var cardio: Int
        /// 0 easy on joints, 2 heavy on them.
        var jointLoad: Int
        var minExperience: Experience = .new
        var variety: Bool = false
        var needs: (GearProfile) -> Bool = { $0.barbell }
        var noGear: Bool = false
    }

    static func profile(_ id: ProgramID) -> Profile {
        switch id {
        case .custom:
            return Profile(aims: [:], styles: [], cardio: 1, jointLoad: 1, needs: { _ in true })
        case .hybrid12:
            return Profile(aims: [.loseFat: 3, .health: 2, .stronger: 1.5, .look: 1.5], styles: [.barbell, .dumbbellsKB, .circuits, .running], cardio: 1, jointLoad: 1)
        case .engineStrength:
            return Profile(aims: [.endurance: 2.5, .stronger: 2.5, .duty: 2, .event: 1.5], styles: [.barbell, .dumbbellsKB, .running, .circuits], cardio: 2, jointLoad: 1, minExperience: .some)
        case .define45:
            return Profile(aims: [.buildMuscle: 2.5, .look: 2.5, .loseFat: 1.5, .stronger: 1], styles: [.barbell, .dumbbellsKB], cardio: 1, jointLoad: 1)
        case .strengthBoxing:
            return Profile(aims: [.duty: 3, .athletic: 2, .loseFat: 1.5, .stronger: 1], styles: [.boxing, .barbell, .olympic], cardio: 2, jointLoad: 1, minExperience: .some, needs: { $0.bag })
        case .screenReady:
            return Profile(aims: [.look: 3.5, .buildMuscle: 2, .loseFat: 2], styles: [.barbell, .dumbbellsKB], cardio: 1, jointLoad: 1, minExperience: .some)
        case .agentCircuits:
            return Profile(aims: [.loseFat: 2.5, .athletic: 1.5, .health: 2, .duty: 1.5], styles: [.circuits, .dumbbellsKB, .bodyweight, .boxing], cardio: 2, jointLoad: 0, variety: true)
        case .vo2Max:
            return Profile(aims: [.endurance: 3.5, .health: 2, .event: 1.5], styles: [.running, .circuits], cardio: 2, jointLoad: 0, needs: { $0.treadmill || $0.bag })
        case .ripped:
            return Profile(aims: [.loseFat: 3, .look: 3, .buildMuscle: 1.5], styles: [.barbell, .dumbbellsKB, .circuits], cardio: 1, jointLoad: 1, minExperience: .some)
        case .squatFocus:
            return Profile(aims: [.specificLift: 3, .stronger: 2], styles: [.barbell], cardio: 0, jointLoad: 2, minExperience: .some)
        case .benchFocus:
            return Profile(aims: [.specificLift: 3, .stronger: 2], styles: [.barbell], cardio: 0, jointLoad: 2, minExperience: .some, needs: { $0.barbell && $0.bench })
        case .deadliftFocus:
            return Profile(aims: [.specificLift: 3, .stronger: 2], styles: [.barbell], cardio: 0, jointLoad: 2, minExperience: .some)
        case .olympic:
            return Profile(aims: [.specificLift: 3, .athletic: 2.5], styles: [.olympic, .barbell], cardio: 0, jointLoad: 2, minExperience: .experienced)
        case .hyroxPrep:
            return Profile(aims: [.event: 3, .endurance: 2.5, .duty: 1.5], styles: [.running, .circuits, .dumbbellsKB], cardio: 2, jointLoad: 1, minExperience: .some, needs: { $0.treadmill })
        case .kettlebellStrong:
            return Profile(aims: [.loseFat: 2, .stronger: 1.5, .health: 2, .athletic: 1.5], styles: [.dumbbellsKB], cardio: 1, jointLoad: 0, needs: { !$0.kettlebells.isEmpty })
        case .pureSize:
            return Profile(aims: [.buildMuscle: 3.5, .look: 1.5], styles: [.barbell, .dumbbellsKB], cardio: 0, jointLoad: 1, minExperience: .some)
        case .busyThirty:
            return Profile(aims: [.health: 2, .stronger: 1.5, .loseFat: 1.5], styles: [.barbell, .dumbbellsKB], cardio: 1, jointLoad: 1)
        case .builtToLast:
            return Profile(aims: [.health: 3.5, .stronger: 1.5, .endurance: 1.5], styles: [.barbell, .dumbbellsKB, .running], cardio: 1, jointLoad: 1)
        case .powerbuilding:
            return Profile(aims: [.stronger: 3, .buildMuscle: 2.5], styles: [.barbell], cardio: 0, jointLoad: 2, minExperience: .experienced)
        case .athleticPower:
            return Profile(aims: [.athletic: 3.5, .stronger: 1.5, .duty: 1], styles: [.olympic, .barbell, .running], cardio: 1, jointLoad: 2, minExperience: .some)
        case .anywhereStrong:
            return Profile(aims: [.health: 1.5, .loseFat: 1.5], styles: [.bodyweight, .circuits], cardio: 1, jointLoad: 0, needs: { _ in true }, noGear: true)
        case .tactical:
            return Profile(aims: [.duty: 3.5, .endurance: 2, .stronger: 1.5], styles: [.running, .barbell, .bodyweight], cardio: 2, jointLoad: 1, minExperience: .some)
        case .jointFriendly:
            return Profile(aims: [.stronger: 1.5, .health: 2.5, .buildMuscle: 1], styles: [.dumbbellsKB, .bodyweight], cardio: 1, jointLoad: 0, needs: { $0.landmine || !$0.dumbbells.isEmpty })
        }
    }

    // MARK: Result

    public struct Pick: Equatable, Sendable, Identifiable {
        public var program: ProgramID
        public var score: Double
        public var reasons: [String]
        /// Where it doesn't fit your answers.
        public var issues: [String] = []
        /// Issues bad enough that a made-to-measure plan is better.
        public var bigIssues: Int = 0
        public var id: String { program.rawValue }
    }

    public struct Plan: Equatable, Sendable {
        public var program: ProgramID
        public var days: Int
        public var length: Int
        /// Session cap for "Time today" (nil: the full sessions fit).
        public var minutes: Int?
        /// Typical full session length for this program and days.
        public var typicalMinutes: Int
        public var priority: [Muscle]
        public var joints: [BodyArea]
        public var reasons: [String]
        public var tailoring: [String]
        public var cautions: [String]
        public var alternatives: [Pick]
        /// Setting the event countdown (event aim with a date).
        public var event: RaceEvent.Kind?
        public var eventDate: Date?
        /// A program made from your answers (always offered).
        public var made: MadePlan
        /// True when none of the built-in programs fits well, so `program` is `.custom`.
        public var madeIsBest: Bool
        /// Why the best built-in program wasn't good enough (when `madeIsBest`).
        public var issues: [String]
        /// The best built-in program's own plan values (for "use it anyway").
        public var bestBuiltIn: ProgramID
    }

    // MARK: Scoring

    /// Typical session minutes (week 1, average over the week).
    public static func typicalMinutes(_ id: ProgramID, days: Int, gear: GearProfile, catalog: Catalog = .bundled) -> Int {
        let s = ProgramPreview.sessions(id, days: days, length: 12, week: 1, gear: gear, catalog: catalog)
        guard !s.isEmpty else { return 45 }
        return s.map(TimeBox.minutes).reduce(0, +) / s.count
    }

    static func effectiveGear(_ a: Answers, gear: GearProfile) -> GearProfile {
        switch a.place {
        case .gym: return gear
        case .minimal:
            var g = gear
            g.barbell = false; g.bench = gear.bench; g.landmine = false; g.bag = false; g.treadmill = false
            if g.dumbbells.isEmpty && g.kettlebells.isEmpty { g.dumbbells = [10, 15, 20, 25] }
            return g
        case .none:
            var g = gear
            g.barbell = false; g.bench = false; g.landmine = false; g.bag = false; g.treadmill = false
            g.dumbbells = []; g.kettlebells = []; g.ropes = false
            return g
        }
    }

    public static func rank(_ a: Answers, gear: GearProfile, catalog: Catalog = .bundled) -> [Pick] {
        let g = effectiveGear(a, gear: gear)
        let days = min(5, max(3, a.days))
        return ProgramID.allCases.filter { $0 != .custom }.compactMap { id -> Pick? in
            let p = profile(id)
            var score = 0.0
            var why: [String] = []
            // Gear first: a program you can't do is out (the no-gear program is always possible).
            if !p.noGear && (a.place == .none || !p.needs(g)) {
                if a.place == .none { return nil }
                return nil
            }
            if a.place == .none && p.noGear { score += 6; why.append("Needs no equipment.") }
            // Goals.
            let main = p.aims[a.aim] ?? 0
            score += main * 3
            if main >= 3 { why.append("Built for \(a.aim.name.lowercased()).") }
            if let s = a.secondAim, let v = p.aims[s] { score += v * 1.5; if v >= 2 { why.append("Also good for \(s.name.lowercased()).") } }
            if a.aim == .specificLift || a.secondAim == .specificLift, let l = a.lift {
                let match: ProgramID = l == .squat ? .squatFocus : l == .bench ? .benchFocus : l == .deadlift ? .deadliftFocus : .olympic
                if id == match { score += 10; why.append("Trains your \(l.name.lowercased()) 3-4 times a week.") }
                else if p.aims[.specificLift] != nil { score -= 6 }
            }
            if a.aim == .event || a.secondAim == .event, let e = a.event {
                let match: ProgramID = e == .hyrox ? .hyroxPrep : e.program
                if id == match { score += 9; why.append("Best fit for a \(e.name).") }
            }
            // Likes and dislikes.
            let liked = p.styles.intersection(a.styles)
            score += Double(liked.count) * 1.5
            if !liked.isEmpty { why.append("Uses what you like: " + liked.map { $0.name.lowercased() }.sorted().joined(separator: ", ") + ".") }
            let hated = p.styles.intersection(a.dislikes)
            score -= Double(hated.count) * 3
            // Conditioning.
            score -= Double(abs(p.cardio - a.cardio.rawValue)) * 2
            if p.cardio == a.cardio.rawValue && a.cardio != .medium { why.append(a.cardio == .high ? "Plenty of conditioning." : "Light on cardio.") }
            // Experience.
            if a.experience.rawValue < p.minExperience.rawValue {
                score -= Double(p.minExperience.rawValue - a.experience.rawValue) * 4
            }
            if a.recent == .none && p.jointLoad == 2 { score -= 2 }
            // Joints and age.
            if !a.joints.isEmpty {
                score -= Double(p.jointLoad) * Double(min(3, a.joints.count)) * 1.5
                if p.jointLoad == 0 { score += 3; why.append("Easy on your " + a.joints.map { $0.name.lowercased() }.sorted().joined(separator: " and ") + ".") }
            }
            if a.age.rawValue >= AgeBand.fifties.rawValue {
                if id == .builtToLast || id == .jointFriendly { score += 3; why.append("Made for training well into later decades.") }
                if p.jointLoad == 2 { score -= 2 }
            }
            // Recovery: poor sleep or high stress favour less hard volume.
            let strain = (a.sleep == .low ? 1 : 0) + (a.stress == .high ? 1 : 0)
            if strain > 0 && p.jointLoad == 2 && p.cardio == 0 { score -= Double(strain) }
            // Intensity.
            if a.intensity == .high, [.powerbuilding, .engineStrength, .ripped, .hyroxPrep, .tactical, .hybrid12].contains(id) { score += 1.5 }
            if a.intensity == .low, [.busyThirty, .builtToLast, .jointFriendly, .kettlebellStrong].contains(id) { score += 1.5 }
            // Time.
            let typical = typicalMinutes(id, days: id.dayOptions.contains(days) ? days : id.defaultDays, gear: g, catalog: catalog)
            if typical > a.minutes + 15 { score -= Double(typical - a.minutes) / 10 }
            if a.minutes <= 30 && id == .busyThirty { score += 5; why.append("Sessions are about 30 minutes.") }
            if typical <= a.minutes + 5 { score += 1 }
            // Days.
            if !id.dayOptions.contains(days) { score -= 3 }
            // Weight direction.
            if a.weight == .lose, (p.aims[.loseFat] ?? 0) >= 2 { score += 1.5 }
            if a.weight == .gain, (p.aims[.buildMuscle] ?? 0) >= 2 { score += 1.5 }
            // Variety.
            if !a.sameLifts && p.variety { score += 1.5; why.append("Lots of variety.") }
            if a.sameLifts && p.variety { score -= 1 }
            // Where it falls short of your answers.
            var issues: [String] = []
            var big = 0
            let goalFit = main >= 1.5 || (a.aim == .specificLift && score >= 30) || (a.aim == .event && why.contains { $0.hasPrefix("Best fit") })
            if !goalFit { issues.append("Not built mainly for \(a.aim.name.lowercased())."); big += 1 }
            if !hated.isEmpty { issues.append("Uses " + hated.map { $0.name.lowercased() }.sorted().joined(separator: ", ") + ", which you'd rather avoid."); big += 1 }
            if !a.joints.isEmpty && p.jointLoad == 2 { issues.append("Heavy on your " + a.joints.map { $0.name.lowercased() }.sorted().joined(separator: " and ") + "."); big += 1 }
            if typical > a.minutes + 15 { issues.append("Sessions run about \(typical) min; you have \(a.minutes).") }
            if a.experience.rawValue < p.minExperience.rawValue { issues.append("Made for more experienced lifters.") }
            if abs(p.cardio - a.cardio.rawValue) == 2 { issues.append(p.cardio > a.cardio.rawValue ? "Much more cardio than you want." : "Much less cardio than you want.") }
            if !id.dayOptions.contains(days) { issues.append("Doesn't run \(days) days a week."); big += 1 }
            if a.styles.count >= 2 && liked.isEmpty { issues.append("Uses none of what you enjoy.") }
            return Pick(program: id, score: score, reasons: why, issues: issues, bigIssues: big)
        }
        .sorted { $0.score != $1.score ? $0.score > $1.score : $0.program.rawValue < $1.program.rawValue }
    }

    /// The full plan: the best program, set up for you.
    public static func plan(_ a: Answers, gear: GearProfile, now: Date = Date(), catalog: Catalog = .bundled) -> Plan? {
        let ranked = rank(a, gear: gear, catalog: catalog)
        guard let best = ranked.first else { return nil }
        let id = best.program
        let g = effectiveGear(a, gear: gear)
        let days = id.dayOptions.contains(a.days) ? a.days : (id.dayOptions.contains(min(5, max(3, a.days))) ? min(5, max(3, a.days)) : id.defaultDays)
        var tailoring: [String] = []
        var cautions: [String] = []

        // Length: the event date, your commitment, or what suits your experience.
        var length: Int
        if (a.aim == .event || a.secondAim == .event), let d = a.eventDate {
            let weeks = Int(d.timeIntervalSince(now) / 604_800)
            length = ProgramLength.valid(min(12, max(4, weeks / 2 * 2)))
            tailoring.append("\(length) weeks so the program ends on your event (\(max(0, weeks)) weeks away).")
            if weeks < 4 { cautions.append("Your event is under 4 weeks away: expect mostly sharpening, not big gains.") }
        } else if let w = a.weeks {
            length = ProgramLength.valid(w)
        } else {
            length = a.experience == .new || a.recent == .none ? 8 : 12
            tailoring.append(length == 8 ? "8 weeks: a full block that's easier to finish when you're starting out." : "The full 12 weeks: three phases, the best results.")
        }
        if length == 4 { cautions.append("4 weeks gets you going; strength and body changes really show from 8 weeks.") }

        // Time.
        let typical = typicalMinutes(id, days: days, gear: g, catalog: catalog)
        var minutes: Int? = nil
        if typical > a.minutes + 5 {
            minutes = a.minutes
            tailoring.append("Sessions capped at \(a.minutes) minutes (they're about \(typical) in full). The app trims the least important work first.")
        }
        if days != a.days { tailoring.append("\(days) days a week (this program runs \(id.dayOptions.map(String.init).joined(separator: "/")) days).") }

        let priority = Array(a.priority).sorted { $0.rawValue < $1.rawValue }
        if !priority.isEmpty {
            tailoring.append("An extra set on " + priority.map { $0.name.lowercased() }.joined(separator: ", ") + " most sessions.")
        }
        let joints = Array(a.joints).sorted { $0.rawValue < $1.rawValue }
        if !joints.isEmpty {
            tailoring.append("Training around your " + joints.map { $0.name.lowercased() }.joined(separator: " and ") + ": lifts that load it are swapped (you can clear this any time on Today).")
        }
        if a.place == .none { tailoring.append("Equipment-free: switch back to a gym program when you're home (Plan > Programs).") }

        // Cautions.
        if a.sleep == .low { cautions.append("Under 6 hours of sleep caps your progress more than any program. Aim for 7+.") }
        if a.stress == .high && a.intensity == .high { cautions.append("High stress plus grinding: the weekly check-in will ease the week when you're run down.") }
        if a.experience == .new { cautions.append("New to lifting: start lighter than you think for 2 weeks and learn each move (tap ⓘ for how-tos).") }
        if a.days >= 6 { cautions.append("6+ days: programs run up to 5. Use the extra days for walks, Zone 2 or the sauna.") }
        if a.weight == .gain && (profile(id).aims[.loseFat] ?? 0) >= 3 { cautions.append("This program leans toward fat loss; eat at or above maintenance to gain.") }

        var reasons = best.reasons
        if reasons.isEmpty { reasons = ["The best overall match for your answers."] }
        let made = PlanMaker.make(a, gear: gear, now: now, catalog: catalog)
        let isEvent = a.aim == .event || a.secondAim == .event
        var plan = Plan(program: id, days: days, length: length, minutes: minutes, typicalMinutes: typical,
                        priority: priority, joints: joints, reasons: reasons, tailoring: tailoring, cautions: cautions,
                        alternatives: Array(ranked.dropFirst().prefix(3)),
                        event: isEvent ? a.event : nil, eventDate: isEvent ? a.eventDate : nil,
                        made: made, madeIsBest: false, issues: best.issues, bestBuiltIn: id)
        if best.bigIssues >= 1 || best.issues.count >= 2 {
            plan = useMade(plan, answers: a)
            plan.alternatives = Array(ranked.prefix(3))
        }
        return plan
    }

    /// The same plan, switched to the made-to-measure program.
    public static func useMade(_ p: Plan, answers a: Answers) -> Plan {
        var q = p
        q.program = .custom
        q.days = p.made.days.count
        q.minutes = nil
        let times = p.made.days.isEmpty ? [] : PlanMaker.minutes(p.made, gear: .standard, catalog: .bundled)
        q.typicalMinutes = times.isEmpty ? a.minutes : times.reduce(0, +) / times.count
        q.madeIsBest = true
        q.reasons = ["None of the built-in programs fits you well, so this one was built from your answers."] + p.made.notes
        q.tailoring = p.tailoring.filter { !$0.hasPrefix("Sessions capped") && !$0.contains("days a week (this program") }
        return q
    }

    // MARK: Priority muscles in each session

    /// One extra set on up to two accessories that mainly train a priority muscle (never on light days,
    /// never on logged items). Runs before `AdjustCap`, so a lift never goes more than one set past its plan.
    @discardableResult
    public static func prioritize(_ s: inout Session, muscles: Set<Muscle>, keep: Set<String>, catalog: Catalog = .bundled) -> [String] {
        guard !muscles.isEmpty, !s.isLightDay else { return [] }
        var notes: [String] = []
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices where notes.count < 2 {
                let item = s.blocks[bi].items[ii]
                guard item.kind == .accessory, !keep.contains(item.key), let id = item.exerciseID,
                      let ex = catalog.exercise(id), let m = SwapOptions.mainMuscle(ex), muscles.contains(m) else { continue }
                s.blocks[bi].items[ii].sets += 1
                notes.append("+1 set of \(item.name) (\(m.name.lowercased()) is a priority).")
            }
        }
        return notes
    }
}
