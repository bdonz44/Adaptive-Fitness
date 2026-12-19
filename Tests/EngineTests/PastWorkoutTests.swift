import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct PastWorkoutTests {
    let day = Date(timeIntervalSince1970: 2_000_000_000)

    @Test func onlyFilledSetsCount() {
        let w = PastWorkout(date: day, title: "Gym", exercises: [
            .init(exerciseID: "bench", sets: [LoggedSet(weight: 185, reps: 5), LoggedSet(weight: 185, reps: nil), LoggedSet(weight: 205, reps: 3)]),
            .init(exerciseID: "ohp", sets: [LoggedSet()]),
        ])
        #expect(w.doneExercises.count == 1 && w.doneExercises[0].sets.count == 2)
        let e = w.entries(weightLb: 200)
        #expect(e["p0"]?.exerciseID == "bench" && e["p0"]?.sets.allSatisfy(\.isDone) == true)
        #expect(Volume.of(entries: e) == 185 * 5 + 205 * 3)
        #expect(MuscleMap.done(entries: e, session: nil).first?.sets == 2)
        #expect(w.history()["bench"]?.weight == 205)
    }

    @Test func caloriesTypedOrEstimated() {
        let typed = PastWorkout(date: day, title: "Spin", cardioMinutes: 45, calories: 520)
        #expect(SessionHeart.read(typed.entries(weightLb: 200))?.caloriesText == "520 kcal")
        let est = PastWorkout(date: day, title: "Run", cardioMinutes: 30)
        #expect(SessionHeart.read(est.entries(weightLb: 200))?.caloriesText?.hasPrefix("~") == true)
        #expect(PastWorkout(date: day, title: "").isEmpty)
    }

    @Test func weekComesFromNearbyWorkouts() {
        let logs = [(week: 5, date: day.addingTimeInterval(-10 * 86400)), (week: 6, date: day.addingTimeInterval(-3 * 86400))]
        #expect(PastWorkout.week(for: day.addingTimeInterval(-5 * 86400), logs: logs, current: 7) == 5)
        #expect(PastWorkout.week(for: day, logs: logs, current: 7) == 6)
        #expect(PastWorkout.week(for: day.addingTimeInterval(-30 * 86400), logs: logs, current: 7) == 5)
        #expect(PastWorkout.week(for: day, logs: [], current: 7) == 7)
    }
}
