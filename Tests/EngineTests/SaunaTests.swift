import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct SaunaTests {
    let cal = Calendar.current
    func day(_ n: Int, hour: Int = 18) -> Date {
        cal.date(byAdding: .hour, value: hour, to: cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: Date()))!)!
    }

    @Test func whoopSaunaJoinsButNotTwice() {
        let logged = [SaunaSession(date: day(0), minutes: 25)]
        let same = WhoopWorkout(start: day(0).addingTimeInterval(600), end: day(0).addingTimeInterval(600 + 1500), sport: "Sauna", strain: nil, averageHR: nil, maxHR: nil, kilojoules: nil, zoneSeconds: [])
        let other = WhoopWorkout(start: day(-2), end: day(-2).addingTimeInterval(1800), sport: "sauna", strain: nil, averageHR: nil, maxHR: nil, kilojoules: nil, zoneSeconds: [])
        let run = WhoopWorkout(start: day(-1), end: day(-1).addingTimeInterval(1800), sport: "running", strain: nil, averageHR: nil, maxHR: nil, kilojoules: nil, zoneSeconds: [])
        let all = Sauna.merged(logged, whoop: [same, other, run])
        #expect(all.count == 2)
        #expect(all.first?.fromWhoop == true)
        #expect(all.first?.minutes == 30)
    }

    @Test func savingWhoopSessionsDoesNotDuplicate() {
        let w = WhoopWorkout(start: day(-1), end: day(-1).addingTimeInterval(1500), sport: "Sauna", strain: nil, averageHR: nil, maxHR: nil, kilojoules: nil, zoneSeconds: [])
        let saved = Sauna.merged([], whoop: [w])
        #expect(saved.count == 1)
        #expect(Sauna.merged(saved, whoop: [w]).count == 1)
    }

    @Test func unscoredSaunaStillComesThrough() {
        let json: [String: Any] = ["records": [
            ["start": "2026-11-29T20:00:00.000Z", "end": "2026-11-29T20:25:00.000Z", "sport_name": "sauna", "score_state": "UNSCORABLE"],
            ["start": "2026-11-29T18:00:00.000Z", "end": "2026-11-29T18:40:00.000Z", "sport_name": "running", "score_state": "PENDING_SCORE"],
        ]]
        let w = WhoopWorkout.parse(json)
        #expect(w.count == 1 && w[0].sport == "sauna" && w[0].zoneSeconds.count == 6)
        #expect(WhoopWorkout.describe(json).count == 2)
        #expect(WhoopWorkout.match(w, start: w[0].start, end: w[0].end) == nil)
    }

    @Test func editedWhoopSessionDoesNotComeBack() {
        let w = WhoopWorkout(start: day(-1), end: day(-1).addingTimeInterval(1500), sport: "Sauna", strain: nil, averageHR: nil, maxHR: nil, kilojoules: nil, zoneSeconds: [])
        var saved = Sauna.merged([], whoop: [w])
        saved[0].date = day(-1).addingTimeInterval(5 * 3600)
        #expect(Sauna.merged(saved, whoop: [w]).count == 1)
        #expect(Sauna.unique(saved + saved).count == 1)
    }

    @Test func saunaIsNeverCardio() {
        let w = WhoopWorkout(start: day(0), end: day(0).addingTimeInterval(1800), sport: "Sauna", strain: nil, averageHR: nil, maxHR: nil, kilojoules: nil, zoneSeconds: [])
        #expect(!WhoopCardio.counts(w, sessionsFinished: []))
    }

    @Test func lastSevenDaysCounts() {
        let s = [SaunaSession(date: day(0), minutes: 20), SaunaSession(date: day(-6), minutes: 30), SaunaSession(date: day(-8), minutes: 40)]
        let t = Sauna.lastSevenDays(s, now: day(0, hour: 23))
        #expect(t.count == 2 && t.minutes == 50)
    }

    @Test func recoveryEffectNeedsData() {
        var sessions: [SaunaSession] = []
        var days: [Insights.Day] = []
        for n in -20 ... -1 {
            let sauna = n % 2 == 0
            if sauna { sessions.append(SaunaSession(date: day(n), minutes: 20)) }
            days.append(Insights.Day(date: cal.startOfDay(for: day(n + 1)), recovery: sauna ? 70 : 60, sleepHours: nil))
        }
        #expect(Sauna.recoveryEffect(sessions, days: days) == 10)
        #expect(Sauna.recoveryEffect(Array(sessions.prefix(2)), days: days) == nil)
    }

    @Test func limitsAreSane() {
        let s = SaunaSession(date: Date(), minutes: 900, tempF: 900)
        #expect(s.minutes == 180 && s.tempF == 250)
    }

    @Test func streakCountsFullWeeks() {
        var c = cal
        c.firstWeekday = 2
        let thisWeek = c.dateInterval(of: .weekOfYear, for: Date())!.start
        var s: [SaunaSession] = []
        for w in 1...2 {
            let start = c.date(byAdding: .weekOfYear, value: -w, to: thisWeek)!
            for d in 0..<3 { s.append(SaunaSession(date: start.addingTimeInterval(Double(d) * 86400 + 3600), minutes: 20)) }
        }
        #expect(Sauna.streak(s, now: Date()) == 2)
    }
}

@Suite struct SaunaTrainingTests {
    @Test func timingFollowsTheDay() {
        #expect(Sauna.timing(trainedToday: true, trainingLeft: false, inSaunaToday: false)?.contains("now") == true)
        #expect(Sauna.timing(trainedToday: false, trainingLeft: true, inSaunaToday: false)?.contains("Train first") == true)
        #expect(Sauna.timing(trainedToday: true, trainingLeft: false, inSaunaToday: true) == nil)
    }

    @Test func weighInAfterSaunaIsFlagged() {
        let s = SaunaSession(date: Date(timeIntervalSince1970: 1_000_000), minutes: 30)
        let end = s.date.addingTimeInterval(1800)
        #expect(Sauna.skewsWeighIn(at: end.addingTimeInterval(3600), sessions: [s]) != nil)
        #expect(Sauna.skewsWeighIn(at: end.addingTimeInterval(13 * 3600), sessions: [s]) == nil)
        #expect(Sauna.skewsWeighIn(at: s.date.addingTimeInterval(-3600), sessions: [s]) == nil)
    }

    @Test func reviewLine() {
        let now = Date()
        let s = (0..<3).map { SaunaSession(date: now.addingTimeInterval(Double(-$0) * 86400 - 60), minutes: 20) }
        let line = Sauna.reviewLine(s, from: now.addingTimeInterval(-7 * 86400), to: now, effect: 4)
        #expect(line?.contains("3 sessions, 60 min (target hit)") == true)
        #expect(line?.contains("+4%") == true)
        #expect(Sauna.reviewLine([], from: now.addingTimeInterval(-7 * 86400), to: now, effect: nil) == nil)
    }

    @Test func eventPhases() {
        let cal = Calendar.current
        let now = cal.startOfDay(for: Date())
        let race = { (d: Int, k: RaceEvent.Kind) in RaceEvent(kind: k, date: cal.date(byAdding: .day, value: d, to: now)!) }
        #expect(Sauna.eventAdvice(race(20, .hyrox), now: now)?.contains("Heat block") == true)
        #expect(Sauna.eventAdvice(race(2, .run5k), now: now)?.contains("No sauna") == true)
        #expect(Sauna.eventAdvice(race(60, .hyrox), now: now) == nil)
        #expect(Sauna.eventAdvice(race(20, .other), now: now) == nil)
    }
}
