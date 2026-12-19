import Foundation
import Testing
@testable import Hybrid12Engine

@Suite struct ProgramLengthTests {
    @Test func twelveWeeksIsUnchanged() {
        for n in 1...30 { #expect(ProgramLength.programWeek(position: n, length: 12) == ProgramWeek(n)) }
    }

    @Test func everyLengthCoversAllThreePhases() {
        for l in ProgramLength.options {
            let weeks = ProgramLength.weeks(length: l)
            #expect(weeks.count == l)
            #expect(Set(weeks.map(\.phase)) == [.foundation, .build, .define], "\(l)")
            #expect(weeks.map(\.phase) == weeks.map(\.phase).sorted { $0.rawValue < $1.rawValue }, "phases in order for \(l)")
        }
        #expect(ProgramLength.weeks(length: 4).allSatisfy { !$0.isDeload })
        #expect(ProgramLength.weeks(length: 8).filter(\.isDeload).map(\.week) == [4])
        #expect(ProgramLength.weeks(length: 12).filter(\.isDeload).map(\.week) == [4, 8])
    }

    @Test func runsRepeat() {
        // Week 7 of a 6-week program is week 1 of the second run.
        let w = ProgramLength.programWeek(position: 7, length: 6)
        #expect(w.wk == 1 && w.cycle == 2)
    }

    @Test func stateShowsWeekOfLength() {
        var s = ProgramState(week: 9, program: .ripped, startWeek: 5)
        s.length = 6
        #expect(s.position == 5 && s.weekInBlock == 5 && s.run == 1)
        #expect(s.programWeek.phase == .define)
        s.week = 12
        #expect(s.weekInBlock == 2 && s.run == 2)
    }

    @Test func lengthIsSavedWithTheProgram() {
        var s = ProgramState(week: 3, program: .vo2Max)
        s.length = 8
        var back = ProgramState(week: 3)
        back.applyStored(doneSlots: s.storedDoneSlots)
        #expect(back.length == 8 && back.program == .vo2Max)
        var plain = ProgramState(week: 3)
        plain.applyStored(doneSlots: ProgramState(week: 3).storedDoneSlots)
        #expect(plain.length == 12)
    }

    @Test func switchingSetsLengthAndShorteningKeepsYouInTheProgram() {
        let s = ProgramState(week: 10, program: .hybrid12)   // week 10 of 12
        let shorter = Program.switchTo(.hybrid12, days: 5, length: 8, state: s)
        #expect(shorter.length == 8 && shorter.weekInBlock == 8)
        let other = Program.switchTo(.ripped, days: 4, length: 6, state: s)
        #expect(other.length == 6 && other.weekInBlock == 1 && other.resumeWeeks["hybrid12"] == 10)
    }

    @Test func jumpStaysInsideTheProgram() {
        var s = ProgramState(week: 3, program: .define45)
        s.length = 4
        let j = Program.jump(toWeekInCycle: 9, state: s)
        #expect(j.weekInBlock == 4)
        #expect(ProgramLength.phaseStart(.define, length: 4) == 3)
    }

    @Test func sessionsBuildForEveryLength() {
        for id in ProgramID.allCases {
            for l in ProgramLength.options {
                var st = ProgramState(week: 1, program: id)
                st.length = l
                for w in 1...l {
                    st.week = w
                    for slot in st.order {
                        let s = SessionBuilder.build(slot: slot, context: SessionDraft(slot: slot, state: st).context(for: st))
                        #expect(!s.blocks.isEmpty, "\(id) \(l)wk w\(w) \(slot)")
                    }
                }
            }
        }
    }
}
