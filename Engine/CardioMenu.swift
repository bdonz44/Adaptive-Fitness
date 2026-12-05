import Foundation

/// Conditioning you can put in a workout you build or design: VO2 max intervals, burn rounds,
/// boxing, AMRAP/EMOM and easy cardio. Reuses the programs' conditioning (round timer, heart-rate
/// targets, interval paces) plus a few extras only available here.
public enum CardioMenu {
    public enum Group: String, Codable, CaseIterable, Sendable {
        case vo2, burn, boxing, amrap, easy
        public var name: String {
            switch self {
            case .vo2: return "VO2 max intervals"
            case .burn: return "Burn rounds"
            case .boxing: return "Boxing"
            case .amrap: return "AMRAP and EMOM"
            case .easy: return "Easy cardio (Zone 2)"
            }
        }
    }

    public struct Option: Equatable, Identifiable, Sendable {
        let cardio: ProgramLibrary.Cardio
        public let group: Group
        public var id: String { cardio.name }
        public var name: String { cardio.name }
        public var detail: String { cardio.detail(.build) }
        public var unit: ExerciseUnit { cardio.unit }
        /// A middle-of-the-road amount (rounds, or minutes for steady cardio and AMRAPs).
        public var defaultRounds: Int { cardio.rounds[min(1, cardio.rounds.count - 1)] }
        public var minutesPerRound: Double { cardio.minPerRound }
        public var needsBag: Bool { cardio.name.lowercased().contains("bag") || group == .boxing }
        public func minutes(rounds: Int) -> Int { Int((Double(rounds) * cardio.minPerRound).rounded()) }
        public static func == (a: Option, b: Option) -> Bool { a.id == b.id }
    }

    // Only here (not in a program).
    static let tabata = ProgramLibrary.Cardio(
        name: "Tabata 8×20:10", rounds: [8, 8, 8], work: 20, rest: 10, minPerRound: 0.5, unit: .rounds,
        details: ["20 sec all-out, 10 sec rest, 8 rounds (4 minutes). Burpees, KB swings, battle ropes or the bag. 2 minutes easy, then a second set if you have it."],
        target: 85...95)
    static let amrap10 = ProgramLibrary.Cardio(
        name: "AMRAP 10", rounds: [10, 10, 10], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["As many rounds as you can in 10 minutes: 10 KB swings, 10 push-ups, 10 goblet squats, 10 TRX rows. Steady pace you can keep; log your rounds and beat them next time."],
        target: 80...90)
    static let amrap20 = ProgramLibrary.Cardio(
        name: "AMRAP 20", rounds: [20, 20, 20], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["As many rounds as you can in 20 minutes: 5 pull-ups (or TRX rows), 10 push-ups, 15 air squats. Break the sets up early so you never stop for long."],
        target: 75...90)
    static let emomAlt = ProgramLibrary.Cardio(
        name: "EMOM 12 Alternating", rounds: [12, 12, 12], work: 60, rest: 0, minPerRound: 1, unit: .rounds,
        details: ["Every minute on the minute. Odd minutes: 15 KB swings. Even minutes: 10 burpees. Rest whatever is left of each minute."],
        target: 80...90)
    static let ladder = ProgramLibrary.Cardio(
        name: "Burpee + Swing Ladder", rounds: [10, 10, 10], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["1 burpee + 1 KB swing, then 2 + 2, then 3 + 3... climbing for 10 minutes. Log the last full rung you finished."],
        target: 80...95)

    static let all: [Option] = {
        let L = ProgramLibrary.self
        func o(_ c: ProgramLibrary.Cardio, _ g: Group) -> Option { Option(cardio: c, group: g) }
        return [
            o(L.norwegian, .vo2), o(L.thirtyThirty, .vo2), o(L.hills, .vo2), o(L.snatch, .vo2), o(tabata, .vo2),
            o(L.circuit, .burn), o(L.kbCircuit, .burn), o(L.trxCircuit, .burn), o(L.dbComplex, .burn),
            o(L.dbBurner, .burn), o(L.ropeFinisher, .burn), o(L.ropeIntervals, .burn), o(L.bagFinisher, .burn), o(L.absBurner, .burn),
            o(L.technique, .boxing), o(L.longTechnique, .boxing), o(L.powerRounds, .boxing), o(L.bagIntervals, .boxing), o(L.agentBag, .boxing),
            o(amrap10, .amrap), o(amrap20, .amrap), o(L.swingEMOM, .amrap), o(emomAlt, .amrap), o(ladder, .amrap),
            o(L.zone2, .easy), o(L.longZone2, .easy), o(L.inclineWalk, .easy), o(L.roadwork, .easy),
        ]
    }()

    /// What you can do with your gear (rope work needs ropes, bag and boxing work needs a bag).
    public static func options(_ group: Group? = nil, gear: GearProfile = .standard) -> [Option] {
        all.filter { o in
            (group == nil || o.group == group) && (!o.cardio.needsRopes || gear.ropes) && (!o.needsBag || gear.bag)
        }
    }

    public static func option(named name: String) -> Option? { all.first { $0.id == name } }

    /// One session item for a pick (round timer and heart-rate target included).
    public static func item(_ pick: CustomWorkout.CardioPick, key: String) -> SessionItem? {
        guard let o = option(named: pick.name) else { return nil }
        let c = o.cardio
        let rounds = max(1, pick.rounds)
        var item = SessionItem(
            key: key, tag: "", kind: .engine, exerciseID: nil, name: c.name, equipment: nil, unit: c.unit,
            sets: 1, low: rounds, high: rounds, restSeconds: 0, rounds: rounds, minutesPerRound: c.minPerRound,
            detail: c.detail(.build), intervalWork: c.work, intervalRest: c.rest)
        item.canSwap = false
        if let t = c.target { item.hrLow = t.lowerBound; item.hrHigh = t.upperBound }
        return item
    }
}

extension CustomWorkout {
    /// Conditioning in a built or designed workout, after the lifts.
    public struct CardioPick: Codable, Equatable, Sendable {
        public var name: String
        public var rounds: Int
        public init(name: String, rounds: Int) { self.name = name; self.rounds = rounds }
    }
}
