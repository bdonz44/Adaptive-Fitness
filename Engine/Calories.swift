import Foundation

/// Calories burned in a workout. WHOOP's number when it has scored the workout; otherwise an
/// estimate from live heart rate (Keytel et al. 2005, men), or from time (about 5 METs for lifting).
public enum Calories {
    public enum Source: String, Codable, Sendable { case whoop, heart, time, manual }

    /// kcal per minute at a heart rate (Keytel 2005, men; below 90 bpm the formula overshoots, so
    /// it's floored at a resting-plus rate).
    public static func perMinute(bpm: Int, weightLb: Double, age: Int) -> Double {
        let kg = weightLb * 0.4536
        let raw = (-55.0969 + 0.6309 * Double(bpm) + 0.1988 * kg + 0.2017 * Double(age)) / 4.184
        let floor = 1.5 * kg / 70   // about 1.5 kcal/min standing around at 70 kg
        return max(floor, raw)
    }

    /// From live heart-rate samples between two times (each sample counts until the next, up to 5 s).
    public static func fromHeart(_ samples: [HeartRate.Sample], from start: Date, to end: Date,
                                 weightLb: Double, age: Int) -> Int? {
        let inside = samples.filter { $0.date >= start && $0.date <= end }.sorted { $0.date < $1.date }
        guard inside.count >= 30 else { return nil }
        var kcal = 0.0, covered = 0.0
        for (i, s) in inside.enumerated() {
            let next = i + 1 < inside.count ? inside[i + 1].date : end
            let dt = min(5, max(0, next.timeIntervalSince(s.date)))
            kcal += perMinute(bpm: s.bpm, weightLb: weightLb, age: age) * dt / 60
            covered += dt
        }
        guard covered >= 300 else { return nil }
        // Gaps (strap dropped) are filled at the session's average rate.
        let total = end.timeIntervalSince(start)
        if covered < total { kcal *= total / covered }
        return Int(kcal.rounded())
    }

    /// From time alone: METs × kg × hours (lifting with short rests about 5 METs).
    public static func fromMinutes(_ minutes: Double, weightLb: Double, met: Double = 5) -> Int {
        Int((met * weightLb * 0.4536 * minutes / 60).rounded())
    }

    /// Weekly totals (Monday-start weeks, newest last).
    public static func byWeek(_ sessions: [(date: Date, kcal: Int)], now: Date, weeks: Int = 8) -> [(start: Date, kcal: Int)] {
        Volume.byWeek(sessions.map { (date: $0.date, pounds: Double($0.kcal)) }, now: now, weeks: weeks)
            .map { (start: $0.start, kcal: Int($0.pounds.rounded())) }
    }
}
