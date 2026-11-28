import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct ResearchTests {
    func build(_ id: ProgramID, _ slot: Slot, week: Int = 1, readiness: Readiness = .normal, days: Int = 4) -> (Session, ProgramState) {
        let s = ProgramState(week: week, program: id, days: days)
        return (SessionBuilder.build(slot: slot, context: SessionDraft(slot: slot, state: s, readiness: readiness).context(for: s)), s)
    }

    // Power primer
    @Test func jumpsGoFirstOnTheFirstTwoLegDaysOnly() throws {
        var (a, st) = build(.ripped, .B)   // Lower A is the first leg day
        #expect(PowerPrimer.add(&a, state: st))
        #expect(a.blocks.first?.items.first?.key == "jump")
        #expect(a.item("jump")?.exerciseID == "pogohop")
        var (upper, st2) = build(.ripped, .A)
        #expect(!PowerPrimer.add(&upper, state: st2))
        var (light, st3) = build(.ripped, .B, readiness: .beat)
        #expect(!PowerPrimer.add(&light, state: st3))
        var (oly, st4) = build(.olympic, .A)
        #expect(!PowerPrimer.add(&oly, state: st4))
        var (later, st5) = build(.ripped, .B, week: 5)
        PowerPrimer.add(&later, state: st5)
        #expect(later.item("jump")?.exerciseID == "squatjump")
        #expect(Set(later.items.map(\.key)).count == later.items.count)
    }

    // Order rule
    @Test func cleansAddedByHandMoveToTheFront() {
        var d = SessionDraft(slot: .A, week: 1)
        d.extras = ["powerclean", "curl"]
        var s = SessionBuilder.build(slot: .A, context: d.context(runMinutes: 25))
        #expect(SessionOrder.powerFirst(&s))
        #expect(s.items.first?.exerciseID == "powerclean")
        #expect(s.blocks.contains { $0.kind == .extras && $0.items.contains { $0.exerciseID == "curl" } })
        #expect(Set(s.blocks.map(\.kind)).count == s.blocks.count)
    }

    // AMRAP
    @Test func amrapWeeksAndDoubleJump() {
        #expect([3, 7, 11].allSatisfy { Amrap.isWeek(ProgramWeek($0)) })
        #expect(!Amrap.isWeek(ProgramWeek(4)))
        var (s, _) = build(.ripped, .A, week: 3)
        #expect(Amrap.mark(&s))
        var item = s.item("main")!
        item.key = "x"
        let rec = LiftRecord(exerciseID: item.exerciseID!, workingWeight: 200)
        let big = finish(item, sets(200, Array(repeating: 8, count: item.sets - 1) + [item.high + 4]), record: rec, week: 3)
        let plain = finish({ var i = item; i.amrap = false; return i }(), sets(200, Array(repeating: 8, count: item.sets - 1) + [item.high + 4]), record: rec, week: 3)
        #expect((big.lifts[item.exerciseID!]?.workingWeight ?? 0) > (plain.lifts[item.exerciseID!]?.workingWeight ?? 0))
    }

    // Rescue and short weeks
    @Test func rescuedLiftJoinsTheNextSession() throws {
        let (skipped, _) = build(.ripped, .B)   // Lower A: squat
        let r = try #require(Rescue.lift(from: skipped))
        #expect(r.exerciseID == "squat")
        var (next, _) = build(.ripped, .C)
        let notes = Rescue.add(&next, [r])
        #expect(notes.count == 1 && next.item("rescue0")?.sets == 2)
        var (same, _) = build(.ripped, .B)
        #expect(Rescue.add(&same, [r]).isEmpty)
    }

    @Test func shortWeekKeepsMainLiftDays() {
        let keep = Rescue.keep([.A, .B, .C, .D, .E], count: 3) { [.B, .D, .E].contains($0) }
        #expect(keep == [.B, .D, .E])
        #expect(Rescue.keep([.A, .B], count: 5) { _ in false } == [.A, .B])
    }

    // Max heart rate
    @Test func learnsAHigherMaxFromSustainedReadings() {
        let s = [180, 182, 181].enumerated().map { HeartRate.Sample(date: t0 + Double($0.offset * 2), bpm: $0.element) }
        #expect(HeartRate.learnedMax(current: 176, samples: s, now: t0 + 5) == 180)
        #expect(HeartRate.learnedMax(current: 176, samples: Array(s.prefix(2)), now: t0 + 5) == nil)
        let spike = [230, 231, 232].enumerated().map { HeartRate.Sample(date: t0 + Double($0.offset), bpm: $0.element) }
        #expect(HeartRate.learnedMax(current: 176, samples: spike, now: t0 + 3) == nil)
    }

    // Longevity
    @Test func longevityLinesAndNudge() {
        let t = LongevityTest(date: t0, sitToRise: 9, oneLegLeft: true, oneLegRight: false, hangSeconds: 45, farmerSeconds: 70, farmerWeight: 50)
        let lines = Longevity.lines(t)
        #expect(lines.count == 4 && lines[1].contains("right"))
        #expect(Longevity.ageNudge(t) == 0)   // -1 sit-to-rise, +1 balance
        #expect(LongevityTest(date: t0, sitToRise: 14).sitToRise == 10)
    }

    // Habits
    @Test func habitEffectsOnNextDayRecovery() {
        var log: [String: [Habit]] = [:]
        var days: [Insights.Day] = []
        let cal = Calendar.current
        for i in 0..<10 {
            let d = cal.startOfDay(for: t0 + Double(i) * day)
            let drink = i % 2 == 0
            log[Habits.dayKey(d)] = drink ? [.alcohol] : []
            let next = cal.date(byAdding: .day, value: 1, to: d)!
            days.append(Insights.Day(date: next, recovery: drink ? 40 : 70, sleepHours: 7))
        }
        let fx = Habits.effects(log, days: days)
        #expect(fx.first?.habit == .alcohol && fx.first?.diff == -30)
    }

    // Zone 2, protein, warm-ups, cap
    @Test func polarizedSummary() {
        let p = Polarized.summary([[0, 600, 1800, 300, 600, 0]])
        #expect(p.easy == 40 && p.moderate == 5 && p.hard == 10)
        #expect(Polarized.summary([]).easyShare == nil)
    }

    @Test func proteinPerMeal() {
        #expect(Nutrition.perMeal(190) == 50)
        #expect(Nutrition.perMeal(40) == 20)
    }

    @Test func warmUpFitsTheDay() {
        let (legs, _) = build(.ripped, .B)
        let m = WarmUpPrep.moves(legs, sore: [.knee], hour: 6)
        #expect(m.first?.contains("cold morning") == true)
        #expect(m.contains { $0.contains("Leg swings") } && m.contains { $0.contains("Wall sit") })
        let (intervals, _) = build(.vo2Max, .A)
        #expect(WarmUpPrep.moves(intervals, sore: [], hour: 12).isEmpty)
    }

    @Test func stackedAdjustmentsAreCapped() {
        let (base, _) = build(.ripped, .A)
        var s = base
        for bi in s.blocks.indices { for ii in s.blocks[bi].items.indices { s.blocks[bi].items[ii].sets = 1 } }
        AdjustCap.cap(&s, base: base)
        for item in s.items where item.isLift {
            #expect(item.sets >= max(1, base.item(item.key)!.sets - 1))
        }
    }
}
