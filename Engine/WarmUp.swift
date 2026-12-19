import Foundation

public struct WarmUpStep: Equatable, Sendable {
    /// Percent of work weight; nil for the empty bar.
    public var percent: Int?
    /// Nil until a work weight is typed in set 1.
    public var weight: Double?
    public var reps: Int
    /// "Empty bar × 10", "40% × 5" before a weight is typed; "135 × 5" after.
    public var label: String
    /// "empty bar" or "45 per side".
    public var plates: String?
}

public enum WarmUp {
    public static let restSeconds = 60
    public static let placeholderHint = "Type your work weight in set 1 and these fill in."

    /// Warm-up ramp for the main lift, built from the weight typed in set 1.
    public static func ramp(lift: String, workWeight: Double?) -> [WarmUpStep] {
        let deadlift = lift == "deadlift"
        let floor: Double = deadlift ? 95 : 45
        var template: [(percent: Int?, reps: Int)] = deadlift
            ? [(40, 5), (60, 3), (80, 2)]
            : [(nil, 10), (40, 5), (60, 3), (80, 2)]

        guard let work = workWeight, work > 0 else {
            return template.map { step in
                let label = step.percent.map { "\($0)% × \(step.reps)" } ?? "Empty bar × \(step.reps)"
                return WarmUpStep(percent: step.percent, weight: nil, reps: step.reps, label: label, plates: nil)
            }
        }

        if work >= 225 { template.append((90, 1)) }
        var steps: [WarmUpStep] = []
        var seen = Set<Double>()
        for step in template {
            let raw = step.percent.map { work * Double($0) / 100 } ?? 45
            let w = max(floor, Suggestions.round5(raw))
            if w >= work || seen.contains(w) { continue }
            seen.insert(w)
            steps.append(WarmUpStep(percent: step.percent, weight: w, reps: step.reps,
                                    label: "\(Fmt.lb(w)) × \(step.reps)", plates: plates(w)))
        }
        return steps
    }

    /// Saved with the session (key "_warmup") so warm-up pounds count. Never counts as work sets.
    public static let entryKey = "_warmup"

    /// The ticked warm-up steps as done sets (hand-edited weights win). Steps without a weight are skipped.
    public static func logged(_ steps: [WarmUpStep], ticks: [Int], edited: (Int) -> Double?) -> LoggedItem? {
        let sets: [LoggedSet] = Set(ticks).sorted().compactMap { i in
            guard steps.indices.contains(i), let w = edited(i) ?? steps[i].weight, w > 0 else { return nil }
            return LoggedSet(weight: w, reps: steps[i].reps, ticked: true)
        }
        return sets.isEmpty ? nil : LoggedItem(sets: sets)
    }

    /// "(W - 45) / 2 per side" or "empty bar".
    public static func plates(_ w: Double) -> String {
        if w <= 45 { return "empty bar" }
        return "\(Fmt.lb((w - 45) / 2)) per side"
    }
}

// MARK: - Warm-up sets you choose (Build your own)

/// One warm-up set in a plan: a percent of the work weight (nil: empty bar, or light for non-barbell) × reps.
public struct WarmUpSet: Codable, Equatable, Hashable, Sendable {
    public var percent: Int?
    public var reps: Int
    public init(percent: Int?, reps: Int) { self.percent = percent; self.reps = reps }
}

extension WarmUp {
    /// Warm-up set counts offered in the builder.
    public static let countChoices = [1, 2, 3, 4, 5]
    public static let percentChoices = [30, 40, 50, 60, 70, 75, 80, 85, 90]

    /// A sensible ramp of `count` sets (climbing percents, falling reps).
    public static func preset(_ count: Int, barbell: Bool) -> [WarmUpSet] {
        switch max(1, min(5, count)) {
        case 1: return [WarmUpSet(percent: 50, reps: 8)]
        case 2: return [WarmUpSet(percent: 50, reps: 8), WarmUpSet(percent: 75, reps: 3)]
        case 3: return [WarmUpSet(percent: 40, reps: 8), WarmUpSet(percent: 60, reps: 5), WarmUpSet(percent: 80, reps: 3)]
        case 4:
            return barbell
                ? [WarmUpSet(percent: nil, reps: 10), WarmUpSet(percent: 40, reps: 5), WarmUpSet(percent: 60, reps: 3), WarmUpSet(percent: 80, reps: 2)]
                : [WarmUpSet(percent: 30, reps: 10), WarmUpSet(percent: 50, reps: 6), WarmUpSet(percent: 70, reps: 3), WarmUpSet(percent: 85, reps: 1)]
        default:
            return [WarmUpSet(percent: barbell ? nil : 30, reps: 10), WarmUpSet(percent: 40, reps: 5), WarmUpSet(percent: 60, reps: 3),
                    WarmUpSet(percent: 75, reps: 2), WarmUpSet(percent: 85, reps: 1)]
        }
    }

    /// "Empty bar × 10" / "50% × 8".
    public static func label(_ s: WarmUpSet, barbell: Bool) -> String {
        s.percent.map { "\($0)% × \(s.reps)" } ?? (barbell ? "Empty bar × \(s.reps)" : "Light × \(s.reps)")
    }

    /// Steps from a chosen plan. Barbell weights round to 5 with a 45 lb floor; other gear rounds to 5
    /// (5 lb floor); bodyweight moves have no weight.
    public static func steps(_ plan: [WarmUpSet], equipment: Equipment?, workWeight: Double?) -> [WarmUpStep] {
        let barbell = equipment == .bb
        let weighted = equipment != .bw && equipment != nil
        return plan.map { s in
            guard weighted, let work = workWeight, work > 0 else {
                let text = weighted ? label(s, barbell: barbell) : "Warm-up × \(s.reps)"
                return WarmUpStep(percent: s.percent, weight: nil, reps: s.reps, label: text, plates: nil)
            }
            let raw = s.percent.map { work * Double($0) / 100 } ?? (barbell ? 45 : work * 0.3)
            let w = min(work, max(barbell ? 45 : 5, Suggestions.round5(raw)))
            return WarmUpStep(percent: s.percent, weight: w, reps: s.reps, label: "\(Fmt.lb(w)) × \(s.reps)",
                              plates: barbell ? plates(w) : nil)
        }
    }

    /// An item's warm-up: its own plan when set, the standard ramp for a main lift, else none.
    public static func steps(for item: SessionItem, workWeight: Double?) -> [WarmUpStep] {
        if let plan = item.warmup { return steps(plan, equipment: item.equipment, workWeight: workWeight) }
        guard item.kind == .main, let id = item.exerciseID else { return [] }
        return ramp(lift: id, workWeight: workWeight)
    }

    public static func has(_ item: SessionItem) -> Bool {
        guard item.isLift else { return false }
        if let plan = item.warmup { return !plan.isEmpty }
        return item.kind == .main && item.exerciseID != nil
    }

    /// The saved entry for an item's warm-up: "_warmup" for the main lift, "_warmup:<key>" for others.
    public static func entryKey(for itemKey: String) -> String { itemKey == "main" ? entryKey : entryKey + ":" + itemKey }
    public static func isEntryKey(_ key: String) -> Bool { key == entryKey || key.hasPrefix(entryKey + ":") }
}

extension WarmUp {
    /// Every ticked warm-up in a session as saved entries ("_warmup", "_warmup:c2"...). Like all "_" entries
    /// they carry no exerciseID, so they count for pounds only (never work sets, PRs or progression).
    public static func loggedAll(session: Session, draft: SessionDraft, workWeight: (SessionItem) -> Double?) -> [String: LoggedItem] {
        var out: [String: LoggedItem] = [:]
        for item in session.items where has(item) {
            let ticks = draft.warmTicks(item: item.key)
            guard !ticks.isEmpty else { continue }
            let steps = steps(for: item, workWeight: workWeight(item))
            if let e = logged(steps, ticks: ticks, edited: { draft.warmWeight(step: $0, item: item.key) }) {
                out[entryKey(for: item.key)] = e
            }
        }
        return out
    }
}
