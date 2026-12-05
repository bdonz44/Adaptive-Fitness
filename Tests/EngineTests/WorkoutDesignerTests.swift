import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct WorkoutDesignerTests {
    let cat = Catalog.bundled
    func ex(_ r: WorkoutDesigner.Result) -> [Exercise] { r.workout.items.compactMap { cat.exercise($0.exerciseID) } }

    @Test func everyChoiceBuildsAWorkout() {
        for f in DesignRequest.Focus.allCases where f != .muscles {
            for g in DesignRequest.Goal.allCases {
                for m in [20, 45, 60] {
                    let r = WorkoutDesigner.design(DesignRequest(focus: f, goal: g, minutes: m))
                    if f == .conditioning { #expect(!(r.workout.cardio ?? []).isEmpty); continue }
                    #expect(r.workout.items.count >= 2, "\(f) \(g) \(m): \(r.workout.items.map(\.exerciseID))")
                    #expect(r.workout.items.count <= 10)
                    #expect(Set(r.workout.items.map(\.exerciseID)).count == r.workout.items.count)
                }
            }
        }
    }

    @Test func moreTimeMoreWork() {
        let short = WorkoutDesigner.design(DesignRequest(focus: .upper, goal: .muscle, minutes: 20)).workout.items.count
        let long = WorkoutDesigner.design(DesignRequest(focus: .upper, goal: .muscle, minutes: 60)).workout.items.count
        #expect(long > short)
    }

    @Test func strengthStartsWithABigLift() {
        let r = WorkoutDesigner.design(DesignRequest(focus: .lower, goal: .strength, minutes: 45))
        #expect(ex(r).first?.category == "main")
        #expect(r.workout.items.first?.rest == 150)
    }

    @Test func respectsGearAndSoreSpots() {
        var gear = GearProfile.standard
        gear.barbell = false
        let r = WorkoutDesigner.design(DesignRequest(focus: .fullBody, goal: .muscle, minutes: 45), gear: gear, sore: [.knee])
        #expect(ex(r).allSatisfy { $0.eq != .bb })
        #expect(ex(r).allSatisfy { !PainMap.loads($0).contains(.knee) })
    }

    @Test func restsTiredMusclesAndPrioritizesLow() {
        let r = WorkoutDesigner.design(DesignRequest(focus: .upper, goal: .muscle, minutes: 45),
                                       recent: [.chest: 9], week: [.lats: 0, .back: 12, .chest: 14, .shoulders: 10, .biceps: 8, .triceps: 9])
        #expect(r.notes.contains { $0.contains("chest") })
        #expect(!ex(r).contains { (MuscleMap.work($0)[.chest] ?? 0) >= 0.75 })
        #expect(r.notes.contains { $0.contains("Lats gets priority") })
    }

    @Test func pickedMusclesOnly() {
        let r = WorkoutDesigner.design(DesignRequest(focus: .muscles, goal: .muscle, minutes: 30, muscles: [.biceps]))
        #expect(ex(r).allSatisfy { (MuscleMap.work($0)[.biceps] ?? 0) >= 0.75 })
    }

    @Test func shuffleChangesPicks() {
        let a = WorkoutDesigner.design(DesignRequest(focus: .upper, goal: .muscle, minutes: 45, seed: 0)).workout.items.map(\.exerciseID)
        let b = (1...5).map { WorkoutDesigner.design(DesignRequest(focus: .upper, goal: .muscle, minutes: 45, seed: $0)).workout.items.map(\.exerciseID) }
        #expect(b.contains { $0 != a })
    }
}
