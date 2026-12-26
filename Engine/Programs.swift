import Foundation

/// The programs you can run. Hybrid 12 is the original (web app) program;
/// the others are built from `ProgramLibrary` day plans.
public enum ProgramID: String, Codable, CaseIterable, Sendable {
    case hybrid12, engineStrength, define45, strengthBoxing, screenReady, agentCircuits, vo2Max, ripped,
         squatFocus, benchFocus, deadliftFocus, olympic,
         hyroxPrep, kettlebellStrong, pureSize, busyThirty, builtToLast,
         powerbuilding, athleticPower, anywhereStrong, tactical, jointFriendly

    public var name: String {
        switch self {
        case .hybrid12: return "Hybrid 12"
        case .engineStrength: return "Engine Strength"
        case .define45: return "Define 45"
        case .strengthBoxing: return "Strength & Boxing"
        case .screenReady: return "Screen Ready"
        case .agentCircuits: return "Agent Circuits"
        case .vo2Max: return "VO2 Max"
        case .ripped: return "Ripped"
        case .squatFocus: return "Squat Builder"
        case .benchFocus: return "Bench Builder"
        case .deadliftFocus: return "Deadlift Builder"
        case .olympic: return "Olympic Lifts"
        case .hyroxPrep: return "HYROX Prep"
        case .kettlebellStrong: return "Kettlebell Strong"
        case .pureSize: return "Pure Size"
        case .busyThirty: return "30-Minute Strong"
        case .builtToLast: return "Built to Last"
        case .powerbuilding: return "Powerbuilding"
        case .athleticPower: return "Athletic Power"
        case .anywhereStrong: return "Anywhere Strong"
        case .tactical: return "Tactical Ready"
        case .jointFriendly: return "Joint-Friendly Strength"
        }
    }

    public var blurb: String {
        switch self {
        case .hybrid12:
            return "Strength plus conditioning. Lose fat, keep muscle."
        case .engineStrength:
            return "Heavy lifting plus Norwegian 4×4, kettlebell snatch and circuit intervals to raise your VO2 max."
        case .define45:
            return "Upper / lower strength and muscle work, 12-16 hard sets per muscle a week, short conditioning. Defined and stronger."
        case .strengthBoxing:
            return "Power cleans, presses and pulls for punching power, plus heavy bag technique, power and fight-pace rounds."
        case .screenReady:
            return "The actor cut: chest, shoulders, arms and abs twice a week on top of heavy lifts, with rest shrinking toward camera-ready."
        case .agentCircuits:
            return "About 45 minutes: one heavy lift, then kettlebell, TRX, dumbbell-complex or bag circuits. Lean, athletic, easy on the joints."
        case .vo2Max:
            return "Cardio first: two hard interval days a week (Norwegian 4×4 and 30/30s), the rest easy Zone 2, plus short heavy lifting to keep your strength. Built to raise VO2 max."
        case .ripped:
            return "Get lean and show the muscle: heavy lifts kept heavy, every muscle twice a week in fast supersets, abs every day and finishers that burn fat."
        case .squatFocus:
            return "Raise your squat: squat 3-4 times a week (heavy, volume, pause and front squats), building from 5s to heavy doubles over 12 weeks."
        case .benchFocus:
            return "Raise your bench: bench 3-4 times a week (heavy, volume, pause and close-grip), with the back, shoulders and triceps that move it."
        case .deadliftFocus:
            return "Raise your deadlift: a heavy pull and a deficit pull every week, plus the squats, hinges and back work that build it."
        case .olympic:
            return "Learn and build the cleans and snatches: technique from the hang first, then full power lifts, on a front squat and pulling base."
        case .hyroxPrep:
            return "Race-ready for HYROX: run repeats at race pace, station circuits with garage stand-ins, running on tired legs, and strength for the sleds."
        case .kettlebellStrong:
            return "Kettlebells and a pull-up bar: swings, snatches, cleans, presses, goblet squats and get-ups. Strength and conditioning in one."
        case .pureSize:
            return "Build muscle: upper/lower splits, 12-20 hard sets per muscle a week in the 8-12 range, main lifts kept heavy."
        case .busyThirty:
            return "About 30 minutes a session: one heavy lift, one superset, a short finisher. For busy weeks."
        case .builtToLast:
            return "Strength for life: heavy basics, jumps, balance and grip, Zone 2 and a weekly 4×4. Built for the long run."
        case .powerbuilding:
            return "Strong and big: a heavy top lift every day (5s to triples to singles), then size work in supersets."
        case .athleticPower:
            return "Move like an athlete: jumps, cleans, landmine throws and sprints before heavy squats, presses and pulls."
        case .anywhereStrong:
            return "No weights needed: TRX, pull-up bar and bodyweight. For travel weeks or when the garage is cold."
        case .tactical:
            return "Fit for duty: heavy deadlifts, push-ups and pull-ups for reps, tempo runs, hill intervals and a long run."
        case .jointFriendly:
            return "Get strong with less wear: landmine, floor press, hip thrusts and TRX instead of heavy bar squats, deadlifts and overhead pressing."
        }
    }

    /// Days-a-week choices.
    public var dayOptions: [Int] { self == .hybrid12 ? [5] : [3, 4, 5] }
    public var defaultDays: Int { self == .hybrid12 ? 5 : 4 }

    public func phaseName(_ phase: Phase) -> String {
        switch self {
        case .hybrid12: return phase.name
        case .engineStrength: return ["Base", "Build", "Peak"][phase.rawValue]
        case .define45: return ["Build", "Sculpt", "Define"][phase.rawValue]
        case .strengthBoxing: return ["Fundamentals", "Power", "Fight Shape"][phase.rawValue]
        case .screenReady: return ["Build", "Cut", "Camera Ready"][phase.rawValue]
        case .agentCircuits: return ["Base", "Operator", "Mission"][phase.rawValue]
        case .vo2Max: return ["Base", "Build", "Peak"][phase.rawValue]
        case .ripped: return ["Lean Out", "Carve", "Ripped"][phase.rawValue]
        case .squatFocus, .benchFocus, .deadliftFocus: return ["Volume", "Strength", "Peak"][phase.rawValue]
        case .olympic: return ["Technique", "Power", "Peak"][phase.rawValue]
        case .hyroxPrep: return ["Base", "Build", "Race Ready"][phase.rawValue]
        case .kettlebellStrong: return ["Groove", "Strength", "Iron"][phase.rawValue]
        case .pureSize: return ["Accumulate", "Intensify", "Pump"][phase.rawValue]
        case .busyThirty: return ["Base", "Build", "Sharp"][phase.rawValue]
        case .builtToLast: return ["Foundation", "Strength", "Resilience"][phase.rawValue]
        case .powerbuilding: return ["Base", "Heavy", "Peak"][phase.rawValue]
        case .athleticPower: return ["Base", "Explode", "Peak"][phase.rawValue]
        case .anywhereStrong: return ["Base", "Build", "Peak"][phase.rawValue]
        case .tactical: return ["Base", "Build", "Test Ready"][phase.rawValue]
        case .jointFriendly: return ["Groove", "Build", "Strong"][phase.rawValue]
        }
    }

    public func phaseBlurb(_ phase: Phase) -> String {
        switch (self, phase) {
        case (.hybrid12, _): return ""
        case (.engineStrength, .foundation): return "Heavy 5s, 4×4 intervals, 10 min of snatches."
        case (.engineStrength, .build): return "Heavier 3-5s, longer snatch blocks and circuits."
        case (.engineStrength, .define): return "Heavy triples, 5 hard 4×4 rounds, 20 min snatch blocks."
        case (.define45, .foundation): return "6-8 rep strength, 10-15 rep muscle work."
        case (.define45, .build): return "Heavier 5-6s, more sets, three pairs on upper days."
        case (.define45, .define): return "Heavy 4-6s, faster pace, more conditioning."
        case (.strengthBoxing, .foundation): return "Learn the combos; heavy 5s."
        case (.strengthBoxing, .build): return "Cleans and heavy 3-5s; hard power rounds."
        case (.strengthBoxing, .define): return "Fight-pace rounds; strength held at 3s."
        case (.screenReady, .foundation): return "Heavy 6-8s, 10-15 rep pump work. Eat near maintenance."
        case (.screenReady, .build): return "Same lifts, shorter rest, 300-500 calorie deficit."
        case (.screenReady, .define): return "4 × 12-15 on 30 sec rest, more abs and incline walking. Main lifts stay heavy."
        case (.agentCircuits, .foundation): return "Heavy 5s, 3-lap circuits."
        case (.agentCircuits, .build): return "4-6s, 4-lap circuits."
        case (.agentCircuits, .define): return "Heavy 3-5s, 5-lap circuits, faster switches."
        case (.vo2Max, .foundation): return "4 rounds of 4×4, 16 × 30/30, 35-45 min Zone 2. Lifts 3 × 5."
        case (.vo2Max, .build): return "5 rounds of 4×4, 20 × 30/30, longer Zone 2. Lifts held, fewer sets."
        case (.vo2Max, .define): return "5 hard 4×4 rounds, 24 × 30/30, up to 70 min Zone 2. Retest VO2 max at week 12."
        case (.ripped, .foundation): return "Heavy 6-8s, 10-12 rep supersets on 60 sec rest. Deficit starts."
        case (.ripped, .build): return "Heavy 5-6s, 12-15 reps on 45 sec rest. Longer finishers."
        case (.ripped, .define): return "Main lifts stay heavy; 4 × 12-15 on 30 sec rest, max finishers."
        case (.squatFocus, .foundation), (.benchFocus, .foundation), (.deadliftFocus, .foundation):
            return "Heavy 5s, volume 8s, technique triples. Build the base."
        case (.squatFocus, .build), (.benchFocus, .build), (.deadliftFocus, .build):
            return "Heavy triples, volume 6s. Heavier every week."
        case (.squatFocus, .define), (.benchFocus, .define), (.deadliftFocus, .define):
            return "Heavy doubles and singles, less volume. Test a new max in week 12."
        case (.olympic, .foundation): return "Hang snatches and cleans, triples. Positions and speed before weight."
        case (.olympic, .build): return "Doubles; full power cleans and snatches come in. Front squat triples."
        case (.olympic, .define): return "Heavy singles and doubles on the full lifts. Test them in week 12."
        case (.hyroxPrep, .foundation): return "4 × 5-minute runs, 3 station rounds, strength 4 × 5."
        case (.hyroxPrep, .build): return "5 run repeats, 4 station rounds, compromised running gets longer."
        case (.hyroxPrep, .define): return "Race pace: 6 run repeats, 5 station rounds, 8 compromised blocks."
        case (.kettlebellStrong, .foundation): return "Swings, cleans and presses for 5s; learn the snatch."
        case (.kettlebellStrong, .build): return "Heavier bells, longer snatch blocks and circuits."
        case (.kettlebellStrong, .define): return "Heaviest bells, 40-round snatch intervals, fast circuits."
        case (.pureSize, .foundation): return "Lots of sets of 8-12 on 75 sec rest. Eat a little above maintenance."
        case (.pureSize, .build): return "Heavier 5-8s on the main lifts, more sets on everything else."
        case (.pureSize, .define): return "Pump phase: 12-15s on short rest, main lifts held heavy."
        case (.busyThirty, .foundation): return "One lift for 3 × 5, one superset, a 6-minute finisher."
        case (.busyThirty, .build): return "Heavier 3-5s, shorter rest, longer finishers."
        case (.busyThirty, .define): return "Heavy triples, fastest pace. Still about 30 minutes."
        case (.builtToLast, .foundation): return "Strength 3 × 6-8, jumps, balance, grip, Zone 2, one 4×4."
        case (.builtToLast, .build): return "Heavier 5s, longer Zone 2, more 4×4 rounds."
        case (.builtToLast, .define): return "Strong 3-5s, 5 rounds of 4×4, long Zone 2. Retest the longevity tests."
        case (.powerbuilding, .foundation): return "Main lifts 4 × 5, back-off 6-8s, size work 8-12."
        case (.powerbuilding, .build): return "Heavy triples on the main lifts, more volume on the rest."
        case (.powerbuilding, .define): return "Doubles and singles you could repeat. Test a max in week 12."
        case (.athleticPower, .foundation): return "Learn to land and catch: jumps, hang cleans, 5s on the big lifts."
        case (.athleticPower, .build): return "Power cleans, more jumps, heavy triples, 8 sprints."
        case (.athleticPower, .define): return "Fast and heavy: doubles, sharp jumps, full-rest sprints."
        case (.anywhereStrong, .foundation): return "Learn the moves: 6-10 reps, full range, slow lowering."
        case (.anywhereStrong, .build): return "Harder angles and slower reps: pistols, deficit push-ups."
        case (.anywhereStrong, .define): return "More sets and reps, shorter rest, longer circuits."
        case (.tactical, .foundation): return "Deadlift 4 × 5, push-ups and pull-ups for quality reps, 3 tempo runs."
        case (.tactical, .build): return "Heavier pulls, more reps on short rest, 4 tempo rounds."
        case (.tactical, .define): return "Test-ready: max-rep sets, 5 tempo rounds, heavy triples."
        case (.jointFriendly, .foundation): return "8-12 reps, slow and controlled. Find the ranges that feel good."
        case (.jointFriendly, .build): return "Heavier 6-10s on the landmine and floor press."
        case (.jointFriendly, .define): return "Strong 5-8s. Still nothing heavy on your back or overhead."
        }
    }

    public var howItWorks: String {
        switch self {
        case .hybrid12:
            return "Do the five sessions in order, on any days. Finishing all five starts the next week. Weeks 4 and 8 are back-off weeks. After week 12, cycle 2 starts with your weights carried over."
        case .engineStrength:
            return "Lift first, then the engine work, so the lifts stay heavy and fast. Intervals are hard: about 85-95% of max heart rate (150-168 bpm at 45) on the work, easy on the rest. Add speed or incline when the last round feels steady. Weeks 4 and 8 back off. Test your VO2 max (Apple Watch Cardio Fitness or a 12-minute run) at weeks 1, 6 and 12."
        case .define45:
            return "Each muscle gets about 12-16 hard sets a week. Stop heavy sets 1-3 reps short of failure. Eat 300-500 calories under maintenance, protein 1 g per lb of goal weight, 8-10k steps a day, 7+ hours of sleep. Weeks 4 and 8 back off."
        case .strengthBoxing:
            return "Strength before the bag on lifting days. Rounds are 3 min with 1 min rest. Hands back to your face after every punch, breathe out on every punch, and stay on the balls of your feet. Wrap your hands. Weeks 4 and 8 back off."
        case .screenReady:
            return "What actor trainers do: a heavy compound lift first so you keep strength while cutting, then supersets for chest, shoulders, arms and abs, each hit twice a week. Lower every rep over 2-3 seconds. 10k steps a day, protein 1 g per lb of goal weight, lose 0.5-1% a week. No water cutting: the Camera Ready phase gets you there by being lean, not dehydrated. Weeks 4 and 8 back off."
        case .agentCircuits:
            return "About 45 minutes. One heavy lift with full rest, a quick pair, then the circuit at a pace you can hold every lap. Circuits get longer each phase. Weeks 4 and 8 back off."
        case .vo2Max:
            return "Mostly easy, some very hard: most of your cardio time (70-80%) is easy Zone 2 (you can talk in full sentences, about 105-125 bpm), 20% is hard intervals at 90%+ of max heart rate (158+ bpm at a max of 176). Hard days are never back to back; the app puts an easy day between them. Warm up 10 min before intervals. Lifting is short and heavy to keep strength, never before the intervals. Treadmill, bike, rower or the heavy bag all count: heart rate is what matters. Test your VO2 max at weeks 1, 6 and 12 (Apple Watch Cardio Fitness, or the farthest you can run in 12 minutes). Weeks 4 and 8 back off."
        case .ripped:
            return "Muscle is kept by lifting heavy while you diet, so the first lift stays heavy all 12 weeks. Every muscle is trained twice a week, about 12-20 hard sets, in supersets that keep each session to about 50-60 minutes. Rest shrinks each phase. Stop sets 1-2 reps short of failure; lower every rep over 2-3 seconds. Eat 300-500 calories under maintenance, protein 1 g per lb of goal weight, 10k steps a day, 7+ hours of sleep; lose 0.5-1% of bodyweight a week. Abs show when you're lean enough: the daily ab work makes them thicker, the deficit reveals them. Weeks 4 and 8 back off."
        case .squatFocus:
            return "Squatting 3-4 times a week builds more practice and strength than once, and the weeks move from volume (5s and 8s) to strength (triples) to peak (doubles and singles). Heavy day: leave 1-2 reps in the tank. Pause squats fix the hole, front squats fix the upright torso. Use the rack's safety arms on every heavy set: you train alone. Weeks 4 and 8 back off; in week 12, work up to a heavy single you could do again (no grinders) for your new max."
        case .benchFocus:
            return "Benching 3-4 times a week with different rep ranges: heavy, volume, pause (no bounce: strength off the chest) and close-grip (lockout). Rows and face pulls every week keep the shoulders healthy. Shoulder blades pinned, feet down, bar to the lower chest. Use safety arms or pins: you bench alone. Weeks 4 and 8 back off; test a heavy single in week 12."
        case .deadliftFocus:
            return "A heavy pull and a deficit pull each week (more is hard to recover from), plus squats, RDLs and hip thrusts for the legs and hips, and rows for the back. Reset every rep: no touch-and-go on heavy sets. Stop a set when the back rounds. Weeks 4 and 8 back off; test a heavy single in week 12."
        case .olympic:
            return "Olympic lifts reward speed and position over weight. Learn from the hang (above the knee) before lifting from the floor, and stop a set when the bar slows or drifts forward. Bumper plates and a platform if you have them; learn to dump a snatch forward or back. Front squats and pulls build the strength to catch heavier. Filming a set from the side is the best coach you have at home. Weeks 4 and 8 back off."
        case .hyroxPrep:
            return "HYROX is 8 × 1 km runs, each followed by a station (ski, sled push and pull, burpee broad jumps, row, farmer carry, sandbag lunges, wall balls). The two things that decide it: running economy and running on tired legs. So: run repeats at race pace, a station circuit with garage stand-ins (thrusters for wall balls, rope waves or the rower for the ski, holds for carries), and compromised running (station, then run). Strength twice a week keeps you strong for the sleds. Set the race in Plan > Event and the last weeks taper."
        case .kettlebellStrong:
            return "Kettlebells only (plus the pull-up bar): swings and snatches for power and conditioning, cleans, presses and goblet squats for strength, get-ups for the shoulders. Ballistics are crisp, not grinding: stop a set when the bell slows or the back rounds. Move up a bell when the top of the rep range feels easy."
        case .pureSize:
            return "Classic muscle building: each muscle trained twice a week, 12-20 hard sets, mostly 8-12 reps taken within 1-2 reps of failure, controlled lowering. Main lifts stay heavy so strength rises with size. Eat 200-300 calories above maintenance and about 1 g of protein per lb of bodyweight. Weeks 4 and 8 back off."
        case .busyThirty:
            return "For busy weeks: about 30 minutes, every time. One heavy lift, one superset, a short finisher. Fewer sets taken seriously build nearly as much strength as long sessions. Warm up on the first lift's ramp-up sets and keep rests honest."
        case .builtToLast:
            return "Training to stay strong and capable into your 60s and beyond: heavy basics (squat, deadlift, press, pull), jumps for power (the first thing lost with age), balance and grip work (two of the best predictors of long life), plenty of Zone 2 and one 4×4 a week for VO2 max. Take the longevity tests on Progress at the start and every few months."
        case .powerbuilding:
            return "Strength and size together. Each day starts with one heavy lift (squat, bench, deadlift or press) that moves from 5s to triples to doubles and singles, then a back-off lift and supersets in the 8-12 range for muscle. Heavy sets: leave 1-2 reps in the tank, use the safety arms, never grind alone. Eat at maintenance or a little above. Weeks 4 and 8 back off; test a heavy single in week 12."
        case .athleticPower:
            return "Power is the first thing lost with age and the thing that makes you feel athletic. Every day starts fresh with something fast (jumps, cleans, landmine throws, snatches) for low reps: stop when it slows. Then heavy strength, a quick pair, and full-rest sprints. Land softly and quietly on jumps; on sprints, rest fully so each one is fast. Weeks 4 and 8 back off."
        case .anywhereStrong:
            return "Bodyweight, TRX straps and a pull-up bar. Make a move harder by changing the angle (walk your feet closer to the anchor), slowing the lowering to 3 seconds, pausing at the hardest point, or going one-legged. Move to the harder version when you hit the top of the rep range on every set. Works in a hotel room with a door anchor. Weeks 4 and 8 back off."
        case .tactical:
            return "Built around the tests military and first-responder fitness standards use: a heavy deadlift, push-ups and pull-ups for reps, core holds and a 2-mile run. Strength days keep the deadlift heavy; muscular endurance days push reps on short rest; running mixes tempo runs, hill intervals and a long easy run. Test yourself at weeks 1, 6 and 12: max push-ups in 2 minutes, max pull-ups, plank time and a 2-mile run. Weeks 4 and 8 back off."
        case .jointFriendly:
            return "For cranky knees, back or shoulders, or just to train hard with less wear. The landmine lets you squat, hinge and press on an arc that's kind to joints; the floor press stops the bench short of the shoulder's weak spot; hip thrusts and goblet squats build legs without a bar on your back. Cardio is low impact. Move slowly, own every rep, and stop any set that pinches. Pairs well with the pain map on Today. Weeks 4 and 8 back off."

        }
    }
}

extension ProgramState {
    /// The week within the running program (week 1 = its first week).
    public var programWeek: ProgramWeek { ProgramLength.programWeek(position: position, length: length) }

    /// Weeks since the program started (1, 2, 3... never resets).
    public var position: Int { max(1, week - startWeek + 1) }
    /// The week to show: 1...length ("Week 3 of 6").
    public var weekInBlock: Int { (position - 1) % length + 1 }
    /// Which run through the program (1 for the first time).
    public var run: Int { (position - 1) / length + 1 }

    /// The required sessions this week, in order.
    public var order: [Slot] { ProgramLibrary.order(program, days: days) }

    /// Leg-heavy sessions (not two days in a row).
    public var lower: [Slot] { ProgramLibrary.lower(program, days: days) }

    /// Name of a session in the running program.
    public func slotName(_ slot: Slot) -> String { ProgramLibrary.name(slot, program: program, days: days) }

    // MARK: Saving in the synced program record

    /// The program, days, start week and other programs' saved weeks ride along in the
    /// synced record's done list as "@..." entries, so the iCloud schema doesn't change.
    static let markerPrefix = "@"

    public var storedDoneSlots: [String] {
        var out = doneSlots
        if program != .hybrid12 || startWeek != 1 || days != program.defaultDays {
            out.append("@p:\(program.rawValue):\(days):\(startWeek)")
        }
        for (id, wk) in resumeWeeks.sorted(by: { $0.key < $1.key }) { out.append("@r:\(id):\(wk)") }
        if length != 12 { out.append("@l:\(length)") }
        return out
    }

    /// Reads a stored done list back (older records have no "@" entries: Hybrid 12).
    public mutating func applyStored(doneSlots stored: [String]) {
        doneSlots = stored.filter { !$0.hasPrefix(Self.markerPrefix) }
        program = .hybrid12
        days = ProgramID.hybrid12.defaultDays
        startWeek = 1
        resumeWeeks = [:]
        length = 12
        for entry in stored where entry.hasPrefix(Self.markerPrefix) {
            let parts = entry.dropFirst().split(separator: ":").map(String.init)
            if parts.first == "p", parts.count == 4, let id = ProgramID(rawValue: parts[1]),
               let d = Int(parts[2]), let s = Int(parts[3]) {
                program = id
                days = id.dayOptions.contains(d) ? d : id.defaultDays
                startWeek = min(s, week)
            } else if parts.first == "r", parts.count == 3, let w = Int(parts[2]) {
                resumeWeeks[parts[1]] = w
            } else if parts.first == "l", parts.count == 2, let l = Int(parts[1]) {
                length = ProgramLength.valid(l)
            }
        }
    }
}

extension Program {
    /// Switch programs. The current program's week is kept so you can come back to it;
    /// the new one starts where you left it (or week 1) on a fresh week number, so
    /// logs from different programs never share a week.
    public static func switchTo(_ id: ProgramID, days: Int, length: Int? = nil, state: ProgramState) -> ProgramState {
        var s = state
        let d = id.dayOptions.contains(days) ? days : id.defaultDays
        if id == s.program {
            if let length {
                let l = ProgramLength.valid(length)
                // Shortening past the week you're on: you're in the new last week, not a new run.
                if s.position > l && s.position <= s.length { s.startWeek = s.week - l + 1 }
                s.length = l
            }
            s.days = d
            s.doneSlots = s.doneSlots.filter { slot in s.order.contains { $0.rawValue == slot } }
            return s
        }
        s.resumeWeeks[s.program.rawValue] = s.position
        let resume = s.resumeWeeks.removeValue(forKey: id.rawValue) ?? 1
        s.week += 1
        s.startWeek = s.week - (resume - 1)
        s.program = id
        s.days = d
        s.length = ProgramLength.valid(length ?? 12)
        s.doneSlots = []
        return s
    }
}

// MARK: - Program length (Dec 19)

/// Programs run 4, 6, 8, 10 or 12 weeks. A shorter program keeps all three phases (Foundation,
/// Build, Define) by stepping through the 12-week plan faster, so every program's doses, rotations
/// and progression work unchanged. Back-off weeks: 12 weeks has weeks 4 and 8; 8 and 10 weeks
/// keep week 4; 4 and 6 weeks have none.
public enum ProgramLength {
    public static let options = [4, 6, 8, 10, 12]

    /// Each week of a shorter program, as the week of the 12-week plan it trains like.
    static let maps: [Int: [Int]] = [
        4: [1, 5, 9, 11],
        6: [1, 2, 5, 6, 9, 10],
        8: [1, 2, 3, 4, 5, 6, 9, 10],
        10: [1, 2, 3, 4, 5, 6, 7, 9, 10, 11],
        12: Array(1...12),
    ]

    public static func valid(_ length: Int) -> Int { maps[length] != nil ? length : 12 }

    /// The 12-week-plan week for week `position` of a program `length` weeks long (runs repeat).
    public static func programWeek(position: Int, length: Int) -> ProgramWeek {
        let l = valid(length)
        let n = max(1, position)
        guard l != 12 else { return ProgramWeek(n) }
        let map = maps[l]!
        return ProgramWeek((n - 1) / l * 12 + map[(n - 1) % l])
    }

    /// First week (1...length) of a phase in a program this long.
    public static func phaseStart(_ phase: Phase, length: Int) -> Int {
        let map = maps[valid(length)]!
        return (map.firstIndex { ProgramWeek($0).phase == phase } ?? 0) + 1
    }

    /// What each week of the program is (for the Plan tab).
    public static func weeks(length: Int) -> [(week: Int, phase: Phase, isDeload: Bool)] {
        maps[valid(length)]!.enumerated().map { (i, w) in (i + 1, ProgramWeek(w).phase, ProgramWeek(w).isDeload) }
    }

    public static func describe(_ length: Int) -> String {
        switch valid(length) {
        case 4: return "4 weeks: one week of each phase plus a peak week. No back-off week."
        case 6: return "6 weeks: two weeks per phase. No back-off week."
        case 8: return "8 weeks: Foundation with a back-off week 4, then Build and Define."
        case 10: return "10 weeks: a back-off week 4, a full Build, three weeks of Define."
        default: return "12 weeks: four weeks per phase, back-off weeks 4 and 8."
        }
    }
}

// MARK: - Preview (Dec 19)

/// Any program's sessions for any week, without starting it (Plan > Programs > Preview).
public enum ProgramPreview {
    public static func sessions(_ id: ProgramID, days: Int, length: Int, week: Int,
                                gear: GearProfile = .standard, catalog: Catalog = .bundled) -> [Session] {
        var state = ProgramState(week: max(1, week), program: id, days: days)
        state.length = ProgramLength.valid(length)
        return state.order.map { slot in
            var ctx = SessionDraft(slot: slot, state: state).context(for: state)
            ctx.gear = gear
            return SessionBuilder.build(slot: slot, context: ctx, catalog: catalog)
        }
    }

    /// "4 × 5 · rest 2:30", "3 × 8-12 each side", "6 rounds · 2:00 on / 1:00 off", "40 min".
    public static func line(_ item: SessionItem) -> String {
        if item.isCardio {
            let r = item.rounds ?? item.high
            if item.unit == .min { return "\(r) min" }
            if let w = item.intervalWork, let rest = item.intervalRest {
                return "\(r) rounds · \(clock(w)) on / \(clock(rest)) off"
            }
            return "\(r) rounds"
        }
        let reps = item.low == item.high ? "\(item.high)" : "\(item.low)-\(item.high)"
        let unit = item.unit == .sec ? " sec" : item.unit == .yd ? " yd" : ""
        var s = "\(item.sets) × \(reps)\(unit)" + (item.side ? " each side" : "")
        if item.restSeconds > 0 { s += " · rest \(clock(item.restSeconds))" }
        return s
    }

    static func clock(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds) sec" : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
