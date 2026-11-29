import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct WhoopStepsTests {
    @Test func readsStepsTopLevelOrInScore() {
        #expect(WhoopSteps.count(["step_count": 8123]) == 8123)
        #expect(WhoopSteps.count(["score": ["step_count": 4000, "strain": 9.1]]) == 4000)
        #expect(WhoopSteps.count(["score": ["strain": 9.1]]) == nil)
        #expect(WhoopSteps.count(["step_count": -5]) == nil)
    }

    @Test func groupsByTheDayYouWokeUp() {
        let cycles: [[String: Any]] = [
            ["start": "2026-11-28T13:00:00.000Z", "step_count": 9000],
            ["start": "2026-11-29T13:30:00.000Z", "step_count": 3100],
            ["start": "2026-11-27T13:00:00.000Z"],
        ]
        let days = WhoopSteps.byDay(cycles)
        #expect(days.count == 2)
        #expect(days.values.sorted() == [3100, 9000])
    }

    @Test func oldSavedTodayStillDecodes() throws {
        let t = try JSONDecoder().decode(WhoopToday.self, from: Data(#"{"recovery":55,"fetchedAt":0}"#.utf8))
        #expect(t.steps == nil && t.recovery == 55)
    }
}
