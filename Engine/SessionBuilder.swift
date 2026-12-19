import Foundation

public enum ItemKind: String, Codable, Sendable {
    case main, accessory, engine, finisher, run
}

public enum BlockKind: String, Codable, Sendable {
    case getStrong, engine, box, run, buildTheLook, extras, burnIt

    public var title: String {
        switch self {
        case .getStrong: return "Get strong"
        case .engine: return "Engine"
        case .box: return "Box"
        case .run: return "Run"
        case .buildTheLook: return "Build the look"
        case .extras: return "Extras"
        case .burnIt: return "Burn it"
        }
    }
}

public struct SessionItem: Equatable, Sendable {
    /// Stable key within the session: "main", "p0c1" (pair 0, position 1), "engine", "finisher", "run".
    public var key: String
    /// Display tag: "A" for the main lift, "B1", "B2", "C1"... for superset pairs; empty otherwise.
    public var tag: String
    public var kind: ItemKind
    public var exerciseID: String?
    public var name: String
    public var equipment: Equipment?
    public var unit: ExerciseUnit
    public var side: Bool = false
    public var sets: Int
    /// Rep range (or seconds / yards for holds and carries).
    public var low: Int
    public var high: Int
    public var restSeconds: Int
    /// Planned rounds for engine, finisher and run items (run: minutes).
    public var rounds: Int? = nil
    public var minutesPerRound: Double? = nil
    /// Cue for exercises, description for engine workouts, finishers and runs.
    public var detail: String
    public var pair: Int? = nil
    public var position: Int? = nil
    public var startWeight: Double? = nil
    /// Round timer defaults (seconds), from the workout data.
    public var intervalWork: Int? = nil
    public var intervalRest: Int? = nil
    /// False for program conditioning blocks that have no alternatives.
    public var canSwap: Bool = true
    /// Last set as many reps as possible (AMRAP week): a big beat jumps the weight twice as far.
    public var amrap: Bool = false
    /// Heart-rate target for the work, as % of max (nil: a default by kind, see `HeartRate.target`).
    public var hrLow: Int? = nil
    public var hrHigh: Int? = nil
    /// Warm-up sets chosen for this exercise (nil: the standard ramp on the main lift, none elsewhere; empty: none).
    public var warmup: [WarmUpSet]? = nil
    /// Exercises in this superset (nil: 2 for program pairs).
    public var pairSize: Int? = nil

    public var isLift: Bool { kind == .main || kind == .accessory }
    /// Added by hand for today ("Add exercise"), keyed "x-<exercise id>".
    public var isExtra: Bool { key.hasPrefix(SessionItem.extraPrefix) }
    public static let extraPrefix = "x-"
    public static func extraKey(_ exerciseID: String) -> String { extraPrefix + exerciseID }
    /// Conditioning added from the menu: "x-cardio:Tabata 8×20:10".
    public static let extraCardioPrefix = extraPrefix + "cardio:"
    public static func extraCardioKey(_ name: String) -> String { extraCardioPrefix + name }
    public var isCardio: Bool { kind == .engine || kind == .finisher || kind == .run }
    /// Not the last exercise of its superset: its tick starts a 20 sec transition to the next one, not the rest.
    public var startsPair: Bool { position.map { $0 < (pairSize ?? 2) - 1 } ?? false }
}

public struct SessionBlock: Equatable, Sendable {
    public var kind: BlockKind
    public var items: [SessionItem]
    public var title: String { kind.title }
}

public struct Session: Equatable, Sendable {
    public var slot: Slot
    public var title: String
    public var week: ProgramWeek
    public var readiness: Readiness
    public var blocks: [SessionBlock]
    /// Time today (adaptive 2): the minutes it was trimmed to, and what was cut.
    public var budget: Int? = nil
    public var trims: [String] = []
    /// Coming back after missed days (adaptive 4): lighter, no progression.
    public var reEntry: ReEntry.Plan? = nil

    public var items: [SessionItem] { blocks.flatMap(\.items) }
    public func item(_ key: String) -> SessionItem? { items.first { $0.key == key } }
    /// Deload weeks, Beat-up days and re-entry sessions: lighter weights, no progression.
    public var isLightDay: Bool { week.isDeload || readiness == .beat || reEntry != nil }
    /// How much lighter: the re-entry percentage, else 90%.
    public var lightenFactor: Double { reEntry.map { min($0.factor, 0.9) } ?? 0.9 }
    /// The suggestion note for a light day.
    public var lightenNote: String {
        if let r = reEntry { return " \(r.percent)% after \(r.daysOff) days off." }
        return " Lightened 10% for today."
    }
}

/// Inputs from the session draft.
public struct SessionContext: Equatable, Sendable {
    public var week: Int
    public var readiness: Readiness
    /// User swaps by item key ("p0c1" -> exercise id).
    public var swaps: [String: String]
    public var condSwap: Int?
    public var finSwap: Int?
    public var runMinutes: Int
    /// Exercises added by hand for today, in order.
    public var extras: [String]
    /// Conditioning added by hand for today (from the conditioning menu).
    public var extraCardio: [CustomWorkout.CardioPick] = []
    /// Coming back after missed days (set by the app from the log).
    public var reEntry: ReEntry.Plan? = nil
    /// The equipment you own (set by the app); planned exercises you can't do are swapped.
    public var gear: GearProfile = .standard
    /// Plateau breakers running (exercise id -> sessions left), set by the app from the lifts.
    public var breakers: [String: Int] = [:]
    /// The program, days a week, and the absolute week it started on (week 1 of the program).
    public var program: ProgramID
    public var days: Int
    public var startWeek: Int
    /// Program length in weeks (4-12): shorter programs step through the phases faster.
    public var length: Int = 12

    public init(week: Int, readiness: Readiness = .normal, swaps: [String: String] = [:],
                condSwap: Int? = nil, finSwap: Int? = nil, runMinutes: Int = Program.defaultRunMinutes,
                extras: [String] = [], program: ProgramID = .hybrid12, days: Int? = nil, startWeek: Int = 1) {
        self.extras = extras
        self.program = program
        self.days = days ?? program.defaultDays
        self.startWeek = startWeek
        self.week = week
        self.readiness = readiness
        self.swaps = swaps
        self.condSwap = condSwap
        self.finSwap = finSwap
        self.runMinutes = runMinutes
    }
}

public enum SessionBuilder {
    private static let letters = Array("ABCDEFGH")

    public static func seed(slot: Slot, week: ProgramWeek) -> Int {
        let index = Array("ABCDER").firstIndex(of: Character(slot.rawValue)) ?? 0
        return (week.wk - 1) + (week.cycle - 1) * 5 + index * 2
    }

    /// Walks the category list starting at n % count and returns the first exercise not already used.
    public static func pick(_ list: [Exercise], n: Int, used: Set<String>) -> Exercise? {
        guard !list.isEmpty else { return nil }
        let start = positiveMod(n, list.count)
        for i in 0..<list.count {
            let e = list[(start + i) % list.count]
            if !used.contains(e.id) { return e }
        }
        return list[start]
    }

    public static func mainSets(liftID: String, week: ProgramWeek, readiness: Readiness) -> Int {
        var sets = PhaseScheme.of(week.phase).mainSets
        if liftID == "deadlift" { sets -= 1 }
        if readiness == .great { sets += 1 }
        if readiness == .beat || week.isDeload { sets -= 1 }
        return max(1, sets)
    }

    public static func build(slot: Slot, context: SessionContext, catalog: Catalog = .bundled) -> Session {
        let week = ProgramLength.programWeek(position: context.week - context.startWeek + 1, length: context.length)
        var session = context.program == .hybrid12
            ? buildHybrid(slot: slot, context: context, week: week, catalog: catalog)
            : ProgramLibrary.build(slot: slot, context: context, week: week, catalog: catalog)
        session.reEntry = context.reEntry
        fitGear(&session, gear: context.gear, catalog: catalog)
        PlateauBreaker.apply(&session, breakers: context.breakers)
        if let extras = extrasBlock(context: context, week: week, catalog: catalog) {
            let at = session.blocks.firstIndex { $0.kind == .burnIt } ?? session.blocks.count
            session.blocks.insert(extras, at: at)
        }
        return session
    }

    static func buildHybrid(slot: Slot, context: SessionContext, week: ProgramWeek, catalog: Catalog) -> Session {
        let scheme = PhaseScheme.of(week.phase)
        let plan = Program.plan(slot)
        let beat = context.readiness == .beat
        var blocks: [SessionBlock] = []
        var used = Set<String>()
        var hasMain = false

        // 1. Get strong
        if let planned = plan.mainLift(for: week.phase),
           let lift = context.swaps["main"].flatMap(catalog.exercise) ?? catalog.exercise(planned) {
            hasMain = true
            used.insert(lift.id)
            let item = SessionItem(
                key: "main", tag: "A", kind: .main, exerciseID: lift.id, name: lift.name,
                equipment: lift.eq, unit: lift.unit, side: lift.side,
                sets: mainSets(liftID: lift.id, week: week, readiness: context.readiness),
                low: scheme.mainLow, high: scheme.mainHigh, restSeconds: scheme.mainRest,
                detail: lift.cue)
            blocks.append(SessionBlock(kind: .getStrong, items: [item]))
        }

        // 2. Engine (Conditioning only)
        if slot == .C, !catalog.engineWorkouts.isEmpty {
            let index = positiveMod(context.condSwap ?? (week.wk - 1 + week.cycle - 1), catalog.engineWorkouts.count)
            let w = catalog.engineWorkouts[index]
            var rounds = w.rounds[week.phase.rawValue]
            if beat { rounds = halfUp(rounds) }
            let item = SessionItem(
                key: "engine", tag: "", kind: .engine, exerciseID: nil, name: w.name,
                equipment: nil, unit: .rounds, sets: 1, low: rounds, high: rounds, restSeconds: 0,
                rounds: rounds, minutesPerRound: w.minPerRound, detail: w.description,
                intervalWork: w.work, intervalRest: w.rest)
            blocks.append(SessionBlock(kind: .engine, items: [item]))
        }

        // 3. Run (optional run only)
        if slot == .R {
            let minutes = beat ? max(15, context.runMinutes - 10) : context.runMinutes
            let item = SessionItem(
                key: "run", tag: "", kind: .run, exerciseID: nil, name: "Easy Run",
                equipment: nil, unit: .min, sets: 1, low: minutes, high: minutes, restSeconds: 0,
                rounds: minutes, minutesPerRound: 1, detail: Program.runDescription)
            blocks.append(SessionBlock(kind: .run, items: [item]))
        }

        // 4. Build the look (skipped on Beat-up days)
        if !beat && !plan.pairs.isEmpty {
            let pairCount = min(slot == .C ? 1 : scheme.pairs, plan.pairs.count)
            let rotation = seed(slot: slot, week: week)
            let letterBase = hasMain ? 1 : 0
            let sets = max(1, scheme.accSets - (week.isDeload ? 1 : 0))
            var items: [SessionItem] = []
            for pi in 0..<pairCount {
                for ci in 0..<2 {
                    let category = plan.pairs[pi][ci]
                    let key = "p\(pi)c\(ci)"
                    let exercise: Exercise?
                    if let swapID = context.swaps[key], let swapped = catalog.exercise(swapID) {
                        exercise = swapped
                    } else {
                        exercise = pick(catalog.accessories(in: category), n: rotation + pi + ci * 3, used: used)
                    }
                    guard let ex = exercise else { continue }
                    used.insert(ex.id)
                    let range: (low: Int, high: Int)
                    switch ex.unit {
                    case .sec: range = (scheme.holdLow, scheme.holdHigh)
                    case .yd: range = (Program.carryYards, Program.carryYards)
                    default: range = (scheme.accLow, scheme.accHigh)
                    }
                    items.append(SessionItem(
                        key: key, tag: "\(letters[letterBase + pi])\(ci + 1)", kind: .accessory,
                        exerciseID: ex.id, name: ex.name, equipment: ex.eq, unit: ex.unit, side: ex.side,
                        sets: sets, low: range.low, high: range.high, restSeconds: scheme.accRest,
                        detail: ex.cue, pair: pi, position: ci))
                }
            }
            if !items.isEmpty { blocks.append(SessionBlock(kind: .buildTheLook, items: items)) }
        }


        // 5. Burn it (A, B, D, E)
        if [Slot.A, .B, .D, .E].contains(slot) {
            let list = catalog.finishers(for: slot)
            if !list.isEmpty {
                let f = list[positiveMod(context.finSwap ?? (week.wk - 1), list.count)]
                var rounds = f.rounds
                if week.phase == .define { rounds = (rounds * 13 + 9) / 10 } // x 1.3, rounded up
                if beat { rounds = halfUp(rounds) }
                let item = SessionItem(
                    key: "finisher", tag: "", kind: .finisher, exerciseID: nil, name: f.name,
                    equipment: f.startWeight != nil ? .db : nil, unit: f.unit, sets: 1,
                    low: rounds, high: rounds, restSeconds: 0,
                    rounds: rounds, minutesPerRound: f.minPerRound ?? 2, detail: f.description,
                    startWeight: f.startWeight, intervalWork: f.work, intervalRest: f.rest)
                blocks.append(SessionBlock(kind: .burnIt, items: [item]))
            }
        }

        return Session(slot: slot, title: plan.name, week: week, readiness: context.readiness, blocks: blocks)
    }

    /// Adds today's hand-added exercises and conditioning to a built workout (which has no extras block).
    public static func appendExtras(_ session: inout Session, context: SessionContext, catalog: Catalog = .bundled) {
        guard !session.blocks.contains(where: { $0.kind == .extras }),
              let extras = extrasBlock(context: context, week: session.week, catalog: catalog) else { return }
        session.blocks.append(extras)
    }

    /// Exercises added by hand: accessory sets, reps and rest for the phase (cleans and snatches: 3-5 reps).
    static func extrasBlock(context: SessionContext, week: ProgramWeek, catalog: Catalog) -> SessionBlock? {
        let scheme = PhaseScheme.of(week.phase)
        let extraItems: [SessionItem] = context.extras.compactMap { id in
            guard let ex = catalog.exercise(id) else { return nil }
            let range: (low: Int, high: Int)
            let power = ex.category == Catalog.powerCategory
            switch ex.unit {
            case .sec: range = (scheme.holdLow, scheme.holdHigh)
            case .yd: range = (Program.carryYards, Program.carryYards)
            default: range = power ? Program.powerReps : (scheme.accLow, scheme.accHigh)
            }
            return SessionItem(
                key: SessionItem.extraKey(ex.id), tag: "+", kind: .accessory,
                exerciseID: ex.id, name: ex.name, equipment: ex.eq, unit: ex.unit, side: ex.side,
                sets: max(1, scheme.accSets - (week.isDeload ? 1 : 0)), low: range.low, high: range.high,
                restSeconds: power ? Program.powerRest : scheme.accRest, detail: ex.cue)
        }
        let cardioItems = context.extraCardio.compactMap { CardioMenu.item($0, key: SessionItem.extraCardioKey($0.name)) }
        let all = extraItems + cardioItems
        return all.isEmpty ? nil : SessionBlock(kind: .extras, items: all)
    }

    /// Without these, a planned lift becomes the first of its stand-ins you can do.
    static let standIns: [String: [String]] = [
        "squat": ["gobletsq", "bulgarian", "trxsquat"], "fsquat": ["gobletsq", "bulgarian", "trxsquat"],
        "bench": ["floorpress", "dbfloor", "dbincline", "trxpress", "pushup"], "incline": ["dbincline", "dbfloor", "trxpress", "pushup"],
        "floorpress": ["dbfloor", "trxpress", "pushup"], "ohp": ["lmpress", "dbpress", "arnold", "kbbottoms", "trxyfly"],
        "pushpress": ["lmpress", "dbpress", "kbcp", "thruster"], "thruster": ["lmthruster", "squatpress", "gobletsq"],
        "kbcp": ["lmpress", "dbpress"], "squatpress": ["lmthruster", "gobletsq"], "deadlift": ["slrdl", "kbswingh", "trxhamcurl"],
        "rdl": ["slrdl", "kbswingh", "trxhamcurl"], "goodmorning": ["slrdl", "kbswingh"],
        "hipthrust": ["trxhippress", "kbswingh"], "bbrow": ["dbrow", "csrow", "trxrow"], "pendlay": ["dbrow", "gorilla", "trxrow"],
        "dbrow": ["gorilla", "trxsarow", "trxrow"], "csrow": ["dbrow", "trxrow"], "bbcurl": ["curl", "trxcurl"],
        "dbincline": ["dbfloor", "trxpress", "pushup"], "dbfly": ["trxchestfly", "pushup"], "skull": ["ohtri", "trxtricep"],
        "inclinecurl": ["curl", "trxcurl"], "dbpress": ["arnold", "kbbottoms"], "arnold": ["dbpress", "kbbottoms"],
        "bulgarian": ["splitsq", "trxlunge", "revlunge"], "stepup": ["lunge", "revlunge", "trxlunge"],
        "powerclean": ["dbhangclean", "kbclean"], "hangclean": ["dbhangclean", "kbclean"],
        "powersnatch": ["dbsnatch", "kbsnatch"], "hangsnatch": ["dbsnatch", "kbsnatch"], "copenhagen": ["sideplank", "hipdip"],
        "pullup": ["trxrow", "dbrow"], "chinup": ["trxrow", "dbrow"],
        "pausesquat": ["gobletsq", "bulgarian", "trxsquat"], "pausebench": ["dbfloor", "pushup"], "cgbench": ["dbfloor", "cgpushup"],
        "deficitdl": ["slrdl", "kbswingh"], "cleanpull": ["kbswingh", "dbhangclean"],
        "suitcase": ["suitcasehold", "sideplank"], "bearcrawl": ["bearhold", "plank"],
        "lmpress": ["dbpress", "arnold"], "lmsquat": ["gobletsq"], "lmrdl": ["rdl", "slrdl"], "lmrotation": ["woodchop", "russiantwist"],
        "lmlunge": ["revlunge", "splitsq"], "lmthruster": ["thruster", "kbcp"], "lmrow": ["bbrow", "dbrow", "trxrow"],
        "lmmeadows": ["dbrow", "trxsarow"], "dbpullover": ["trxpowerpull", "pullup"],
        "ropewaves": ["burpee"], "ropeslams": ["burpee"], "ropecircles": ["shouldertap"],
    ]

    /// Replaces planned lifts that need gear you don't own (stand-ins first, then the same category).
    static func fitGear(_ session: inout Session, gear: GearProfile, catalog: Catalog) {
        var used = Set(session.items.compactMap(\.exerciseID))
        for bi in session.blocks.indices {
            for ii in session.blocks[bi].items.indices {
                let item = session.blocks[bi].items[ii]
                guard item.isLift, let id = item.exerciseID, let ex = catalog.exercise(id), !gear.has(ex) else { continue }
                let candidates = (standIns[id] ?? []).compactMap(catalog.exercise)
                    + catalog.swapChoices(for: ex.category).filter { $0.unit == ex.unit }
                guard let pick = candidates.first(where: { gear.has($0) && !used.contains($0.id) }) else { continue }
                used.insert(pick.id)
                var new = item
                new.exerciseID = pick.id
                new.name = pick.name
                new.equipment = pick.eq
                new.unit = pick.unit
                new.side = pick.side
                new.detail = pick.cue
                if pick.unit != item.unit {
                    // e.g. a 40-yard carry becomes a timed hold
                    switch pick.unit {
                    case .sec: (new.low, new.high) = (30, 45)
                    case .yd: (new.low, new.high) = (Program.carryYards, Program.carryYards)
                    default: (new.low, new.high) = (8, 12)
                    }
                }
                session.blocks[bi].items[ii] = new
            }
        }
    }

    /// Swap: the next exercise in the same category not already in the session (and that you have the gear for).
    public static func swapOption(for key: String, in session: Session, catalog: Catalog = .bundled,
                                  gear: GearProfile = .standard) -> String? {
        guard let item = session.item(key), item.kind == .accessory, !item.isExtra,
              let id = item.exerciseID, let ex = catalog.exercise(id) else { return nil }
        let list = catalog.swapChoices(for: ex.category)
        guard let index = list.firstIndex(where: { $0.id == id }) else { return nil }
        let inSession = Set(session.items.compactMap(\.exerciseID))
        for step in 1..<max(1, list.count) {
            let candidate = list[(index + step) % list.count]
            if !inSession.contains(candidate.id) && gear.has(candidate) { return candidate.id }
        }
        return nil
    }
}

func positiveMod(_ n: Int, _ m: Int) -> Int {
    guard m > 0 else { return 0 }
    return ((n % m) + m) % m
}

/// Half, rounded up.
func halfUp(_ n: Int) -> Int { (n + 1) / 2 }
