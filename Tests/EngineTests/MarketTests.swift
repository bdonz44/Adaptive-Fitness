import Foundation
import Testing
@testable import Hybrid12Engine

/// Low ceiling, gym setup, event mode, the change list, heart sources (Nov 28).
@Suite struct MarketTests {
    func week(_ id: ProgramID, days: Int, week w: Int = 1, gear: GearProfile) -> [Session] {
        let s = ProgramState(week: w, program: id, days: days)
        return s.order.map { slot in
            var ctx = SessionDraft(slot: slot, state: s).context(for: s)
            ctx.gear = gear
            return SessionBuilder.build(slot: slot, context: ctx)
        }
    }

    @Test func lowCeilingHasNoStandingOverheadLifts() {
        var gear = GearProfile(landmine: true, carrySpace: false)
        gear.lowCeiling = true
        for id in ProgramID.allCases {
            for w in [1, 5, 9] {
                for s in week(id, days: id.defaultDays, week: w, gear: gear) {
                    for item in s.items where item.isLift {
                        let overhead = GearProfile.overheadIDs.contains(item.exerciseID ?? "")
                        #expect(!overhead, "\(id) wk\(w) \(s.title): \(item.name)")
                    }
                }
            }
        }
    }

    @Test func lowCeilingPressBecomesLandmine() {
        var gear = GearProfile(landmine: true)
        gear.lowCeiling = true
        let ohp = Catalog.bundled.exercise("ohp")!
        #expect(!gear.has(ohp))
        let press = week(.hybrid12, days: 4, gear: gear).flatMap(\.items).filter { $0.kind == .main }.map(\.exerciseID)
        #expect(press.contains("lmpress"))
    }

    @Test func oldGearSavesHaveAHighCeiling() throws {
        let old = try JSONDecoder().decode(GearProfile.self, from: Data(#"{"barbell":true}"#.utf8))
        #expect(old.lowCeiling == false)
    }

    @Test func setupRoundTrips() {
        let setup = GymSetup(plates: .basic, dumbbells: .heavy, kettlebells: [35, 53], trx: true, landmine: true, lowCeiling: true)
        let g = setup.profile
        #expect(g.barbellMax == 225)
        #expect(g.dumbbells.last == 50)
        #expect(g.lowCeiling && g.landmine && !g.carrySpace)
        #expect(GymSetup(g) == setup)
        let noBar = GymSetup(plates: .none, landmine: true).profile
        #expect(!noBar.barbell && !noBar.landmine)
        #expect(GymSetup(plates: .none, bag: true).suggestedPrograms().first == .strengthBoxing)
    }

    func day(_ n: Int, from base: Date) -> Date { Calendar.current.date(byAdding: .day, value: n, to: base)! }

    @Test func eventPhases() {
        let now = Calendar.current.startOfDay(for: Date())
        let at: (Int) -> EventPlan.Phase = { EventPlan.phase(RaceEvent(kind: .hyrox, date: self.day($0, from: now)), now: now) }
        #expect(at(60) == .build)
        #expect(at(42) == .sharpen)
        #expect(at(11) == .sharpen)
        #expect(at(10) == .taper)
        #expect(at(3) == .raceWeek)
        #expect(at(0) == .raceWeek)
        #expect(at(-3) == .recover)
        #expect(at(-30) == .over)
    }

    @Test func taperCutsVolumeNotWeight() {
        let now = Calendar.current.startOfDay(for: Date())
        let e = RaceEvent(kind: .hyrox, date: day(7, from: now))
        let plain = week(.hybrid12, days: 4, gear: .standard)[0]
        var s = plain
        let notes = EventPlan.apply(e, now: now, to: &s, keep: [])
        #expect(!notes.isEmpty)
        #expect(!s.items.contains { $0.kind == .finisher })
        for item in s.items {
            guard let p = plain.item(item.key) else { continue }
            #expect(item.sets <= p.sets)
            #expect(item.startWeight == p.startWeight)
        }
    }

    @Test func sharpenTurnsFinisherIntoRacePractice() {
        let now = Calendar.current.startOfDay(for: Date())
        let e = RaceEvent(kind: .fight, date: day(20, from: now))
        for plain in week(.hybrid12, days: 4, gear: .standard) {
            var s = plain
            EventPlan.apply(e, now: now, to: &s, keep: [])
            for f in s.items where f.kind == .finisher { #expect(f.name == "Fight Sim") }
        }
    }

    @Test func loggedItemsAreLeftAlone() {
        let now = Calendar.current.startOfDay(for: Date())
        let e = RaceEvent(kind: .run5k, date: day(2, from: now))
        let plain = week(.hybrid12, days: 4, gear: .standard)[0]
        var s = plain
        let keep = Set(plain.items.map(\.key))
        EventPlan.apply(e, now: now, to: &s, keep: keep)
        #expect(s.items.map(\.sets) == plain.items.map(\.sets))
    }

    @Test func diffListsEveryChange() {
        let plain = week(.hybrid12, days: 4, gear: .standard)[0]
        var s = plain
        let acc = s.items.first { $0.kind == .accessory }!
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices where s.blocks[bi].items[ii].key == acc.key {
                s.blocks[bi].items[ii].sets -= 1
            }
        }
        let lines = SessionDiff.lines(planned: plain, final: s)
        #expect(lines.count == 1)
        #expect(lines[0].contains("\(acc.sets) → \(acc.sets - 1)"))
        #expect(SessionDiff.lines(planned: plain, final: plain).isEmpty)
    }

    @Test func everyEventHasAProgramAndSim() {
        for k in RaceEvent.Kind.allCases {
            #expect(ProgramID.allCases.contains(k.program))
            #expect(!k.simulation.detail.isEmpty)
        }
        #expect(HeartSource.appleWatch.freshSeconds > HeartSource.bluetooth.freshSeconds)
    }
}
