import Foundation

/// A workout you build yourself: exercises with sets, reps and rest. Done on any day as an
/// extra session (it never counts as one of the program's sessions or moves the week).
public struct CustomWorkout: Codable, Equatable, Identifiable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var exerciseID: String
        public var sets: Int
        public var low: Int
        public var high: Int
        public var rest: Int
        /// Warm-up sets before the work sets. Nil: the standard ramp on the first big barbell lift, none
        /// elsewhere. Empty: no warm-up.
        public var warmup: [WarmUpSet]?
        /// Done as a superset with the exercise above it (back and forth, rest after the round).
        public var superset: Bool?
        public init(exerciseID: String, sets: Int, low: Int, high: Int, rest: Int,
                    warmup: [WarmUpSet]? = nil, superset: Bool? = nil) {
            self.exerciseID = exerciseID; self.sets = sets; self.low = low; self.high = high; self.rest = rest
            self.warmup = warmup; self.superset = superset
        }
    }

    public var id: String
    public var name: String
    public var items: [Item]
    /// Conditioning after the lifts (intervals, rounds, AMRAP, easy cardio).
    public var cardio: [CardioPick]?

    public init(id: String = UUID().uuidString, name: String, items: [Item], cardio: [CardioPick]? = nil) {
        self.id = id; self.name = name; self.items = items; self.cardio = cardio
    }

    /// True when there's nothing to do.
    public var isEmpty: Bool { items.isEmpty && (cardio ?? []).isEmpty }

    /// Starting sets, reps and rest for an exercise added to a workout.
    public static func defaults(for ex: Exercise) -> Item {
        switch (ex.unit, ex.category) {
        case (.sec, _): return Item(exerciseID: ex.id, sets: 3, low: 30, high: 45, rest: 45)
        case (.yd, _): return Item(exerciseID: ex.id, sets: 3, low: Program.carryYards, high: Program.carryYards, rest: 60)
        case (_, "main"): return Item(exerciseID: ex.id, sets: 4, low: 5, high: 5, rest: 150)
        case (_, "power"), (_, "olyvar"): return Item(exerciseID: ex.id, sets: 5, low: 3, high: 3, rest: 120)
        default: return Item(exerciseID: ex.id, sets: 3, low: 8, high: 12, rest: 60)
        }
    }

    /// Rep choices offered for each unit.
    public static func repChoices(_ unit: ExerciseUnit) -> [(low: Int, high: Int)] {
        switch unit {
        case .sec: return [(20, 30), (30, 45), (45, 60), (60, 90)]
        case .yd: return [(Program.carryYards, Program.carryYards)]
        default: return [(1, 2), (3, 3), (3, 5), (5, 5), (6, 8), (8, 10), (8, 12), (10, 15), (15, 20)]
        }
    }

    public static let restChoices = [30, 45, 60, 90, 120, 150, 180, 240]

    /// Exercises grouped into supersets, as item indexes in order: [[0], [1, 2], [3]].
    public var groups: [[Int]] {
        var out: [[Int]] = []
        for i in items.indices {
            if i > 0, items[i].superset == true, !out.isEmpty { out[out.count - 1].append(i) } else { out.append([i]) }
        }
        return out
    }

    /// True when the exercise at `i` leads into a superset partner (its rest is replaced by a quick switch).
    public func leadsSuperset(_ i: Int) -> Bool { i + 1 < items.count && items[i + 1].superset == true }

    /// Starts or ends a superset between the exercise at `i` and the one above it.
    public mutating func toggleSuperset(_ i: Int) {
        guard items.indices.contains(i), i > 0 else { return }
        items[i].superset = items[i].superset == true ? nil : true
    }

    /// Keeps the data tidy after moves and deletes: the first exercise can't join a superset.
    public mutating func tidy() { if !items.isEmpty { items[0].superset = nil } }

    /// "Superset: Bench + Row" lines for previews.
    public func supersetText(catalog: Catalog = .bundled) -> [String] {
        groups.filter { $0.count > 1 }.map { g in
            (g.count == 2 ? "Superset: " : g.count == 3 ? "Tri-set: " : "Circuit: ")
                + g.compactMap { catalog.exercise(items[$0].exerciseID)?.name }.joined(separator: " + ")
        }
    }

    /// Whether the warm-up switch is on for the exercise (nil plan follows the default).
    public func warmsUp(_ i: Int, catalog: Catalog = .bundled) -> Bool {
        guard items.indices.contains(i) else { return false }
        if let plan = items[i].warmup { return !plan.isEmpty }
        return defaultWarmUpIndex(catalog: catalog) == i
    }

    /// The item that gets the standard ramp when nothing was chosen: the first big barbell lift.
    public func defaultWarmUpIndex(catalog: Catalog = .bundled) -> Int? {
        items.firstIndex { catalog.exercise($0.exerciseID).map { $0.category == "main" && $0.eq == .bb } ?? false }
    }
}

extension SessionBuilder {
    /// Today's session from a workout you built. The first main barbell lift gets the warm-up.
    public static func buildCustom(_ w: CustomWorkout, week: ProgramWeek, readiness: Readiness,
                                   catalog: Catalog = .bundled) -> Session {
        var items: [SessionItem] = []
        var hasMain = false
        var letter = 0
        for group in w.groups {
            let valid = group.filter { catalog.exercise(w.items[$0].exerciseID) != nil }
            guard !valid.isEmpty else { continue }
            let tagLetter = String(UnicodeScalar(UInt8(65 + min(letter, 25))))
            letter += 1
            for (pos, i) in valid.enumerated() {
                let it = w.items[i]
                guard let ex = catalog.exercise(it.exerciseID) else { continue }
                let isMain = !hasMain && ex.category == "main" && ex.eq == .bb
                if isMain { hasMain = true }
                let sets = max(1, it.sets - (readiness == .beat ? 1 : 0))
                var item = SessionItem(key: isMain ? "main" : "c\(i)", tag: valid.count > 1 ? "\(tagLetter)\(pos + 1)" : tagLetter,
                                       kind: isMain ? .main : .accessory,
                                       exerciseID: ex.id, name: ex.name, equipment: ex.eq, unit: ex.unit, side: ex.side,
                                       sets: sets, low: min(it.low, it.high), high: max(it.low, it.high),
                                       restSeconds: max(0, it.rest), detail: ex.cue)
                if valid.count > 1 {
                    item.pair = 100 + letter
                    item.position = pos
                    item.pairSize = valid.count
                }
                // A warm-up chosen by hand; the default (nil) gives the main lift its usual ramp.
                if let plan = it.warmup {
                    item.warmup = plan.prefix(8).map { WarmUpSet(percent: $0.percent.map { min(100, max(10, $0)) }, reps: min(30, max(1, $0.reps))) }
                }
                items.append(item)
            }
        }
        var blocks = items.isEmpty ? [] : [SessionBlock(kind: .getStrong, items: items)]
        let cardio = (w.cardio ?? []).enumerated().compactMap { CardioMenu.item($0.element, key: "k\($0.offset)") }
        if !cardio.isEmpty { blocks.append(SessionBlock(kind: .engine, items: cardio)) }
        return Session(slot: .R, title: w.name.isEmpty ? "Your workout" : w.name, week: week, readiness: readiness, blocks: blocks)
    }
}
