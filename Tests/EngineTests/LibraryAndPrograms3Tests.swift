import Foundation
import Testing
@testable import Hybrid12Engine

/// Powerbuilding, Athletic Power, Anywhere Strong, Tactical Ready, Joint-Friendly Strength (Dec 26).
@Suite struct Programs3Tests {
    let new: [ProgramID] = [.powerbuilding, .athleticPower, .anywhereStrong, .tactical, .jointFriendly]

    func week(_ id: ProgramID, days: Int, week w: Int, gear: GearProfile = .standard) -> [Session] {
        let s = ProgramState(week: w, program: id, days: days)
        return s.order.map { slot in
            var ctx = SessionDraft(slot: slot, state: s).context(for: s)
            ctx.gear = gear
            return SessionBuilder.build(slot: slot, context: ctx)
        }
    }

    @Test func everyDayBuildsWithRealExercises() {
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

    @Test func anywhereStrongNeedsNoWeights() {
        for s in week(.anywhereStrong, days: 5, week: 5) {
            for item in s.items where item.isLift { #expect(item.equipment == .bw, "\(s.title): \(item.name)") }
        }
    }

    @Test func jointFriendlySkipsHeavyBarbellSquatsPullsAndPresses() {
        let rough: Set<String> = ["squat", "fsquat", "deadlift", "ohp", "pushpress", "bench", "pausesquat", "deficitdl"]
        for d in [3, 4, 5] {
            for s in week(.jointFriendly, days: d, week: 9) {
                for item in s.items where item.isLift { #expect(!rough.contains(item.exerciseID ?? ""), "\(s.title): \(item.name)") }
            }
        }
    }

    @Test func powerbuildingPeaksHeavy() {
        let main = week(.powerbuilding, days: 4, week: 9).compactMap { $0.items.first { $0.kind == .main } }
        #expect(main.count == 4 && main.allSatisfy { $0.high <= 2 })
    }

    @Test func tacticalRunsEveryWeek() {
        let names = week(.tactical, days: 3, week: 1).flatMap(\.items).filter(\.isCardio).map(\.name)
        #expect(names.contains("Tempo Run") && names.contains("Hill Sprints"))
    }
}

@Suite struct ExerciseLibraryTests {
    let c = Catalog.bundled
    let added = ["dbbench", "dbsqueeze", "archerpu", "declinepu", "inclineyraise", "leaninglat", "frontraise", "pikepu",
                 "kbhalo", "zpress", "zottman", "spidercurl", "crosscurl", "reversecurl", "tatepress", "benchdip", "dbcgpress",
                 "yatesrow", "kbhighpull", "reardeltrow", "sealrow", "heelgoblet", "dbfrontsq", "skatersq", "cossack",
                 "laterallunge", "wallsit", "bbbridge", "kbsumodl", "slbridge", "nordic", "bstancerdl", "hangingkr",
                 "toestobar", "plankpull", "dragonflag", "kbarmbar", "deadhang", "broadjump", "tuckjump", "lateralbound",
                 "manmaker", "devilpress", "sprawl", "lmsplitjerk", "calfraise", "tibraise"]

    @Test func everyNewExerciseIsComplete() {
        for id in added {
            let e = c.exercise(id)
            #expect(e != nil, "\(id)")
            guard let e else { continue }
            #expect(c.howTo(id) != nil, "how-to \(id)")
            #expect(e.category == "calves" || Catalog.families[e.category] != nil, "own category \(id)")
            #expect(!MuscleMap.work(e).isEmpty, "muscles \(id)")
            #expect(!PainMap.loads(e).isEmpty || ["absx", "holdx"].contains(e.category), "pain map \(id)")
        }
    }

    @Test func plansNeverRotateThroughTheNewCategories() {
        // The rotated categories keep exactly their old members, so current weeks don't reshuffle.
        for base in ["core", "delt", "chest", "bicep", "tricep", "row", "quad", "hinge", "abs", "full", "jumps", "power", "hold"] {
            #expect(c.accessories(in: base).allSatisfy { !added.contains($0.id) }, "\(base)")
        }
    }

    @Test func swapAndFamiliesIncludeTheNewOnes() {
        #expect(Catalog.family("chestx") == "chest" && Catalog.family("chest") == "chest")
        let chest = c.swapChoices(for: "chest").map(\.id)
        #expect(chest.contains("pushup") && chest.contains("dbbench"))
        #expect(c.swapChoices(for: "core").map(\.id).contains("hangingkr"))
        #expect(c.swapChoices(for: "bicepx").map(\.id).contains("curl"))
    }

    @Test func barMovesNeedTheBarAndBenchMovesTheBench() {
        var g = GearProfile.standard
        g.pullupBar = false
        #expect(!g.has(c.exercise("hangingkr")!))
        g.bench = false
        #expect(!g.has(c.exercise("sealrow")!) && g.has(c.exercise("cossack")!))
    }

    @Test func neverUseRemovesItEverywhereAndPlansSwapIn() {
        var g = GearProfile.standard
        g.hidden = ["squat"]
        #expect(!g.has(c.exercise("squat")!))
        let s = ProgramState(week: 1, program: .powerbuilding, days: 4)
        var ctx = SessionDraft(slot: .A, state: s).context(for: s)
        ctx.gear = g
        let session = SessionBuilder.build(slot: .A, context: ctx)
        #expect(!session.items.contains { $0.exerciseID == "squat" })
        #expect(session.items.contains { $0.kind == .main })
        let data = try! JSONEncoder().encode(g)
        #expect(try! JSONDecoder().decode(GearProfile.self, from: data).hidden == ["squat"])
        let old = try! JSONDecoder().decode(GearProfile.self, from: Data(#"{"barbell":true}"#.utf8))
        #expect(old.hidden.isEmpty)
    }

    @Test func designerAvoidsHiddenExercises() {
        var g = GearProfile.standard
        g.hidden = Set(c.swapChoices(for: "bicep").map(\.id)).subtracting(["hammer"])
        for seed in 0..<6 {
            let w = WorkoutDesigner.design(DesignRequest(focus: .arms, goal: .muscle, minutes: 45, seed: seed), gear: g)
            #expect(w.workout.items.allSatisfy { !g.hidden.contains($0.exerciseID) })
        }
    }
}
