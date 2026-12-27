import Foundation

/// Day plans for the programs beyond Hybrid 12 (Engine Strength, Define 45, Strength & Boxing),
/// each with 3, 4 and 5 day weeks. Research notes are in README ("Programs").
public enum ProgramLibrary {

    // MARK: Building blocks

    /// How a lift is dosed. Each role has a (sets, low, high, rest) per phase.
    public enum Role: Sendable { case power, main, strength, accessory }

    public struct Dose: Sendable {
        let sets: Int, low: Int, high: Int, rest: Int
        init(_ sets: Int, _ low: Int, _ high: Int, _ rest: Int) {
            self.sets = sets; self.low = low; self.high = high; self.rest = rest
        }
    }

    /// One lift in a day. `ids` holds one exercise, or one per phase.
    public struct Lift: Sendable {
        let key: String
        let role: Role
        let ids: [String]
        func id(_ phase: Phase) -> String { ids.count == 3 ? ids[phase.rawValue] : ids[0] }
    }

    /// An interval, circuit, bag or easy cardio block.
    public struct Cardio: Sendable {
        let name: String
        /// Rounds per phase (minutes for easy cardio).
        let rounds: [Int]
        let work: Int?
        let rest: Int?
        let minPerRound: Double
        let unit: ExerciseUnit
        /// One description, or one per phase.
        let details: [String]
        /// Heart-rate target during the work, % of max.
        var target: ClosedRange<Int>? = nil
        /// Battle ropes: without them (Plan > Equipment) the day uses `ropeFallback` instead.
        var needsRopes = false
        func detail(_ phase: Phase) -> String { details.count == 3 ? details[phase.rawValue] : details[0] }
    }

    public struct Day: Sendable {
        public let name: String
        public let lower: Bool
        /// Power, main, strength lifts in order ("Get strong").
        let lifts: [Lift]
        /// Superset pairs: [[a, b], [c, d]] (ids, one per phase or one for all).
        let pairs: [[[String]]]
        /// Main conditioning (kept when time is short; only trimmed to half).
        let engine: Cardio?
        let engineBlock: BlockKind
        /// Add-on conditioning at the end (first thing cut when time is short).
        let finisher: Cardio?

        init(_ name: String, lower: Bool = false, lifts: [Lift], pairs: [[[String]]] = [],
             engine: Cardio? = nil, engineBlock: BlockKind = .engine, finisher: Cardio? = nil) {
            self.name = name; self.lower = lower; self.lifts = lifts; self.pairs = pairs
            self.engine = engine; self.engineBlock = engineBlock; self.finisher = finisher
        }
    }

    struct Spec: Sendable {
        let doses: [Role: [Dose]]
        let days: [Int: [Day]]
    }

    static func p(_ key: String, _ ids: String...) -> Lift { Lift(key: key, role: .power, ids: ids) }
    static func m(_ ids: String...) -> Lift { Lift(key: "main", role: .main, ids: ids) }
    static func s(_ key: String, _ ids: String...) -> Lift { Lift(key: key, role: .strength, ids: ids) }
    static func pair(_ a: String, _ b: String) -> [[String]] { [[a], [b]] }

    static let holds: [(Int, Int)] = [(30, 45), (40, 60), (45, 60)]

    // MARK: Conditioning

    static let norwegian = Cardio(
        name: "Norwegian 4×4", rounds: [4, 4, 5], work: 240, rest: 180, minPerRound: 7, unit: .rounds,
        details: ["Treadmill at 6-10% incline (or a hill). 4 min hard: 85-95% of max heart rate (about 150-168 bpm), breathing hard, only a few words. 3 min easy walk. Same speed every round; add speed or incline when round 4 feels steady."], target: 85...95)
    static let snatch = Cardio(
        name: "KB Snatch 15:15", rounds: [20, 30, 40], work: 15, rest: 15, minPerRound: 0.5, unit: .rounds,
        details: ["15 sec of kettlebell snatches, 15 sec rest, switch hands every round. 20 or 35 lb bell. Smooth hips, punch through at the top. If form slips, swap to swings for the round."], target: 80...90)
    static let circuit = Cardio(
        name: "Engine Circuit 40:20", rounds: [20, 25, 30], work: 40, rest: 20, minPerRound: 1, unit: .rounds,
        details: ["40 sec work, 20 sec to switch. Stations in order: DB thruster, TRX row, KB swing, push-up, TRX mountain climber. Each 5 stations is one lap."], target: 80...90)
    static let bagIntervals = Cardio(
        name: "Heavy Bag Intervals", rounds: [6, 8, 10], work: 120, rest: 60, minPerRound: 3, unit: .rounds,
        details: ["2 min hard on the bag, 1 min easy. Keep your hands moving the whole 2 min: jab, cross, hooks, body shots. Hard enough you can only say a few words."], target: 80...90)
    static let hills = Cardio(
        name: "Hill Sprints", rounds: [6, 8, 10], work: 30, rest: 90, minPerRound: 2, unit: .rounds,
        details: ["30 sec hard on the treadmill at 8-10% incline (or a real hill), 90 sec easy walk."], target: 85...95)
    static let easy = Cardio(
        name: "Easy Aerobic", rounds: [30, 40, 45], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["Trails, treadmill walk on an incline or an easy jog. You should be able to talk the whole time (about 115-135 bpm)."], target: 60...70)
    static let swingEMOM = Cardio(
        name: "Swing EMOM", rounds: [8, 10, 12], work: 60, rest: 0, minPerRound: 1, unit: .rounds,
        details: ["Every minute on the minute: 15 KB swings, rest the rest of the minute. 35 or 50 lb bell."], target: 75...90)
    static let bagFinisher = Cardio(
        name: "Bag Finisher", rounds: [4, 5, 6], work: 60, rest: 30, minPerRound: 1.5, unit: .rounds,
        details: ["1 min all-out punching, 30 sec rest. Straight punches and hooks, keep the hands up."], target: 85...95)

    // Boxing
    static let technique = Cardio(
        name: "Technique Rounds", rounds: [5, 6, 6], work: 180, rest: 60, minPerRound: 4, unit: .rounds,
        details: [
            "Shadowbox 1 round first. R1 jab only, moving. R2 jab-cross (1-2). R3 1-2-3 (lead hook). R4 1-2 to the body, 1-2 to the head. R5 freestyle, sharp and light. Hands back to the face after every punch; breathe out on each.",
            "R1 1-2-3-2. R2 slip left, slip right, then 1-2. R3 lead hook to the body, lead hook to the head. R4 3-2-3. R5 1-2, roll under, 2-3-2. R6 freestyle with feints and angles.",
            "Fight pace. Every minute, 20 sec of nonstop 4-6 punch combos, then move and pick shots. Last 20 sec of each round: straight punches as fast as you can. Finish the round strong.",
        ], target: 70...85)
    static let longTechnique = Cardio(
        name: "Bag Rounds", rounds: [6, 8, 8], work: 180, rest: 60, minPerRound: 4, unit: .rounds,
        details: [
            "Shadowbox 2 rounds, then bag. Odd rounds: technique (1-2, 1-2-3, 1-1-2). Even rounds: move and counter. Stay on the balls of your feet.",
            "Odd rounds: power combos (2-3-2, 3-3-2, uppercut-hook). Even rounds: volume, keep punching the whole 3 min.",
            "Fight simulation: every round 3 min of real pace. Defense after every combo (slip, roll or step out).",
        ], target: 70...85)
    static let powerRounds = Cardio(
        name: "Power Rounds", rounds: [10, 12, 16], work: 30, rest: 30, minPerRound: 1, unit: .rounds,
        details: ["30 sec: the hardest shots you can throw with good form (crosses, hooks, uppercuts), turning the hips into each. 30 sec: bounce and shadowbox easy."], target: 85...95)
    static let roadwork = Cardio(
        name: "Roadwork", rounds: [20, 25, 30], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["Easy run or brisk incline walk at a pace you can talk at. Boxers' base."], target: 60...70)

    // MARK: Engine Strength

    static let engineStrength = Spec(
        doses: [
            .power: [Dose(5, 3, 3, 120), Dose(5, 2, 2, 120), Dose(5, 2, 2, 120)],
            .main: [Dose(4, 5, 5, 150), Dose(4, 3, 5, 180), Dose(4, 3, 3, 180)],
            .strength: [Dose(3, 6, 8, 120), Dose(3, 5, 6, 120), Dose(3, 5, 5, 120)],
            .accessory: [Dose(3, 8, 12, 60), Dose(3, 10, 12, 60), Dose(3, 8, 10, 60)],
        ],
        days: [
            3: [
                Day("Squat + 4×4", lower: true, lifts: [m("squat"), s("s1", "bench")],
                    pairs: [pair("bbrow", "reversecrunch")], engine: norwegian),
                Day("Power + Snatch", lifts: [p("power", "hangclean"), m("ohp", "ohp", "pushpress"), s("s1", "rdl")],
                    pairs: [pair("pullup", "splitsq")], engine: snatch),
                Day("Deadlift + Circuit", lower: true, lifts: [m("deadlift"), s("s1", "dbincline")],
                    pairs: [pair("trxfacepull", "sideplank")], engine: circuit),
            ],
            4: [
                Day("Squat + 4×4", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "trxbodysaw")], engine: norwegian),
                Day("Press + Bag", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "pullup"), pair("curl", "ohtri")], engine: bagIntervals),
                Day("Power + Snatch", lower: true, lifts: [p("power", "hangclean", "hangclean", "powerclean"), m("deadlift")],
                    pairs: [pair("stepup", "trxfallout")], engine: snatch),
                Day("Upper + Circuit", lifts: [m("ohp", "ohp", "pushpress"), s("s1", "dbincline")],
                    pairs: [pair("lmmeadows", "trxfacepull")], engine: circuit, finisher: ropeFinisher),
            ],
            5: [
                Day("Squat + 4×4", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "trxbodysaw")], engine: norwegian),
                Day("Press + Bag", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "pullup"), pair("curl", "ohtri")], engine: bagIntervals),
                Day("Power + Snatch", lower: true, lifts: [p("power", "hangclean", "hangclean", "powerclean"), m("deadlift")],
                    pairs: [pair("stepup", "trxfallout")], engine: snatch),
                Day("Upper + Circuit", lifts: [m("ohp", "ohp", "pushpress"), s("s1", "dbincline")],
                    pairs: [pair("lmmeadows", "trxfacepull")], engine: circuit, finisher: ropeFinisher),
                Day("Aerobic Base + Core", lifts: [],
                    pairs: [pair("trxoblique", "hipdip"), pair("kbwindmill", "suitcase")], engine: easy),
            ],
        ])

    // MARK: Define 45

    static let define45 = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 120), Dose(4, 3, 3, 120), Dose(4, 2, 3, 120)],
            .main: [Dose(4, 6, 8, 150), Dose(4, 5, 6, 150), Dose(3, 4, 6, 180)],
            .strength: [Dose(3, 8, 10, 90), Dose(3, 8, 10, 90), Dose(3, 6, 8, 90)],
            .accessory: [Dose(3, 10, 15, 60), Dose(4, 10, 12, 60), Dose(3, 12, 15, 45)],
        ],
        days: [
            3: [
                Day("Full Body A", lower: true, lifts: [m("squat"), s("s1", "bench")],
                    pairs: [pair("bbrow", "lateral"), pair("curl", "ohtri")], finisher: hills),
                Day("Full Body B", lower: true, lifts: [m("deadlift"), s("s1", "ohp")],
                    pairs: [pair("pullup", "trxchestfly"), pair("reardelt", "trxfallout")], finisher: ropeFinisher),
                Day("Full Body C", lifts: [m("incline"), s("s1", "bulgarian")],
                    pairs: [pair("dbrow", "arnold"), pair("hammer", "skull"), pair("vup", "woodchop")], finisher: swingEMOM),
            ],
            4: [
                Day("Upper A", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbincline", "trxfacepull"), pair("curl", "ohtri"), pair("trxchestfly", "legraise")], finisher: bagFinisher),
                Day("Lower A", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("splitsq", "trxhamcurl"), pair("trxbodysaw", "hipdip")], finisher: hills),
                Day("Upper B", lifts: [m("ohp"), s("s1", "pendlay")],
                    pairs: [pair("lmpress", "pullup"), pair("hammer", "skull"), pair("lateral", "dbpullover")], finisher: ropeFinisher),
                Day("Lower B", lower: true, lifts: [p("power", "hangclean"), m("deadlift"), s("s1", "gobletsq")],
                    pairs: [pair("hipthrust", "russiantwist")], finisher: swingEMOM),
            ],
            5: [
                Day("Upper A", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbincline", "trxfacepull"), pair("curl", "ohtri"), pair("trxchestfly", "legraise")], finisher: bagFinisher),
                Day("Lower A", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("splitsq", "trxhamcurl"), pair("trxbodysaw", "hipdip")], finisher: hills),
                Day("Upper B", lifts: [m("ohp"), s("s1", "pendlay")],
                    pairs: [pair("lmpress", "pullup"), pair("hammer", "skull"), pair("lateral", "dbpullover")], finisher: ropeFinisher),
                Day("Lower B", lower: true, lifts: [p("power", "hangclean"), m("deadlift"), s("s1", "gobletsq")],
                    pairs: [pair("hipthrust", "russiantwist")], finisher: swingEMOM),
                Day("Arms, Delts + Engine", lifts: [],
                    pairs: [pair("inclinecurl", "skull"), pair("lateral", "reardelt"), pair("trxchestfly", "trxhighrow")],
                    engine: norwegian),
            ],
        ])

    // MARK: Strength & Boxing

    static let strengthBoxing = Spec(
        doses: [
            .power: [Dose(5, 3, 3, 120), Dose(5, 2, 3, 120), Dose(5, 2, 2, 120)],
            .main: [Dose(4, 5, 5, 150), Dose(4, 3, 5, 150), Dose(4, 3, 3, 180)],
            .strength: [Dose(3, 6, 8, 90), Dose(3, 6, 8, 90), Dose(3, 5, 6, 90)],
            .accessory: [Dose(3, 10, 12, 60), Dose(3, 10, 12, 60), Dose(3, 8, 10, 45)],
        ],
        days: [
            3: [
                Day("Strength + Technique", lower: true, lifts: [p("power", "powerclean"), m("squat"), s("s1", "bench")],
                    pairs: [pair("trxrow", "sideplank")], engine: technique, engineBlock: .box),
                Day("Press + Power Rounds", lifts: [m("pushpress"), s("s1", "rdl")],
                    pairs: [pair("dbrow", "woodchop")], engine: powerRounds, engineBlock: .box),
                Day("Deadlift + Fight Rounds", lower: true, lifts: [m("deadlift"), s("s1", "floorpress")],
                    pairs: [pair("bulgarian", "russiantwist")], engine: technique, engineBlock: .box),
            ],
            4: [
                Day("Lower Strength + Technique", lower: true, lifts: [p("power", "hangclean"), m("squat"), s("s1", "rdl")],
                    pairs: [pair("splitsq", "sideplank")], engine: technique, engineBlock: .box),
                Day("Upper Strength + Power Rounds", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "pullup"), pair("trxfacepull", "hammer")], engine: powerRounds, engineBlock: .box),
                Day("Power + Fight Rounds", lower: true, lifts: [p("power", "powerclean"), m("deadlift")],
                    pairs: [pair("trxpowerpull", "lmrotation")], engine: technique, engineBlock: .box, finisher: ropeFinisher),
                Day("Upper + Roadwork", lifts: [m("pushpress"), s("s1", "pendlay")],
                    pairs: [pair("lmpress", "lmrow"), pair("trxyfly", "russiantwist")], engine: roadwork),
            ],
            5: [
                Day("Lower Strength + Technique", lower: true, lifts: [p("power", "hangclean"), m("squat"), s("s1", "rdl")],
                    pairs: [pair("splitsq", "sideplank")], engine: technique, engineBlock: .box),
                Day("Upper Strength + Power Rounds", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "pullup"), pair("trxfacepull", "hammer")], engine: powerRounds, engineBlock: .box),
                Day("Power + Fight Rounds", lower: true, lifts: [p("power", "powerclean"), m("deadlift")],
                    pairs: [pair("trxpowerpull", "lmrotation")], engine: technique, engineBlock: .box, finisher: ropeFinisher),
                Day("Upper + Roadwork", lifts: [m("pushpress"), s("s1", "pendlay")],
                    pairs: [pair("lmpress", "lmrow"), pair("trxyfly", "russiantwist")], engine: roadwork),
                Day("Bag Day + Core", lifts: [],
                    pairs: [pair("trxbodysaw", "bicycle"), pair("suitcase", "trxoblique")],
                    engine: longTechnique, engineBlock: .box),
            ],
        ])

    // MARK: Screen Ready (the actor cut)

    static let absBurner = Cardio(
        name: "Abs Burner", rounds: [8, 10, 12], work: 40, rest: 20, minPerRound: 1, unit: .rounds,
        details: ["40 sec on, 20 off, rotating: V-ups, bicycle crunch, plank shoulder taps, reverse crunch. Quality reps, ribs down."], target: 65...80)
    static let inclineWalk = Cardio(
        name: "Incline Walk", rounds: [30, 35, 40], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["Treadmill at 10-12% incline, a brisk walk you could talk through. Burns fat without eating into recovery."], target: 60...70)

    static let screenReady = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 120), Dose(3, 3, 3, 120), Dose(3, 3, 3, 120)],
            .main: [Dose(4, 6, 8, 120), Dose(4, 6, 8, 105), Dose(3, 6, 8, 90)],
            .strength: [Dose(3, 8, 10, 90), Dose(3, 8, 12, 75), Dose(3, 10, 12, 60)],
            .accessory: [Dose(3, 10, 15, 60), Dose(3, 12, 15, 45), Dose(4, 12, 15, 30)],
        ],
        days: [
            3: [
                Day("Chest, Shoulders + Abs", lifts: [m("incline"), s("s1", "dbincline")],
                    pairs: [pair("trxchestfly", "lateral"), pair("bbcurl", "skull"), pair("vup", "trxoblique")],
                    finisher: absBurner),
                Day("Legs + Back", lower: true, lifts: [m("squat"), s("s1", "bbrow")],
                    pairs: [pair("bulgarian", "pullup"), pair("hipthrust", "legraise")], finisher: hills),
                Day("Full Body + Arms", lower: true, lifts: [p("power", "hangclean"), m("deadlift"), s("s1", "ohp")],
                    pairs: [pair("trxrow", "trxchestfly"), pair("hammer", "trxtricep"), pair("trxfallout", "russiantwist")],
                    finisher: bagFinisher),
            ],
            4: [
                Day("Chest, Shoulders + Abs", lifts: [m("incline"), s("s1", "dbincline")],
                    pairs: [pair("trxchestfly", "lateral"), pair("arnold", "reardelt"), pair("vup", "trxoblique")],
                    finisher: absBurner),
                Day("Legs + Back", lower: true, lifts: [m("squat"), s("s1", "bbrow")],
                    pairs: [pair("bulgarian", "pullup"), pair("hipthrust", "legraise")], finisher: hills),
                Day("Arms, Delts + Abs", lifts: [m("ohp"), s("s1", "dbfloor")],
                    pairs: [pair("bbcurl", "skull"), pair("hammer", "trxtricep"), pair("trxfallout", "bicycle")],
                    finisher: absBurner),
                Day("Full Body", lower: true, lifts: [p("power", "hangclean"), m("deadlift"), s("s1", "bench")],
                    pairs: [pair("lmmeadows", "trxchestfly"), pair("lateral", "russiantwist")], finisher: ropeFinisher),
            ],
            5: [
                Day("Chest, Shoulders + Abs", lifts: [m("incline"), s("s1", "dbincline")],
                    pairs: [pair("trxchestfly", "lateral"), pair("arnold", "reardelt"), pair("vup", "trxoblique")],
                    finisher: absBurner),
                Day("Legs + Back", lower: true, lifts: [m("squat"), s("s1", "bbrow")],
                    pairs: [pair("bulgarian", "pullup"), pair("hipthrust", "legraise")], finisher: hills),
                Day("Arms, Delts + Abs", lifts: [m("ohp"), s("s1", "dbfloor")],
                    pairs: [pair("bbcurl", "skull"), pair("hammer", "trxtricep"), pair("trxfallout", "bicycle")],
                    finisher: absBurner),
                Day("Full Body", lower: true, lifts: [p("power", "hangclean"), m("deadlift"), s("s1", "bench")],
                    pairs: [pair("lmmeadows", "trxchestfly"), pair("lateral", "russiantwist")], finisher: ropeFinisher),
                Day("Pump + Incline Walk", lifts: [],
                    pairs: [pair("trxchestfly", "trxhighrow"), pair("inclinecurl", "ohtri"), pair("lateral", "hollowrock")],
                    engine: inclineWalk),
            ],
        ])

    // MARK: Agent Circuits (about 45 minutes: heavy lift, then a circuit)

    static let kbCircuit = Cardio(
        name: "Kettlebell Circuit", rounds: [15, 20, 25], work: 45, rest: 15, minPerRound: 1, unit: .rounds,
        details: ["45 sec work, 15 sec to switch, 5 stations per lap: KB swing, goblet squat, KB clean & press (switch arms each lap), renegade row, TRX atomic push-up."], target: 80...90)
    static let trxCircuit = Cardio(
        name: "TRX & Bodyweight Circuit", rounds: [15, 20, 25], work: 45, rest: 15, minPerRound: 1, unit: .rounds,
        details: ["45 sec work, 15 sec to switch, 5 stations per lap: TRX row, push-up, reverse lunge, TRX pike, burpee."], target: 75...90)
    static let dbComplex = Cardio(
        name: "Dumbbell Complex", rounds: [4, 5, 6], work: 120, rest: 75, minPerRound: 3.25, unit: .rounds,
        details: ["One round = 6 of each without putting the bells down: DB hang clean, front squat, push press, renegade row, reverse lunge each leg. Rest 75 sec between rounds."], target: 80...90)
    static let agentBag = Cardio(
        name: "Bag + Ropes Circuit", rounds: [12, 16, 20], work: 60, rest: 15, minPerRound: 1.25, unit: .rounds,
        details: ["60 sec stations, 15 sec to move, 4 per lap: heavy bag, battle rope waves (bag again without ropes), KB suitcase hold (switch hands halfway), mountain climbers, bag again."], target: 80...90)

    static let agentCircuits = Spec(
        doses: [
            .power: [Dose(4, 5, 5, 90), Dose(5, 5, 5, 90), Dose(5, 3, 3, 90)],
            .main: [Dose(4, 5, 5, 150), Dose(4, 4, 6, 150), Dose(3, 3, 5, 150)],
            .strength: [Dose(3, 6, 8, 90), Dose(3, 6, 8, 90), Dose(3, 6, 8, 75)],
            .accessory: [Dose(2, 8, 12, 45), Dose(3, 10, 12, 45), Dose(3, 10, 15, 30)],
        ],
        days: [
            3: [
                Day("Lower Power", lower: true, lifts: [m("squat")],
                    pairs: [pair("trxpistol", "trxfallout")], engine: kbCircuit),
                Day("Upper Push-Pull", lifts: [m("bench"), s("s1", "pendlay")],
                    pairs: [pair("trxchestfly", "pullup")], engine: trxCircuit),
                Day("Hinge + Press", lower: true, lifts: [m("deadlift"), s("s1", "pushpress")],
                    pairs: [pair("trxpowerpull", "woodchop")], engine: dbComplex),
            ],
            4: [
                Day("Lower Power", lower: true, lifts: [m("squat")],
                    pairs: [pair("trxpistol", "trxfallout")], engine: kbCircuit),
                Day("Upper Push-Pull", lifts: [m("bench"), s("s1", "pendlay")],
                    pairs: [pair("trxchestfly", "pullup")], engine: trxCircuit),
                Day("Hinge + Grip", lower: true, lifts: [m("deadlift"), s("s1", "hipthrust")],
                    pairs: [pair("farmerhold", "copenhagen")], engine: dbComplex),
                Day("Athletic", lifts: [p("power", "dbsnatch"), m("pushpress")],
                    pairs: [pair("lmmeadows", "lmrotation")], engine: agentBag, finisher: ropeFinisher),
            ],
            5: [
                Day("Lower Power", lower: true, lifts: [m("squat")],
                    pairs: [pair("trxpistol", "trxfallout")], engine: kbCircuit),
                Day("Upper Push-Pull", lifts: [m("bench"), s("s1", "pendlay")],
                    pairs: [pair("trxchestfly", "pullup")], engine: trxCircuit),
                Day("Hinge + Grip", lower: true, lifts: [m("deadlift"), s("s1", "hipthrust")],
                    pairs: [pair("farmerhold", "copenhagen")], engine: dbComplex),
                Day("Athletic", lifts: [p("power", "dbsnatch"), m("pushpress")],
                    pairs: [pair("lmmeadows", "lmrotation")], engine: agentBag, finisher: ropeFinisher),
                Day("Recovery Run + Core", lifts: [],
                    pairs: [pair("trxbodysaw", "hipdip"), pair("kbwindmill", "shouldertap")], engine: easy),
            ],
        ])

    // MARK: VO2 Max (cardio first)
    // Hard days are marked `lower` so the app keeps 48 hours between them (Program.nextSlot).

    static let thirtyThirty = Cardio(
        name: "30/30 Intervals", rounds: [16, 20, 24], work: 30, rest: 30, minPerRound: 1, unit: .rounds,
        details: ["Warm up 10 min first. 30 sec fast, 30 sec easy jog or walk. Fast is a pace you could hold for about 6 minutes, a bit quicker than your 4×4 pace. Heart rate climbs for the first few rounds, then stays near 90% of max. Easiest outdoors, on a bike or rower, with battle ropes or on the heavy bag; on the treadmill, step to the side rails for the easy 30. Stop the set when you can't hold the pace."],
        target: 85...95)
    static let zone2 = Cardio(
        name: "Zone 2", rounds: [35, 40, 45], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["Steady and easy: you can talk in full sentences (about 105-125 bpm at a max of 176). Incline walk, easy jog, bike or rower. This is the aerobic base the intervals stand on. If heart rate drifts up, slow down."],
        target: 60...70)
    static let longZone2 = Cardio(
        name: "Long Zone 2", rounds: [45, 60, 70], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["The long easy one. Same rules as Zone 2: full sentences, about 105-125 bpm. Outside if you can: trails, a long walk with hills, an easy ride."],
        target: 60...70)

    static let ropeFinisher = Cardio(
        name: "Battle Ropes 20:40", rounds: [6, 8, 10], work: 20, rest: 40, minPerRound: 1, unit: .rounds,
        details: ["20 sec as hard as you can, 40 sec easy. Rotate: alternating waves, double slams, outside circles. Short and sharp to finish."],
        target: 85...95, needsRopes: true)
    static let ropeIntervals = Cardio(
        name: "Battle Ropes 30:30", rounds: [8, 10, 12], work: 30, rest: 30, minPerRound: 1, unit: .rounds,
        details: ["30 sec hard, 30 sec rest. Rotate each round: alternating waves, double slams, outside circles, jumping jacks with waves. Soft knees, hips back, brace your abs; the waves come from the shoulders and hips, not just the arms."],
        target: 85...95, needsRopes: true)
    /// Without ropes: the same work on the heavy bag.
    static let ropeFallback = Cardio(
        name: "Bag Finisher", rounds: [8, 10, 12], work: 30, rest: 30, minPerRound: 1, unit: .rounds,
        details: ["30 sec all-out punching, 30 sec rest. Straight punches and hooks, keep the hands up."], target: 85...95)

    static let vo2Max = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 120), Dose(3, 3, 3, 120), Dose(3, 3, 3, 120)],
            .main: [Dose(3, 5, 5, 150), Dose(3, 4, 6, 150), Dose(2, 3, 5, 150)],
            .strength: [Dose(3, 6, 8, 90), Dose(2, 6, 8, 90), Dose(2, 5, 6, 90)],
            .accessory: [Dose(2, 10, 12, 45), Dose(2, 10, 12, 45), Dose(2, 8, 10, 45)],
        ],
        days: [
            3: [
                Day("Norwegian 4×4", lower: true, lifts: [], engine: norwegian),
                Day("Strength + Long Zone 2", lifts: [m("squat"), s("s1", "bench"), s("s2", "pullup")],
                    pairs: [pair("deadbug", "sideplank")], engine: longZone2),
                Day("30/30 Intervals", lower: true, lifts: [], engine: thirtyThirty),
            ],
            4: [
                Day("Norwegian 4×4", lower: true, lifts: [], engine: norwegian),
                Day("Lower Strength + Zone 2", lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("lmrow", "sideplank")], engine: zone2),
                Day("30/30 Intervals", lower: true, lifts: [], engine: thirtyThirty),
                Day("Upper Strength + Long Zone 2", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbpress", "deadbug")], engine: longZone2),
            ],
            5: [
                Day("Norwegian 4×4", lower: true, lifts: [], engine: norwegian),
                Day("Lower Strength + Zone 2", lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("lmrow", "sideplank")], engine: zone2),
                Day("30/30 Intervals", lower: true, lifts: [], engine: thirtyThirty),
                Day("Upper Strength + Zone 2", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbpress", "deadbug")], engine: zone2),
                Day("Long Zone 2", lifts: [], pairs: [pair("trxbodysaw", "suitcasehold")], engine: longZone2),
            ],
        ])

    // MARK: Ripped (lean and defined)

    static let dbBurner = Cardio(
        name: "Dumbbell Burner", rounds: [6, 8, 10], work: 40, rest: 20, minPerRound: 1, unit: .rounds,
        details: ["40 sec on, 20 sec off, alternating: DB thrusters, then renegade rows. Light enough to keep moving the whole 40."],
        target: 80...90)

    static let ripped = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 120), Dose(3, 3, 3, 120), Dose(3, 3, 3, 120)],
            .main: [Dose(4, 6, 8, 150), Dose(4, 5, 6, 150), Dose(4, 5, 6, 150)],
            .strength: [Dose(3, 8, 10, 90), Dose(3, 8, 10, 75), Dose(3, 8, 12, 60)],
            .accessory: [Dose(3, 10, 12, 60), Dose(3, 12, 15, 45), Dose(4, 12, 15, 30)],
        ],
        days: [
            3: [
                Day("Full Body A", lower: true, lifts: [m("squat"), s("s1", "bench")],
                    pairs: [pair("dbrow", "lateral"), pair("curl", "ohtri"), pair("legraise", "sideplank")], finisher: hills),
                Day("Full Body B", lower: true, lifts: [m("deadlift"), s("s1", "ohp")],
                    pairs: [pair("pullup", "dbincline"), pair("bulgarian", "reardelt"), pair("trxbodysaw", "lmrotation")],
                    finisher: swingEMOM),
                Day("Full Body C", lifts: [m("incline"), s("s1", "pullup")],
                    pairs: [pair("hipthrust", "arnold"), pair("hammer", "skull"), pair("vup", "trxoblique")], finisher: ropeIntervals),
            ],
            4: [
                Day("Upper A", lifts: [m("bench"), s("s1", "pendlay")],
                    pairs: [pair("dbincline", "lmrow"), pair("lateral", "trxfacepull"), pair("curl", "ohtri")],
                    finisher: absBurner),
                Day("Lower A", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "trxhamcurl"), pair("hipthrust", "legraise")], finisher: ropeIntervals),
                Day("Upper B", lifts: [m("ohp"), s("s1", "pullup")],
                    pairs: [pair("dbfly", "trxhighrow"), pair("arnold", "reardelt"), pair("hammer", "skull")],
                    finisher: absBurner),
                Day("Lower B", lower: true, lifts: [m("deadlift"), s("s1", "fsquat")],
                    pairs: [pair("lmlunge", "hollowrock"), pair("dbpullover", "russiantwist")], finisher: swingEMOM),
            ],
            5: [
                Day("Upper A", lifts: [m("bench"), s("s1", "pendlay")],
                    pairs: [pair("dbincline", "lmrow"), pair("lateral", "trxfacepull"), pair("curl", "ohtri")],
                    finisher: absBurner),
                Day("Lower A", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "trxhamcurl"), pair("hipthrust", "legraise")], finisher: ropeIntervals),
                Day("Upper B", lifts: [m("ohp"), s("s1", "pullup")],
                    pairs: [pair("dbfly", "trxhighrow"), pair("arnold", "reardelt"), pair("hammer", "skull")],
                    finisher: absBurner),
                Day("Lower B", lower: true, lifts: [m("deadlift"), s("s1", "fsquat")],
                    pairs: [pair("lmlunge", "hollowrock"), pair("dbpullover", "russiantwist")], finisher: swingEMOM),
                Day("Arms, Abs + Incline Walk", lifts: [],
                    pairs: [pair("inclinecurl", "trxtricep"), pair("lateral", "reardelt"), pair("vup", "trxoblique")],
                    engine: inclineWalk),
            ],
        ])

    // MARK: Lift specialization (Squat, Bench, Deadlift Builder) and Olympic Lifts
    // Main = the heavy day, strength = the volume day, power = technique (pause / front / deficit).
    // Weeks 4 and 8 back off (the builder's deload rules); week 12 is the peak.

    static let liftFocusDoses: [Role: [Dose]] = [
        .power: [Dose(5, 3, 3, 150), Dose(5, 3, 3, 150), Dose(4, 2, 2, 180)],
        .main: [Dose(5, 5, 5, 180), Dose(5, 3, 3, 210), Dose(5, 1, 2, 240)],
        .strength: [Dose(4, 8, 8, 150), Dose(4, 6, 6, 150), Dose(3, 4, 5, 180)],
        .accessory: [Dose(3, 10, 12, 75), Dose(3, 8, 10, 75), Dose(3, 8, 10, 60)],
    ]

    static let squatFocus = Spec(
        doses: liftFocusDoses,
        days: [
            3: [
                Day("Heavy Squat", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "legraise")]),
                Day("Upper + Front Squat", lifts: [p("power", "fsquat"), m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "pullup")]),
                Day("Volume Squat", lower: true, lifts: [s("s1", "squat"), s("s2", "pendlay")],
                    pairs: [pair("hipthrust", "sideplank")]),
            ],
            4: [
                Day("Heavy Squat", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "legraise")]),
                Day("Upper Strength", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "pullup"), pair("curl", "ohtri")]),
                Day("Volume Squat", lower: true, lifts: [s("s1", "squat")],
                    pairs: [pair("lmsquat", "trxhamcurl"), pair("hollowrock", "lmrotation")]),
                Day("Pause Squat + Press", lower: true, lifts: [p("power", "pausesquat"), m("ohp"), s("s1", "pendlay")],
                    pairs: [pair("trxfacepull", "sideplank")]),
            ],
            5: [
                Day("Heavy Squat", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "legraise")]),
                Day("Upper Strength", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "pullup"), pair("curl", "ohtri")]),
                Day("Volume Squat", lower: true, lifts: [s("s1", "squat")],
                    pairs: [pair("lmsquat", "trxhamcurl"), pair("hollowrock", "lmrotation")]),
                Day("Pause Squat + Press", lower: true, lifts: [p("power", "pausesquat"), m("ohp"), s("s1", "pendlay")],
                    pairs: [pair("trxfacepull", "sideplank")]),
                Day("Front Squat + Zone 2", lifts: [p("power", "fsquat")],
                    pairs: [pair("trxrow", "deadbug")], engine: zone2),
            ],
        ])

    static let benchFocus = Spec(
        doses: liftFocusDoses,
        days: [
            3: [
                Day("Heavy Bench", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "trxfacepull"), pair("ohtri", "curl")]),
                Day("Squat + Pause Bench", lower: true, lifts: [p("power", "pausebench"), m("squat"), s("s1", "rdl")],
                    pairs: [pair("pullup", "legraise")]),
                Day("Volume Bench", lifts: [s("s1", "bench"), s("s2", "cgbench")],
                    pairs: [pair("dbrow", "lateral"), pair("skull", "hammer")]),
            ],
            4: [
                Day("Heavy Bench", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "trxfacepull"), pair("ohtri", "curl")]),
                Day("Lower Strength", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "legraise")]),
                Day("Volume Bench", lifts: [s("s1", "bench"), s("s2", "cgbench")],
                    pairs: [pair("dbrow", "lateral"), pair("skull", "reardelt")]),
                Day("Pause Bench + Pull", lower: true, lifts: [p("power", "pausebench"), m("deadlift"), s("s1", "pullup")],
                    pairs: [pair("lmpress", "trxfacepull")]),
            ],
            5: [
                Day("Heavy Bench", lifts: [m("bench"), s("s1", "bbrow")],
                    pairs: [pair("dbpress", "trxfacepull"), pair("ohtri", "curl")]),
                Day("Lower Strength", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "legraise")]),
                Day("Volume Bench", lifts: [s("s1", "bench"), s("s2", "cgbench")],
                    pairs: [pair("dbrow", "lateral"), pair("skull", "reardelt")]),
                Day("Pause Bench + Pull", lower: true, lifts: [p("power", "pausebench"), m("deadlift"), s("s1", "pullup")],
                    pairs: [pair("lmpress", "trxfacepull")]),
                Day("Press, Shoulders + Arms", lifts: [s("s1", "floorpress"), s("s2", "ohp")],
                    pairs: [pair("ohtri", "curl"), pair("lateral", "reardelt")]),
            ],
        ])

    static let deadliftFocus = Spec(
        doses: liftFocusDoses,
        days: [
            3: [
                Day("Heavy Deadlift", lower: true, lifts: [m("deadlift"), s("s1", "pendlay")],
                    pairs: [pair("hipthrust", "sideplank")]),
                Day("Squat + Upper", lower: true, lifts: [m("squat"), s("s1", "bench")],
                    pairs: [pair("pullup", "dbpress")]),
                Day("Deficit Pulls", lower: true, lifts: [p("power", "deficitdl"), m("ohp")],
                    pairs: [pair("trxhamcurl", "lmrow"), pair("legraise", "suitcasehold")]),
            ],
            4: [
                Day("Heavy Deadlift", lower: true, lifts: [m("deadlift"), s("s1", "pendlay")],
                    pairs: [pair("hipthrust", "sideplank")]),
                Day("Upper Strength", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbrow", "trxfacepull"), pair("curl", "ohtri")]),
                Day("Squat + Hinge", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("hipthrust", "legraise")]),
                Day("Deficit Pulls + Press", lower: true, lifts: [p("power", "deficitdl"), m("ohp")],
                    pairs: [pair("trxhamcurl", "lmrow"), pair("suitcasehold", "hollowrock")]),
            ],
            5: [
                Day("Heavy Deadlift", lower: true, lifts: [m("deadlift"), s("s1", "pendlay")],
                    pairs: [pair("hipthrust", "sideplank")]),
                Day("Upper Strength", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbrow", "trxfacepull"), pair("curl", "ohtri")]),
                Day("Squat + Hinge", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("hipthrust", "legraise")]),
                Day("Deficit Pulls + Press", lower: true, lifts: [p("power", "deficitdl"), m("ohp")],
                    pairs: [pair("trxhamcurl", "lmrow"), pair("suitcasehold", "hollowrock")]),
                Day("Back + Zone 2", lifts: [s("s1", "bbrow")],
                    pairs: [pair("pullup", "reardelt"), pair("kbswingh", "trxbodysaw")], engine: zone2),
            ],
        ])

    static let olympic = Spec(
        doses: [
            .power: [Dose(6, 3, 3, 120), Dose(6, 2, 2, 150), Dose(6, 1, 2, 150)],
            .main: [Dose(4, 5, 5, 150), Dose(4, 3, 3, 180), Dose(4, 2, 3, 180)],
            .strength: [Dose(3, 3, 5, 120), Dose(4, 3, 3, 150), Dose(4, 2, 3, 150)],
            .accessory: [Dose(3, 8, 10, 60), Dose(3, 8, 10, 60), Dose(3, 6, 8, 60)],
        ],
        days: [
            3: [
                Day("Snatch + Squat", lower: true, lifts: [p("power", "hangsnatch", "hangsnatch", "powersnatch"), m("squat"), s("s1", "ohp")],
                    pairs: [pair("trxfacepull", "hollowrock")]),
                Day("Clean + Press", lower: true, lifts: [p("power", "hangclean", "powerclean", "powerclean"), m("pushpress"), s("s1", "cleanpull")],
                    pairs: [pair("pullup", "legraise")]),
                Day("Full Lifts + Front Squat", lower: true, lifts: [p("power", "hangsnatch", "powersnatch", "powersnatch"), m("fsquat"), s("s1", "powerclean")],
                    pairs: [pair("bulgarian", "sideplank")]),
            ],
            4: [
                Day("Snatch + Squat", lower: true, lifts: [p("power", "hangsnatch", "hangsnatch", "powersnatch"), m("squat"), s("s1", "ohp")],
                    pairs: [pair("trxfacepull", "hollowrock")]),
                Day("Clean + Press", lower: true, lifts: [p("power", "hangclean", "powerclean", "powerclean"), m("pushpress"), s("s1", "cleanpull")],
                    pairs: [pair("pullup", "legraise")]),
                Day("Upper Strength", lifts: [m("bench"), s("s1", "pendlay")],
                    pairs: [pair("dbpress", "pullup"), pair("trxfacepull", "legraise")]),
                Day("Full Lifts + Front Squat", lower: true, lifts: [p("power", "hangsnatch", "powersnatch", "powersnatch"), m("fsquat"), s("s1", "powerclean")],
                    pairs: [pair("bulgarian", "sideplank")]),
            ],
            5: [
                Day("Snatch + Squat", lower: true, lifts: [p("power", "hangsnatch", "hangsnatch", "powersnatch"), m("squat"), s("s1", "ohp")],
                    pairs: [pair("trxfacepull", "hollowrock")]),
                Day("Clean + Press", lower: true, lifts: [p("power", "hangclean", "powerclean", "powerclean"), m("pushpress"), s("s1", "cleanpull")],
                    pairs: [pair("pullup", "legraise")]),
                Day("Upper Strength", lifts: [m("bench"), s("s1", "pendlay")],
                    pairs: [pair("dbpress", "pullup"), pair("trxfacepull", "legraise")]),
                Day("Full Lifts + Front Squat", lower: true, lifts: [p("power", "hangsnatch", "powersnatch", "powersnatch"), m("fsquat"), s("s1", "powerclean")],
                    pairs: [pair("bulgarian", "sideplank")]),
                Day("Pulls + Zone 2", lifts: [s("s1", "cleanpull"), s("s2", "rdl")],
                    pairs: [pair("trxbodysaw", "suitcasehold")], engine: zone2),
            ],
        ])

    // MARK: HYROX Prep

    static let runRepeats = Cardio(
        name: "Run Repeats", rounds: [4, 5, 6], work: 300, rest: 120, minPerRound: 7, unit: .rounds,
        details: ["5 min at goal race pace on the treadmill (about 1 km), 2 min walking. Same pace every repeat; when the last one feels steady, add 0.2 mph next time."],
        target: 80...90)
    static let stationCircuit = Cardio(
        name: "HYROX Stations", rounds: [3, 4, 5], work: 390, rest: 90, minPerRound: 8, unit: .rounds,
        details: ["One round, no stopping: 2 min battle rope waves (the ski erg), 20 DB thrusters (wall balls), 10 burpees (burpee broad jumps), 20 KB reverse lunges (sandbag lunges), 60 sec farmer hold (the carry). Rest 90 sec between rounds."],
        target: 80...90)
    static let compromisedRun = Cardio(
        name: "Compromised Running", rounds: [4, 6, 8], work: 240, rest: 60, minPerRound: 5, unit: .rounds,
        details: ["2 min of a station (rotate: KB swings, thrusters, lunges, burpees), straight into 2 min on the treadmill at race pace, then 1 min easy. Running on tired legs is the HYROX skill."],
        target: 85...92)

    static let hyroxPrep = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 90), Dose(3, 3, 3, 90), Dose(3, 3, 3, 90)],
            .main: [Dose(4, 5, 5, 150), Dose(4, 4, 5, 150), Dose(3, 3, 5, 150)],
            .strength: [Dose(3, 6, 8, 90), Dose(3, 6, 8, 90), Dose(3, 8, 10, 75)],
            .accessory: [Dose(3, 10, 12, 45), Dose(3, 10, 15, 45), Dose(3, 12, 15, 30)],
        ],
        days: [
            3: [
                Day("Run Repeats + Legs", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("lmrow", "sideplank")], engine: runRepeats),
                Day("Upper Strength + Stations", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbpress", "farmerhold")], engine: stationCircuit),
                Day("Compromised Running", lower: true, lifts: [],
                    pairs: [pair("lmlunge", "deadbug")], engine: compromisedRun),
            ],
            4: [
                Day("Run Repeats + Legs", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("lmrow", "sideplank")], engine: runRepeats),
                Day("Upper Strength + Stations", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbpress", "farmerhold")], engine: stationCircuit),
                Day("Compromised Running", lower: true, lifts: [],
                    pairs: [pair("lmlunge", "deadbug")], engine: compromisedRun),
                Day("Pull + Zone 2", lifts: [s("s1", "lmpress"), s("s2", "dbpullover")],
                    pairs: [pair("trxrow", "suitcasehold")], engine: zone2),
            ],
            5: [
                Day("Run Repeats + Legs", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("lmrow", "sideplank")], engine: runRepeats),
                Day("Upper Strength + Stations", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbpress", "farmerhold")], engine: stationCircuit),
                Day("Compromised Running", lower: true, lifts: [],
                    pairs: [pair("lmlunge", "deadbug")], engine: compromisedRun),
                Day("Pull + Zone 2", lifts: [s("s1", "lmpress"), s("s2", "dbpullover")],
                    pairs: [pair("trxrow", "suitcasehold")], engine: zone2),
                Day("Long Zone 2", lifts: [], pairs: [pair("trxbodysaw", "copenhagen")], engine: longZone2),
            ],
        ])

    // MARK: Kettlebell Strong

    static let kettlebellStrong = Spec(
        doses: [
            .power: [Dose(5, 5, 5, 60), Dose(5, 5, 5, 60), Dose(6, 5, 5, 45)],
            .main: [Dose(4, 5, 5, 120), Dose(4, 5, 6, 120), Dose(4, 6, 8, 90)],
            .strength: [Dose(4, 5, 8, 90), Dose(4, 6, 8, 90), Dose(4, 8, 10, 75)],
            .accessory: [Dose(3, 8, 10, 60), Dose(3, 10, 12, 45), Dose(3, 12, 15, 30)],
        ],
        days: [
            3: [
                Day("Clean + Press", lower: true, lifts: [p("p1", "kbclean"), s("s1", "kbcp"), s("s2", "gobletsq")],
                    pairs: [pair("gorilla", "getup")], finisher: swingEMOM),
                Day("Snatch + Pull", lifts: [p("p1", "kbsnatch"), s("s1", "pullup"), s("s2", "kbbottoms")],
                    pairs: [pair("revlunge", "russiantwist")], engine: kbCircuit),
                Day("Swing + Hinge", lower: true, lifts: [s("s1", "kbswingh"), s("s2", "slrdl")],
                    pairs: [pair("pullup", "kbwindmill"), pair("gobletsq", "suitcasehold")], finisher: snatch),
            ],
            4: [
                Day("Clean + Press", lower: true, lifts: [p("p1", "kbclean"), s("s1", "kbcp"), s("s2", "gobletsq")],
                    pairs: [pair("gorilla", "getup")], finisher: swingEMOM),
                Day("Snatch + Pull", lifts: [p("p1", "kbsnatch"), s("s1", "pullup"), s("s2", "kbbottoms")],
                    pairs: [pair("revlunge", "russiantwist")], engine: kbCircuit),
                Day("Swing + Hinge", lower: true, lifts: [s("s1", "kbswingh"), s("s2", "slrdl")],
                    pairs: [pair("pullup", "kbwindmill"), pair("gobletsq", "suitcasehold")]),
                Day("Snatch Intervals + Core", lifts: [s("s1", "kbcp")],
                    pairs: [pair("gorilla", "getup"), pair("trxrow", "plank")], engine: snatch),
            ],
            5: [
                Day("Clean + Press", lower: true, lifts: [p("p1", "kbclean"), s("s1", "kbcp"), s("s2", "gobletsq")],
                    pairs: [pair("gorilla", "getup")], finisher: swingEMOM),
                Day("Snatch + Pull", lifts: [p("p1", "kbsnatch"), s("s1", "pullup"), s("s2", "kbbottoms")],
                    pairs: [pair("revlunge", "russiantwist")], engine: kbCircuit),
                Day("Swing + Hinge", lower: true, lifts: [s("s1", "kbswingh"), s("s2", "slrdl")],
                    pairs: [pair("pullup", "kbwindmill"), pair("gobletsq", "suitcasehold")]),
                Day("Snatch Intervals + Core", lifts: [s("s1", "kbcp")],
                    pairs: [pair("gorilla", "getup"), pair("trxrow", "plank")], engine: snatch),
                Day("Zone 2 + Mobility", lifts: [], pairs: [pair("kbwindmill", "copenhagen")], engine: zone2),
            ],
        ])

    // MARK: Pure Size

    static let pureSize = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 120), Dose(3, 3, 3, 120), Dose(3, 3, 3, 120)],
            .main: [Dose(4, 6, 8, 150), Dose(4, 5, 8, 150), Dose(3, 8, 10, 120)],
            .strength: [Dose(3, 8, 10, 90), Dose(4, 8, 10, 90), Dose(3, 10, 12, 60)],
            .accessory: [Dose(3, 10, 12, 75), Dose(4, 10, 12, 60), Dose(3, 12, 15, 45)],
        ],
        days: [
            3: [
                Day("Full Body A", lower: true, lifts: [m("squat"), s("s1", "bench")],
                    pairs: [pair("lmrow", "lateral"), pair("curl", "ohtri")]),
                Day("Full Body B", lifts: [m("ohp"), s("s1", "pullup")],
                    pairs: [pair("dbincline", "dbrow"), pair("hammer", "skull")]),
                Day("Full Body C", lower: true, lifts: [m("deadlift"), s("s1", "incline")],
                    pairs: [pair("bulgarian", "trxfacepull"), pair("hipthrust", "reardelt")]),
            ],
            4: [
                Day("Upper A", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbincline", "lmrow"), pair("lateral", "reardelt"), pair("curl", "ohtri")]),
                Day("Lower A", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "legraise"), pair("hipthrust", "hollowrock")]),
                Day("Upper B", lifts: [m("ohp"), s("s1", "pendlay")],
                    pairs: [pair("dbfly", "dbpullover"), pair("arnold", "trxfacepull"), pair("hammer", "skull")]),
                Day("Lower B", lower: true, lifts: [m("deadlift"), s("s1", "fsquat")],
                    pairs: [pair("lmlunge", "trxhamcurl"), pair("goodmorning", "vup")]),
            ],
            5: [
                Day("Upper A", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbincline", "lmrow"), pair("lateral", "reardelt"), pair("curl", "ohtri")]),
                Day("Lower A", lower: true, lifts: [m("squat"), s("s1", "rdl")],
                    pairs: [pair("bulgarian", "legraise"), pair("hipthrust", "hollowrock")]),
                Day("Upper B", lifts: [m("ohp"), s("s1", "pendlay")],
                    pairs: [pair("dbfly", "dbpullover"), pair("arnold", "trxfacepull"), pair("hammer", "skull")]),
                Day("Lower B", lower: true, lifts: [m("deadlift"), s("s1", "fsquat")],
                    pairs: [pair("lmlunge", "trxhamcurl"), pair("goodmorning", "vup")]),
                Day("Arms + Delts", lifts: [s("s1", "incline")],
                    pairs: [pair("lateral", "reardelt"), pair("curl", "skull"), pair("hammer", "ohtri")], finisher: absBurner),
            ],
        ])

    // MARK: 30-Minute Strong

    static let zone2Short = Cardio(
        name: "Zone 2 · 30", rounds: [25, 30, 30], work: nil, rest: nil, minPerRound: 1, unit: .min,
        details: ["Easy and steady: you can talk in full sentences. Incline walk, bike or easy jog."],
        target: 60...70)

    static let busyThirty = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 60), Dose(3, 3, 3, 60), Dose(3, 3, 3, 60)],
            .main: [Dose(3, 5, 5, 120), Dose(3, 3, 5, 120), Dose(3, 3, 3, 120)],
            .strength: [Dose(3, 6, 8, 75), Dose(3, 6, 8, 60), Dose(3, 5, 6, 60)],
            .accessory: [Dose(3, 8, 12, 45), Dose(3, 10, 12, 40), Dose(3, 10, 12, 30)],
        ],
        days: [
            3: [
                Day("Squat Day", lower: true, lifts: [m("squat")], pairs: [pair("pullup", "pushup")], finisher: swingEMOM),
                Day("Bench Day", lifts: [m("bench")], pairs: [pair("lmrow", "gobletsq")], finisher: dbBurner),
                Day("Deadlift Day", lower: true, lifts: [m("deadlift")], pairs: [pair("dbpress", "trxrow")], finisher: ropeFinisher),
            ],
            4: [
                Day("Squat Day", lower: true, lifts: [m("squat")], pairs: [pair("pullup", "pushup")], finisher: swingEMOM),
                Day("Bench Day", lifts: [m("bench")], pairs: [pair("lmrow", "gobletsq")], finisher: dbBurner),
                Day("Deadlift Day", lower: true, lifts: [m("deadlift")], pairs: [pair("dbpress", "trxrow")], finisher: ropeFinisher),
                Day("Press Day", lifts: [m("ohp")], pairs: [pair("dbpullover", "revlunge")], finisher: absBurner),
            ],
            5: [
                Day("Squat Day", lower: true, lifts: [m("squat")], pairs: [pair("pullup", "pushup")], finisher: swingEMOM),
                Day("Bench Day", lifts: [m("bench")], pairs: [pair("lmrow", "gobletsq")], finisher: dbBurner),
                Day("Deadlift Day", lower: true, lifts: [m("deadlift")], pairs: [pair("dbpress", "trxrow")], finisher: ropeFinisher),
                Day("Press Day", lifts: [m("ohp")], pairs: [pair("dbpullover", "revlunge")], finisher: absBurner),
                Day("Zone 2", lifts: [], engine: zone2Short),
            ],
        ])

    // MARK: Built to Last

    static let builtToLast = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 90), Dose(4, 3, 3, 90), Dose(4, 3, 3, 90)],
            .main: [Dose(3, 6, 8, 150), Dose(4, 5, 5, 150), Dose(4, 3, 5, 150)],
            .strength: [Dose(3, 8, 10, 90), Dose(3, 6, 8, 90), Dose(3, 6, 8, 90)],
            .accessory: [Dose(2, 8, 12, 60), Dose(3, 8, 12, 60), Dose(3, 8, 12, 60)],
        ],
        days: [
            3: [
                Day("Legs + Zone 2", lower: true, lifts: [p("p1", "squatjump"), m("squat"), s("s1", "pullup")],
                    pairs: [pair("farmerhold", "copenhagen")], engine: zone2),
                Day("Press + 4×4", lifts: [m("bench"), s("s1", "lmrow")],
                    pairs: [pair("getup", "sideplank")], engine: norwegian),
                Day("Hinge + Balance", lower: true, lifts: [m("deadlift"), s("s1", "stepup")],
                    pairs: [pair("suitcasehold", "birddog"), pair("dbpullover", "deadbug")], engine: zone2),
            ],
            4: [
                Day("Legs + Zone 2", lower: true, lifts: [p("p1", "squatjump"), m("squat"), s("s1", "pullup")],
                    pairs: [pair("farmerhold", "copenhagen")], engine: zone2),
                Day("Press + 4×4", lifts: [m("bench"), s("s1", "lmrow")],
                    pairs: [pair("getup", "sideplank")], engine: norwegian),
                Day("Hinge + Balance", lower: true, lifts: [m("deadlift"), s("s1", "stepup")],
                    pairs: [pair("suitcasehold", "birddog")]),
                Day("Upper + Long Zone 2", lifts: [s("s1", "dbpress"), s("s2", "dbpullover")],
                    pairs: [pair("kbwindmill", "farmerhold")], engine: longZone2),
            ],
            5: [
                Day("Legs + Zone 2", lower: true, lifts: [p("p1", "squatjump"), m("squat"), s("s1", "pullup")],
                    pairs: [pair("farmerhold", "copenhagen")], engine: zone2),
                Day("Press + 4×4", lifts: [m("bench"), s("s1", "lmrow")],
                    pairs: [pair("getup", "sideplank")], engine: norwegian),
                Day("Hinge + Balance", lower: true, lifts: [m("deadlift"), s("s1", "stepup")],
                    pairs: [pair("suitcasehold", "birddog")]),
                Day("Upper + Zone 2", lifts: [s("s1", "dbpress"), s("s2", "dbpullover")],
                    pairs: [pair("kbwindmill", "farmerhold")], engine: zone2),
                Day("Long Zone 2", lifts: [], pairs: [pair("trxbodysaw", "copenhagen")], engine: longZone2),
            ],
        ])

    // MARK: Powerbuilding

    static let powerbuilding = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 120), Dose(3, 2, 2, 120), Dose(3, 2, 2, 120)],
            .main: [Dose(4, 5, 5, 180), Dose(4, 3, 3, 180), Dose(5, 1, 2, 210)],
            .strength: [Dose(3, 6, 8, 120), Dose(3, 5, 6, 120), Dose(3, 4, 6, 120)],
            .accessory: [Dose(3, 8, 12, 75), Dose(3, 10, 12, 60), Dose(3, 10, 15, 60)],
        ],
        days: [
            3: [
                Day("Squat + Upper Size", lower: true, lifts: [m("squat"), s("s1", "pausebench")],
                    pairs: [pair("pendlay", "lateral"), pair("hipthrust", "hollowrock")]),
                Day("Bench + Back", lifts: [m("bench"), s("s1", "pullup")],
                    pairs: [pair("dbincline", "dbrow"), pair("curl", "ohtri")]),
                Day("Deadlift + Shoulders", lower: true, lifts: [m("deadlift"), s("s1", "ohp")],
                    pairs: [pair("bulgarian", "dbpullover"), pair("reardelt", "skull")]),
            ],
            4: [
                Day("Squat Day", lower: true, lifts: [m("squat"), s("s1", "pausesquat")],
                    pairs: [pair("bulgarian", "legraise"), pair("hipthrust", "sideplank")]),
                Day("Bench Day", lifts: [m("bench"), s("s1", "cgbench")],
                    pairs: [pair("dbincline", "pullup"), pair("lateral", "ohtri")]),
                Day("Deadlift Day", lower: true, lifts: [m("deadlift"), s("s1", "rdl")],
                    pairs: [pair("lmlunge", "deadbug"), pair("pendlay", "russiantwist")]),
                Day("Press + Arms", lifts: [m("ohp"), s("s1", "incline")],
                    pairs: [pair("dbrow", "dbpullover"), pair("curl", "skull"), pair("hammer", "reardelt")]),
            ],
            5: [
                Day("Squat Day", lower: true, lifts: [m("squat"), s("s1", "pausesquat")],
                    pairs: [pair("bulgarian", "legraise"), pair("hipthrust", "sideplank")]),
                Day("Bench Day", lifts: [m("bench"), s("s1", "cgbench")],
                    pairs: [pair("dbincline", "pullup"), pair("lateral", "ohtri")]),
                Day("Deadlift Day", lower: true, lifts: [m("deadlift"), s("s1", "rdl")],
                    pairs: [pair("lmlunge", "deadbug"), pair("pendlay", "russiantwist")]),
                Day("Press + Arms", lifts: [m("ohp"), s("s1", "incline")],
                    pairs: [pair("dbrow", "dbpullover"), pair("curl", "skull"), pair("hammer", "reardelt")]),
                Day("Pump Day", lifts: [s("s1", "dbincline"), s("s2", "chinup")],
                    pairs: [pair("lateral", "reardelt"), pair("inclinecurl", "kickback"), pair("dbfly", "csrow")], finisher: absBurner),
            ],
        ])

    // MARK: Athletic Power

    static let sprints = Cardio(
        name: "Sprint Repeats", rounds: [6, 8, 8], work: 10, rest: 80, minPerRound: 1.5, unit: .rounds,
        details: ["10 sec all-out, then walk it back (80 sec). Treadmill at 8-10% incline from a running start, a hill, or the bike. Full rest: each one as fast as the first. Stop if you slow down a lot."],
        target: 85...95)

    static let athleticPower = Spec(
        doses: [
            .power: [Dose(4, 3, 3, 90), Dose(5, 3, 3, 90), Dose(5, 2, 2, 120)],
            .main: [Dose(4, 5, 5, 150), Dose(4, 3, 3, 180), Dose(4, 2, 3, 180)],
            .strength: [Dose(3, 6, 6, 90), Dose(3, 5, 5, 90), Dose(3, 4, 5, 90)],
            .accessory: [Dose(3, 8, 10, 60), Dose(3, 8, 10, 60), Dose(2, 8, 10, 60)],
        ],
        days: [
            3: [
                Day("Jump + Squat", lower: true, lifts: [p("p1", "squatjump"), p("p2", "hangclean", "powerclean", "powerclean"), m("squat")],
                    pairs: [pair("pullup", "copenhagen")], finisher: sprints),
                Day("Throw + Press", lifts: [p("p1", "lmrotation"), m("pushpress"), s("s1", "pendlay")],
                    pairs: [pair("trxpowerpull", "trxsprinter")], finisher: ropeFinisher),
                Day("Bound + Hinge", lower: true, lifts: [p("p1", "splitjump"), p("p2", "kbsnatch"), m("deadlift")],
                    pairs: [pair("lmrow", "sideplank"), pair("stepup", "pogohop")], finisher: sprints),
            ],
            4: [
                Day("Jump + Squat", lower: true, lifts: [p("p1", "squatjump"), p("p2", "hangclean", "powerclean", "powerclean"), m("squat")],
                    pairs: [pair("pullup", "copenhagen")], finisher: sprints),
                Day("Throw + Press", lifts: [p("p1", "lmrotation"), m("pushpress"), s("s1", "pendlay")],
                    pairs: [pair("trxpowerpull", "trxsprinter")], finisher: ropeFinisher),
                Day("Bound + Hinge", lower: true, lifts: [p("p1", "splitjump"), p("p2", "kbsnatch"), m("deadlift")],
                    pairs: [pair("lmrow", "sideplank"), pair("stepup", "pogohop")]),
                Day("Speed Bench + Agility", lifts: [p("p1", "dbsnatch"), m("bench"), s("s1", "chinup")],
                    pairs: [pair("lmthruster", "russiantwist")], finisher: sprints),
            ],
            5: [
                Day("Jump + Squat", lower: true, lifts: [p("p1", "squatjump"), p("p2", "hangclean", "powerclean", "powerclean"), m("squat")],
                    pairs: [pair("pullup", "copenhagen")], finisher: sprints),
                Day("Throw + Press", lifts: [p("p1", "lmrotation"), m("pushpress"), s("s1", "pendlay")],
                    pairs: [pair("trxpowerpull", "trxsprinter")], finisher: ropeFinisher),
                Day("Bound + Hinge", lower: true, lifts: [p("p1", "splitjump"), p("p2", "kbsnatch"), m("deadlift")],
                    pairs: [pair("lmrow", "sideplank"), pair("stepup", "pogohop")]),
                Day("Speed Bench + Agility", lifts: [p("p1", "dbsnatch"), m("bench"), s("s1", "chinup")],
                    pairs: [pair("lmthruster", "russiantwist")], finisher: sprints),
                Day("Zone 2 + Mobility", lifts: [], pairs: [pair("kbwindmill", "birddog")], engine: zone2),
            ],
        ])

    // MARK: Anywhere Strong (bodyweight + TRX)

    static let anywhereStrong = Spec(
        doses: [
            .power: [Dose(3, 5, 5, 60), Dose(4, 5, 5, 60), Dose(4, 6, 6, 60)],
            .main: [Dose(4, 6, 10, 90), Dose(4, 5, 8, 90), Dose(5, 5, 8, 90)],
            .strength: [Dose(3, 8, 12, 75), Dose(4, 8, 12, 60), Dose(4, 10, 15, 60)],
            .accessory: [Dose(3, 10, 15, 45), Dose(3, 12, 15, 45), Dose(3, 15, 20, 30)],
        ],
        days: [
            3: [
                Day("Push + Legs", lower: true, lifts: [p("p1", "squatjump"), s("s1", "deficitpu"), s("s2", "trxpistol")],
                    pairs: [pair("trxrow", "trxlunge"), pair("trxtricep", "trxbodysaw")], engine: trxCircuit),
                Day("Pull + Core", lifts: [s("s1", "pullup"), s("s2", "trxpress")],
                    pairs: [pair("chinup", "trxpike"), pair("trxcurl", "hollowrock")], finisher: sprints),
                Day("Full Body", lower: true, lifts: [p("p1", "splitjump"), s("s1", "trxhamcurl"), s("s2", "trxatomic")],
                    pairs: [pair("trxsarow", "trxsquatrow"), pair("trxyfly", "copenhagen")], engine: trxCircuit),
            ],
            4: [
                Day("Push", lifts: [s("s1", "deficitpu"), s("s2", "trxpress")],
                    pairs: [pair("trxchestfly", "trxtricep"), pair("cgpushup", "trxfallout")], finisher: ropeFinisher),
                Day("Legs", lower: true, lifts: [p("p1", "squatjump"), s("s1", "trxpistol"), s("s2", "trxhamcurl")],
                    pairs: [pair("trxlunge", "copenhagen"), pair("trxhippress", "sideplank")], finisher: sprints),
                Day("Pull", lifts: [s("s1", "pullup"), s("s2", "trxrow")],
                    pairs: [pair("chinup", "trxyfly"), pair("trxcurl", "trxfacepull")], finisher: absBurner),
                Day("Circuit", lower: true, lifts: [p("p1", "splitjump")],
                    pairs: [pair("trxsquatrow", "trxatomic")], engine: trxCircuit),
            ],
            5: [
                Day("Push", lifts: [s("s1", "deficitpu"), s("s2", "trxpress")],
                    pairs: [pair("trxchestfly", "trxtricep"), pair("cgpushup", "trxfallout")], finisher: ropeFinisher),
                Day("Legs", lower: true, lifts: [p("p1", "squatjump"), s("s1", "trxpistol"), s("s2", "trxhamcurl")],
                    pairs: [pair("trxlunge", "copenhagen"), pair("trxhippress", "sideplank")], finisher: sprints),
                Day("Pull", lifts: [s("s1", "pullup"), s("s2", "trxrow")],
                    pairs: [pair("chinup", "trxyfly"), pair("trxcurl", "trxfacepull")], finisher: absBurner),
                Day("Circuit", lower: true, lifts: [p("p1", "splitjump")],
                    pairs: [pair("trxsquatrow", "trxatomic")], engine: trxCircuit),
                Day("Zone 2", lifts: [], pairs: [pair("trxsarow", "birddog")], engine: zone2),
            ],
        ])

    // MARK: Tactical Ready

    static let tempoRun = Cardio(
        name: "Tempo Run", rounds: [3, 4, 5], work: 300, rest: 90, minPerRound: 6.5, unit: .rounds,
        details: ["5 min at a comfortably hard pace (you could say a short sentence), 90 sec walk. This is the pace of a 2-mile test. Add 0.2 mph when the last round feels steady."],
        target: 82...90)

    static let tactical = Spec(
        doses: [
            .power: [Dose(3, 3, 3, 90), Dose(3, 3, 3, 90), Dose(3, 3, 3, 90)],
            .main: [Dose(4, 5, 5, 150), Dose(4, 3, 5, 150), Dose(3, 3, 3, 150)],
            .strength: [Dose(3, 8, 10, 90), Dose(4, 8, 12, 75), Dose(4, 10, 15, 60)],
            .accessory: [Dose(3, 10, 15, 45), Dose(3, 12, 15, 45), Dose(3, 15, 20, 30)],
        ],
        days: [
            3: [
                Day("Deadlift + Tempo Run", lower: true, lifts: [m("deadlift"), s("s1", "pullup")],
                    pairs: [pair("pushup", "plank")], engine: tempoRun),
                Day("Press + Muscular Endurance", lifts: [m("pushpress"), s("s1", "dbrow")],
                    pairs: [pair("deficitpu", "chinup"), pair("revlunge", "sideplank")], finisher: swingEMOM),
                Day("Squat + Intervals", lower: true, lifts: [p("p1", "squatjump"), m("fsquat")],
                    pairs: [pair("trxrow", "burpee")], engine: hills),
            ],
            4: [
                Day("Deadlift + Tempo Run", lower: true, lifts: [m("deadlift"), s("s1", "pullup")],
                    pairs: [pair("pushup", "plank")], engine: tempoRun),
                Day("Press + Muscular Endurance", lifts: [m("pushpress"), s("s1", "dbrow")],
                    pairs: [pair("deficitpu", "chinup"), pair("revlunge", "sideplank")], finisher: swingEMOM),
                Day("Squat + Intervals", lower: true, lifts: [p("p1", "squatjump"), m("fsquat")],
                    pairs: [pair("trxrow", "burpee")], engine: hills),
                Day("Long Run + Core", lifts: [s("s1", "lmpress")],
                    pairs: [pair("pullup", "hollowrock")], engine: longZone2),
            ],
            5: [
                Day("Deadlift + Tempo Run", lower: true, lifts: [m("deadlift"), s("s1", "pullup")],
                    pairs: [pair("pushup", "plank")], engine: tempoRun),
                Day("Press + Muscular Endurance", lifts: [m("pushpress"), s("s1", "dbrow")],
                    pairs: [pair("deficitpu", "chinup"), pair("revlunge", "sideplank")], finisher: swingEMOM),
                Day("Squat + Intervals", lower: true, lifts: [p("p1", "squatjump"), m("fsquat")],
                    pairs: [pair("trxrow", "burpee")], engine: hills),
                Day("Long Run + Core", lifts: [s("s1", "lmpress")],
                    pairs: [pair("pullup", "hollowrock")], engine: longZone2),
                Day("Circuit", lifts: [], pairs: [pair("pushup", "chinup")], engine: circuit),
            ],
        ])

    // MARK: Joint-Friendly Strength

    static let easyIntervals = Cardio(
        name: "Low-Impact Intervals", rounds: [6, 8, 10], work: 60, rest: 60, minPerRound: 2, unit: .rounds,
        details: ["1 min hard, 1 min easy on a bike, rower, incline walk or the heavy bag. No jumping, no running needed. Hard means only a few words."],
        target: 80...88)

    static let jointFriendly = Spec(
        doses: [
            .power: [Dose(3, 5, 5, 75), Dose(3, 5, 5, 75), Dose(3, 5, 5, 75)],
            .main: [Dose(3, 8, 10, 120), Dose(4, 6, 8, 120), Dose(4, 5, 6, 120)],
            .strength: [Dose(3, 8, 12, 90), Dose(3, 8, 10, 90), Dose(3, 6, 8, 90)],
            .accessory: [Dose(3, 10, 15, 60), Dose(3, 10, 15, 60), Dose(3, 12, 15, 45)],
        ],
        days: [
            3: [
                Day("Landmine Legs", lower: true, lifts: [s("s1", "lmsquat"), s("s2", "lmrdl")],
                    pairs: [pair("stepup", "deadbug"), pair("trxhamcurl", "birddog")], engine: easyIntervals),
                Day("Press + Pull", lifts: [m("floorpress"), s("s1", "lmpress"), s("s2", "lmrow")],
                    pairs: [pair("trxfacepull", "sideplank"), pair("hammer", "trxtricep")], engine: zone2),
                Day("Hips + Back", lower: true, lifts: [s("s1", "hipthrust"), s("s2", "gobletsq")],
                    pairs: [pair("chinup", "copenhagen"), pair("dbpullover", "suitcasehold")], engine: easyIntervals),
            ],
            4: [
                Day("Landmine Legs", lower: true, lifts: [s("s1", "lmsquat"), s("s2", "lmrdl")],
                    pairs: [pair("stepup", "deadbug"), pair("trxhamcurl", "birddog")], engine: easyIntervals),
                Day("Press + Pull", lifts: [m("floorpress"), s("s1", "lmpress"), s("s2", "lmrow")],
                    pairs: [pair("trxfacepull", "sideplank"), pair("hammer", "trxtricep")]),
                Day("Hips + Back", lower: true, lifts: [s("s1", "hipthrust"), s("s2", "gobletsq")],
                    pairs: [pair("chinup", "copenhagen"), pair("dbpullover", "suitcasehold")], engine: easyIntervals),
                Day("Upper + Zone 2", lifts: [s("s1", "dbincline"), s("s2", "csrow")],
                    pairs: [pair("lateral", "reardelt"), pair("lmrotation", "kbwindmill")], engine: zone2),
            ],
            5: [
                Day("Landmine Legs", lower: true, lifts: [s("s1", "lmsquat"), s("s2", "lmrdl")],
                    pairs: [pair("stepup", "deadbug"), pair("trxhamcurl", "birddog")], engine: easyIntervals),
                Day("Press + Pull", lifts: [m("floorpress"), s("s1", "lmpress"), s("s2", "lmrow")],
                    pairs: [pair("trxfacepull", "sideplank"), pair("hammer", "trxtricep")]),
                Day("Hips + Back", lower: true, lifts: [s("s1", "hipthrust"), s("s2", "gobletsq")],
                    pairs: [pair("chinup", "copenhagen"), pair("dbpullover", "suitcasehold")], engine: easyIntervals),
                Day("Upper + Zone 2", lifts: [s("s1", "dbincline"), s("s2", "csrow")],
                    pairs: [pair("lateral", "reardelt"), pair("lmrotation", "kbwindmill")], engine: zone2),
                Day("Long Zone 2", lifts: [], pairs: [pair("birddog", "copenhagen")], engine: longZone2),
            ],
        ])

    static func spec(_ id: ProgramID) -> Spec? {
        switch id {
        case .hybrid12: return nil
        case .engineStrength: return engineStrength
        case .define45: return define45
        case .strengthBoxing: return strengthBoxing
        case .screenReady: return screenReady
        case .agentCircuits: return agentCircuits
        case .vo2Max: return vo2Max
        case .ripped: return ripped
        case .squatFocus: return squatFocus
        case .benchFocus: return benchFocus
        case .deadliftFocus: return deadliftFocus
        case .olympic: return olympic
        case .hyroxPrep: return hyroxPrep
        case .kettlebellStrong: return kettlebellStrong
        case .pureSize: return pureSize
        case .busyThirty: return busyThirty
        case .builtToLast: return builtToLast
        case .powerbuilding: return powerbuilding
        case .athleticPower: return athleticPower
        case .anywhereStrong: return anywhereStrong
        case .tactical: return tactical
        case .jointFriendly: return jointFriendly
        case .custom: return MadePlan.current?.spec ?? define45
        }
    }

    static let slots: [Slot] = [.A, .B, .C, .D, .E]

    /// Day plans for a program and days-a-week (empty for Hybrid 12).
    public static func days(_ id: ProgramID, days: Int) -> [Day] {
        guard let spec = spec(id) else { return [] }
        return spec.days[days] ?? spec.days[id.defaultDays] ?? []
    }

    static func day(_ slot: Slot, program: ProgramID, days count: Int) -> Day? {
        guard let i = slots.firstIndex(of: slot) else { return nil }
        let list = days(program, days: count)
        return i < list.count ? list[i] : nil
    }

    public static func order(_ id: ProgramID, days count: Int) -> [Slot] {
        guard id != .hybrid12 else { return Program.order }
        return Array(slots.prefix(days(id, days: count).count))
    }

    public static func lower(_ id: ProgramID, days count: Int) -> [Slot] {
        guard id != .hybrid12 else { return Program.lower }
        return order(id, days: count).filter { day($0, program: id, days: count)?.lower == true }
    }

    public static func name(_ slot: Slot, program: ProgramID, days count: Int) -> String {
        guard program != .hybrid12 else { return Program.plan(slot).name }
        return day(slot, program: program, days: count)?.name ?? "Day"
    }

    // MARK: Building a session

    static func build(slot: Slot, context: SessionContext, week: ProgramWeek, catalog: Catalog) -> Session {
        let program = context.program
        guard let spec = spec(program), let day = day(slot, program: program, days: context.days) else {
            return Session(slot: slot, title: "Rest day", week: week, readiness: context.readiness, blocks: [])
        }
        return build(day: day, spec: spec, slot: slot, context: context, week: week, catalog: catalog)
    }

    static func build(day: Day, spec: Spec, slot: Slot, context: SessionContext, week: ProgramWeek, catalog: Catalog) -> Session {
        let phase = week.phase
        let beat = context.readiness == .beat
        let great = context.readiness == .great
        var blocks: [SessionBlock] = []

        func dose(_ role: Role) -> Dose { spec.doses[role]![phase.rawValue] }
        func range(_ ex: Exercise, _ d: Dose) -> (Int, Int) {
            switch ex.unit {
            case .sec: return holds[phase.rawValue]
            case .yd: return (Program.carryYards, Program.carryYards)
            default: return (d.low, d.high)
            }
        }
        func exercise(_ key: String, _ planned: String) -> Exercise? {
            if let swap = context.swaps[key], let ex = catalog.exercise(swap) { return ex }
            return catalog.exercise(planned)
        }

        // Get strong: power, main, strength lifts.
        var strong: [SessionItem] = []
        var strengthIndex = 0
        for lift in day.lifts {
            guard let ex = exercise(lift.key, lift.id(phase)) else { continue }
            let d = dose(lift.role)
            var sets = d.sets
            if lift.role == .main || lift.role == .power {
                if lift.role == .main && ex.id == "deadlift" { sets -= 1 }   // heavy pulls: one set fewer
                if great { sets += 1 }
                if beat || week.isDeload { sets -= 1 }
            } else if week.isDeload || beat {
                sets -= 1
            }
            let (low, high) = range(ex, d)
            let tag: String
            switch lift.role {
            case .power: tag = "P"
            case .main: tag = "A"
            default: strengthIndex += 1; tag = "S\(strengthIndex)"
            }
            strong.append(SessionItem(
                key: lift.key, tag: tag, kind: lift.role == .main ? .main : .accessory,
                exerciseID: ex.id, name: ex.name, equipment: ex.eq, unit: ex.unit, side: ex.side,
                sets: max(lift.role == .main ? 2 : 1, sets), low: low, high: high, restSeconds: d.rest,
                detail: ex.cue))
        }
        if !strong.isEmpty { blocks.append(SessionBlock(kind: .getStrong, items: strong)) }

        // Supersets ("Build the look"). Beat-up days keep only the first pair.
        let acc = dose(.accessory)
        let accSets = max(1, acc.sets - (week.isDeload ? 1 : 0))
        let letters = Array(strong.isEmpty ? "ABCDEF" : "BCDEFG")
        var pairItems: [SessionItem] = []
        for (pi, pairIDs) in day.pairs.enumerated() where !(beat && pi > 0) {
            for (ci, ids) in pairIDs.enumerated() {
                let key = "p\(pi)c\(ci)"
                let planned = ids.count == 3 ? ids[phase.rawValue] : ids[0]
                guard let ex = exercise(key, planned) else { continue }
                let (low, high) = range(ex, acc)
                pairItems.append(SessionItem(
                    key: key, tag: "\(letters[min(letters.count - 1, pi)])\(ci + 1)",
                    kind: .accessory, exerciseID: ex.id, name: ex.name, equipment: ex.eq, unit: ex.unit, side: ex.side,
                    sets: accSets, low: low, high: high, restSeconds: acc.rest, detail: ex.cue,
                    pair: pi, position: ci))
            }
        }
        if !pairItems.isEmpty { blocks.append(SessionBlock(kind: .buildTheLook, items: pairItems)) }

        // Conditioning.
        func cardioItem(_ c: Cardio, key: String, kind: ItemKind) -> SessionItem {
            var rounds = c.rounds[phase.rawValue]
            if week.isDeload { rounds = (rounds * 3 + 3) / 4 }   // about 75%
            if beat { rounds = halfUp(rounds) }
            var item = SessionItem(
                key: key, tag: "", kind: kind, exerciseID: nil, name: c.name, equipment: nil, unit: c.unit,
                sets: 1, low: rounds, high: rounds, restSeconds: 0, rounds: rounds, minutesPerRound: c.minPerRound,
                detail: c.detail(phase), intervalWork: c.work, intervalRest: c.rest)
            item.canSwap = false
            if let t = c.target { item.hrLow = t.lowerBound; item.hrHigh = t.upperBound }
            return item
        }
        func fit(_ c: Cardio) -> Cardio { c.needsRopes && !context.gear.ropes ? ropeFallback : c }
        if let e = day.engine.map(fit) {
            blocks.append(SessionBlock(kind: day.engineBlock, items: [cardioItem(e, key: "engine", kind: .engine)]))
        }
        if let f = day.finisher.map(fit), !beat {
            blocks.append(SessionBlock(kind: .burnIt, items: [cardioItem(f, key: "finisher", kind: .finisher)]))
        }

        return Session(slot: slot, title: day.name, week: week, readiness: context.readiness, blocks: blocks)
    }
}
