import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct HistoryTests {
    let now = Date(timeIntervalSince1970: 2_000_000_000)
    func name(_ s: Slot) -> String { "Day \(s.rawValue)" }

    @Test func inOrder() {
        let state = ProgramState(week: 1, program: .hybrid12, days: 4)
        let first = state.order[0]
        #expect(Program.pickReason(state: state, logs: [], now: now, today: first, name: name).contains("in order"))
    }

    @Test func legRuleIsExplained() {
        var state = ProgramState(week: 1, program: .hybrid12, days: 4)
        let lower = state.lower
        // Finish sessions until the next open one is a leg day.
        for slot in state.order {
            if lower.contains(slot) && state.order.firstIndex(of: slot)! > 0 { break }
            state = Program.setDone(slot, true, state: state)
        }
        guard let first = state.order.first(where: { !state.isDone($0) }), lower.contains(first),
              let upper = state.order.first(where: { !state.isDone($0) && !lower.contains($0) }),
              let leg = lower.first else { return }
        let logs = [LogStamp(slot: leg, date: now.addingTimeInterval(-20 * 3600))]
        #expect(Program.nextSlot(state: state, logs: logs, now: now) == upper)
        let why = Program.pickReason(state: state, logs: logs, now: now, today: upper, name: name)
        #expect(why.contains("Legs aren't trained two days in a row"))
        #expect(why.contains("still open"))
    }

    @Test func weekDone() {
        var state = ProgramState(week: 1, program: .hybrid12, days: 4)
        for s in state.order { state = Program.setDone(s, true, state: state) }
        #expect(Program.pickReason(state: state, logs: [], now: now, today: .A, name: name).contains("extra"))
    }
}
