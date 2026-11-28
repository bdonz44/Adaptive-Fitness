import Foundation

// MARK: - Weekly check-in

/// Three taps at the start of a program week (1 = bad ... 5 = great for each).
public struct WeeklyCheckIn: Codable, Equatable, Sendable {
    /// The absolute program week it's for.
    public var week: Int
    public var sleep: Int
    /// 1 = very stressed, 5 = calm.
    public var stress: Int
    /// 1 = very sore, 5 = fresh.
    public var soreness: Int
    public var date: Date
    public init(week: Int, sleep: Int, stress: Int, soreness: Int, date: Date) {
        self.week = week
        self.sleep = min(5, max(1, sleep)); self.stress = min(5, max(1, stress)); self.soreness = min(5, max(1, soreness))
        self.date = date
    }
}

public enum WeekAdjust: String, Codable, Sendable {
    case easier, normal, harder

    public var headline: String {
        switch self {
        case .easier: return "Rough week: accessories one set lighter, no finishers. Main lifts stay."
        case .normal: return "Normal week: the plan as written."
        case .harder: return "Great week: one extra set on each main lift."
        }
    }
}

public enum CheckIn {
    /// Any answer of 1, or an average under 2.5: easier. Average 4.3+ with nothing under 4: harder.
    public static func adjust(_ c: WeeklyCheckIn) -> WeekAdjust {
        let all = [c.sleep, c.stress, c.soreness]
        let avg = Double(all.reduce(0, +)) / 3
        if all.contains(1) || avg < 2.5 { return .easier }
        if avg >= 4.3 && all.allSatisfy({ $0 >= 4 }) { return .harder }
        return .normal
    }

    /// Applies the week's call to a session. Items with logged sets keep their sets.
    /// Harder never on back-off weeks or light days.
    @discardableResult
    public static func apply(_ a: WeekAdjust, to session: inout Session, keep: Set<String>) -> Bool {
        var changed = false
        switch a {
        case .normal:
            return false
        case .easier:
            for bi in session.blocks.indices {
                for ii in session.blocks[bi].items.indices {
                    let item = session.blocks[bi].items[ii]
                    guard item.kind == .accessory, item.isLift, !keep.contains(item.key), item.sets > 1 else { continue }
                    session.blocks[bi].items[ii].sets -= 1
                    changed = true
                }
            }
            let before = session.blocks.count
            session.blocks.removeAll { $0.kind == .burnIt && !$0.items.contains { keep.contains($0.key) } }
            changed = changed || session.blocks.count != before
        case .harder:
            guard !session.isLightDay else { return false }
            for bi in session.blocks.indices {
                for ii in session.blocks[bi].items.indices where session.blocks[bi].items[ii].kind == .main {
                    session.blocks[bi].items[ii].sets += 1
                    changed = true
                }
            }
        }
        return changed
    }
}

// MARK: - Smarter rest

public enum RestRules {
    /// Rest after a set, from how it went:
    /// a grinder or short of the range: +30% (up to a minute more);
    /// easy at the top of the range: -25% (never under 2 min for main lifts or 45 sec for others).
    public static func seconds(base: Int, isMain: Bool, reps: Int?, low: Int, high: Int,
                               effort: CoachCues.Effort?) -> (seconds: Int, reason: String?) {
        guard base > 0 else { return (base, nil) }
        let done = reps ?? high
        if effort == .grind || done < low {
            let extra = min(60, Int((Double(base) * 0.3).rounded()))
            return (base + extra, effort == .grind ? "longer: that was a grind" : "longer: short of \(low)")
        }
        if effort == .easy && done >= high {
            let floor = isMain ? 120 : 45
            let shorter = max(floor, Int((Double(base) * 0.75).rounded()))
            return shorter < base ? (shorter, "shorter: that was easy") : (base, nil)
        }
        return (base, nil)
    }

    /// Heart rate back under this share of max: recovered enough for the next accessory set.
    public static let recoveredPercent = 65
    /// Never end a rest early before this share of it has passed.
    public static let minShare = 0.6

    public static func recovered(bpm: Int?, max: Int, elapsed: TimeInterval, total: TimeInterval) -> Bool {
        guard let bpm, max > 0, total > 0 else { return false }
        return elapsed >= total * minShare && HeartRate.percent(bpm: bpm, max: max) <= recoveredPercent
    }
}
