import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct CaloriesTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func heartEstimateIsSensible() {
        // 45 min at 140 bpm, 200 lb, 45 years: roughly 10-14 kcal/min.
        let s = (0..<2700).map { HeartRate.Sample(date: t0.addingTimeInterval(Double($0)), bpm: 140) }
        let kcal = Calories.fromHeart(s, from: t0, to: t0.addingTimeInterval(2700), weightLb: 200, age: 45)!
        #expect((400...650).contains(kcal), "\(kcal)")
    }

    @Test func gapsAreFilledAndTooLittleIsNil() {
        let s = (0..<600).map { HeartRate.Sample(date: t0.addingTimeInterval(Double($0)), bpm: 130) }
        let half = Calories.fromHeart(s, from: t0, to: t0.addingTimeInterval(600), weightLb: 200, age: 45)!
        let withGap = Calories.fromHeart(s, from: t0, to: t0.addingTimeInterval(1200), weightLb: 200, age: 45)!
        #expect(abs(withGap - half * 2) <= 2)
        #expect(Calories.fromHeart(Array(s.prefix(10)), from: t0, to: t0.addingTimeInterval(600), weightLb: 200, age: 45) == nil)
    }

    @Test func lowHeartRateIsFloored() {
        #expect(Calories.perMinute(bpm: 60, weightLb: 200, age: 45) > 1)
    }

    @Test func timeEstimate() {
        #expect(Calories.fromMinutes(60, weightLb: 200) == 454)   // 5 METs × 90.7 kg × 1 h
    }

    @Test func whoopReplacesEstimate() {
        var h = SessionHeart(calories: 300, source: .time)
        #expect(h.caloriesText == "~300 kcal")
        #expect(h.line == "~300 kcal")
        h.apply(WhoopWorkout(start: t0, end: t0, sport: "weightlifting", strain: 10, averageHR: 120, maxHR: 160, kilojoules: 1674.4, zoneSeconds: [0, 0, 0, 0, 0, 0]))
        #expect(h.calories == 400 && h.caloriesText == "400 kcal")
    }

    @Test func oldSaveDecodes() throws {
        let h = try JSONDecoder().decode(SessionHeart.self, from: Data(#"{"zoneSeconds":[0,0,0,0,0,0],"fromWhoop":true,"calories":350}"#.utf8))
        #expect(h.caloriesText == "350 kcal")
    }
}
