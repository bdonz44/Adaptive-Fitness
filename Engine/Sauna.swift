import Foundation

// MARK: - Infrared sauna

public struct SaunaSession: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var date: Date
    public var minutes: Int
    /// Cabin temperature in °F, if you want to note it.
    public var tempF: Int?
    /// Logged as a WHOOP "Sauna" activity (not typed in the app).
    public var fromWhoop: Bool

    public init(id: String = UUID().uuidString, date: Date, minutes: Int, tempF: Int? = nil, fromWhoop: Bool = false) {
        self.id = id
        self.date = date
        self.minutes = min(180, max(1, minutes))
        self.tempF = tempF.map { min(250, max(80, $0)) }
        self.fromWhoop = fromWhoop
    }
}

public enum Sauna {
    /// Sessions a week most sauna research uses (3-4).
    public static let weeklyTarget = 3
    public static let minuteChoices = [15, 20, 25, 30, 40]

    /// Your logged sessions plus WHOOP "Sauna" activities (a WHOOP one within 2 hours of a logged one is the same visit).
    public static func merged(_ logged: [SaunaSession], whoop: [WhoopWorkout]) -> [SaunaSession] {
        var out = logged
        let ids = Set(logged.map(\.id))
        for w in whoop where isSauna(w) {
            let id = "whoop-\(Int(w.start.timeIntervalSince1970))"
            guard !ids.contains(id), !logged.contains(where: { abs($0.date.timeIntervalSince(w.start)) < 2 * 3600 }) else { continue }
            let minutes = Int((w.end.timeIntervalSince(w.start) / 60).rounded())
            guard minutes >= 3 else { continue }
            out.append(SaunaSession(id: id, date: w.start, minutes: minutes, fromWhoop: true))
        }
        return out.sorted { $0.date < $1.date }
    }

    public static func isSauna(_ w: WhoopWorkout) -> Bool {
        (w.sport ?? "").lowercased().contains("sauna")
    }

    /// One copy of each session (by id), oldest first.
    public static func unique(_ sessions: [SaunaSession]) -> [SaunaSession] {
        var seen = Set<String>()
        return sessions.filter { seen.insert($0.id).inserted }.sorted { $0.date < $1.date }
    }

    /// Sessions and minutes in a stretch of days.
    public static func total(_ sessions: [SaunaSession], from start: Date, to end: Date) -> (count: Int, minutes: Int) {
        let s = sessions.filter { $0.date >= start && $0.date <= end }
        return (s.count, s.reduce(0) { $0 + $1.minutes })
    }

    /// The last 7 days, counting today.
    public static func lastSevenDays(_ sessions: [SaunaSession], now: Date, calendar: Calendar = .current) -> (count: Int, minutes: Int) {
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        return total(sessions, from: start, to: now)
    }

    /// Next-morning WHOOP recovery after sauna days vs other days (3+ of each needed).
    public static func recoveryEffect(_ sessions: [SaunaSession], days: [Insights.Day], calendar: Calendar = .current) -> Int? {
        let saunaDays = Set(sessions.map { Habits.dayKey($0.date, calendar: calendar) })
        var with: [Int] = [], without: [Int] = []
        for d in days {
            guard let r = d.recovery, let before = calendar.date(byAdding: .day, value: -1, to: d.date) else { continue }
            if saunaDays.contains(Habits.dayKey(before, calendar: calendar)) { with.append(r) } else { without.append(r) }
        }
        guard with.count >= 3, without.count >= 3 else { return nil }
        let a = Double(with.reduce(0, +)) / Double(with.count), b = Double(without.reduce(0, +)) / Double(without.count)
        return Int((a - b).rounded())
    }

    /// Weeks in a row (ending this week) with at least the target, Monday to Sunday.
    public static func streak(_ sessions: [SaunaSession], now: Date, calendar: Calendar = .current) -> Int {
        var cal = calendar
        cal.firstWeekday = 2
        guard var start = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return 0 }
        var weeks = 0
        // This week counts once it reaches the target; an unfinished week doesn't break the run.
        if total(sessions, from: start, to: now).count >= weeklyTarget { weeks += 1 }
        while true {
            guard let prev = cal.date(byAdding: .weekOfYear, value: -1, to: start) else { break }
            let end = start.addingTimeInterval(-1)
            guard total(sessions, from: prev, to: end).count >= weeklyTarget else { break }
            weeks += 1
            start = prev
        }
        return weeks
    }

    /// One plain tip for right now.
    public static func tip(lastSession: SaunaSession?, trainedToday: Bool, now: Date) -> String {
        if let last = lastSession, now.timeIntervalSince(last.date) < 3 * 3600 {
            return "Drink about 16 oz of water for every 20 minutes you were in."
        }
        return trainedToday
            ? "Good time for it: after training, not before heavy lifting."
            : "Infrared runs cooler (120-150°F): 20-40 minutes. Get out if you feel dizzy."
    }
}
