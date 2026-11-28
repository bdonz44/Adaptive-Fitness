import Foundation

// MARK: - Finishers sized to the day

/// Training load from heart rate (Edwards' zones: minutes in each zone × the zone number, zones 1-5),
/// and the finisher sized to fit the day's target.
public enum SessionLoad {
    public static func edwards(_ zoneSeconds: [Double]) -> Double {
        guard zoneSeconds.count == 6 else { return 0 }
        return (1...5).reduce(0) { $0 + zoneSeconds[$1] / 60 * Double($1) }
    }

    /// The whole session's target by WHOOP recovery: red 70, yellow 100, green 130 (no recovery: 100).
    public static func target(recovery: Int?) -> Double {
        guard let r = recovery else { return 100 }
        return r < 34 ? 70 : r < 67 ? 100 : 130
    }

    /// Before the finisher: load already at the target → about half the rounds;
    /// under 60% of it → up to 3 more rounds (about +25%). Otherwise as planned.
    public static func finisherRounds(planned: Int, load: Double, target: Double) -> (rounds: Int, note: String?) {
        guard planned > 0, target > 0, load.isFinite else { return (planned, nil) }
        if load >= target {
            let r = max(1, (planned + 1) / 2)
            return r < planned ? (r, "Finisher cut to \(r) rounds: you've already done a hard session (load \(Int(load)) of \(Int(target))).") : (planned, nil)
        }
        if load < 0.6 * target {
            let r = planned + min(3, max(1, Int((Double(planned) * 0.25).rounded())))
            return (r, "Finisher up to \(r) rounds: the session's been easy so far (load \(Int(load)) of \(Int(target))).")
        }
        return (planned, nil)
    }

    /// Resizes the session's finisher (unless it's already been logged). Returns the note, if it changed.
    @discardableResult
    public static func sizeFinisher(_ session: inout Session, load: Double, target: Double, keep: Set<String>) -> String? {
        for bi in session.blocks.indices where session.blocks[bi].kind == .burnIt {
            for ii in session.blocks[bi].items.indices {
                let item = session.blocks[bi].items[ii]
                guard item.kind == .finisher, !keep.contains(item.key), let planned = item.rounds else { continue }
                let (r, note) = finisherRounds(planned: planned, load: load, target: target)
                guard r != planned else { return nil }
                session.blocks[bi].items[ii].rounds = r
                session.blocks[bi].items[ii].low = r
                session.blocks[bi].items[ii].high = r
                return note
            }
        }
        return nil
    }
}

// MARK: - Volume follows the weight trend

public enum TrendVolume {
    public enum Call: Equatable, Sendable { case fewer, normal, more }

    /// Losing over 1% of bodyweight a week: fewer sets, to hold strength while dieting hard.
    /// Holding or gaining (0.25%+ a week): more sets, to build. Otherwise as planned.
    public static func call(ratePerWeek: Double?, bodyweight: Double?) -> Call {
        guard let rate = ratePerWeek, let bw = bodyweight, bw > 0, rate.isFinite else { return .normal }
        let pct = rate / bw * 100
        if pct < -1 { return .fewer }
        if pct >= 0.25 { return .more }
        return .normal
    }

    /// Fewer: every accessory one set lighter (never under 2). More: the first two accessories one set
    /// heavier (never over 5). Not on light days; logged items untouched.
    @discardableResult
    public static func apply(_ call: Call, to session: inout Session, keep: Set<String>) -> String? {
        guard call != .normal, !session.isLightDay else { return nil }
        var changed = 0
        for bi in session.blocks.indices {
            for ii in session.blocks[bi].items.indices {
                let item = session.blocks[bi].items[ii]
                guard item.kind == .accessory, item.isLift, !keep.contains(item.key) else { continue }
                if call == .fewer, item.sets > 2 {
                    session.blocks[bi].items[ii].sets -= 1
                    changed += 1
                } else if call == .more, changed < 2, item.sets < 5 {
                    session.blocks[bi].items[ii].sets += 1
                    changed += 1
                }
            }
        }
        guard changed > 0 else { return nil }
        return call == .fewer
            ? "Losing fast: accessories a set lighter to hold your strength."
            : "Weight's holding or rising: an extra set on two accessories to build."
    }
}
