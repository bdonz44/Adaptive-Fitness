import Foundation

// MARK: - Gym setup in 60 seconds

/// Quick answers that become a `GearProfile`. Presets cover the common home gyms.
public struct GymSetup: Codable, Equatable, Sendable {
    public enum Dumbbells: String, Codable, CaseIterable, Sendable {
        case none, light, standard, heavy, adjustable
        public var name: String {
            switch self {
            case .none: return "None"
            case .light: return "5 to 25 lb"
            case .standard: return "5 to 35 lb"
            case .heavy: return "5 to 50 lb"
            case .adjustable: return "Adjustable 5 to 52.5 lb"
            }
        }
        public var weights: [Double] {
            switch self {
            case .none: return []
            case .light: return stride(from: 5.0, through: 25, by: 5).map { $0 }
            case .standard: return stride(from: 5.0, through: 35, by: 5).map { $0 }
            case .heavy: return stride(from: 5.0, through: 50, by: 5).map { $0 }
            case .adjustable: return stride(from: 5.0, through: 52.5, by: 2.5).map { $0 }
            }
        }
    }

    public enum Plates: String, Codable, CaseIterable, Sendable {
        case none, basic, full
        public var name: String {
            switch self {
            case .none: return "No barbell"
            case .basic: return "Barbell, up to about 225 lb"
            case .full: return "Barbell and a full set of plates"
            }
        }
    }

    public var plates: Plates
    /// Smallest plates you own (2.5 or 5).
    public var smallestPlate: Double
    public var dumbbells: Dumbbells
    public var kettlebells: [Double]
    public var bench: Bool
    public var pullupBar: Bool
    public var trx: Bool
    public var bag: Bool
    public var treadmill: Bool
    public var ropes: Bool
    public var landmine: Bool
    public var carrySpace: Bool
    public var lowCeiling: Bool

    public init(plates: Plates = .full, smallestPlate: Double = 2.5, dumbbells: Dumbbells = .standard,
                kettlebells: [Double] = [20, 35, 50], bench: Bool = true, pullupBar: Bool = true, trx: Bool = false,
                bag: Bool = false, treadmill: Bool = false, ropes: Bool = false, landmine: Bool = false,
                carrySpace: Bool = false, lowCeiling: Bool = false) {
        self.plates = plates; self.smallestPlate = smallestPlate; self.dumbbells = dumbbells
        self.kettlebells = kettlebells.sorted(); self.bench = bench; self.pullupBar = pullupBar; self.trx = trx
        self.bag = bag; self.treadmill = treadmill; self.ropes = ropes; self.landmine = landmine
        self.carrySpace = carrySpace; self.lowCeiling = lowCeiling
    }

    /// Reads an existing profile back into answers (closest dumbbell set).
    public init(_ g: GearProfile) {
        let dbs = Dumbbells.allCases.min { a, b in
            Set(a.weights).symmetricDifference(g.dumbbells).count < Set(b.weights).symmetricDifference(g.dumbbells).count
        } ?? .standard
        self.init(plates: !g.barbell ? .none : (g.barbellMax.map { $0 <= 230 } ?? false) ? .basic : .full,
                  smallestPlate: g.smallestPlate, dumbbells: dbs, kettlebells: g.kettlebells, bench: g.bench,
                  pullupBar: g.pullupBar, trx: g.trx, bag: g.bag, treadmill: g.treadmill, ropes: g.ropes,
                  landmine: g.landmine, carrySpace: g.carrySpace, lowCeiling: g.lowCeiling)
    }

    public var profile: GearProfile {
        var g = GearProfile(barbell: plates != .none, barbellMax: plates == .basic ? 225 : nil,
                            smallestPlate: smallestPlate, dumbbells: dumbbells.weights, kettlebells: kettlebells,
                            bench: bench, trx: trx, bag: bag, treadmill: treadmill, pullupBar: pullupBar,
                            ropes: ropes, landmine: landmine && plates != .none, carrySpace: carrySpace)
        g.lowCeiling = lowCeiling
        return g
    }

    /// Bells people commonly own, for the picker.
    public static let bellChoices: [Double] = [10, 15, 20, 26, 35, 44, 50, 53, 62, 70]

    /// Programs that suit what you have, best first.
    public func suggestedPrograms() -> [ProgramID] {
        var out: [ProgramID] = []
        if plates != .none { out += [.hybrid12, .engineStrength] }
        if bag { out.append(.strengthBoxing) }
        if treadmill { out.append(.vo2Max) }
        out += [.define45, .agentCircuits]
        return out
    }
}

// MARK: - Event mode

public struct RaceEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case hyrox, obstacle, run5k, run10k, half, fight, other
        public var name: String {
            switch self {
            case .hyrox: return "HYROX"
            case .obstacle: return "Obstacle race (Spartan, Tough Mudder)"
            case .run5k: return "5K"
            case .run10k: return "10K"
            case .half: return "Half marathon"
            case .fight: return "Fight or sparring bout"
            case .other: return "Something else (test day, trip, photo shoot)"
            }
        }
        /// The program that trains for it best.
        public var program: ProgramID {
            switch self {
            case .hyrox, .obstacle: return .engineStrength
            case .run5k, .run10k, .half: return .vo2Max
            case .fight: return .strengthBoxing
            case .other: return .hybrid12
            }
        }
        /// The finisher during the sharpen phase: the event's demands with home-gym gear.
        public var simulation: (name: String, detail: String) {
            switch self {
            case .hyrox:
                return ("HYROX Sim", "4 rounds: 800 m treadmill run, 20 DB thrusters, 10 burpee broad jumps (or burpees), 20 KB reverse lunges. Race effort, rest only between rounds.")
            case .obstacle:
                return ("Obstacle Sim", "4 rounds: 3 min treadmill at 10% incline, max dead hang, 10 burpees, 30 sec farmer hold. Grip is what fails on race day.")
            case .run5k:
                return ("5K Pace Work", "5 × 3 min at goal 5K pace, 2 min easy jog between. Goal pace = goal time ÷ 3.1 miles.")
            case .run10k:
                return ("10K Pace Work", "4 × 6 min at goal 10K pace, 2 min easy jog between.")
            case .half:
                return ("Half Pace Work", "3 × 10 min at goal half-marathon pace, 3 min easy between.")
            case .fight:
                return ("Fight Sim", "Bag rounds the length of your bout (e.g. 3 × 3 min), 1 min rest; last 30 sec of each round all-out.")
            case .other:
                return ("Test Run", "Rehearse the day: the same time of day, the same warm-up, the same effort.")
            }
        }
    }

    public var kind: Kind
    public var date: Date
    public var name: String

    public init(kind: Kind, date: Date, name: String = "") {
        self.kind = kind; self.date = date; self.name = name
    }

    public var title: String { name.isEmpty ? kind.name : name }
}

public enum EventPlan {
    public enum Phase: String, Equatable, Sendable {
        /// More than 6 weeks out: train normally.
        case build
        /// 6 weeks to 11 days: the finisher becomes the event's demands.
        case sharpen
        /// The last 10 days: volume down, weight stays heavy.
        case taper
        /// The last 3 days: short, sharp, fresh.
        case raceWeek
        /// Up to a week after: easy.
        case recover
        case over

        public var name: String {
            switch self {
            case .build: return "Build"
            case .sharpen: return "Sharpen"
            case .taper: return "Taper"
            case .raceWeek: return "Race week"
            case .recover: return "Recover"
            case .over: return "Done"
            }
        }
    }

    public static func days(to e: RaceEvent, now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: e.date)).day ?? 0
    }

    public static func phase(_ e: RaceEvent, now: Date, calendar: Calendar = .current) -> Phase {
        let d = days(to: e, now: now, calendar: calendar)
        switch d {
        case 43...: return .build
        case 11...42: return .sharpen
        case 4...10: return .taper
        case 0...3: return .raceWeek
        case -7 ..< 0: return .recover
        default: return .over
        }
    }

    public static func headline(_ e: RaceEvent, now: Date, calendar: Calendar = .current) -> String {
        let d = days(to: e, now: now, calendar: calendar)
        switch phase(e, now: now, calendar: calendar) {
        case .build: return "\(e.title) in \(d) days. Building: sharpening starts in \(d - 42) days."
        case .sharpen: return "\(e.title) in \(d) days. Sharpening: finishers are race practice. Taper in \(d - 10) days."
        case .taper: return "\(e.title) in \(d) days. Taper: fewer sets, same heavy weights. Sleep and eat well."
        case .raceWeek: return d == 0 ? "\(e.title) is today. Go get it." : "\(e.title) in \(d) day\(d == 1 ? "" : "s"). Short and sharp: arrive fresh."
        case .recover: return "\(e.title) is done. Easy week: lighter lifting, walks, sleep."
        case .over: return "\(e.title) is behind you. Pick the next one."
        }
    }

    /// Changes a session for the event phase. Logged items stay. Returns a line per change.
    @discardableResult
    public static func apply(_ e: RaceEvent, now: Date, to s: inout Session, keep: Set<String>,
                             calendar: Calendar = .current) -> [String] {
        let p = phase(e, now: now, calendar: calendar)
        var notes: [String] = []
        for bi in s.blocks.indices {
            for ii in s.blocks[bi].items.indices {
                var item = s.blocks[bi].items[ii]
                guard !keep.contains(item.key) else { continue }
                switch (p, item.kind) {
                case (.sharpen, .finisher):
                    let sim = e.kind.simulation
                    item.name = sim.name
                    item.detail = sim.detail
                    item.canSwap = false
                    notes.append("Finisher is \(sim.name): race practice for \(e.title).")
                case (.taper, .main), (.recover, .main):
                    item.sets = max(2, item.sets - 1)
                case (.taper, .accessory), (.recover, .accessory):
                    item.sets = max(1, item.sets / 2)
                case (.raceWeek, .main):
                    item.sets = min(item.sets, 2)
                case (.taper, .engine), (.raceWeek, .engine), (.recover, .engine):
                    if let r = item.rounds { item.rounds = max(1, Int((Double(r) * 0.6).rounded())) }
                default: break
                }
                s.blocks[bi].items[ii] = item
            }
        }
        if [.taper, .raceWeek, .recover].contains(p) {
            for bi in s.blocks.indices {
                s.blocks[bi].items.removeAll { !keep.contains($0.key) && ($0.kind == .finisher || (p == .raceWeek && $0.kind == .accessory)) }
            }
            s.blocks.removeAll { $0.items.isEmpty }
            switch p {
            case .taper: notes.append("Taper for \(e.title): main lifts one set fewer, accessories halved, no finisher. Same weights.")
            case .raceWeek: notes.append("Race week: two heavy sets of the main lift and short conditioning. Nothing new.")
            default: notes.append("Recovery week after \(e.title): about half the work.")
            }
        }
        return notes
    }
}

// MARK: - What changed and why

public enum SessionDiff {
    /// Plain lines comparing the plan with what you'll actually do today.
    public static func lines(planned: Session, final: Session) -> [String] {
        var out: [String] = []
        let after = Dictionary(final.items.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let before = Set(planned.items.map(\.key))
        for p in planned.items {
            guard let f = after[p.key] else { out.append("\(p.name): out today"); continue }
            if f.exerciseID != p.exerciseID || f.name != p.name { out.append("\(p.name) → \(f.name)") }
            if f.sets != p.sets, f.isLift || p.isLift {
                out.append("\(f.name): \(p.sets) → \(f.sets) set\(f.sets == 1 ? "" : "s")")
            }
            if let a = p.rounds, let b = f.rounds, a != b { out.append("\(f.name): \(a) → \(b) rounds") }
            if f.amrap && !p.amrap { out.append("\(f.name): last set as many reps as you can") }
        }
        for f in final.items where !before.contains(f.key) { out.append("\(f.name): added") }
        return out
    }
}

// MARK: - Heart-rate sources

public enum HeartSource: String, Codable, CaseIterable, Sendable {
    /// Any Bluetooth heart-rate broadcast: WHOOP, Garmin, Polar, Wahoo, Coros, chest straps, many gym watches.
    case bluetooth
    /// Apple Watch through Apple Health (a workout running on the watch writes heart rate every few seconds).
    case appleWatch

    public var name: String {
        switch self {
        case .bluetooth: return "Strap or watch (Bluetooth)"
        case .appleWatch: return "Apple Watch"
        }
    }

    /// How old a reading can be and still count as live.
    public var freshSeconds: Double { self == .bluetooth ? 5 : 20 }

    /// How to switch on broadcasting, by brand.
    public static let setupSteps: [(brand: String, steps: String)] = [
        ("WHOOP", "WHOOP app → profile picture → Device Settings → Heart Rate Broadcast on."),
        ("Garmin", "On the watch: hold the menu (or Settings) → Sensors & Accessories / Wrist Heart Rate → Broadcast Heart Rate. Some models: start a workout first."),
        ("Polar", "Polar Flow app → Devices → your watch → Share HR with other devices on (or start a training session on the watch)."),
        ("Coros / Suunto / Amazfit", "Look for Heart Rate Broadcast or HR Share in the watch settings."),
        ("Chest strap (Polar H10, Wahoo TICKR, Garmin HRM)", "Wet the strap and put it on: it broadcasts by itself."),
        ("Apple Watch", "Pick Apple Watch above, then start a Strength or HIIT workout on the watch when you train. Readings arrive through Apple Health a few seconds behind."),
    ]
}
