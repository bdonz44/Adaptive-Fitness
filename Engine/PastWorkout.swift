import Foundation

/// A workout logged after the fact: lifting (exercises with sets) or cardio (minutes), on any
/// past date. Saved like any finished workout so it counts for every stat; it never moves the
/// program's week or working weights (PR history and charts do get the sets).
public struct PastWorkout: Equatable, Sendable {
    public struct Exercise: Equatable, Sendable {
        public var exerciseID: String
        public var sets: [LoggedSet]
        public init(exerciseID: String, sets: [LoggedSet]) { self.exerciseID = exerciseID; self.sets = sets }
    }

    public var date: Date
    public var title: String
    public var exercises: [Exercise]
    /// Cardio minutes (a run, a class, intervals).
    public var cardioMinutes: Int
    /// How long the whole workout took (for the calorie estimate).
    public var minutes: Int?
    /// Calories burned, if you know them (a watch or machine). Otherwise estimated.
    public var calories: Int?

    public init(date: Date, title: String, exercises: [Exercise] = [], cardioMinutes: Int = 0, minutes: Int? = nil, calories: Int? = nil) {
        self.date = date; self.title = title; self.exercises = exercises
        self.cardioMinutes = max(0, min(600, cardioMinutes)); self.minutes = minutes; self.calories = calories
    }

    /// Only finished sets with something in them count.
    public var doneExercises: [Exercise] {
        exercises.compactMap { e in
            let sets = e.sets.filter { ($0.reps ?? 0) > 0 }.map { s -> LoggedSet in var s = s; s.ticked = true; return s }
            return sets.isEmpty ? nil : Exercise(exerciseID: e.exerciseID, sets: sets)
        }
    }

    public var isEmpty: Bool { doneExercises.isEmpty && cardioMinutes == 0 }

    /// The log's entries: one per exercise (keys "p0", "p1"...), plus calories under "_session".
    public func entries(weightLb: Double) -> [String: LoggedItem] {
        var out: [String: LoggedItem] = [:]
        for (i, e) in doneExercises.enumerated() {
            var item = LoggedItem(sets: e.sets)
            item.exerciseID = e.exerciseID
            out["p\(i)"] = item
        }
        let length = Double(minutes ?? (cardioMinutes > 0 ? cardioMinutes : doneExercises.count * 8))
        let kcal: (Int, Calories.Source)? = calories.map { ($0, .manual) }
            ?? (length >= 5 ? (Calories.fromMinutes(length, weightLb: weightLb, met: cardioMinutes > 0 && doneExercises.isEmpty ? 7 : 5), .time) : nil)
        if let (c, source) = kcal { SessionHeart.write(SessionHeart(calories: c, source: source), into: &out) }
        return out
    }

    /// The best set of each exercise, for the lift's history (PRs, charts).
    public func history() -> [String: HistoryEntry] {
        var out: [String: HistoryEntry] = [:]
        for e in doneExercises {
            let best = e.sets.max { a, b in
                Suggestions.e1RM(weight: a.weight ?? 0, reps: a.reps ?? 0) < Suggestions.e1RM(weight: b.weight ?? 0, reps: b.reps ?? 0)
            }
            if let b = best { out[e.exerciseID] = HistoryEntry(date: date, weight: b.weight, reps: b.reps, targetHi: nil) }
        }
        return out
    }

    /// The program week a past date belongs to: the week of the latest workout on or before it,
    /// else the earliest week logged, else the current week.
    public static func week(for date: Date, logs: [(week: Int, date: Date)], current: Int) -> Int {
        let sorted = logs.sorted { $0.date < $1.date }
        if let before = sorted.last(where: { $0.date <= date }) { return before.week }
        return sorted.first?.week ?? current
    }
}
