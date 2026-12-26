import Foundation

public enum Equipment: String, Codable, Sendable {
    /// bb = barbell, db = dumbbell, kb = kettlebell, bw = bodyweight
    case bb, db, kb, bw
}

public enum ExerciseUnit: String, Codable, Sendable {
    case reps, sec, yd, min, rounds
}

public struct Exercise: Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    /// "main" for the main barbell lifts, otherwise the accessory category
    /// (hinge, quad, core, delt, chest, bicep, tricep, row, full).
    public let category: String
    public let eq: Equipment
    /// Barbell increment in lb. Dumbbells always move 5 lb.
    public let inc: Double?
    public let unit: ExerciseUnit
    /// Done each side.
    public let side: Bool
    public let cue: String
}

public struct EngineWorkout: Codable, Hashable, Sendable {
    public let name: String
    /// Rounds by phase: Foundation, Build, Define.
    public let rounds: [Int]
    public let minPerRound: Double
    /// Round timer: seconds of work and rest per round (interval workouts only).
    public let work: Int?
    public let rest: Int?
    public let description: String
}

public struct Finisher: Codable, Hashable, Sendable {
    public let slot: String
    public let name: String
    public let rounds: Int
    /// `.min` when the rounds are minutes (EMOM), otherwise `.rounds`.
    public let unit: ExerciseUnit
    public let minPerRound: Double?
    public let startWeight: Double?
    /// Round timer: seconds of work and rest per round (interval finishers only).
    public let work: Int?
    public let rest: Int?
    public let description: String
}

/// The bundled exercise data. New moves go in the JSON files, not code.
public struct Catalog: Sendable {
    public let mainLifts: [Exercise]
    /// Order within a category matters: rotation walks the list.
    public let accessories: [Exercise]
    public let engineWorkouts: [EngineWorkout]
    public let finishers: [Finisher]
    private let byID: [String: Exercise]
    /// How to do each exercise: setup, the movement, the most common mistake.
    private let howTos: [String: [String]]

    public init(mainLifts: [Exercise], accessories: [Exercise], engineWorkouts: [EngineWorkout], finishers: [Finisher],
                howTos: [String: [String]] = [:]) {
        self.howTos = howTos
        self.mainLifts = mainLifts
        self.accessories = accessories
        self.engineWorkouts = engineWorkouts
        self.finishers = finishers
        var map: [String: Exercise] = [:]
        for e in mainLifts + accessories { map[e.id] = e }
        self.byID = map
    }

    public func exercise(_ id: String) -> Exercise? { byID[id] }

    public struct HowTo: Equatable, Sendable {
        public let setup: String
        public let movement: String
        public let mistake: String
    }

    public func howTo(_ id: String) -> HowTo? {
        guard let h = howTos[id], h.count == 3 else { return nil }
        return HowTo(setup: h[0], movement: h[1], mistake: h[2])
    }

    /// A YouTube search for good form videos of this exercise (opens the YouTube app if installed).
    public static func formVideoURL(for name: String) -> URL? {
        var c = URLComponents(string: "https://www.youtube.com/results")
        c?.queryItems = [URLQueryItem(name: "search_query", value: "\(name) proper form how to")]
        return c?.url
    }

    /// Cleans and snatches: never rotated into a plan (no plan uses this category),
    /// only added by hand. Built with low reps and long rest.
    public static let powerCategory = "power"
    /// TRX suspension moves: bodyweight, add-by-hand only (no plan uses this category).
    public static let trxCategory = "trx"

    public func accessories(in category: String) -> [Exercise] {
        accessories.filter { $0.category == category }
    }

    /// Ab moves beyond the core list: never rotated into Hybrid 12 (that would reshuffle
    /// its core picks), but Swap on a core exercise walks through them too.
    public static let absCategory = "abs"

    /// Library additions live in their own categories ("chestx"...) so the plans' position-based
    /// rotation never changes; everywhere else they count as their family ("chest").
    public static let families: [String: String] = [
        "chestx": "chest", "deltx": "delt", "bicepx": "bicep", "tricepx": "tricep", "rowx": "row",
        "quadx": "quad", "hingex": "hinge", "absx": "abs", "holdx": "hold", "jumpsx": "jumps",
        "fullx": "full", "powerx": "power",
    ]
    /// "chestx" -> "chest"; other categories are their own family.
    public static func family(_ category: String) -> String { families[category] ?? category }

    /// Every category in a family, base first.
    public func categories(inFamily family: String) -> [String] {
        [family] + Catalog.families.filter { $0.value == family }.map(\.key).sorted()
    }

    /// What Swap cycles through for an exercise in this category.
    public func swapChoices(for category: String) -> [Exercise] {
        let fam = Catalog.family(category)
        if fam == "core" || fam == Catalog.absCategory {
            return (categories(inFamily: "core") + categories(inFamily: Catalog.absCategory)).flatMap { accessories(in: $0) }
        }
        return categories(inFamily: fam).flatMap { accessories(in: $0) }
    }

    public func finishers(for slot: Slot) -> [Finisher] {
        finishers.filter { $0.slot == slot.rawValue }
    }

    public func isMainLift(_ id: String) -> Bool {
        mainLifts.contains { $0.id == id }
    }

    private struct ExerciseFile: Codable {
        let main: [Exercise]
        let accessories: [Exercise]
    }

    public static func load(bundle: Bundle) throws -> Catalog {
        func data(_ name: String) throws -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(name).json"])
            }
            return try Data(contentsOf: url)
        }
        let decoder = JSONDecoder()
        let ex = try decoder.decode(ExerciseFile.self, from: data("exercises"))
        let engine = try decoder.decode([EngineWorkout].self, from: data("engine"))
        let fin = try decoder.decode([Finisher].self, from: data("finishers"))
        let howTos = (try? decoder.decode([String: [String]].self, from: data("howto"))) ?? [:]
        return Catalog(mainLifts: ex.main, accessories: ex.accessories, engineWorkouts: engine, finishers: fin, howTos: howTos)
    }

    /// The data shipped in this package.
    public static let bundled: Catalog = {
        do { return try Catalog.load(bundle: .module) } catch { fatalError("Bundled exercise data is missing or invalid: \(error)") }
    }()
}

enum Fmt {
    /// 135 -> "135", 2.5 -> "2.5"
    static func lb(_ w: Double) -> String {
        guard w.isFinite, abs(w) < 1e9 else { return "–" }
        if w == w.rounded() { return String(Int(w)) }
        return String(format: "%.1f", w)
    }
}
