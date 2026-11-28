import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct CheckInRestTests {
    func session(readiness: Readiness = .normal, week: Int = 1) -> Session {
        let s = ProgramState(week: week, program: .ripped, days: 4)
        return SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: s, readiness: readiness).context(for: s))
    }

    @Test func answersPickTheWeek() {
        func c(_ a: Int, _ b: Int, _ d: Int) -> WeekAdjust { CheckIn.adjust(WeeklyCheckIn(week: 1, sleep: a, stress: b, soreness: d, date: t0)) }
        #expect(c(1, 4, 4) == .easier)
        #expect(c(2, 2, 3) == .easier)
        #expect(c(3, 3, 3) == .normal)
        #expect(c(5, 4, 4) == .harder)
        #expect(c(5, 5, 3) == .normal)
        #expect(WeeklyCheckIn(week: 1, sleep: 9, stress: 0, soreness: 3, date: t0).sleep == 5)
    }

    @Test func easierTrimsAccessoriesAndFinishersButKeepsMainAndLoggedWork() throws {
        var s = session()
        let before = s
        let logged = try #require(s.items.first { $0.kind == .accessory && $0.isLift }).key
        #expect(CheckIn.apply(.easier, to: &s, keep: [logged]))
        #expect(s.item("main")?.sets == before.item("main")?.sets)
        #expect(s.item(logged)?.sets == before.item(logged)?.sets)
        for item in s.items where item.kind == .accessory && item.isLift && item.key != logged {
            #expect(item.sets == before.item(item.key)!.sets - 1)
        }
        #expect(!s.blocks.contains { $0.kind == .burnIt })
    }

    @Test func harderAddsAMainSetButNotOnLightDays() {
        var s = session()
        let sets = s.item("main")!.sets
        CheckIn.apply(.harder, to: &s, keep: [])
        #expect(s.item("main")?.sets == sets + 1)
        var beat = session(readiness: .beat)
        #expect(!CheckIn.apply(.harder, to: &beat, keep: []))
        var deload = session(week: 4)
        #expect(!CheckIn.apply(.harder, to: &deload, keep: []))
    }

    @Test func restFollowsTheSet() {
        #expect(RestRules.seconds(base: 150, isMain: true, reps: 5, low: 5, high: 5, effort: .grind).seconds == 195)
        #expect(RestRules.seconds(base: 90, isMain: false, reps: 6, low: 8, high: 12, effort: nil).seconds == 117)
        #expect(RestRules.seconds(base: 300, isMain: true, reps: 5, low: 5, high: 5, effort: .grind).seconds == 360)   // +1 min cap
        #expect(RestRules.seconds(base: 150, isMain: true, reps: 5, low: 5, high: 5, effort: .easy).seconds == 120)
        #expect(RestRules.seconds(base: 60, isMain: false, reps: 12, low: 8, high: 12, effort: .easy).seconds == 45)
        #expect(RestRules.seconds(base: 45, isMain: false, reps: 12, low: 8, high: 12, effort: .easy).reason == nil)
        #expect(RestRules.seconds(base: 90, isMain: false, reps: 10, low: 8, high: 12, effort: .solid).seconds == 90)
    }

    @Test func heartRateRecovery() {
        #expect(RestRules.recovered(bpm: 110, max: 176, elapsed: 40, total: 60))
        #expect(!RestRules.recovered(bpm: 110, max: 176, elapsed: 20, total: 60))
        #expect(!RestRules.recovered(bpm: 140, max: 176, elapsed: 50, total: 60))
        #expect(!RestRules.recovered(bpm: nil, max: 176, elapsed: 50, total: 60))
    }
}
