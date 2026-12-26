import Foundation

// Smart features (Dec 26): plateau detective, what works for you, jump readiness,
// garage weather, injury early warning, recovery forecast and taste learning. Pure functions; the app
// feeds in its data and shows the results.

// MARK: - 1. Plateau detective

public enum PlateauDetective {
    /// What the app knows around a lift.
    public struct Context: Equatable, Sendable {
        public var sleepHours: Double?
        public var recovery: Double?
        /// Average calories eaten minus target on days with food logged (negative = under).
        public var calorieGap: Double?
        /// Hard sets this week for the lift's main muscle.
        public var weeklySets: Double?
        public var muscle: Muscle?
        public init(sleepHours: Double? = nil, recovery: Double? = nil, calorieGap: Double? = nil,
                    weeklySets: Double? = nil, muscle: Muscle? = nil) {
            self.sleepHours = sleepHours; self.recovery = recovery; self.calorieGap = calorieGap
            self.weeklySets = weeklySets; self.muscle = muscle
        }
    }

    public enum Fix: Equatable, Sendable {
        /// Drop the working weight by this fraction and build back up.
        case resetWeight(Double)
        case advice
    }

    public struct Cause: Equatable, Sendable {
        public var title: String
        public var detail: String
        public var fix: String
        public var action: Fix
    }

    public struct Diagnosis: Equatable, Sendable {
        public var exerciseID: String
        public var name: String
        /// "Stuck at about 225 lb for 5 weeks"
        public var headline: String
        /// Most likely first.
        public var causes: [Cause]
    }

    static func points(_ r: LiftRecord) -> [(date: Date, e1RM: Double, reps: Int, rir: Int?, hi: Int?)] {
        r.history.compactMap { e in
            guard let w = e.weight, w > 0, let reps = e.reps, reps > 0 else { return nil }
            return (e.date, Suggestions.e1RM(weight: w, reps: reps), reps, e.rir, e.targetHi)
        }.sorted { $0.date < $1.date }
    }

    /// True when the last 3 sessions beat nothing before them and they cover at least two weeks.
    public static func isStalled(_ r: LiftRecord) -> Bool {
        let p = points(r)
        guard p.count >= 5 else { return r.fails >= 2 }
        let recent = p.suffix(3), before = p.dropLast(3)
        guard let first = recent.first, let last = recent.last,
              last.date.timeIntervalSince(before.last?.date ?? first.date) >= 14 * 86400 || p.suffix(4).first.map({ last.date.timeIntervalSince($0.date) >= 14 * 86400 }) == true
        else { return r.fails >= 2 }
        let best = before.map(\.e1RM).max() ?? 0
        return recent.map(\.e1RM).max() ?? 0 <= best * 1.005 || r.fails >= 2
    }

    public static func diagnose(_ r: LiftRecord, name: String, context c: Context) -> Diagnosis? {
        guard isStalled(r) else { return nil }
        let p = points(r)
        var causes: [Cause] = []
        if let s = c.sleepHours, s < 6.75 {
            causes.append(Cause(title: "Sleep", detail: String(format: "You're averaging %.1f hours. Strength gains stall under about 7.", s),
                                fix: "Get 7+ hours for two weeks before chasing more weight.", action: .advice))
        }
        if let rec = c.recovery, rec < 50 {
            causes.append(Cause(title: "Recovery", detail: "WHOOP recovery has averaged \(Int(rec))%: you're carrying fatigue.",
                                fix: "Take 10% off and build back up over 2-3 weeks.", action: .resetWeight(0.10)))
        }
        if let gap = c.calorieGap, gap < -400 {
            causes.append(Cause(title: "Food", detail: "You're eating about \(Int(-gap)) calories under target. Hard to add strength in a big deficit.",
                                fix: "Eat at maintenance on lifting days, protein 1 g per lb.", action: .advice))
        }
        let recentRIR = p.suffix(3).compactMap(\.rir)
        if recentRIR.count >= 2, Double(recentRIR.reduce(0, +)) / Double(recentRIR.count) <= 0.5 {
            causes.append(Cause(title: "Grinding", detail: "Your last sessions were all-out grinders (no reps left).",
                                fix: "Reset 10% and stop sets with 1-2 reps left. Speed builds strength faster than grinders.",
                                action: .resetWeight(0.10)))
        }
        if let sets = c.weeklySets, let m = c.muscle {
            if sets < 8 {
                causes.append(Cause(title: "Volume", detail: "Only \(Int(sets)) hard sets a week for \(m.name.lowercased()).",
                                    fix: "Add a set or two (Smart coaching > muscle balancing does this).", action: .advice))
            } else if sets > 22 {
                causes.append(Cause(title: "Too much", detail: "\(Int(sets)) hard sets a week for \(m.name.lowercased()): more than you can recover from.",
                                    fix: "Drop an accessory for that muscle for two weeks.", action: .advice))
            }
        }
        let his = p.suffix(6).compactMap(\.hi)
        if his.count >= 6, Set(his).count == 1 {
            causes.append(Cause(title: "Same reps", detail: "Six sessions in a row of the same \(his[0])-rep target.",
                                fix: "Switch rep range for a block (a program in the other range, or Build your own).", action: .advice))
        }
        if p.count >= 4 {
            let span = p.last!.date.timeIntervalSince(p[p.count - 4].date) / 86400 / 3
            if span > 8 {
                causes.append(Cause(title: "Not often enough", detail: String(format: "You've done it about every %.0f days.", span),
                                    fix: "Train it at least once a week, ideally twice.", action: .advice))
            }
        }
        if causes.isEmpty {
            causes.append(Cause(title: "Classic plateau", detail: "Sleep, food and volume look fine: your body has adapted.",
                                fix: "Reset 10% and build back over 3 weeks; you'll pass the old best.", action: .resetWeight(0.10)))
        }
        let top = p.map(\.e1RM).max() ?? 0
        let weeks = max(2, Int((p.last?.date.timeIntervalSince(p.first(where: { $0.e1RM >= top * 0.995 })?.date ?? Date()) ?? 0) / 604_800))
        return Diagnosis(exerciseID: r.exerciseID, name: name,
                         headline: "Stuck around \(Fmt.lb(top)) lb (estimated max) for \(weeks)+ weeks", causes: causes)
    }

    /// The working weight after a reset, rounded to 5.
    public static func reset(_ weight: Double, by fraction: Double) -> Double {
        max(5, Suggestions.round5(weight * (1 - fraction)))
    }
}

// MARK: - 2. What works for you

public enum WhatWorks {
    public enum Range: String, CaseIterable, Sendable {
        case heavy = "1-5 reps", strength = "6-8 reps", muscle = "9-12 reps", high = "13+ reps"
        static func of(_ reps: Int) -> Range { reps <= 5 ? .heavy : reps <= 8 ? .strength : reps <= 12 ? .muscle : .high }
    }

    public struct Finding: Equatable, Sendable {
        public var exerciseID: String
        public var name: String
        public var best: Range
        /// Estimated-max gain per week while training in each range (lb).
        public var perWeek: [Range: Double]
        public var line: String
    }

    /// Per lift: which rep range moved the estimated max fastest. Needs 6+ sessions with 2+ in two ranges.
    public static func findings(_ records: [LiftRecord], name: (String) -> String) -> [Finding] {
        records.compactMap { r in
            let p = PlateauDetective.points(r)
            guard p.count >= 6 else { return nil }
            var sums: [Range: (gain: Double, days: Double, n: Int)] = [:]
            for i in 0..<(p.count - 1) {
                let days = p[i + 1].date.timeIntervalSince(p[i].date) / 86400
                let k = Range.of(p[i].reps)
                // Only session to session in the same range: switching ranges moves the estimate on its own.
                guard days >= 1, days <= 21, Range.of(p[i + 1].reps) == k else { continue }
                let s = sums[k] ?? (0, 0, 0)
                sums[k] = (s.gain + p[i + 1].e1RM - p[i].e1RM, s.days + days, s.n + 1)
            }
            let rates = sums.filter { $0.value.n >= 2 && $0.value.days > 0 }.mapValues { $0.gain / $0.days * 7 }
            guard rates.count >= 2, let best = rates.max(by: { $0.value < $1.value }) else { return nil }
            let others = rates.filter { $0.key != best.key }.sorted { $0.value > $1.value }
            let vs = others.map { "\($0.key.rawValue) \(signed($0.value))" }.joined(separator: ", ")
            return Finding(exerciseID: r.exerciseID, name: name(r.exerciseID), best: best.key, perWeek: rates,
                           line: "\(name(r.exerciseID)): \(best.key.rawValue) grew it fastest (\(signed(best.value)) lb a week) vs \(vs).")
        }.sorted { $0.name < $1.name }
    }

    /// The range that wins most often across lifts, with a suggestion for the next block.
    public static func summary(_ f: [Finding]) -> String? {
        guard !f.isEmpty else { return nil }
        var count: [Range: Int] = [:]
        for x in f { count[x.best, default: 0] += 1 }
        guard let top = count.max(by: { $0.value < $1.value }) else { return nil }
        let pick: String
        switch top.key {
        case .heavy: pick = "Powerbuilding or a lift Builder program"
        case .strength: pick = "Hybrid 12, Engine Strength or Powerbuilding"
        case .muscle: pick = "Pure Size, Ripped or Define 45"
        case .high: pick = "Ripped, Agent Circuits or Kettlebell Strong"
        }
        return "You grow fastest on \(top.key.rawValue) (\(top.value) of \(f.count) lifts). Next block: \(pick)."
    }

    static func signed(_ v: Double) -> String { (v >= 0 ? "+" : "") + String(format: "%.1f", v) }
}

// MARK: - 3. Jump readiness

public struct JumpTest: Codable, Equatable, Sendable {
    public var date: Date
    /// Best of the jumps, inches.
    public var inches: Double
    public init(date: Date, inches: Double) { self.date = date; self.inches = inches }
}

public enum JumpReadiness {
    public enum Call: String, Equatable, Sendable { case low, normal, high }

    /// Free-fall stretches in accelerometer samples (g, magnitude). A jump's flight reads near 0 g.
    public static func flightTimes(_ samples: [(t: Double, g: Double)], threshold: Double = 0.35) -> [Double] {
        var out: [Double] = []
        var start: Double?
        for s in samples {
            if s.g < threshold {
                if start == nil { start = s.t }
            } else if let st = start {
                let d = s.t - st
                if d >= 0.15 && d <= 1.0 { out.append(d) }
                start = nil
            }
        }
        return out
    }

    /// Jump height from flight time: h = g·t²/8, in inches.
    public static func inches(flight t: Double) -> Double { 9.81 * t * t / 8 * 39.37 }

    /// Today against your usual (mean of up to 10 earlier tests; needs 3).
    public static func call(_ today: Double, history: [JumpTest]) -> (call: Call, ratio: Double?, text: String) {
        let base = history.suffix(10).map(\.inches)
        guard base.count >= 3 else {
            return (.normal, nil, String(format: "%.1f in. %d more test%@ and the app knows your usual.", today, 3 - base.count, 3 - base.count == 1 ? "" : "s"))
        }
        let mean = base.reduce(0, +) / Double(base.count)
        let r = mean > 0 ? today / mean : 1
        let pct = Int(((r - 1) * 100).rounded())
        if r < 0.93 {
            return (.low, r, String(format: "%.1f in, %d%% under your usual. Your nervous system is tired: one main set comes off today.", today, -pct))
        }
        if r > 1.04 {
            return (.high, r, String(format: "%.1f in, %d%% over your usual. Springy today: a good day to push the top set.", today, pct))
        }
        return (.normal, r, String(format: "%.1f in, right on your usual (%@%d%%). Train as planned.", today, pct >= 0 ? "+" : "", pct))
    }

    /// A low jump takes one set off the main lift (never under 2). Logged items stay.
    @discardableResult
    public static func apply(_ call: Call, to s: inout Session, keep: Set<String>) -> String? {
        guard call == .low else { return nil }
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices where s.blocks[bi].items[ii].kind == .main && !keep.contains(s.blocks[bi].items[ii].key) {
                if s.blocks[bi].items[ii].sets > 2 { s.blocks[bi].items[ii].sets -= 1; return "Low jump test: one main set off." }
            }
        }
        return nil
    }
}

// MARK: - 5. Garage weather

public enum GarageWeather {
    public struct Advice: Equatable, Sendable {
        public var extraWarmupMinutes: Int
        /// Finisher rounds removed (Int.max: drop it).
        public var finisherCut: Int
        public var lines: [String]
    }

    /// Feels-like temperature (NWS Rothfusz) above 80 °F; the air temperature below.
    public static func heatIndex(tempF t: Double, humidity rh: Double) -> Double {
        guard t >= 80 else { return t }
        return -42.379 + 2.04901523 * t + 10.14333127 * rh - 0.22475541 * t * rh - 0.00683783 * t * t
            - 0.05481717 * rh * rh + 0.00122874 * t * t * rh + 0.00085282 * t * rh * rh - 0.00000199 * t * t * rh * rh
    }

    public static func advice(tempF: Double, humidity: Double) -> Advice {
        let feels = heatIndex(tempF: tempF, humidity: humidity)
        let t = Int(tempF.rounded())
        if tempF < 32 {
            return Advice(extraWarmupMinutes: 8, finisherCut: 0,
                          lines: ["\(t)°F outside: freezing garage. 8 extra minutes of warm-up, keep layers on until the work sets, and add a warm-up set on the main lift."])
        }
        if tempF < 50 {
            return Advice(extraWarmupMinutes: 5, finisherCut: 0,
                          lines: ["\(t)°F outside: cold garage. 5 extra minutes of warm-up and a hoodie for the first sets."])
        }
        if feels >= 103 {
            return Advice(extraWarmupMinutes: 0, finisherCut: Int.max,
                          lines: ["Feels like \(Int(feels))°F: dangerous heat. Finisher dropped, rest 30 sec longer, 16-24 oz of water an hour, stop if you feel dizzy."])
        }
        if feels >= 90 {
            return Advice(extraWarmupMinutes: 0, finisherCut: 2,
                          lines: ["Feels like \(Int(feels))°F: hot garage. Finisher 2 rounds shorter, fan on, 16 oz of water an hour."])
        }
        return Advice(extraWarmupMinutes: 0, finisherCut: 0, lines: [])
    }

    /// Shortens or drops the finisher in the heat. Logged items stay.
    @discardableResult
    public static func apply(_ a: Advice, to s: inout Session, keep: Set<String>) -> Bool {
        guard a.finisherCut > 0 else { return false }
        var changed = false
        for bi in s.blocks.indices.reversed() {
            for ii in s.blocks[bi].items.indices.reversed() where s.blocks[bi].items[ii].kind == .finisher && !keep.contains(s.blocks[bi].items[ii].key) {
                if a.finisherCut == Int.max {
                    s.blocks[bi].items.remove(at: ii)
                } else if let r = s.blocks[bi].items[ii].rounds {
                    s.blocks[bi].items[ii].rounds = max(1, r - a.finisherCut)
                }
                changed = true
            }
            if s.blocks[bi].items.isEmpty { s.blocks.remove(at: bi) }
        }
        return changed
    }

    /// Open-Meteo current weather (free, no key) in °F.
    public static func url(latitude: Double, longitude: Double) -> URL? {
        URL(string: String(format: "https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f&current=temperature_2m,relative_humidity_2m&temperature_unit=fahrenheit", latitude, longitude))
    }

    public static func parse(_ data: Data) -> (tempF: Double, humidity: Double)? {
        struct R: Decodable { struct C: Decodable { let temperature_2m: Double; let relative_humidity_2m: Double }; let current: C }
        guard let r = try? JSONDecoder().decode(R.self, from: data), r.current.temperature_2m.isFinite else { return nil }
        return (r.current.temperature_2m, r.current.relative_humidity_2m)
    }
}

// MARK: - 6. Injury early warning

public enum InjuryWatch {
    /// One logged workout: done sets per exercise.
    public struct Day: Equatable, Sendable {
        public var date: Date
        public var sets: [String: Int]
        public init(date: Date, sets: [String: Int]) { self.date = date; self.sets = sets }
    }

    public struct Warning: Equatable, Sendable {
        public var area: BodyArea
        public var text: String
    }

    /// Sets loading each area in a window.
    public static func load(_ days: [Day], from: Date, to: Date, catalog: Catalog = .bundled) -> [BodyArea: Double] {
        var out: [BodyArea: Double] = [:]
        for d in days where d.date >= from && d.date < to {
            for (id, n) in d.sets {
                guard let ex = catalog.exercise(id) else { continue }
                for a in PainMap.loads(ex) { out[a, default: 0] += Double(n) }
            }
        }
        return out
    }

    /// Warnings when a joint's load this week is 1.5× its 4-week average (and meaningful), or a sore
    /// spot has come back 2+ times in 30 days.
    public static func warnings(_ days: [Day], soreReports: [(area: BodyArea, date: Date)], now: Date,
                                catalog: Catalog = .bundled) -> [Warning] {
        let week = now.addingTimeInterval(-7 * 86400), month = now.addingTimeInterval(-28 * 86400)
        let acute = load(days, from: week, to: now.addingTimeInterval(1), catalog: catalog)
        let chronic = load(days, from: month, to: now.addingTimeInterval(1), catalog: catalog).mapValues { $0 / 4 }
        var out: [Warning] = []
        for a in BodyArea.allCases {
            let ac = acute[a] ?? 0, ch = chronic[a] ?? 0
            if ac >= 15, ch > 0, ac / ch >= 1.5 {
                out.append(Warning(area: a, text: "\(a.name): \(Int(ac)) sets loaded it this week, \(String(format: "%.1f", ac / ch))× your usual. Jumps like this come before most overuse injuries; keep next week closer to normal."))
            }
            let recent = soreReports.filter { $0.area == a && $0.date >= now.addingTimeInterval(-30 * 86400) }
            if recent.count >= 2 {
                out.append(Warning(area: a, text: "\(a.name) has been sore \(recent.count) times this month. Worth a lighter variation for 2 weeks (Joint-Friendly Strength) or getting it looked at."))
            }
        }
        return out
    }
}

// MARK: - 7. Recovery forecast

public enum RecoveryForecast {
    /// One day: the strain you put in and the next morning's recovery.
    public struct Pair: Codable, Equatable, Sendable {
        public var strain: Double
        public var nextRecovery: Int
        public init(strain: Double, nextRecovery: Int) { self.strain = strain; self.nextRecovery = nextRecovery }
    }

    public struct Model: Equatable, Sendable {
        public var intercept: Double
        public var slope: Double
        public var learned: Bool
    }

    /// Least squares on your own days (5+); otherwise a typical drop of about 2.5 points per strain point.
    public static func model(_ pairs: [Pair], baseline: Double?) -> Model {
        let p = pairs.suffix(60)
        if p.count >= 5 {
            let xs = p.map(\.strain), ys = p.map { Double($0.nextRecovery) }
            let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
            let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
            if sxx > 1 {
                let sxy = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
                let slope = min(0.5, max(-6, sxy / sxx))
                return Model(intercept: my - slope * mx, slope: slope, learned: true)
            }
        }
        let base = baseline ?? 60
        return Model(intercept: base + 2.5 * 10, slope: -2.5, learned: false)
    }

    public static func predict(strain: Double, model m: Model) -> Int {
        Int(min(99, max(1, (m.intercept + m.slope * strain).rounded())))
    }

    /// WHOOP-style strain from a session's training load when WHOOP hasn't scored the day yet.
    public static func strain(fromLoad load: Double) -> Double { min(21, 4 + load / 12) }

    /// Average miss (points) between earlier forecasts and what WHOOP said.
    public static func accuracy(_ pairs: [(predicted: Int, actual: Int)]) -> Double? {
        guard !pairs.isEmpty else { return nil }
        return Double(pairs.reduce(0) { $0 + abs($1.predicted - $1.actual) }) / Double(pairs.count)
    }

    public static func line(_ r: Int) -> String {
        let color = r >= 67 ? "green" : r >= 34 ? "yellow" : "red"
        return "Tomorrow's recovery: about \(r)% (\(color))."
    }
}

// MARK: - 8. Taste learning

public enum Taste {
    public enum Event: String, Codable, Sendable { case love, dislike, swappedAway, swappedTo, skipped }

    /// Score per exercise: love +3, dislike −3, swapped away −1, swapped to +0.5, skipped (not for pain or time) −1.
    public static func scores(_ events: [(id: String, event: Event)]) -> [String: Double] {
        var s: [String: Double] = [:]
        for e in events {
            switch e.event {
            case .love: s[e.id, default: 0] += 3
            case .dislike: s[e.id, default: 0] -= 3
            case .swappedAway: s[e.id, default: 0] -= 1
            case .swappedTo: s[e.id, default: 0] += 0.5
            case .skipped: s[e.id, default: 0] -= 1
            }
        }
        return s
    }

    public static let dislikeAt = -3.0

    /// Accessories you clearly don't like become the best-liked choice you have the gear for.
    /// Main lifts, logged items and hand-added extras stay. Returns a line per change.
    @discardableResult
    public static func apply(_ scores: [String: Double], to s: inout Session, keep: Set<String>,
                             gear: GearProfile, catalog: Catalog = .bundled) -> [String] {
        var notes: [String] = []
        var used = Set(s.items.compactMap(\.exerciseID))
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices {
                let item = s.blocks[bi].items[ii]
                guard item.kind == .accessory, !item.isExtra, !keep.contains(item.key), let id = item.exerciseID,
                      (scores[id] ?? 0) <= dislikeAt, let ex = catalog.exercise(id) else { continue }
                let options = catalog.swapChoices(for: ex.category)
                    .filter { $0.unit == ex.unit && gear.has($0) && !used.contains($0.id) && (scores[$0.id] ?? 0) > dislikeAt }
                    .sorted { (scores[$0.id] ?? 0, $1.id) > (scores[$1.id] ?? 0, $0.id) }
                guard let pick = options.first else { continue }
                used.insert(pick.id)
                var new = item
                new.exerciseID = pick.id; new.name = pick.name; new.equipment = pick.eq; new.side = pick.side; new.detail = pick.cue
                s.blocks[bi].items[ii] = new
                notes.append("\(pick.name) instead of \(ex.name) (you don't like it).")
            }
        }
        return notes
    }
}

// MARK: - Swap options (a real list to choose from)

public enum SwapOptions {
    public struct Option: Equatable, Sendable, Identifiable {
        public var exercise: Exercise
        /// "Liked", "Easier on your knee", "Same move"...
        public var tags: [String]
        public var id: String { exercise.id }
    }

    public struct Group: Equatable, Sendable, Identifiable {
        public var title: String
        public var options: [Option]
        public var id: String { title }
    }

    /// The muscle an exercise works most.
    public static func mainMuscle(_ ex: Exercise) -> Muscle? {
        MuscleMap.work(ex).max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key
    }

    /// Everything you could do instead, grouped: same kind of move first, then anything else that
    /// works the same main muscle. Only gear you have, nothing already in today's session, and
    /// liked or sore-friendly picks first in each group.
    public static func groups(for item: SessionItem, in session: Session, gear: GearProfile, sore: Set<BodyArea> = [],
                              taste: [String: Double] = [:], catalog: Catalog = .bundled) -> [Group] {
        guard let id = item.exerciseID, let ex = catalog.exercise(id) else { return [] }
        let used = Set(session.items.compactMap(\.exerciseID))
        func ok(_ e: Exercise) -> Bool {
            e.id != id && !used.contains(e.id) && gear.has(e) && e.unit == ex.unit
        }
        func option(_ e: Exercise, extra: [String] = []) -> Option {
            var tags = extra
            if (taste[e.id] ?? 0) >= 2 { tags.insert("Liked", at: 0) }
            if !sore.isEmpty {
                let hit = PainMap.loads(e).intersection(sore)
                if hit.isEmpty { tags.append("Easy on your " + sore.sorted { $0.rawValue < $1.rawValue }.map { $0.name.lowercased() }.joined(separator: " and ")) }
                else { tags.append("Loads your " + hit.sorted { $0.rawValue < $1.rawValue }.map { $0.name.lowercased() }.joined(separator: " and ")) }
            }
            return Option(exercise: e, tags: tags)
        }
        func rank(_ a: Exercise, _ b: Exercise) -> Bool {
            let sa = (PainMap.loads(a).isDisjoint(with: sore) ? 1 : 0, taste[a.id] ?? 0)
            let sb = (PainMap.loads(b).isDisjoint(with: sore) ? 1 : 0, taste[b.id] ?? 0)
            return sa != sb ? sa > sb : a.name < b.name
        }
        var seen = Set<String>()
        var out: [Group] = []
        // Same kind of move: the stand-ins and the swap list (for a main lift: the other main lifts and their variations).
        var same: [Exercise] = (SessionBuilder.standIns[id] ?? []).compactMap(catalog.exercise)
        if ex.category == "main" {
            same += catalog.mainLifts + ["squatvar", "benchvar", "dlvar"].flatMap { catalog.accessories(in: $0) }
            same = same.filter { mainMuscle($0) == mainMuscle(ex) }
        } else {
            same += catalog.swapChoices(for: ex.category)
        }
        let sameList = same.filter { ok($0) && seen.insert($0.id).inserted }.sorted(by: rank)
        if !sameList.isEmpty { out.append(Group(title: "Same kind of move", options: sameList.map { option($0) })) }
        if let m = mainMuscle(ex) {
            let all = catalog.mainLifts + catalog.accessories
            let muscle = all.filter { e in ok(e) && !seen.contains(e.id) && (MuscleMap.work(e)[m] ?? 0) >= 1 }.sorted(by: rank)
            for e in muscle { seen.insert(e.id) }
            if !muscle.isEmpty { out.append(Group(title: "Also works your \(m.name.lowercased())", options: muscle.map { option($0) })) }
            let helpers = all.filter { e in ok(e) && !seen.contains(e.id) && (MuscleMap.work(e)[m] ?? 0) >= 0.5 }.sorted(by: rank)
            if !helpers.isEmpty { out.append(Group(title: "Hits your \(m.name.lowercased()) a bit", options: helpers.map { option($0) })) }
        }
        return out
    }
}

extension SwapOptions {
    /// Swaps picked by hand in a built or designed workout (the plan builder applies them itself).
    public static func apply(_ swaps: [String: String], to s: inout Session, catalog: Catalog = .bundled) {
        guard !swaps.isEmpty else { return }
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices {
                let item = s.blocks[bi].items[ii]
                guard let id = swaps[item.key], id != item.exerciseID, let ex = catalog.exercise(id) else { continue }
                s.blocks[bi].items[ii].exerciseID = ex.id
                s.blocks[bi].items[ii].name = ex.name
                s.blocks[bi].items[ii].equipment = ex.eq
                s.blocks[bi].items[ii].side = ex.side
                s.blocks[bi].items[ii].detail = ex.cue
            }
        }
    }
}
