import Foundation

/// "Design me a workout": what you'd like to train, your goal and your time become a full workout,
/// fitted to your gear, sore spots and what your muscles have already done this week.
public struct DesignRequest: Codable, Equatable, Sendable {
    public enum Focus: String, Codable, CaseIterable, Sendable {
        case fullBody, upper, lower, push, pull, arms, core, conditioning, muscles
        public var name: String {
            switch self {
            case .fullBody: return "Full body"
            case .upper: return "Upper body"
            case .lower: return "Legs and glutes"
            case .push: return "Push (chest, shoulders, triceps)"
            case .pull: return "Pull (back, lats, biceps)"
            case .arms: return "Arms and shoulders"
            case .core: return "Core and abs"
            case .conditioning: return "Conditioning (sweat)"
            case .muscles: return "Pick muscles"
            }
        }
        public var short: String {
            switch self {
            case .fullBody: return "Full Body"
            case .upper: return "Upper"
            case .lower: return "Legs"
            case .push: return "Push"
            case .pull: return "Pull"
            case .arms: return "Arms"
            case .core: return "Core"
            case .conditioning: return "Conditioning"
            case .muscles: return "Custom"
            }
        }
    }

    public enum Goal: String, Codable, CaseIterable, Sendable {
        case strength, muscle, burn
        public var name: String {
            switch self {
            case .strength: return "Get stronger"
            case .muscle: return "Build muscle"
            case .burn: return "Burn and sweat"
            }
        }
    }

    public var focus: Focus
    public var goal: Goal
    public var minutes: Int
    /// For `.muscles`.
    public var muscles: Set<Muscle>
    /// Changes the picks ("Shuffle").
    public var seed: Int
    /// Conditioning to finish with (nil: none).
    public var conditioning: CardioMenu.Group?

    public init(focus: Focus = .fullBody, goal: Goal = .muscle, minutes: Int = 45, muscles: Set<Muscle> = [], seed: Int = 0,
                conditioning: CardioMenu.Group? = nil) {
        self.focus = focus; self.goal = goal; self.minutes = minutes; self.muscles = muscles; self.seed = seed
        self.conditioning = conditioning
    }

    public var targets: [Muscle] {
        switch focus {
        case .fullBody: return [.quads, .back, .chest, .hamstrings, .shoulders, .glutes, .lats, .core]
        case .upper: return [.chest, .back, .shoulders, .lats, .biceps, .triceps]
        case .lower: return [.quads, .hamstrings, .glutes, .core]
        case .push: return [.chest, .shoulders, .triceps]
        case .pull: return [.back, .lats, .biceps]
        case .arms: return [.biceps, .triceps, .shoulders]
        case .core: return [.core]
        case .conditioning: return [.quads, .glutes, .shoulders, .core, .back]
        case .muscles: return Muscle.allCases.filter { muscles.contains($0) }
        }
    }
}

public enum WorkoutDesigner {
    public struct Result: Equatable, Sendable {
        public var workout: CustomWorkout
        public var notes: [String]
    }

    /// Big lifts first, small ones last.
    static func rank(_ category: String) -> Int {
        switch Catalog.family(category) {
        case "main": return 0
        case "squatvar", "benchvar", "dlvar", "olyvar", "power": return 1
        case "landmine", "row", "pull", "lats", "quad", "hinge", "chest": return 2
        case "full", "jumps", "ropes": return 3
        case "delt", "bicep", "tricep", "trx": return 4
        default: return 5
        }
    }

    static let burnCategories: Set<String> = ["full", "ropes", "jumps", "core", "abs", "hold"]

    /// Minutes one exercise takes at this goal (sets × (work + rest)).
    static func minutesEach(_ goal: DesignRequest.Goal, main: Bool) -> Double {
        switch goal {
        case .strength: return main ? 13 : 7
        case .muscle: return main ? 8 : 5.5
        case .burn: return 3.5
        }
    }

    public static func design(_ r: DesignRequest, catalog: Catalog = .bundled, gear: GearProfile = .standard,
                              sore: Set<BodyArea> = [], recent: [Muscle: Double] = [:], week: [Muscle: Double] = [:]) -> Result {
        var notes: [String] = []
        // Muscles worked hard in the last 48 hours rest unless you picked them yourself.
        var targets = r.targets
        let tired = targets.filter { (recent[$0] ?? 0) >= 6 }
        if r.focus != .muscles, !tired.isEmpty, tired.count < targets.count {
            targets.removeAll { tired.contains($0) }
            notes.append("Easy on " + tired.map { $0.name.lowercased() }.joined(separator: ", ") + ": worked hard in the last 2 days.")
        }
        // Fewest sets this week goes first.
        targets.sort { (week[$0] ?? 0) < (week[$1] ?? 0) }
        if let low = targets.first, (week[low] ?? 0) < MuscleMap.low, r.focus != .conditioning, r.focus != .core {
            notes.append("\(low.name) gets priority: \(Int((week[low] ?? 0).rounded())) sets this week so far.")
        }

        let pool = (catalog.mainLifts + catalog.accessories).filter { ex in
            gear.has(ex) && PainMap.loads(ex).isDisjoint(with: sore) && ex.unit != .min && ex.unit != .rounds
                && (r.goal != .strength || ex.unit == .reps)
        }
        if !sore.isEmpty { notes.append("Nothing that loads your " + sore.map { $0.name.lowercased() }.sorted().joined(separator: ", ") + ".") }

        var budget = Double(max(15, r.minutes) - 5)   // 5 minutes of warm-up
        // Conditioning first takes its share of the time (up to all of it for a conditioning-only day).
        var cardio: [CustomWorkout.CardioPick] = []
        if let group = r.conditioning ?? (r.focus == .conditioning ? .burn : nil) {
            let options = CardioMenu.options(group, gear: gear)
            if !options.isEmpty {
                let o = options[(r.seed + group.rawValue.count) % options.count]
                let share = r.focus == .conditioning ? budget : budget * 0.4
                var rounds = o.defaultRounds
                while rounds > 1 && Double(o.minutes(rounds: rounds)) > share { rounds -= 1 }
                cardio.append(.init(name: o.name, rounds: rounds))
                budget -= Double(o.minutes(rounds: rounds))
                notes.append("Finishes with \(o.name): about \(o.minutes(rounds: rounds)) min.")
            }
        }
        let minLifts = budget >= 8 ? 2 : 0
        var picked: [Exercise] = []
        var used = Set<String>()
        var spent = 0.0
        var round = 0
        while spent < budget - 2 || picked.count < minLifts, budget >= 4, round < 12, picked.count < 10 {
            var addedThisRound = false
            for (ti, m) in targets.enumerated() {
                let candidates = pool.filter { ex in
                    !used.contains(ex.id) && (MuscleMap.work(ex)[m] ?? 0) >= 0.75
                        && (r.goal != .burn || burnCategories.contains(Catalog.family(ex.category)) || ex.eq == .kb || ex.unit == .sec || r.focus != .conditioning)
                }
                .sorted { a, b in
                    let ra = rank(a.category), rb = rank(b.category)
                    if r.goal == .burn { return (burnCategories.contains(Catalog.family(a.category)) ? 0 : 1, a.id) < (burnCategories.contains(Catalog.family(b.category)) ? 0 : 1, b.id) }
                    return ra != rb ? ra < rb : a.id < b.id
                }
                guard !candidates.isEmpty else { continue }
                // Shuffle picks among the best few of the same rank.
                let best = candidates.filter { rank($0.category) == rank(candidates[0].category) }
                let pick = best[(r.seed + ti + round * 3) % best.count]
                let isMain = picked.isEmpty && pick.category == "main"
                let cost = minutesEach(r.goal, main: isMain)
                if spent + cost > budget + 2 && picked.count >= minLifts { continue }
                picked.append(pick)
                used.insert(pick.id)
                // A lift covering two targets counts for both (bench: chest and triceps).
                spent += cost
                addedThisRound = true
                if (spent >= budget - 2 && picked.count >= minLifts) || picked.count >= 10 { break }
            }
            if !addedThisRound { break }
            round += 1
        }
        picked.sort { rank($0.category) < rank($1.category) }
        if r.goal == .burn { picked.sort { ($0.unit == .sec ? 1 : 0, $0.id) < ($1.unit == .sec ? 1 : 0, $1.id) } }

        var mainDone = false
        let items: [CustomWorkout.Item] = picked.map { ex in
            let main = !mainDone && ex.category == "main"
            if main { mainDone = true }
            switch r.goal {
            case .strength:
                return main ? .init(exerciseID: ex.id, sets: 4, low: 4, high: 6, rest: 150)
                            : .init(exerciseID: ex.id, sets: 3, low: 6, high: 8, rest: 90)
            case .muscle:
                if ex.unit == .sec { return .init(exerciseID: ex.id, sets: 3, low: 30, high: 45, rest: 45) }
                return main ? .init(exerciseID: ex.id, sets: 4, low: 6, high: 8, rest: 120)
                            : .init(exerciseID: ex.id, sets: 3, low: 8, high: 12, rest: 75)
            case .burn:
                if ex.unit == .sec { return .init(exerciseID: ex.id, sets: 3, low: 30, high: 40, rest: 30) }
                if ex.unit == .yd { return .init(exerciseID: ex.id, sets: 3, low: Program.carryYards, high: Program.carryYards, rest: 30) }
                return .init(exerciseID: ex.id, sets: 3, low: 12, high: 15, rest: 30)
            }
        }
        if r.goal == .burn { notes.append("Move from one to the next with short rests: keep your heart rate up.") }
        let name = "\(r.focus.short) · \(r.goal.name) · \(r.minutes) min"
        return Result(workout: CustomWorkout(name: name, items: items, cardio: cardio.isEmpty ? nil : cardio), notes: notes)
    }
}
