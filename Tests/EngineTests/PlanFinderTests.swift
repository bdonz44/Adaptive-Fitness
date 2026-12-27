import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct PlanFinderTests {
    func answers(_ edit: (inout PlanFinder.Answers) -> Void) -> PlanFinder.Answers {
        var a = PlanFinder.Answers(); edit(&a); return a
    }

    @Test func everyAimGivesAPlan() {
        for aim in PlanFinder.Aim.allCases {
            let p = PlanFinder.plan(answers { $0.aim = aim; $0.lift = .squat; $0.event = .hyrox }, gear: .standard)
            #expect(p != nil, "\(aim)")
            #expect(p.map { ProgramLength.options.contains($0.length) } ?? false)
            #expect(p.map { $0.program.dayOptions.contains($0.days) } ?? false)
        }
    }

    @Test func goalsPickTheRightProgram() {
        #expect(PlanFinder.plan(answers { $0.aim = .specificLift; $0.lift = .bench; $0.experience = .experienced }, gear: .standard)?.program == .benchFocus)
        #expect(PlanFinder.plan(answers { $0.aim = .specificLift; $0.lift = .deadlift; $0.experience = .experienced }, gear: .standard)?.program == .deadliftFocus)
        #expect(PlanFinder.plan(answers { $0.aim = .event; $0.event = .hyrox }, gear: .standard)?.program == .hyroxPrep)
        #expect(PlanFinder.plan(answers { $0.aim = .endurance; $0.cardio = .high }, gear: .standard)?.program == .vo2Max)
        #expect(PlanFinder.plan(answers { $0.aim = .buildMuscle; $0.weight = .gain; $0.cardio = .low; $0.experience = .experienced }, gear: .standard)?.program == .pureSize)
        #expect(PlanFinder.plan(answers { $0.aim = .health; $0.minutes = 30; $0.cardio = .medium }, gear: .standard)?.program == .busyThirty)
        #expect(PlanFinder.plan(answers { $0.place = .none }, gear: .standard)?.program == .anywhereStrong)
    }

    @Test func jointsAndAgeSteerAwayFromHeavyBar() throws {
        let p = try #require(PlanFinder.plan(answers {
            $0.aim = .stronger; $0.joints = [.knee, .lowerBack]; $0.age = .sixtyPlus; $0.cardio = .medium
        }, gear: .standard))
        #expect([.jointFriendly, .builtToLast, .kettlebellStrong, .agentCircuits].contains(p.program), "\(p.program)")
        #expect(p.tailoring.contains { $0.contains("Training around") })
    }

    @Test func gearRulesProgramsOut() {
        var noBag = GearProfile.standard; noBag.bag = false
        #expect(!PlanFinder.rank(answers { $0.aim = .duty }, gear: noBag).contains { $0.program == .strengthBoxing })
        var noKB = GearProfile.standard; noKB.kettlebells = []
        #expect(!PlanFinder.rank(answers { _ in }, gear: noKB).contains { $0.program == .kettlebellStrong })
        #expect(PlanFinder.rank(answers { $0.place = .none }, gear: .standard).map(\.program) == [.anywhereStrong])
    }

    @Test func lengthAndTime() throws {
        let now = Date(timeIntervalSince1970: 0)
        let ev = try #require(PlanFinder.plan(answers { $0.aim = .event; $0.event = .run10k; $0.eventDate = now.addingTimeInterval(9 * 604_800) }, gear: .standard, now: now))
        #expect(ev.length == 8 && ev.event == .run10k)
        let new = try #require(PlanFinder.plan(answers { $0.experience = .new; $0.recent = .none }, gear: .standard))
        #expect(new.length == 8)
        let chosen = try #require(PlanFinder.plan(answers { $0.weeks = 6 }, gear: .standard))
        #expect(chosen.length == 6)
        let short = try #require(PlanFinder.plan(answers { $0.aim = .buildMuscle; $0.minutes = 30; $0.experience = .experienced }, gear: .standard))
        if short.typicalMinutes > 35 { #expect(short.minutes == 30) }
        #expect(PlanFinder.plan(answers { $0.days = 6 }, gear: .standard)?.cautions.contains { $0.contains("6+") } == true)
    }

    @Test func alternativesAndReasons() throws {
        let p = try #require(PlanFinder.plan(answers { $0.aim = .loseFat; $0.styles = [.circuits, .dumbbellsKB] }, gear: .standard))
        #expect(p.alternatives.count == 3 && !p.alternatives.contains { $0.program == p.program })
        #expect(!p.reasons.isEmpty)
    }

    @Test func priorityMusclesAddASet() {
        let st = ProgramState(week: 1)
        var s = SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: st).context(for: st))
        let before = s.items.map(\.sets).reduce(0, +)
        let all = Set(Muscle.allCases)
        let notes = PlanFinder.prioritize(&s, muscles: all, keep: [])
        #expect(notes.count == min(2, notes.count) && s.items.map(\.sets).reduce(0, +) == before + notes.count)
        var none = SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: st).context(for: st))
        #expect(PlanFinder.prioritize(&none, muscles: [], keep: []).isEmpty)
    }

    @Test func answersRoundTrip() throws {
        let a = answers { $0.aim = .stronger; $0.joints = [.knee]; $0.priority = [.biceps]; $0.styles = [.barbell] }
        let back = try JSONDecoder().decode(PlanFinder.Answers.self, from: JSONEncoder().encode(a))
        #expect(back == a)
    }
}
