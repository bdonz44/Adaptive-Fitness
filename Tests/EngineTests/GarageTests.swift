import Foundation
import Testing
@testable import Hybrid12Engine

/// Garage gym (no room for carries), landmine, lats in every program (Nov 28).
@Suite struct GarageTests {
    var garage: GearProfile { GearProfile(landmine: true, carrySpace: false) }

    func week(_ id: ProgramID, days: Int, week w: Int = 1, gear: GearProfile) -> [Session] {
        let s = ProgramState(week: w, program: id, days: days)
        return s.order.map { slot in
            var ctx = SessionDraft(slot: slot, state: s).context(for: s)
            ctx.gear = gear
            return SessionBuilder.build(slot: slot, context: ctx)
        }
    }

    @Test func noCarriesOrCrawlsInAGarage() {
        for id in ProgramID.allCases {
            for d in id.dayOptions {
                for w in [1, 5, 9] {
                    for s in week(id, days: d, week: w, gear: garage) {
                        for item in s.items where item.isLift {
                            #expect(item.unit != .yd, "\(id) \(d)d wk\(w) \(s.title): \(item.name)")
                            if item.unit == .sec { #expect(item.low >= 20 && item.high <= 90, "\(item.name) \(item.low)-\(item.high)") }
                        }
                    }
                }
            }
        }
    }

    @Test func everyProgramTrainsLatsEveryWeek() {
        for id in ProgramID.allCases {
            let d = id.dayOptions.contains(4) ? 4 : id.defaultDays
            for w in [1, 5, 9] {
                var done: [(exerciseID: String, sets: Int)] = []
                for s in week(id, days: d, week: w, gear: garage) {
                    for item in s.items where item.isLift { if let x = item.exerciseID { done.append((x, item.sets)) } }
                }
                let lats = MuscleMap.sets(done)[.lats] ?? 0
                #expect(lats >= 4, "\(id) wk\(w): only \(lats) lat sets")
            }
        }
    }

    @Test func landmineWeightIsThePlatesOnTheEnd() {
        let g = GearProfile.standard
        #expect(Suggestions.clamp(47, equipment: .bb, gear: g, id: "lmpress") == 47.5)
        #expect(Suggestions.clamp(20, equipment: .bb, gear: g, id: "lmrow") == 20)
        #expect(Suggestions.clamp(20, equipment: .bb, gear: g, id: "bench") == 45)
    }

    @Test func noLandmineSwapsLandmineLifts() {
        var gear = garage
        gear.landmine = false
        for id in ProgramID.allCases {
            for s in week(id, days: id.defaultDays, gear: gear) {
                #expect(!s.items.contains { GearProfile.isLandmine($0.exerciseID) }, "\(id) \(s.title)")
            }
        }
    }

    @Test func noRopesMeansBagFinishers() {
        var gear = garage
        gear.ropes = false
        for s in week(.engineStrength, days: 4, gear: gear) {
            #expect(!s.items.contains { $0.name.contains("Rope") }, "\(s.title)")
        }
    }

    @Test func olderSavedGearKeepsCarriesAllowed() throws {
        let old = #"{"barbell":true,"smallestPlate":2.5,"dumbbells":[5],"kettlebells":[35],"bench":true}"#
        let g = try JSONDecoder().decode(GearProfile.self, from: Data(old.utf8))
        #expect(g.carrySpace && g.landmine)
    }
}
