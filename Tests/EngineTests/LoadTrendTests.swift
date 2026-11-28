import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct LoadTrendTests {
    func session(readiness: Readiness = .normal) -> Session {
        let s = ProgramState(program: .ripped, days: 4)
        return SessionBuilder.build(slot: .B, context: SessionDraft(slot: .B, state: s, readiness: readiness).context(for: s))
    }

    @Test func edwardsLoad() {
        // 10 min zone 2, 10 min zone 4: 20 + 40.
        #expect(SessionLoad.edwards([0, 0, 600, 0, 600, 0]) == 60)
        #expect(SessionLoad.edwards([1, 2]) == 0)
        #expect(SessionLoad.target(recovery: 20) == 70 && SessionLoad.target(recovery: 50) == 100 && SessionLoad.target(recovery: 80) == 130)
    }

    @Test func finisherFollowsTheLoad() {
        #expect(SessionLoad.finisherRounds(planned: 8, load: 130, target: 100).rounds == 4)
        #expect(SessionLoad.finisherRounds(planned: 8, load: 40, target: 100).rounds == 10)
        #expect(SessionLoad.finisherRounds(planned: 12, load: 20, target: 100).rounds == 15)
        #expect(SessionLoad.finisherRounds(planned: 8, load: 80, target: 100).note == nil)
        #expect(SessionLoad.finisherRounds(planned: 1, load: 200, target: 100).rounds == 1)
    }

    @Test func sizesTheSessionsFinisherButNotALoggedOne() throws {
        var s = session()
        let planned = try #require(s.item("finisher")?.rounds)
        #expect(SessionLoad.sizeFinisher(&s, load: 200, target: 100, keep: []) != nil)
        #expect(s.item("finisher")?.rounds == max(1, (planned + 1) / 2))
        var logged = session()
        #expect(SessionLoad.sizeFinisher(&logged, load: 200, target: 100, keep: ["finisher"]) == nil)
        #expect(logged.item("finisher")?.rounds == planned)
    }

    @Test func weightTrendCall() {
        #expect(TrendVolume.call(ratePerWeek: -2.5, bodyweight: 200) == .fewer)    // -1.25%
        #expect(TrendVolume.call(ratePerWeek: -1.5, bodyweight: 200) == .normal)   // -0.75%
        #expect(TrendVolume.call(ratePerWeek: 0.6, bodyweight: 200) == .more)      // +0.3%
        #expect(TrendVolume.call(ratePerWeek: nil, bodyweight: 200) == .normal)
    }

    @Test func trendVolumeChangesAccessories() {
        var fewer = session()
        let before = fewer
        #expect(TrendVolume.apply(.fewer, to: &fewer, keep: []) != nil)
        for item in fewer.items where item.kind == .accessory && item.isLift {
            let b = before.item(item.key)!.sets
            #expect(item.sets == (b > 2 ? b - 1 : b))
        }
        #expect(fewer.item("main")?.sets == before.item("main")?.sets)
        var more = session()
        TrendVolume.apply(.more, to: &more, keep: [])
        let added = zip(before.items, more.items).filter { $1.sets == $0.sets + 1 }.count
        #expect(added == 2)
        var light = session(readiness: .beat)
        #expect(TrendVolume.apply(.more, to: &light, keep: []) == nil)
    }
}
