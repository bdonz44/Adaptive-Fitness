import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct SmartsTests {
    let day = 86400.0
    func rec(_ id: String, _ sets: [(Double, Int, Int?)], every: Double = 7, hi: Int? = 5) -> LiftRecord {
        LiftRecord(exerciseID: id, history: sets.enumerated().map { i, s in
            HistoryEntry(date: Date(timeIntervalSince1970: Double(i) * every * 86400), weight: s.0, reps: s.1, targetHi: hi, rir: s.2)
        })
    }

    // 1. Plateau detective
    @Test func stalledLiftGetsCauses() throws {
        let r = rec("bench", [(185, 5, 2), (195, 5, 1), (205, 5, 1), (205, 5, 0), (205, 4, 0), (205, 5, 0)])
        #expect(PlateauDetective.isStalled(r))
        let d = try #require(PlateauDetective.diagnose(r, name: "Bench", context: .init(sleepHours: 6.1, recovery: 44, calorieGap: -600, weeklySets: 6, muscle: .chest)))
        let titles = d.causes.map(\.title)
        #expect(titles.prefix(3) == ["Sleep", "Recovery", "Food"] && titles.contains("Grinding") && titles.contains("Volume"))
        #expect(d.causes.contains { $0.action == .resetWeight(0.10) })
        #expect(PlateauDetective.reset(205, by: 0.10) == 185)
    }

    @Test func progressingLiftIsNotStalled() {
        let r = rec("squat", [(185, 5, 2), (195, 5, 2), (205, 5, 2), (215, 5, 2), (225, 5, 2), (235, 5, 2)])
        #expect(!PlateauDetective.isStalled(r))
        #expect(PlateauDetective.diagnose(r, name: "Squat", context: .init()) == nil)
    }

    @Test func noObviousCauseIsAClassicPlateau() throws {
        let r = rec("ohp", [(95, 5, 2), (100, 5, 2), (105, 5, 2), (105, 5, 2), (105, 5, 2), (105, 5, 2)], hi: nil)
        let d = try #require(PlateauDetective.diagnose(r, name: "Press", context: .init(sleepHours: 7.5, recovery: 70)))
        #expect(d.causes.map(\.title) == ["Classic plateau"])
    }

    // 2. What works
    @Test func findsTheFastestRepRange() throws {
        // Heavy 5s add 10 lb a week; 10s add almost nothing.
        let sets: [(Double, Int, Int?)] = [(200, 5, nil), (210, 5, nil), (220, 5, nil), (150, 10, nil), (150, 10, nil), (152, 10, nil), (230, 5, nil)]
        let f = WhatWorks.findings([rec("squat", sets)], name: { _ in "Squat" })
        let x = try #require(f.first)
        #expect(x.best == .heavy && x.line.hasPrefix("Squat: 1-5 reps grew it fastest"))
        #expect(WhatWorks.summary(f)?.contains("1-5 reps") == true)
        #expect(WhatWorks.findings([rec("squat", Array(sets.prefix(4)))], name: { _ in "" }).isEmpty)
    }

    // 3. Jump readiness
    @Test func flightTimeAndHeight() {
        var samples: [(t: Double, g: Double)] = []
        var t = 0.0
        for _ in 0..<3 {
            for _ in 0..<50 { samples.append((t, 1.0)); t += 0.01 }
            for _ in 0..<45 { samples.append((t, 0.05)); t += 0.01 }   // 0.45 s flight
            for _ in 0..<10 { samples.append((t, 2.5)); t += 0.01 }
        }
        let f = JumpReadiness.flightTimes(samples)
        #expect(f.count == 3 && abs(f[0] - 0.45) < 0.011)
        #expect(abs(JumpReadiness.inches(flight: 0.45) - 9.8) < 0.1)
    }

    @Test func jumpCallsAndSessionChange() {
        let h = (0..<5).map { JumpTest(date: Date(timeIntervalSince1970: Double($0) * day), inches: 16) }
        #expect(JumpReadiness.call(14, history: h).call == .low)
        #expect(JumpReadiness.call(17, history: h).call == .high)
        #expect(JumpReadiness.call(16.2, history: h).call == .normal)
        #expect(JumpReadiness.call(16, history: Array(h.prefix(2))).ratio == nil)
        let st = ProgramState(week: 1)
        var s = SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: st).context(for: st))
        let before = s.items.first { $0.kind == .main }!.sets
        #expect(JumpReadiness.apply(.low, to: &s, keep: []) != nil)
        #expect(s.items.first { $0.kind == .main }!.sets == before - 1)
        #expect(JumpReadiness.apply(.normal, to: &s, keep: []) == nil)
    }

    // 5. Garage weather
    @Test func weatherAdvice() {
        #expect(GarageWeather.advice(tempF: 25, humidity: 50).extraWarmupMinutes == 8)
        #expect(GarageWeather.advice(tempF: 42, humidity: 50).extraWarmupMinutes == 5)
        #expect(GarageWeather.advice(tempF: 70, humidity: 50).lines.isEmpty)
        #expect(GarageWeather.advice(tempF: 92, humidity: 60).finisherCut == Int.max)    // feels ~105
        #expect(GarageWeather.advice(tempF: 88, humidity: 50).finisherCut == 2)          // feels ~91
        #expect(abs(GarageWeather.heatIndex(tempF: 90, humidity: 50) - 95) < 1.5)
        let json = #"{"current":{"time":"x","temperature_2m":38.4,"relative_humidity_2m":61}}"#
        #expect(GarageWeather.parse(Data(json.utf8))?.tempF == 38.4)
        #expect(GarageWeather.url(latitude: 30.27, longitude: -97.74)?.absoluteString.contains("fahrenheit") == true)
    }

    @Test func heatShortensTheFinisher() {
        let st = ProgramState(week: 1)
        var s = SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: st).context(for: st))
        guard let fin = s.items.first(where: { $0.kind == .finisher }) else { return }
        GarageWeather.apply(GarageWeather.Advice(extraWarmupMinutes: 0, finisherCut: 2, lines: []), to: &s, keep: [])
        #expect(s.items.first { $0.kind == .finisher }?.rounds == max(1, (fin.rounds ?? 0) - 2))
        GarageWeather.apply(GarageWeather.Advice(extraWarmupMinutes: 0, finisherCut: Int.max, lines: []), to: &s, keep: [])
        #expect(!s.items.contains { $0.kind == .finisher })
    }

    // 6. Injury watch
    @Test func spikeAndRecurringSoreness() {
        let now = Date(timeIntervalSince1970: 60 * day)
        var days: [InjuryWatch.Day] = []
        for w in 1...3 { days.append(.init(date: now.addingTimeInterval(-Double(w * 7 + 2) * day), sets: ["squat": 5])) }
        days.append(.init(date: now.addingTimeInterval(-2 * day), sets: ["squat": 10, "bulgarian": 8]))
        let warn = InjuryWatch.warnings(days, soreReports: [(.shoulder, now.addingTimeInterval(-3 * day)), (.shoulder, now.addingTimeInterval(-20 * day))], now: now)
        #expect(warn.contains { $0.area == .knee && $0.text.contains("your usual") })
        #expect(warn.contains { $0.area == .shoulder && $0.text.contains("2 times") })
        #expect(InjuryWatch.warnings(Array(days.prefix(3)), soreReports: [], now: now).isEmpty)
    }

    // 7. Recovery forecast
    @Test func forecastLearnsYourSlope() {
        let pairs = (0..<10).map { i in RecoveryForecast.Pair(strain: Double(8 + i), nextRecovery: 90 - 4 * i) }
        let m = RecoveryForecast.model(pairs, baseline: nil)
        #expect(m.learned && abs(m.slope + 4) < 0.01)
        #expect(RecoveryForecast.predict(strain: 12, model: m) == 74)
        let d = RecoveryForecast.model([], baseline: 60)
        #expect(!d.learned && RecoveryForecast.predict(strain: 10, model: d) == 60)
        #expect(RecoveryForecast.predict(strain: 40, model: m) == 1)
        #expect(RecoveryForecast.accuracy([(70, 60), (50, 54)]) == 7)
        #expect(RecoveryForecast.line(70).contains("green"))
        #expect(RecoveryForecast.strain(fromLoad: 1000) == 21)
    }

    // 8. Taste
    @Test func dislikedAccessoriesAreSwapped() {
        let st = ProgramState(week: 1)
        var s = SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: st).context(for: st))
        guard let acc = s.items.first(where: { $0.kind == .accessory && !$0.isExtra }), let id = acc.exerciseID else { return }
        let scores = Taste.scores([(id, .dislike), (id, .swappedAway)])
        #expect(scores[id] == -4)
        let notes = Taste.apply(scores, to: &s, keep: [], gear: .standard)
        #expect(notes.count == 1 && s.item(acc.key)?.exerciseID != id)
        var kept = SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: st).context(for: st))
        #expect(Taste.apply(scores, to: &kept, keep: [acc.key], gear: .standard).isEmpty)
    }

    // Swap options
    @Test func swapGivesALongGroupedList() throws {
        let st = ProgramState(week: 1)
        let s = SessionBuilder.build(slot: .A, context: SessionDraft(slot: .A, state: st).context(for: st))
        let acc = try #require(s.items.first { $0.kind == .accessory && $0.unit == .reps })
        let g = SwapOptions.groups(for: acc, in: s, gear: .standard, sore: [.knee], taste: [:])
        let all = g.flatMap(\.options)
        #expect(all.count >= 8, "\(acc.name): \(all.count)")
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(!all.contains { s.items.compactMap(\.exerciseID).contains($0.id) })
        #expect(g.first?.title == "Same kind of move")
        let main = try #require(s.items.first { $0.kind == .main })
        let mg = SwapOptions.groups(for: main, in: s, gear: .standard)
        #expect(!mg.flatMap(\.options).isEmpty)
    }
}

@Suite struct SwapApplyTests {
    @Test func customWorkoutSwapsApply() throws {
        let w = CustomWorkout(name: "Mine", items: [.init(exerciseID: "dbbench", sets: 3, low: 8, high: 12, rest: 90)])
        var s = SessionBuilder.buildCustom(w, week: ProgramWeek(1), readiness: .normal)
        let key = try #require(s.items.first?.key)
        SwapOptions.apply([key: "pushup"], to: &s)
        #expect(s.items.first?.exerciseID == "pushup" && s.items.first?.name == Catalog.bundled.exercise("pushup")?.name)
    }
}
