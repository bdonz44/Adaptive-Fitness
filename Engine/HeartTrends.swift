import Foundation

/// Heart rate across a whole workout and across weeks: the session graph, recovery between sets,
/// drift, heart rate at a treadmill pace, weekly load spikes, and flags when something's off.
public enum HeartTrends {
    public static let traceStep = 10.0

    // MARK: One workout

    /// Heart rate every 10 seconds from `start` (each point is the average of its 10 seconds; gaps carry the last value).
    public static func trace(_ samples: [HeartRate.Sample], from start: Date, to end: Date) -> [Int] {
        let inside = samples.filter { $0.date >= start && $0.date <= end }.sorted { $0.date < $1.date }
        guard !inside.isEmpty, end > start else { return [] }
        let n = min(1080, Int((end.timeIntervalSince(start) / traceStep).rounded(.up)))   // 3 hours max
        var out: [Int] = []
        var last = inside[0].bpm
        var i = 0
        for k in 0..<n {
            let to = start.addingTimeInterval(Double(k + 1) * traceStep)
            var sum = 0, count = 0
            while i < inside.count, inside[i].date < to { sum += inside[i].bpm; count += 1; i += 1 }
            if count > 0 { last = Int((Double(sum) / Double(count)).rounded()) }
            out.append(last)
        }
        return out
    }

    /// Average drop in the first 45 seconds of each rest (from the peak at the end of the set).
    public static func restDrop(_ samples: [HeartRate.Sample], restStarts: [Date]) -> Int? {
        let sorted = samples.sorted { $0.date < $1.date }
        var drops: [Int] = []
        for r in restStarts {
            guard let peak = sorted.filter({ $0.date >= r.addingTimeInterval(-10) && $0.date <= r.addingTimeInterval(5) }).map(\.bpm).max(),
                  let after = nearest(sorted, to: r.addingTimeInterval(45)) else { continue }
            let d = peak - after
            if (0...80).contains(d) { drops.append(d) }
        }
        guard drops.count >= 3 else { return nil }
        return Int((Double(drops.reduce(0, +)) / Double(drops.count)).rounded())
    }

    /// Heart rate at the end of sets: last third of the workout's sets minus the first third.
    public static func drift(_ samples: [HeartRate.Sample], restStarts: [Date]) -> Int? {
        let sorted = samples.sorted { $0.date < $1.date }
        let peaks: [Int] = restStarts.sorted().compactMap { r in
            sorted.filter { $0.date >= r.addingTimeInterval(-10) && $0.date <= r.addingTimeInterval(5) }.map(\.bpm).max()
        }
        guard peaks.count >= 6 else { return nil }
        let third = peaks.count / 3
        let first = peaks.prefix(third), last = peaks.suffix(third)
        let a = Double(first.reduce(0, +)) / Double(first.count), b = Double(last.reduce(0, +)) / Double(last.count)
        return Int((b - a).rounded())
    }

    /// Average heart rate in the second half of each work round (rounds end at `workEnds`).
    public static func paceHeart(_ samples: [HeartRate.Sample], workEnds: [Date], workSeconds: Int) -> Int? {
        guard workSeconds >= 20 else { return nil }
        var values: [Int] = []
        for end in workEnds {
            let from = end.addingTimeInterval(-Double(workSeconds) / 2)
            values += samples.filter { $0.date >= from && $0.date <= end }.map(\.bpm)
        }
        guard values.count >= 5 else { return nil }
        return Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }

    static func nearest(_ sorted: [HeartRate.Sample], to t: Date, within: Double = 5) -> Int? {
        sorted.filter { abs($0.date.timeIntervalSince(t)) <= within }
            .min { abs($0.date.timeIntervalSince(t)) < abs($1.date.timeIntervalSince(t)) }?.bpm
    }

    // MARK: Across weeks

    public struct Point: Equatable, Sendable {
        public var date: Date
        public var heart: SessionHeart
        public init(date: Date, heart: SessionHeart) { self.date = date; self.heart = heart }
    }

    public struct Trend: Equatable, Sendable {
        public var title: String
        public var latest: String
        /// e.g. "+4 vs your average": nil until there's enough history.
        public var change: String?
        /// True when the change is good.
        public var good: Bool?
        public var values: [(date: Date, value: Double)]
        public static func == (a: Trend, b: Trend) -> Bool { a.title == b.title && a.latest == b.latest && a.change == b.change }
    }

    /// Latest vs the average of the 5 before it (needs 3+ before).
    static func compare(_ values: [Double]) -> Double? {
        guard values.count >= 4, let last = values.last else { return nil }
        let before = values.dropLast().suffix(5)
        return last - before.reduce(0, +) / Double(before.count)
    }

    public static func trends(_ points: [Point]) -> [Trend] {
        let p = points.sorted { $0.date < $1.date }
        var out: [Trend] = []
        func series(_ f: (SessionHeart) -> Double?) -> [(date: Date, value: Double)] {
            p.compactMap { x in f(x.heart).map { (x.date, $0) } }
        }
        func add(_ title: String, _ s: [(date: Date, value: Double)], unit: String, higherIsBetter: Bool) {
            guard let last = s.last else { return }
            let d = compare(s.map(\.value))
            out.append(Trend(title: title, latest: "\(Int(last.value.rounded())) \(unit)",
                             change: d.map { "\($0 >= 0 ? "+" : "")\(Int($0.rounded())) vs your average" },
                             good: d.map { abs($0) < 1 ? true : ($0 > 0) == higherIsBetter }, values: s))
        }
        add("Recovery after hard efforts", series { $0.recovery.map(Double.init) }, unit: "bpm drop in 1 min", higherIsBetter: true)
        add("Recovery between sets", series { $0.restDrop.map(Double.init) }, unit: "bpm drop in 45 s", higherIsBetter: true)
        add("Drift across the workout", series { $0.drift.map(Double.init) }, unit: "bpm", higherIsBetter: false)
        return out
    }

    /// Heart rate at the same treadmill workout and speed (±0.1 mph): first vs latest.
    public static func paceLines(_ points: [Point]) -> [String] {
        var groups: [String: [(date: Date, pace: PaceHeart)]] = [:]
        for x in points { if let pc = x.heart.pace { groups["\(pc.name)|\(Int((pc.speed * 10).rounded()))|\(Int(pc.incline.rounded()))", default: []].append((x.date, pc)) } }
        return groups.values.compactMap { g -> String? in
            let s = g.sorted { $0.date < $1.date }
            guard s.count >= 2, let a = s.first, let b = s.last else { return nil }
            let d = b.pace.bpm - a.pace.bpm
            let speed = String(format: "%.1f", b.pace.speed)
            let when = a.date.formatted(.dateTime.month(.abbreviated).day())
            if d <= -3 { return "\(b.pace.name) at \(speed) mph: \(-d) bpm lower than \(when). Your engine is improving." }
            if d >= 5 { return "\(b.pace.name) at \(speed) mph: \(d) bpm higher than \(when). Tired, hot or under-recovered?" }
            return "\(b.pace.name) at \(speed) mph: about the same heart rate as \(when)."
        }.sorted()
    }

    /// Weekly load (Edwards) for Monday-start weeks, newest last.
    public static func weeklyLoad(_ points: [Point], now: Date, weeks: Int = 8, calendar: Calendar = .current) -> [(start: Date, load: Double)] {
        Volume.byWeek(points.map { (date: $0.date, pounds: SessionLoad.edwards($0.heart.zoneSeconds)) }, now: now, weeks: weeks, calendar: calendar)
            .map { (start: $0.start, load: $0.pounds) }
    }

    /// This week vs the average of the 4 before (needs some load in those weeks).
    public static func loadRatio(_ weeks: [(start: Date, load: Double)]) -> Double? {
        guard weeks.count >= 5, let now = weeks.last?.load else { return nil }
        let before = weeks.dropLast().suffix(4).map(\.load)
        let avg = before.reduce(0, +) / Double(before.count)
        guard avg > 20, before.filter({ $0 > 0 }).count >= 3 else { return nil }
        return now / avg
    }

    /// Plain warnings and wins from the latest workout and this week.
    public static func flags(_ points: [Point], now: Date) -> [String] {
        let p = points.sorted { $0.date < $1.date }
        var out: [String] = []
        let rest = p.compactMap { $0.heart.restDrop.map(Double.init) }
        if let d = compare(rest), let last = rest.last, d < -0.2 * (last - d) {
            out.append("Recovery between sets was \(Int((-d / (last - d) * 100).rounded()))% slower than usual last workout. Rough day, poor sleep, or coming down with something?")
        }
        let hrr = p.compactMap { $0.heart.recovery.map(Double.init) }
        if let d = compare(hrr), let last = hrr.last, d < -0.2 * (last - d) {
            out.append("Heart-rate recovery after hard efforts dropped \(Int(-d.rounded())) bpm below your average. Keep the next day easy if WHOOP agrees.")
        }
        if let last = p.last, let drift = last.heart.drift, drift >= 15 {
            out.append("Heart rate climbed \(drift) bpm from early to late sets. Usually heat or low water: drink more next time.")
        }
        let peaks = p.filter { $0.heart.recovery != nil }.compactMap { $0.heart.peak.map(Double.init) }
        if let d = compare(peaks), d <= -8 {
            out.append("Couldn't reach your usual peak on intervals (\(Int(-d.rounded())) bpm under). That often means fatigue.")
        }
        if let r = loadRatio(weeklyLoad(p, now: now)) {
            if r >= 1.5 { out.append("This week's heart-rate load is \(String(format: "%.1f", r))× your recent weeks. Big jumps are when injuries happen: keep the extras easy.") }
            else if r >= 1.2 { out.append("Load is building (\(String(format: "%.1f", r))× recent weeks). Good, as long as sleep keeps up.") }
        }
        return out
    }
}
