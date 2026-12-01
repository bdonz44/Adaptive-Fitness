import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct HeartTrendsTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    func samples(_ f: (Int) -> Int, seconds: Int) -> [HeartRate.Sample] {
        (0..<seconds).map { HeartRate.Sample(date: t0.addingTimeInterval(Double($0)), bpm: f($0)) }
    }

    @Test func traceIsOnePointPer10Seconds() {
        let s = samples({ $0 < 30 ? 100 : 150 }, seconds: 60)
        let t = HeartTrends.trace(s, from: t0, to: t0.addingTimeInterval(60))
        #expect(t == [100, 100, 100, 150, 150, 150])
    }

    @Test func restDropAndDrift() {
        // Sets end every 120 s at a peak that climbs 3 bpm a set; heart rate falls 1 bpm/s for 45 s after.
        var s: [HeartRate.Sample] = []
        var rests: [Date] = []
        for set in 0..<9 {
            let end = Double(set * 120 + 60)
            let peak = 150 + set * 3
            rests.append(t0.addingTimeInterval(end))
            for i in -60...59 { s.append(.init(date: t0.addingTimeInterval(end + Double(i)), bpm: i <= 0 ? peak : max(90, peak - i))) }
        }
        #expect(HeartTrends.restDrop(s, restStarts: rests) == 45)
        #expect(HeartTrends.drift(s, restStarts: rests) == 18)
        #expect(HeartTrends.restDrop(s, restStarts: Array(rests.prefix(2))) == nil)
    }

    @Test func paceHeartUsesSecondHalfOfWork() {
        let s = samples({ $0 % 60 < 15 ? 120 : 160 }, seconds: 600)
        let ends = (1...5).map { t0.addingTimeInterval(Double($0 * 60 + 30)) }
        #expect(HeartTrends.paceHeart(s, workEnds: ends, workSeconds: 30) == 160)
    }

    func point(_ day: Int, recovery: Int? = nil, rest: Int? = nil, peak: Int? = nil, zone4: Double = 0, pace: PaceHeart? = nil) -> HeartTrends.Point {
        var h = SessionHeart(live: HeartRate.Summary(zoneSeconds: [0, 0, 0, 0, zone4, 0], average: 130, peak: peak ?? 170))
        h.recovery = recovery; h.restDrop = rest; h.pace = pace
        return .init(date: t0.addingTimeInterval(Double(day) * 86400), heart: h)
    }

    @Test func flagsSlowRecoveryBetweenSets() {
        let pts = [30, 31, 29, 30, 18].enumerated().map { point($0.offset, rest: $0.element) }
        #expect(HeartTrends.flags(pts, now: t0).contains { $0.contains("slower than usual") })
        let fine = [30, 31, 29, 30, 30].enumerated().map { point($0.offset, rest: $0.element) }
        #expect(HeartTrends.flags(fine, now: t0).isEmpty)
    }

    @Test func trendNeedsHistory() {
        let few = HeartTrends.trends([point(0, recovery: 20), point(1, recovery: 22)])
        #expect(few.first?.change == nil)
        let many = HeartTrends.trends((0..<5).map { point($0, recovery: $0 == 4 ? 30 : 20) })
        #expect(many.first?.change == "+10 vs your average" && many.first?.good == true)
    }

    @Test func samePaceLowerHeartIsAWin() {
        let a = PaceHeart(name: "4×4", speed: 6.5, incline: 1, bpm: 165)
        var b = a; b.bpm = 158
        let lines = HeartTrends.paceLines([point(0, pace: a), point(20, pace: b)])
        #expect(lines.first?.contains("7 bpm lower") == true)
    }

    @Test func loadSpike() {
        let weeks: [(start: Date, load: Double)] = [100, 100, 100, 100, 180].enumerated().map { (t0.addingTimeInterval(Double($0.offset) * 604800), $0.element) }
        #expect(HeartTrends.loadRatio(weeks) == 1.8)
        let empty: [(start: Date, load: Double)] = [0, 0, 0, 0, 100].enumerated().map { (t0.addingTimeInterval(Double($0.offset) * 604800), $0.element) }
        #expect(HeartTrends.loadRatio(empty) == nil)
    }

    @Test func oldSavedHeartStillDecodes() throws {
        let h = try JSONDecoder().decode(SessionHeart.self, from: Data(#"{"zoneSeconds":[0,0,0,0,0,0],"fromWhoop":false,"average":120}"#.utf8))
        #expect(h.trace == nil && h.restDrop == nil && h.average == 120)
    }
}
