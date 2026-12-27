import Foundation

// Built for You (Dec 27): when no built-in program fits the plan finder's answers, a new program
// is generated from them: split by days, main lifts and stand-ins your equipment and joints allow,
// accessory pairs by muscle (priority muscles first), conditioning by goal and taste, doses by goal
// and intensity, trimmed until a session fits your minutes. It runs as `ProgramID.custom` through
// the same builder as every program (phases, back-offs, progression, swaps, time box, pain map).

public struct MadePlan: Codable, Equatable, Sendable {
    public struct Lift: Codable, Equatable, Sendable {
        public var key: String
        /// "power", "main" or "strength".
        public var role: String
        /// One id, or one per phase.
        public var ids: [String]
    }

    public struct Day: Codable, Equatable, Sendable {
        public var name: String
        public var lower: Bool
        public var lifts: [Lift]
        /// Superset pairs: each pair holds two slots, each slot one id or one per phase.
        public var pairs: [[[String]]]
        /// Cardio block names (`ProgramLibrary.cardioNamed`).
        public var engine: String?
        public var finisher: String?
    }

    public var title: String
    public var summary: String
    public var how: String
    public var days: [Day]
    /// Role ("power", "main", "strength", "accessory") → three phases of [sets, low, high, rest].
    public var doses: [String: [[Int]]]
    public var created: Date
    /// Why it was built this way.
    public var notes: [String]

    // MARK: The plan in use (set by the app from what's saved on the phone)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var stored: MadePlan?
    public static var current: MadePlan? {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }

    // MARK: As a program spec

    var spec: ProgramLibrary.Spec {
        func role(_ r: String) -> ProgramLibrary.Role {
            switch r { case "power": return .power; case "main": return .main; case "accessory": return .accessory; default: return .strength }
        }
        var d: [ProgramLibrary.Role: [ProgramLibrary.Dose]] = [:]
        for (k, v) in doses where v.count == 3 && v.allSatisfy({ $0.count == 4 }) {
            d[role(k)] = v.map { ProgramLibrary.Dose($0[0], $0[1], $0[2], $0[3]) }
        }
        for r in ["power", "main", "strength", "accessory"] where d[role(r)] == nil {
            d[role(r)] = [ProgramLibrary.Dose(3, 8, 10, 90), ProgramLibrary.Dose(3, 6, 8, 90), ProgramLibrary.Dose(3, 5, 6, 90)]
        }
        let list = days.map { day in
            ProgramLibrary.Day(day.name, lower: day.lower,
                               lifts: day.lifts.map { ProgramLibrary.Lift(key: $0.key, role: role($0.role), ids: $0.ids) },
                               pairs: day.pairs,
                               engine: day.engine.flatMap(ProgramLibrary.cardioNamed),
                               finisher: day.finisher.flatMap(ProgramLibrary.cardioNamed))
        }
        return ProgramLibrary.Spec(doses: d, days: [list.count: list])
    }
}

extension ProgramLibrary {
    static let namedCardio: [Cardio] = [
        norwegian, snatch, circuit, bagIntervals, hills, easy, swingEMOM, bagFinisher, roadwork, absBurner, inclineWalk,
        kbCircuit, trxCircuit, dbComplex, agentBag, thirtyThirty, zone2, longZone2, ropeFinisher, ropeIntervals,
        dbBurner, runRepeats, zone2Short, sprints, tempoRun, easyIntervals,
    ]
    static func cardioNamed(_ name: String) -> Cardio? { namedCardio.first { $0.name == name } }
}

public enum PlanMaker {
    public typealias A = PlanFinder.Answers

    // MARK: Exercise choices (best first)

    static let mainSquat = ["squat", "fsquat"]
    static let mainHinge = ["deadlift"]
    static let mainPress = ["bench", "incline", "floorpress"]
    static let mainOverhead = ["ohp", "pushpress"]

    static let squatAlt = ["lmsquat", "gobletsq", "heelgoblet", "dbfrontsq", "bulgarian", "trxsquat", "skatersq"]
    static let hingeAlt = ["rdl", "lmrdl", "kbsumodl", "bstancerdl", "hipthrust", "slrdl", "trxhippress", "slbridge"]
    static let pressAlt = ["dbbench", "dbfloor", "dbincline", "pushup", "trxpushup", "deficitpu"]
    static let overheadAlt = ["lmpress", "dbpress", "arnold", "zpress", "pikepu", "trxpress"]
    /// Lower B leads with different stand-ins from Lower A.
    static let hingeB = ["hipthrust", "kbsumodl", "bstancerdl", "rdl", "lmrdl", "slrdl", "trxhippress", "slbridge"]
    static let squatB = ["bulgarian", "dbfrontsq", "heelgoblet", "lmsquat", "gobletsq", "trxsquat", "skatersq"]
    static let vertical = ["pullup", "chinup", "lmmeadows", "dbpullover", "trxhighrow"]
    static let row = ["pendlay", "bbrow", "lmrow", "dbrow", "csrow", "sealrow", "gorilla", "trxrow"]
    static let power = ["hangclean", "powerclean", "kbclean", "dbhangclean", "dbsnatch", "squatjump", "broadjump"]

    enum Pool: String { case chest, delts, rear, back, biceps, triceps, quads, hams, core, calves }
    static let pools: [Pool: [String]] = [
        .chest: ["dbincline", "dbfly", "dbsqueeze", "pushup", "trxchestfly", "declinepu"],
        .delts: ["lateral", "leaninglat", "inclineyraise", "arnold", "trxyfly", "kbhalo"],
        .rear: ["reardelt", "trxfacepull", "reardeltrow", "trxtfly"],
        .back: ["dbpullover", "lmrow", "dbrow", "chinup", "sealrow", "trxrow"],
        .biceps: ["curl", "hammer", "inclinecurl", "zottman", "trxcurl"],
        .triceps: ["ohtri", "skull", "tatepress", "kickback", "trxtricep", "cgpushup"],
        .quads: ["bulgarian", "stepup", "revlunge", "lmlunge", "lunge", "trxlunge", "wallsit"],
        .hams: ["hipthrust", "trxhamcurl", "slrdl", "kbswingh", "nordic", "slbridge"],
        .core: ["deadbug", "hollowrock", "legraise", "sideplank", "birddog", "trxfallout", "russiantwist", "vup", "plank"],
        .calves: ["calfraise", "tibraise"],
    ]

    static func pool(for m: Muscle) -> Pool {
        switch m {
        case .chest: return .chest
        case .shoulders: return .delts
        case .back, .lats: return .back
        case .biceps: return .biceps
        case .triceps: return .triceps
        case .quads: return .quads
        case .hamstrings, .glutes: return .hams
        case .core: return .core
        }
    }
    static func upperMuscle(_ m: Muscle) -> Bool { ![.quads, .hamstrings, .glutes].contains(m) }

    // MARK: Filtering

    struct Chooser {
        let a: A
        let gear: GearProfile
        let catalog: Catalog
        var used: Set<String> = []

        func allowed(_ id: String) -> Bool {
            guard let ex = catalog.exercise(id), gear.has(ex) else { return false }
            if !PainMap.loads(ex).isDisjoint(with: a.joints) { return false }
            if a.dislikes.contains(.barbell) && ex.eq == .bb && ex.category != "landmine" && ex.category != "lats" { return false }
            if a.dislikes.contains(.olympic) && (ex.category == "power" || ex.category == "olyvar") { return false }
            if a.dislikes.contains(.bodyweight) && ex.category == "trx" { return false }
            if a.experience == .new && ["powerclean", "hangclean", "powersnatch", "hangsnatch", "nordic"].contains(id) { return false }
            return true
        }

        func liked(_ id: String) -> Bool {
            guard let ex = catalog.exercise(id) else { return false }
            switch ex.eq {
            case .bb: return a.styles.contains(.barbell)
            case .db, .kb: return a.styles.contains(.dumbbellsKB)
            default: return a.styles.contains(.bodyweight)
            }
        }

        /// The best allowed choice not used yet today; liked styles move up.
        mutating func pick(_ list: [String], avoid: Set<String> = []) -> String? {
            let ok = list.filter { allowed($0) && !used.contains($0) && !avoid.contains($0) }
            let best = ok.first { liked($0) } ?? ok.first
            if let b = best { used.insert(b) }
            return best
        }

        /// One id, or three (one per phase) when variety is wanted.
        mutating func slot(_ list: [String]) -> [String]? {
            guard let first = pick(list) else { return nil }
            guard !a.sameLifts else { return [first] }
            let rest = list.filter { allowed($0) && !used.contains($0) && $0 != first }
            guard rest.count >= 2 else { return [first] }
            return [first, rest[0], rest[1]]
        }
    }

    // MARK: Building

    enum Focus { case strength, size, burn, engine, health }

    static func focus(_ a: A) -> Focus {
        switch a.aim {
        case .stronger, .specificLift, .duty: return .strength
        case .buildMuscle, .look: return a.weight == .lose ? .burn : .size
        case .loseFat: return .burn
        case .endurance, .event: return .engine
        case .athletic: return .strength
        case .health: return .health
        }
    }

    static func doses(_ a: A, focus: Focus) -> [String: [[Int]]] {
        var d: [String: [[Int]]]
        switch focus {
        case .strength:
            d = ["main": [[4, 5, 6, 150], [5, 3, 5, 180], [5, 2, 4, 180]],
                 "strength": [[3, 6, 8, 120], [4, 5, 8, 120], [3, 5, 6, 120]],
                 "accessory": [[3, 8, 12, 60], [3, 8, 10, 60], [3, 8, 10, 60]]]
        case .size:
            d = ["main": [[4, 6, 8, 120], [4, 5, 8, 150], [3, 8, 10, 120]],
                 "strength": [[3, 8, 10, 90], [4, 8, 10, 90], [3, 10, 12, 60]],
                 "accessory": [[3, 10, 12, 60], [4, 10, 12, 60], [3, 12, 15, 45]]]
        case .burn:
            d = ["main": [[3, 6, 8, 90], [4, 5, 8, 90], [3, 8, 10, 75]],
                 "strength": [[3, 8, 12, 60], [3, 8, 12, 60], [3, 10, 15, 45]],
                 "accessory": [[3, 12, 15, 45], [3, 12, 15, 40], [3, 15, 20, 30]]]
        case .engine, .health:
            d = ["main": [[3, 6, 8, 120], [4, 5, 6, 120], [3, 5, 6, 120]],
                 "strength": [[3, 8, 10, 90], [3, 8, 10, 90], [3, 6, 8, 90]],
                 "accessory": [[2, 10, 12, 60], [3, 10, 12, 60], [3, 12, 15, 45]]]
        }
        d["power"] = [[3, 3, 3, 90], [4, 3, 3, 90], [4, 2, 3, 90]]
        func adjust(_ role: String, sets delta: Int, min lo: Int, max hi: Int) {
            d[role] = d[role]!.map { var x = $0; x[0] = Swift.min(hi, Swift.max(lo, x[0] + delta)); return x }
        }
        if a.intensity == .high { adjust("accessory", sets: 1, min: 2, max: 4); adjust("strength", sets: 1, min: 2, max: 5) }
        if a.intensity == .low { adjust("accessory", sets: -1, min: 2, max: 4); adjust("main", sets: -1, min: 3, max: 5) }
        if a.experience == .new {
            adjust("main", sets: -1, min: 3, max: 5)
            d["main"] = d["main"]!.map { var x = $0; x[1] = Swift.max(5, x[1]); x[2] = Swift.max(x[1], x[2]); return x }
        }
        if a.sleep == .low || a.stress == .high { adjust("accessory", sets: -1, min: 2, max: 4) }
        return d
    }

    /// A lift for a movement: the main barbell version when allowed, else the best stand-in as a strength lift.
    static func heavy(_ c: inout Chooser, main: [String], alt: [String], asMain: Bool, key: String) -> MadePlan.Lift? {
        if asMain, let id = c.pick(main) { return .init(key: "main", role: "main", ids: [id]) }
        if let id = c.pick(alt) { return .init(key: key, role: "strength", ids: [id]) }
        return nil
    }

    // MARK: Conditioning

    static func cardioAllowed(_ name: String, a: A, gear: GearProfile) -> Bool {
        let running = ["Norwegian 4×4", "Hill Sprints", "Sprint Repeats", "Tempo Run", "Run Repeats", "30/30 Intervals", "Roadwork"]
        let bag = ["Heavy Bag Intervals", "Bag Finisher", "Bag + Ropes Circuit"]
        let kb = ["Swing EMOM", "KB Snatch 15:15", "Kettlebell Circuit"]
        let db = ["Dumbbell Burner", "Dumbbell Complex"]
        let impact = running + ["Engine Circuit 40:20", "KB Snatch 15:15"]
        if running.contains(name) && (!gear.treadmill || a.dislikes.contains(.running)) { return false }
        if bag.contains(name) && (!gear.bag || a.dislikes.contains(.boxing)) { return false }
        if kb.contains(name) && gear.kettlebells.isEmpty { return false }
        if db.contains(name) && gear.dumbbells.isEmpty { return false }
        if name.hasPrefix("Battle Ropes") && !gear.ropes { return false }
        if name == "TRX & Bodyweight Circuit" && !gear.trx { return false }
        if name == "Incline Walk" && !gear.treadmill { return false }
        if a.dislikes.contains(.circuits) && name.contains("Circuit") { return false }
        if !a.joints.isDisjoint(with: [.knee, .ankle, .hip]) && impact.contains(name) { return false }
        if a.joints.contains(.lowerBack) && kb.contains(name) { return false }
        return true
    }

    static func firstCardio(_ names: [String], a: A, gear: GearProfile, liked: [PlanFinder.Style: [String]] = [:]) -> String? {
        let ok = names.filter { cardioAllowed($0, a: a, gear: gear) }
        for (style, list) in liked where a.styles.contains(style) {
            if let hit = ok.first(where: list.contains) { return hit }
        }
        return ok.first
    }

    static let likedCardio: [PlanFinder.Style: [String]] = [
        .boxing: ["Heavy Bag Intervals", "Bag Finisher", "Bag + Ropes Circuit"],
        .running: ["Norwegian 4×4", "30/30 Intervals", "Tempo Run", "Sprint Repeats"],
        .dumbbellsKB: ["Swing EMOM", "Kettlebell Circuit", "Dumbbell Burner"],
        .circuits: ["Engine Circuit 40:20", "Kettlebell Circuit", "TRX & Bodyweight Circuit"],
        .bodyweight: ["TRX & Bodyweight Circuit"],
    ]

    // MARK: Make

    public static func make(_ a: A, gear: GearProfile, now: Date = Date(), catalog: Catalog = .bundled) -> MadePlan {
        let g = PlanFinder.effectiveGear(a, gear: gear)
        let focus = focus(a)
        let count = min(5, max(3, a.days))
        let mainOK = g.barbell && !a.dislikes.contains(.barbell)
        let wantsPower = (a.aim == .athletic || a.secondAim == .athletic || a.styles.contains(.olympic))
            && a.joints.isDisjoint(with: [.knee, .ankle, .lowerBack])
        let upperPriority = a.priority.filter(upperMuscle).sorted { $0.rawValue < $1.rawValue }
        let lowerPriority = a.priority.filter { !upperMuscle($0) }.sorted { $0.rawValue < $1.rawValue }
        var notes: [String] = []

        func pairs(_ c: inout Chooser, _ plan: [(Pool, Pool)], priority: [Muscle]) -> [[[String]]] {
            var out: [[[String]]] = []
            // Priority muscles get their own pair first, so trimming for time keeps it.
            if !priority.isEmpty {
                let partner: [Pool: Pool] = [.chest: .back, .delts: .rear, .back: .chest, .biceps: .triceps,
                                             .triceps: .biceps, .quads: .hams, .hams: .quads, .core: .core]
                let p1 = pool(for: priority[0])
                let p2 = priority.count > 1 ? pool(for: priority[1]) : partner[p1] ?? .core
                if let x = c.slot(pools[p1]!), let y = c.slot(pools[p2]!) { out.append([x, y]) }
            }
            for (p, q) in plan {
                if let x = c.slot(pools[p]!), let y = c.slot(pools[q]!) { out.append([x, y]) }
                else if let x = c.slot(pools[p]!) ?? c.slot(pools[q]!), let y = c.slot(pools[.core]!) { out.append([x, y]) }
            }
            return out
        }

        func day(_ name: String, lower: Bool, _ build: (inout Chooser) -> ([MadePlan.Lift], [(Pool, Pool)])) -> MadePlan.Day {
            var c = Chooser(a: a, gear: g, catalog: catalog)
            let (lifts, plan) = build(&c)
            let pr = lower ? lowerPriority : upperPriority
            let p = pairs(&c, plan, priority: pr)
            let lead = lifts.first.flatMap { catalog.exercise($0.ids[0])?.name }
            return MadePlan.Day(name: lead.map { "\(name): \($0)" } ?? name, lower: lower, lifts: lifts, pairs: p)
        }

        func powerLift(_ c: inout Chooser) -> MadePlan.Lift? {
            guard wantsPower, let id = c.pick(power) else { return nil }
            return .init(key: "p1", role: "power", ids: [id])
        }

        let upperA: (inout Chooser) -> ([MadePlan.Lift], [(Pool, Pool)]) = { c in
            (Array([heavy(&c, main: mainPress, alt: pressAlt, asMain: mainOK, key: "s0"),
                    heavy(&c, main: [], alt: row, asMain: false, key: "s1")].compactMap { $0 }),
             [(.chest, .back), (.delts, .rear), (.biceps, .triceps)])
        }
        let upperB: (inout Chooser) -> ([MadePlan.Lift], [(Pool, Pool)]) = { c in
            (Array([heavy(&c, main: mainOverhead, alt: overheadAlt, asMain: mainOK && !a.joints.contains(.shoulder), key: "s0"),
                    heavy(&c, main: [], alt: vertical + row, asMain: false, key: "s1")].compactMap { $0 }),
             [(.chest, .back), (.delts, .rear), (.triceps, .biceps)])
        }
        let lowerA: (inout Chooser) -> ([MadePlan.Lift], [(Pool, Pool)]) = { c in
            (Array([powerLift(&c),
                    heavy(&c, main: mainSquat, alt: squatAlt, asMain: mainOK, key: "s0"),
                    heavy(&c, main: [], alt: hingeAlt, asMain: false, key: "s1")].compactMap { $0 }),
             [(.quads, .core), (.hams, .calves)])
        }
        let lowerB: (inout Chooser) -> ([MadePlan.Lift], [(Pool, Pool)]) = { c in
            (Array([powerLift(&c),
                    heavy(&c, main: mainHinge, alt: hingeB, asMain: mainOK && !a.joints.contains(.lowerBack), key: "s0"),
                    heavy(&c, main: [], alt: squatB, asMain: false, key: "s1")].compactMap { $0 }),
             [(.quads, .hams), (.core, .core)])
        }

        var days: [MadePlan.Day]
        let split: String
        switch count {
        case 3:
            split = "full body"
            days = [
                day("Full Body A", lower: true) { c in
                    (Array([powerLift(&c), heavy(&c, main: mainSquat, alt: squatAlt, asMain: mainOK, key: "s0"),
                            heavy(&c, main: [], alt: pressAlt, asMain: false, key: "s1"),
                            heavy(&c, main: [], alt: row, asMain: false, key: "s2")].compactMap { $0 }),
                     [(.hams, .delts), (.biceps, .core)])
                },
                day("Full Body B", lower: false) { c in
                    (Array([heavy(&c, main: mainPress + mainOverhead, alt: pressAlt + overheadAlt, asMain: mainOK, key: "s0"),
                            heavy(&c, main: [], alt: vertical + row, asMain: false, key: "s1"),
                            heavy(&c, main: [], alt: Array(squatAlt.dropFirst()), asMain: false, key: "s2")].compactMap { $0 }),
                     [(.rear, .hams), (.triceps, .core)])
                },
                day("Full Body C", lower: true) { c in
                    (Array([heavy(&c, main: mainHinge, alt: hingeAlt, asMain: mainOK && !a.joints.contains(.lowerBack), key: "s0"),
                            heavy(&c, main: [], alt: overheadAlt + pressAlt, asMain: false, key: "s1"),
                            heavy(&c, main: [], alt: row + vertical, asMain: false, key: "s2")].compactMap { $0 }),
                     [(.quads, .chest), (.biceps, .core)])
                },
            ]
        case 4:
            split = "upper/lower"
            days = [day("Upper A", lower: false, upperA), day("Lower A", lower: true, lowerA),
                    day("Upper B", lower: false, upperB), day("Lower B", lower: true, lowerB)]
        default:
            split = "upper/lower + a conditioning day"
            let fifth: MadePlan.Day
            if focus == .size && a.cardio == .low {
                fifth = day("Arms + Delts", lower: false) { _ in ([], [(.delts, .rear), (.biceps, .triceps), (.chest, .back)]) }
            } else {
                fifth = day("Conditioning", lower: false) { _ in ([], [(.core, .core)]) }
            }
            days = [day("Upper A", lower: false, upperA), day("Lower A", lower: true, lowerA), fifth,
                    day("Upper B", lower: false, upperB), day("Lower B", lower: true, lowerB)]
        }

        // Conditioning: by how much you want, your goal, your gear, joints and what you like.
        let hard = ["30/30 Intervals", "Norwegian 4×4", "Heavy Bag Intervals", "Battle Ropes 30:30", "Engine Circuit 40:20",
                    "Kettlebell Circuit", "TRX & Bodyweight Circuit", "Low-Impact Intervals", "Dumbbell Burner"]
        let short = ["Battle Ropes 20:40", "Bag Finisher", "Swing EMOM", "Dumbbell Burner", "Abs Burner"]
        let steady = ["Zone 2 · 30", "Incline Walk", "Zone 2", "Easy Aerobic"]
        let interval = firstCardio(hard, a: a, gear: g, liked: likedCardio)
        let finisher = firstCardio(short, a: a, gear: g, liked: likedCardio) ?? "Abs Burner"
        let base = firstCardio(steady, a: a, gear: g) ?? "Easy Aerobic"
        for i in days.indices {
            let isCond = days[i].name.hasPrefix("Conditioning")
            if isCond {
                days[i].engine = (focus == .engine || focus == .health) && i % 2 == 0 ? base : (interval ?? base)
                days[i].name = "Conditioning: " + (days[i].engine ?? "")
                continue
            }
            switch a.cardio {
            case .low:
                if focus == .burn && i == 0 { days[i].finisher = finisher }
            case .medium:
                if i % 2 == 0 || focus == .burn { days[i].finisher = finisher }
            case .high:
                days[i].finisher = finisher
                if focus == .engine && count < 5 && i == 1 { days[i].engine = interval ?? base }
            }
        }
        if focus == .engine, !days.contains(where: { $0.engine == base }), let i = days.indices.last {
            days[i].engine = base
            days[i].finisher = nil
        }

        var plan = MadePlan(title: "Built for You", summary: "", how: "", days: days,
                            doses: doses(a, focus: focus), created: now, notes: [])

        // Fit the time: drop the last pair from the longest day, then finishers, until every day fits.
        var stuck: Set<Int> = []
        for _ in 0..<60 {
            let times = minutes(plan, gear: g, catalog: catalog)
            guard let worst = times.indices.filter({ !stuck.contains($0) }).max(by: { times[$0] < times[$1] }),
                  times[worst] > a.minutes + 3 else { break }
            if plan.days[worst].pairs.count > 1 { plan.days[worst].pairs.removeLast() }
            else if plan.days[worst].finisher != nil { plan.days[worst].finisher = nil }
            else if plan.days[worst].lifts.count > 2 { plan.days[worst].lifts.removeLast() }
            else if plan.days[worst].pairs.count == 1 && !plan.days[worst].lifts.isEmpty { plan.days[worst].pairs.removeLast() }
            else { stuck.insert(worst) }
        }
        let times = minutes(plan, gear: g, catalog: catalog)
        let avg = times.isEmpty ? 0 : times.reduce(0, +) / times.count

        // Words.
        let goal = a.aim.name.lowercased() + (a.secondAim.map { " + " + $0.name.lowercased() } ?? "")
        plan.summary = "\(count) days, \(split), about \(avg) min. Made from your answers for \(goal)."
        if !mainOK { notes.append("No heavy barbell lifts: built on " + (g.landmine && g.barbell ? "landmine, " : "") + "dumbbells, kettlebells and bodyweight.") }
        if !a.joints.isEmpty { notes.append("Leaves out lifts that load your " + a.joints.map { $0.name.lowercased() }.sorted().joined(separator: " and ") + ".") }
        if !a.priority.isEmpty { notes.append("Each day starts its supersets with " + a.priority.map { $0.name.lowercased() }.sorted().joined(separator: " and ") + ".") }
        if wantsPower { notes.append("Power first on lower days (cleans or jumps) while you're fresh.") }
        if !a.sameLifts { notes.append("Accessories change every phase for variety; main lifts stay so progress is clear.") }
        if !a.dislikes.isEmpty { notes.append("Nothing from: " + a.dislikes.map { $0.name.lowercased() }.sorted().joined(separator: ", ") + ".") }
        notes.append("Sessions fit \(a.minutes) minutes (about \(avg) on average).")
        plan.notes = notes
        let focusText: String
        switch focus {
        case .strength: focusText = "Heavy main lifts (2-6 reps by the end), strength lifts at 5-8, accessories at 8-12."
        case .size: focusText = "Lots of sets of 6-12 for muscle, with pump work in the last phase."
        case .burn: focusText = "Moderate weights on short rests to keep your heart rate up, plus finishers."
        case .engine: focusText = "Two or three lifts a day to stay strong, with interval and Zone 2 work for your engine."
        case .health: focusText = "Steady strength on the big movements, easy aerobic work and nothing that beats you up."
        }
        plan.how = "Built from your answers in Find my plan: \(count) days (\(split)). \(focusText) Three phases (Foundation, Build, Peak) with back-off weeks like every program; main lifts progress from your logs, and every exercise can still be swapped on Today."
        return plan
    }

    /// The plan's sessions for a week, before starting it (the result screen's preview).
    public static func sessions(_ plan: MadePlan, week: Int, gear: GearProfile = .standard, catalog: Catalog = .bundled) -> [Session] {
        let spec = plan.spec
        let list = spec.days[plan.days.count] ?? []
        var ctx = SessionContext(week: week, program: .custom, days: plan.days.count)
        ctx.gear = gear
        let w = ProgramLength.programWeek(position: week, length: 12)
        return list.enumerated().map { i, d in
            var s = ProgramLibrary.build(day: d, spec: spec, slot: ProgramLibrary.slots[min(i, 4)], context: ctx, week: w, catalog: catalog)
            SessionBuilder.fitGear(&s, gear: gear, catalog: catalog)
            return s
        }
    }

    /// Minutes per day (week 5, normal readiness).
    static func minutes(_ plan: MadePlan, gear: GearProfile, catalog: Catalog) -> [Int] {
        let spec = plan.spec
        let list = spec.days[plan.days.count] ?? []
        var ctx = SessionContext(week: 5, program: .custom, days: plan.days.count)
        ctx.gear = gear
        let week = ProgramLength.programWeek(position: 5, length: 12)
        return list.enumerated().map { i, d in
            let slot = ProgramLibrary.slots[min(i, ProgramLibrary.slots.count - 1)]
            return TimeBox.minutes(ProgramLibrary.build(day: d, spec: spec, slot: slot, context: ctx, week: week, catalog: catalog))
        }
    }
}
