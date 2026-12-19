import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct WarmUpSupersetTests {
    // Bench alone, then curl + push-up superset, then a tri-set of row, press and pull-up.
    var workout: CustomWorkout {
        CustomWorkout(name: "Upper", items: [
            CustomWorkout.Item(exerciseID: "bench", sets: 4, low: 5, high: 5, rest: 150),
            CustomWorkout.Item(exerciseID: "curl", sets: 3, low: 8, high: 12, rest: 30,
                               warmup: [WarmUpSet(percent: 50, reps: 10)]),
            CustomWorkout.Item(exerciseID: "pushup", sets: 3, low: 10, high: 15, rest: 90, superset: true),
            CustomWorkout.Item(exerciseID: "dbrow", sets: 3, low: 8, high: 12, rest: 60),
            CustomWorkout.Item(exerciseID: "dbpress", sets: 3, low: 8, high: 12, rest: 60, superset: true),
            CustomWorkout.Item(exerciseID: "pullup", sets: 3, low: 5, high: 8, rest: 120, superset: true),
        ])
    }

    @Test func groupsFollowTheSupersetSwitch() {
        #expect(workout.groups == [[0], [1, 2], [3, 4, 5]])
        #expect(workout.leadsSuperset(1) && !workout.leadsSuperset(2) && workout.leadsSuperset(4) && !workout.leadsSuperset(5))
        #expect(workout.supersetText() == ["Superset: DB Curl + Push-Up", "Tri-set: One-Arm DB Row + Seated DB Shoulder Press + Pull-Up"])
    }

    @Test func theFirstExerciseNeverJoinsASuperset() {
        var w = workout
        w.items[0].superset = true
        w.tidy()
        #expect(w.groups.first == [0])
        w.toggleSuperset(0)
        #expect(w.items[0].superset == nil)
        w.toggleSuperset(3)
        #expect(w.groups == [[0], [1, 2, 3, 4, 5]])
    }

    @Test func sessionTagsAndPairs() throws {
        let s = SessionBuilder.buildCustom(workout, week: ProgramWeek(1), readiness: .normal)
        #expect(s.items.map(\.tag) == ["A", "B1", "B2", "C1", "C2", "C3"])
        let main = try #require(s.item("main"))
        #expect(main.pair == nil && !main.startsPair)
        let curl = try #require(s.item("c1")), push = try #require(s.item("c2"))
        #expect(curl.pair == push.pair && curl.pair != nil && curl.startsPair && !push.startsPair)
        let row = try #require(s.item("c3")), press = try #require(s.item("c4")), pull = try #require(s.item("c5"))
        #expect(row.pairSize == 3 && row.startsPair && press.startsPair && !pull.startsPair)
        #expect(Set([row.pair, press.pair, pull.pair]).count == 1 && row.pair != curl.pair)
        // Program pairs (no size) keep working: position 0 leads, 1 ends.
        var p = curl; p.pairSize = nil; p.position = 0
        #expect(p.startsPair)
        p.position = 1
        #expect(!p.startsPair)
    }

    @Test func supersetsAlternateSetBySet() {
        let s = SessionBuilder.buildCustom(workout, week: ProgramWeek(1), readiness: .normal)
        var entries: [String: LoggedItem] = [:]
        for _ in 0..<4 { entries["main", default: LoggedItem()].sets.append(LoggedSet(weight: 185, reps: 5, ticked: true)) }
        var order: [String] = []
        for _ in 0..<9 {
            guard let next = SessionInsights.nextOpenSet(session: s, entries: entries) else { break }
            order.append("\(next.key)/\(next.set)")
            var e = entries[next.key] ?? LoggedItem()
            while e.sets.count <= next.set { e.sets.append(LoggedSet()) }
            e.sets[next.set] = LoggedSet(weight: 20, reps: 10, ticked: true)
            entries[next.key] = e
        }
        #expect(order.prefix(6) == ["c1/0", "c2/0", "c1/1", "c2/1", "c1/2", "c2/2"])
        #expect(Array(order.suffix(3)) == ["c3/0", "c4/0", "c5/0"])
    }

    @Test func warmUpDefaultsAndChoices() throws {
        let s = SessionBuilder.buildCustom(workout, week: ProgramWeek(1), readiness: .normal)
        let main = try #require(s.item("main"))
        #expect(main.warmup == nil && WarmUp.has(main))           // standard ramp
        #expect(WarmUp.steps(for: main, workWeight: 185) == WarmUp.ramp(lift: "bench", workWeight: 185))
        let curl = try #require(s.item("c1"))
        #expect(WarmUp.has(curl))
        let steps = WarmUp.steps(for: curl, workWeight: 30)
        #expect(steps.count == 1 && steps[0].weight == 15 && steps[0].reps == 10 && steps[0].plates == nil)
        #expect(!WarmUp.has(try #require(s.item("c2"))))
        // Turning the main lift's warm-up off.
        var w = workout
        w.items[0].warmup = []
        let off = SessionBuilder.buildCustom(w, week: ProgramWeek(1), readiness: .normal)
        #expect(!WarmUp.has(try #require(off.item("main"))))
        #expect(!w.warmsUp(0) && w.warmsUp(1) && !w.warmsUp(2) && workout.warmsUp(0))
    }

    @Test func chosenWarmUpWeights() {
        let bar = WarmUp.steps(WarmUp.preset(4, barbell: true), equipment: .bb, workWeight: 225)
        #expect(bar.map(\.weight) == [45, 90, 135, 180])
        #expect(bar[0].plates == "empty bar")
        let none = WarmUp.steps(WarmUp.preset(3, barbell: true), equipment: .bb, workWeight: nil)
        #expect(none.map(\.label) == ["40% × 8", "60% × 5", "80% × 3"] && none.allSatisfy { $0.weight == nil })
        let bw = WarmUp.steps([WarmUpSet(percent: 50, reps: 5)], equipment: .bw, workWeight: nil)
        #expect(bw.first?.label == "Warm-up × 5")
        #expect(WarmUp.steps([WarmUpSet(percent: 90, reps: 1)], equipment: .db, workWeight: 7).first?.weight == 5)
        for n in 1...5 { #expect(WarmUp.preset(n, barbell: false).count == n) }
    }

    @Test func ticksAndWeightsPerExercise() {
        var d = SessionDraft(slot: .R, week: 1)
        d.toggleWarmTick(0)
        d.toggleWarmTick(0, item: "c1")
        d.setWarmWeight(20, step: 0, item: "c1")
        #expect(d.warmTicks == [0] && d.warmTicks(item: "c1") == [0] && d.warmTicks(item: "c3").isEmpty)
        #expect(d.warmWeight(step: 0, item: "c1") == 20 && d.warmWeight(step: 0) == nil)
        #expect(d.hasWarmEdits(item: "c1") && !d.hasWarmEdits(item: "main"))
        d.noteStart(at: Date(timeIntervalSince1970: 0))
        #expect(d.startedAt != nil)
        let data = try! JSONEncoder().encode(d)
        let back = try! JSONDecoder().decode(SessionDraft.self, from: data)
        #expect(back.warmTicksByItem == ["c1": [0]] && back.warmWeight(step: 0, item: "c1") == 20)
        d.toggleWarmTick(0, item: "c1")
        #expect(d.warmTicksByItem == nil)
    }

    @Test func tickedWarmUpsAreSavedForPoundsOnly() {
        let s = SessionBuilder.buildCustom(workout, week: ProgramWeek(1), readiness: .normal)
        var d = SessionDraft(slot: .R, week: 1)
        d.custom = workout
        d.toggleWarmTick(1)
        d.toggleWarmTick(0, item: "c1")
        let saved = WarmUp.loggedAll(session: s, draft: d) { $0.key == "main" ? 185 : 30 }
        #expect(Set(saved.keys) == ["_warmup", "_warmup:c1"])
        #expect(saved["_warmup:c1"]?.sets.first?.weight == 15 && saved["_warmup:c1"]?.exerciseID == nil)
        #expect(Volume.of(entries: saved) == 75 * 5 + 15 * 10)
        #expect(WarmUp.isEntryKey("_warmup:c1") && WarmUp.isEntryKey("_warmup") && !WarmUp.isEntryKey("_session"))
    }

    @Test func oldSavedWorkoutsStillRead() throws {
        let json = #"{"id":"a","name":"Old","items":[{"exerciseID":"bench","sets":4,"low":5,"high":5,"rest":150}]}"#
        let w = try JSONDecoder().decode(CustomWorkout.self, from: Data(json.utf8))
        #expect(w.items[0].warmup == nil && w.items[0].superset == nil && w.groups == [[0]])
    }
}
