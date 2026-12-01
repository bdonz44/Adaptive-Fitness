import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct WarmUpPoundsTests {
    @Test func tickedStepsBecomeSets() {
        let steps = WarmUp.ramp(lift: "squat", workWeight: 225)   // 45×10, 90×5, 135×3, 180×2, 205×1
        let item = WarmUp.logged(steps, ticks: [0, 2, 2], edited: { $0 == 2 ? 140 : nil })!
        #expect(item.sets.count == 2)
        #expect(item.sets.map(\.weight) == [45, 140])
        #expect(Volume.of(entries: [WarmUp.entryKey: item]) == 45 * 10 + 140 * 3)
    }

    @Test func nothingWithoutAWorkWeight() {
        let steps = WarmUp.ramp(lift: "bench", workWeight: nil)
        #expect(WarmUp.logged(steps, ticks: [0, 1], edited: { _ in nil }) == nil)
        #expect(WarmUp.logged(steps, ticks: [], edited: { _ in nil }) == nil)
    }

    @Test func warmUpNeverCountsAsWorkSets() {
        let steps = WarmUp.ramp(lift: "squat", workWeight: 225)
        let item = WarmUp.logged(steps, ticks: [0, 1], edited: { _ in nil })!
        #expect(MuscleMap.done(entries: [WarmUp.entryKey: item], session: nil).isEmpty)
    }
}
