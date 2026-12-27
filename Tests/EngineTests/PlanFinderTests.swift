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

@Suite(.serialized) struct MadePlanTests {
    func answers(_ edit: (inout PlanFinder.Answers) -> Void) -> PlanFinder.Answers {
        var a = PlanFinder.Answers(); edit(&a); return a
    }

    @Test func makesAValidPlanForManyAnswers() {
        let catalog = Catalog.bundled
        for aim in PlanFinder.Aim.allCases {
            for days in [3, 4, 5, 6] {
                for place in PlanFinder.Place.allCases {
                    let a = answers { $0.aim = aim; $0.days = days; $0.place = place; $0.minutes = 45; $0.sameLifts = days != 4 }
                    let m = PlanMaker.make(a, gear: .standard)
                    #expect(m.days.count == min(5, days), "\(aim) \(days) \(place)")
                    for d in m.days {
                        #expect(!d.lifts.isEmpty || !d.pairs.isEmpty || d.engine != nil, "\(d.name) empty")
                        for id in d.lifts.flatMap(\.ids) + d.pairs.flatMap({ $0.flatMap { $0 } }) {
                            #expect(catalog.exercise(id) != nil, "unknown \(id)")
                        }
                        if let e = d.engine { #expect(ProgramLibrary.cardioNamed(e) != nil, "\(e)") }
                        if let f = d.finisher { #expect(ProgramLibrary.cardioNamed(f) != nil, "\(f)") }
                    }
                }
            }
        }
    }

    @Test func respectsGearJointsAndDislikes() {
        let catalog = Catalog.bundled
        let a = answers { $0.joints = [.knee, .lowerBack]; $0.dislikes = [.barbell, .running]; $0.days = 4 }
        let m = PlanMaker.make(a, gear: .standard)
        let ids = m.days.flatMap { $0.lifts.flatMap(\.ids) + $0.pairs.flatMap { $0.flatMap { $0 } } }
        for id in ids {
            let ex = catalog.exercise(id)!
            #expect(PainMap.loads(ex).isDisjoint(with: [.knee, .lowerBack]), "\(id) loads a sore joint")
        }
        #expect(!m.days.flatMap(\.lifts).contains { $0.role == "main" })
        #expect(!m.days.contains { ["Sprint Repeats", "Norwegian 4×4", "30/30 Intervals"].contains($0.finisher ?? $0.engine ?? "") })
        let none = PlanMaker.make(answers { $0.place = .none }, gear: .standard)
        for id in none.days.flatMap({ $0.lifts.flatMap(\.ids) + $0.pairs.flatMap { $0.flatMap { $0 } } }) {
            #expect(catalog.exercise(id)!.eq == .bw, "\(id) needs equipment")
        }
    }

    @Test func fitsTheMinutes() {
        for minutes in [30, 45, 60] {
            let m = PlanMaker.make(answers { $0.aim = .buildMuscle; $0.minutes = minutes; $0.cardio = .high }, gear: .standard)
            for t in PlanMaker.minutes(m, gear: .standard, catalog: .bundled) { #expect(t <= minutes + 12, "\(t) > \(minutes)") }
        }
    }

    @Test func priorityMusclesComeFirst() {
        let m = PlanMaker.make(answers { $0.priority = [.biceps]; $0.days = 4; $0.sameLifts = true }, gear: .standard)
        let upper = m.days.filter { !$0.lower && !$0.lifts.isEmpty }
        #expect(upper.allSatisfy { ["curl", "hammer", "inclinecurl", "zottman", "trxcurl"].contains($0.pairs.first?.first?.first ?? "") })
    }

    @Test func runsAsTheCustomProgram() throws {
        let m = PlanMaker.make(answers { $0.aim = .stronger; $0.days = 3 }, gear: .standard)
        let old = MadePlan.current
        MadePlan.current = m
        defer { MadePlan.current = old }
        #expect(ProgramID.custom.dayOptions == [3])
        #expect(ProgramID.listed.contains(.custom))
        let sessions = ProgramPreview.sessions(.custom, days: 3, length: 12, week: 1)
        #expect(sessions.count == 3 && sessions.allSatisfy { !$0.blocks.isEmpty })
        #expect(sessions[0].items.contains { $0.key == "main" })
        let back = try JSONDecoder().decode(MadePlan.self, from: JSONEncoder().encode(m))
        #expect(back == m)
    }

    @Test func madeWinsWhenNothingFits() throws {
        // Hates barbells and circuits, bad knees and back, wants muscle in 30 min with lots of cardio.
        let a = answers {
            $0.aim = .buildMuscle; $0.dislikes = [.barbell, .circuits, .running]; $0.joints = [.knee, .lowerBack, .shoulder]
            $0.minutes = 30; $0.cardio = .high; $0.days = 5
        }
        let p = try #require(PlanFinder.plan(a, gear: .standard))
        #expect(p.madeIsBest && p.program == .custom && !p.issues.isEmpty)
        #expect(!p.alternatives.contains { $0.program == .custom })
        // A clean match keeps the built-in program.
        let fit = try #require(PlanFinder.plan(answers { $0.aim = .event; $0.event = .hyrox; $0.cardio = .high; $0.styles = [.running] }, gear: .standard))
        #expect(!fit.madeIsBest && fit.program == .hyroxPrep)
    }
}
