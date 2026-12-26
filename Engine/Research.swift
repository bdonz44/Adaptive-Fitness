import Foundation

// Features from the Nov 28 research review: power primer, longevity tests, learned max heart rate,
// steps, missed-session rescue and short weeks, habit tags, AMRAP top sets, session order, Zone 2 dose,
// protein per meal, smart warm-ups, and a cap on stacked adjustments.

// MARK: - Power primer (jumps before lifting)

public enum PowerPrimer {
    /// Jumps on the first two leg days of the week, before lifting: pogo hops, then squat jumps, then split jumps.
    /// Not on light days, interval-only days, or days that already start with cleans or snatches.
    @discardableResult
    public static func add(_ s: inout Session, state: ProgramState, catalog: Catalog = .bundled) -> Bool {
        let legDays = Array(state.lower.prefix(2))
        guard legDays.contains(s.slot), !s.isLightDay, s.items.contains(where: \.isLift),
              !s.items.contains(where: { ["power", "jumps", "olyvar"].contains(Catalog.family(catalog.exercise($0.exerciseID ?? "")?.category ?? "")) })
        else { return false }
        let pick: (id: String, sets: Int, reps: Int)
        switch s.week.phase {
        case .foundation: pick = ("pogohop", 3, 10)
        case .build: pick = ("squatjump", 4, 4)
        case .define: pick = ("splitjump", 4, 3)
        }
        guard let ex = catalog.exercise(pick.id) else { return false }
        let item = SessionItem(key: "jump", tag: "J", kind: .accessory, exerciseID: ex.id, name: ex.name, equipment: ex.eq,
                               unit: ex.unit, side: ex.side, sets: pick.sets, low: pick.reps, high: pick.reps, restSeconds: 60,
                               detail: ex.cue + " Before lifting: power fades fastest after 40, and jumps keep it (and your bones).")
        if let i = s.blocks.firstIndex(where: { $0.kind == .getStrong }) {
            s.blocks[i].items.insert(item, at: 0)
        } else {
            s.blocks.insert(SessionBlock(kind: .getStrong, items: [item]), at: 0)
        }
        return true
    }

    /// "Drive up fast" on main lifts: intent to move fast builds power at any weight.
    public static func speedCue(_ s: inout Session) {
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices where s.blocks[bi].items[ii].kind == .main {
                s.blocks[bi].items[ii].detail = "Lower under control, then drive up as fast as you can. " + s.blocks[bi].items[ii].detail
            }
        }
    }
}

// MARK: - Session order: fast stuff first

public enum SessionOrder {
    /// Jumps, cleans and snatches added by hand move to the start (fresh), never after lifting or intervals.
    @discardableResult
    public static func powerFirst(_ s: inout Session, catalog: Catalog = .bundled) -> Bool {
        guard let xi = s.blocks.firstIndex(where: { $0.kind == .extras }) else { return false }
        let fast = s.blocks[xi].items.filter { ["power", "jumps", "olyvar"].contains(Catalog.family(catalog.exercise($0.exerciseID ?? "")?.category ?? "")) }
        guard !fast.isEmpty else { return false }
        s.blocks[xi].items.removeAll { item in fast.contains { $0.key == item.key } }
        if s.blocks[xi].items.isEmpty { s.blocks.remove(at: xi) }
        if let gi = s.blocks.firstIndex(where: { $0.kind == .getStrong }) {
            s.blocks[gi].items.insert(contentsOf: fast, at: 0)
        } else {
            s.blocks.insert(SessionBlock(kind: .getStrong, items: fast), at: 0)
        }
        return true
    }
}

// MARK: - AMRAP top set

public enum Amrap {
    /// Week 3 of each phase (program weeks 3, 7, 11): the last main-lift set is as many reps as possible.
    public static func isWeek(_ w: ProgramWeek) -> Bool { w.wk % 4 == 3 }

    @discardableResult
    public static func mark(_ s: inout Session) -> Bool {
        guard isWeek(s.week), !s.isLightDay else { return false }
        var did = false
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices where s.blocks[bi].items[ii].kind == .main {
                s.blocks[bi].items[ii].amrap = true
                s.blocks[bi].items[ii].detail = "Top-set week: last set, as many good reps as you can (stop one short of failure). 3+ over the target jumps the weight twice as far. " + s.blocks[bi].items[ii].detail
                did = true
            }
        }
        return did
    }
}

// MARK: - Missed-session rescue and short weeks

public struct RescueLift: Codable, Equatable, Sendable {
    public var exerciseID: String
    public var low: Int
    public var high: Int
    public var from: String
    public init(exerciseID: String, low: Int, high: Int, from: String) {
        self.exerciseID = exerciseID; self.low = low; self.high = high; self.from = from
    }
}

public enum Rescue {
    /// The lift worth saving from a skipped session: its main lift (else its first strength lift).
    public static func lift(from s: Session) -> RescueLift? {
        let item = s.items.first { $0.kind == .main } ?? s.items.first { $0.isLift && $0.restSeconds >= 90 }
        guard let item, let id = item.exerciseID else { return nil }
        return RescueLift(exerciseID: id, low: item.low, high: item.high, from: s.title)
    }

    /// Two sets of each rescued lift at the end of today's strength work (not if it's already in today's session).
    @discardableResult
    public static func add(_ s: inout Session, _ lifts: [RescueLift], catalog: Catalog = .bundled) -> [String] {
        var notes: [String] = []
        for (i, r) in lifts.prefix(2).enumerated() {
            guard !s.items.contains(where: { $0.exerciseID == r.exerciseID }), let ex = catalog.exercise(r.exerciseID) else { continue }
            let item = SessionItem(key: "rescue\(i)", tag: "+", kind: .accessory, exerciseID: ex.id, name: ex.name, equipment: ex.eq,
                                   unit: ex.unit, side: ex.side, sets: 2, low: r.low, high: r.high, restSeconds: 150,
                                   detail: "Saved from \(r.from), which you skipped. " + ex.cue)
            if let gi = s.blocks.firstIndex(where: { $0.kind == .getStrong }) {
                s.blocks[gi].items.append(item)
            } else {
                s.blocks.insert(SessionBlock(kind: .getStrong, items: [item]), at: 0)
            }
            notes.append("+2 sets of \(ex.name), saved from \(r.from)")
        }
        return notes
    }

    /// "Only N days this week": which open sessions to keep. Days with a main lift first, in order.
    public static func keep(_ open: [Slot], count: Int, hasMain: (Slot) -> Bool) -> [Slot] {
        let ranked = open.enumerated().sorted { a, b in
            let (ma, mb) = (hasMain(a.element), hasMain(b.element))
            return ma != mb ? ma : a.offset < b.offset
        }.map(\.element)
        let kept = Set(ranked.prefix(max(0, count)))
        return open.filter { kept.contains($0) }
    }
}

// MARK: - Learned max heart rate

extension HeartRate {
    /// Three readings in the last 10 seconds all above your max: the lowest of them is your new max
    /// (never more than 15 above the old one, never over 215, so a glitch can't move it far).
    public static func learnedMax(current: Int, samples: [Sample], now: Date) -> Int? {
        let recent = samples.filter { $0.date > now.addingTimeInterval(-10) && $0.date <= now }
        guard recent.count >= 3, recent.allSatisfy({ $0.bpm > current }) else { return nil }
        let candidate = recent.map(\.bpm).min()!
        guard candidate <= min(215, current + 15) else { return nil }
        return candidate
    }
}

// MARK: - Longevity tests

public struct LongevityTest: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var date: Date
    /// Sit-to-rise score 0-10 (5 down, 5 up; -1 for each hand, knee or forearm used).
    public var sitToRise: Int?
    /// 10 seconds on one leg, eyes open, no support.
    public var oneLegLeft: Bool?
    public var oneLegRight: Bool?
    public var hangSeconds: Int?
    /// Farmer hold (no room needed): seconds with `farmerWeight` lb in each hand.
    public var farmerSeconds: Int?
    public var farmerWeight: Double?
    public init(id: String = UUID().uuidString, date: Date, sitToRise: Int? = nil, oneLegLeft: Bool? = nil, oneLegRight: Bool? = nil,
                hangSeconds: Int? = nil, farmerSeconds: Int? = nil, farmerWeight: Double? = nil) {
        self.id = id; self.date = date; self.sitToRise = sitToRise.map { min(10, max(0, $0)) }
        self.oneLegLeft = oneLegLeft; self.oneLegRight = oneLegRight
        self.hangSeconds = hangSeconds; self.farmerSeconds = farmerSeconds; self.farmerWeight = farmerWeight
    }
}

public enum Longevity {
    public static func lines(_ t: LongevityTest) -> [String] {
        var out: [String] = []
        if let s = t.sitToRise {
            out.append("Sit-to-rise \(s)/10: " + (s >= 8 ? "excellent" : s >= 6 ? "fine, room to gain" : "work on it: hips, ankles and leg strength"))
        }
        if let l = t.oneLegLeft, let r = t.oneLegRight {
            out.append("One-leg stand: " + (l && r ? "10 sec both sides, good" : "missed \(l ? "the right" : r ? "the left" : "both sides"): practice daily while brushing teeth"))
        }
        if let h = t.hangSeconds {
            out.append("Dead hang \(h) sec: " + (h >= 60 ? "strong grip and shoulders" : h >= 30 ? "good, aim for 60" : "build it: hangs at the end of pull days"))
        }
        if let f = t.farmerSeconds {
            out.append("Farmer hold \(f) sec\(t.farmerWeight.map { " with \(Fmt.lb($0)) lb each hand" } ?? ""): " + (f >= 60 ? "strong" : "aim for 60"))
        }
        return out
    }

    /// Fitness age nudge: strong results take a year off, poor ones add one.
    public static func ageNudge(_ t: LongevityTest?) -> Int {
        guard let t else { return 0 }
        var n = 0
        if let s = t.sitToRise { n += s >= 8 ? -1 : s <= 5 ? 1 : 0 }
        if let l = t.oneLegLeft, let r = t.oneLegRight, !(l && r) { n += 1 }
        return n
    }
}

// MARK: - Habit tags

public enum Habit: String, Codable, CaseIterable, Sendable {
    case alcohol, lateMeal, lateScreens, lateCaffeine, stress

    public var name: String {
        switch self {
        case .alcohol: return "Alcohol"
        case .lateMeal: return "Late meal"
        case .lateScreens: return "Screens in bed"
        case .lateCaffeine: return "Caffeine after 2 pm"
        case .stress: return "Stressful day"
        }
    }
}

public enum Habits {
    public static func dayKey(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Next-morning WHOOP recovery after nights with each habit vs without (3+ of each needed).
    public static func effects(_ log: [String: [Habit]], days: [Insights.Day], calendar: Calendar = .current) -> [(habit: Habit, diff: Int)] {
        var byDay: [String: Int] = [:]
        for d in days { if let r = d.recovery { byDay[dayKey(d.date, calendar: calendar)] = r } }
        var out: [(Habit, Int)] = []
        for h in Habit.allCases {
            var with: [Int] = [], without: [Int] = []
            for (key, tags) in log {
                guard let date = DateFormatter.habitDay.date(from: key),
                      let next = calendar.date(byAdding: .day, value: 1, to: date),
                      let r = byDay[dayKey(next, calendar: calendar)] else { continue }
                if tags.contains(h) { with.append(r) } else { without.append(r) }
            }
            guard with.count >= 3, without.count >= 3 else { continue }
            let a = Double(with.reduce(0, +)) / Double(with.count), b = Double(without.reduce(0, +)) / Double(without.count)
            out.append((h, Int((a - b).rounded())))
        }
        return out.sorted { $0.1 < $1.1 }
    }
}

extension DateFormatter {
    static let habitDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}

// MARK: - Zone 2 dose (polarized check)

public enum Polarized {
    public static let easyTarget = 150.0

    /// Easy (zones 1-2), moderate (3) and hard (4-5) minutes from zone seconds.
    public static func summary(_ zones: [[Double]]) -> (easy: Double, moderate: Double, hard: Double, easyShare: Double?) {
        var e = 0.0, m = 0.0, h = 0.0
        for z in zones where z.count == 6 {
            e += (z[1] + z[2]) / 60; m += z[3] / 60; h += (z[4] + z[5]) / 60
        }
        let total = e + m + h
        return (e, m, h, total > 0 ? e / total : nil)
    }
}

// MARK: - Protein per meal

extension Nutrition {
    /// About a quarter of the day's protein at each of 4 meals (rounded to 5 g).
    public static func perMeal(_ daily: Int) -> Int { max(20, Int((Double(daily) / 4 / 5).rounded()) * 5) }
}

// MARK: - Smart warm-ups

public enum WarmUpPrep {
    public static func moves(_ s: Session, sore: Set<BodyArea>, hour: Int, catalog: Catalog = .bundled) -> [String] {
        let lifts = s.items.filter(\.isLift)
        guard !lifts.isEmpty else { return [] }
        let muscles = Set(lifts.compactMap { $0.exerciseID.flatMap(catalog.exercise) }.flatMap { MuscleMap.work($0).keys })
        let lower = !muscles.isDisjoint(with: [.quads, .hamstrings, .glutes])
        let upper = !muscles.isDisjoint(with: [.chest, .shoulders, .back, .lats])
        var out = [hour < 8 ? "5 min easy (bike, rope waves, skipping): cold morning, take longer" : "3 min easy: bike, rope waves or skipping"]
        if lower { out += ["Leg swings, 10 each way", "Goblet squat hold, 30 sec", "Glute bridges, 10"] }
        if upper { out += ["TRX or band pull-aparts, 15", "Scap push-ups, 10"] }
        let extra: [BodyArea: String] = [
            .knee: "Wall sit 3 × 30 sec (warms the knee tendon)", .shoulder: "Light face pulls 2 × 15 and arm circles",
            .lowerBack: "Cat-camel 10, bird dogs 5 each side", .hip: "90/90 hip switches, 10", .elbow: "Light curls and pushdowns 2 × 20",
            .wrist: "Wrist circles and rocks, 10 each", .ankle: "Calf raises 15, ankle rocks 10",
        ]
        for a in BodyArea.allCases where sore.contains(a) { if let m = extra[a] { out.append(m) } }
        return Array(out.prefix(7))
    }
}

// MARK: - Cap on stacked adjustments

public enum AdjustCap {
    /// After every adjuster has run, no lift ends more than one set away from its plan (never under 1).
    public static func cap(_ s: inout Session, base: Session) {
        var planned: [String: Int] = [:]
        for item in base.items { planned[item.key] = item.sets }
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices {
                let item = s.blocks[bi].items[ii]
                guard item.isLift, let p = planned[item.key] else { continue }
                s.blocks[bi].items[ii].sets = min(p + 1, max(max(1, p - 1), item.sets))
            }
        }
    }
}
