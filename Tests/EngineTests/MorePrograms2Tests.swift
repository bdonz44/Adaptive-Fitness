import Foundation
import Testing
@testable import Hybrid12Engine

/// HYROX Prep, Kettlebell Strong, Pure Size, 30-Minute Strong, Built to Last (Dec 19).
@Suite struct MoreProgramsTests {
    let new: [ProgramID] = [.hyroxPrep, .kettlebellStrong, .pureSize, .busyThirty, .builtToLast]

    func week(_ id: ProgramID, days: Int, week w: Int, gear: GearProfile = .standard) -> [Session] {
        let s = ProgramState(week: w, program: id, days: days)
        return s.order.map { slot in
            var ctx = SessionDraft(slot: slot, state: s).context(for: s)
            ctx.gear = gear
            return SessionBuilder.build(slot: slot, context: ctx)
        }
    }

    @Test func everyExerciseExistsAndEveryDayBuilds() {
        for id in new {
            for d in id.dayOptions {
                #expect(ProgramLibrary.days(id, days: d).count == d, "\(id) \(d)")
                for w in [1, 5, 9] {
                    for s in week(id, days: d, week: w) {
                        #expect(!s.blocks.isEmpty, "\(id) \(d)d wk\(w) \(s.title)")
                        for item in s.items where item.isLift {
                            #expect(Catalog.bundled.exercise(item.exerciseID ?? "") != nil, "\(id): \(item.exerciseID ?? "?")")
                        }
                    }
                }
            }
        }
    }

    @Test func kettlebellStrongNeedsNoBarbell() {
        var gear = GearProfile.standard
        gear.barbell = false
        for s in week(.kettlebellStrong, days: 4, week: 1, gear: gear) {
            for item in s.items where item.isLift { #expect(item.equipment != .bb, "\(s.title): \(item.name)") }
        }
    }

    @Test func busyThirtyStaysShort() {
        for w in [1, 5, 9] {
            for s in week(.busyThirty, days: 4, week: w) {
                #expect(TimeBox.minutes(s) <= 42, "\(s.title) wk\(w): \(TimeBox.minutes(s)) min")
            }
        }
    }

    @Test func hyroxHasRunningEveryWeek() {
        let names = week(.hyroxPrep, days: 3, week: 1).flatMap(\.items).filter(\.isCardio).map(\.name)
        #expect(names.contains("Run Repeats") && names.contains("Compromised Running") && names.contains("HYROX Stations"))
    }

    @Test func everyProgramHasNameBlurbAndPhases() {
        for id in ProgramID.allCases {
            #expect(!id.name.isEmpty && !id.blurb.isEmpty && !id.howItWorks.isEmpty)
            for p in [Phase.foundation, .build, .define] { #expect(!id.phaseName(p).isEmpty) }
        }
    }
}

@Suite struct ProgramPreviewTests {
    @Test func previewBuildsEveryProgramAndWeek() {
        for id in ProgramID.allCases {
            for l in [4, 12] {
                for w in 1...l {
                    let s = ProgramPreview.sessions(id, days: id.defaultDays, length: l, week: w)
                    #expect(s.count == ProgramLength.valid(l) > 0 ? s.count : 0)
                    #expect(!s.isEmpty && s.allSatisfy { !$0.blocks.isEmpty }, "\(id) \(l)wk w\(w)")
                }
            }
        }
    }

    @Test func lines() {
        let s = ProgramPreview.sessions(.vo2Max, days: 4, length: 12, week: 1)
        let fourByFour = s.flatMap(\.items).first { $0.name == "Norwegian 4×4" }!
        #expect(ProgramPreview.line(fourByFour) == "4 rounds · 4:00 on / 3:00 off")
        let main = s.flatMap(\.items).first { $0.kind == .main }!
        #expect(ProgramPreview.line(main).contains("×") && ProgramPreview.line(main).contains("rest"))
    }
}
