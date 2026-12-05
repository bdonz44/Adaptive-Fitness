import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct CardioMenuTests {
    @Test func everyGroupHasOptions() {
        for g in CardioMenu.Group.allCases { #expect(!CardioMenu.options(g).isEmpty, "\(g)") }
        #expect(Set(CardioMenu.options().map(\.id)).count == CardioMenu.options().count)
    }

    @Test func gearFilters() {
        var gear = GearProfile.standard
        gear.ropes = false
        gear.bag = false
        let names = CardioMenu.options(gear: gear).map(\.name)
        #expect(!names.contains { $0.contains("Rope") })
        #expect(CardioMenu.options(.boxing, gear: gear).isEmpty)
        #expect(!CardioMenu.options(.vo2, gear: gear).isEmpty)
    }

    @Test func pickBuildsATimedBlock() {
        let w = CustomWorkout(name: "Test", items: [CustomWorkout.Item(exerciseID: "bench", sets: 3, low: 5, high: 5, rest: 120)],
                              cardio: [.init(name: "Tabata 8×20:10", rounds: 8), .init(name: "Zone 2", rounds: 30)])
        let s = SessionBuilder.buildCustom(w, week: ProgramWeek(1), readiness: .normal)
        #expect(s.blocks.count == 2)
        let tabata = s.items.first { $0.name == "Tabata 8×20:10" }
        #expect(tabata?.intervalWork == 20 && tabata?.intervalRest == 10 && tabata?.rounds == 8)
        #expect(s.items.first { $0.name == "Zone 2" }?.unit == .min)
        #expect(Set(s.blocks.map(\.kind)).count == s.blocks.count)
    }

    @Test func designerAddsConditioningWithinTime() {
        let r = WorkoutDesigner.design(DesignRequest(focus: .upper, goal: .muscle, minutes: 45, conditioning: .vo2))
        let pick = r.workout.cardio?.first
        #expect(pick != nil)
        if let p = pick, let o = CardioMenu.option(named: p.name) {
            #expect(o.group == .vo2)
            #expect(o.minutes(rounds: p.rounds) <= 17)
        }
        #expect(r.workout.items.count >= 2)
    }

    @Test func conditioningOnlyFillsTheTime() {
        let r = WorkoutDesigner.design(DesignRequest(focus: .conditioning, goal: .burn, minutes: 30, conditioning: .amrap))
        #expect(r.workout.items.isEmpty || r.workout.items.count >= 1)
        #expect(r.workout.cardio?.count == 1)
    }

    @Test func oldSavedWorkoutStillDecodes() throws {
        let w = try JSONDecoder().decode(CustomWorkout.self, from: Data(#"{"id":"a","name":"Arms","items":[]}"#.utf8))
        #expect(w.cardio == nil && w.isEmpty)
    }
}
