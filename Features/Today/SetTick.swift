import Foundation
import Hybrid12Engine

/// Ticking a work set, shared by the set rows, the Now card and focus mode.
enum SetTick {
    /// Ticks (or unticks) a set. Ticking fills a blank weight with the suggestion,
    /// stores `reps` when given, and starts the rest (or the superset transition).
    static func toggle(_ item: SessionItem, set index: Int, in session: Session, store: AppStore,
                       timer: RestTimer, reps: Int? = nil, weight: Double? = nil,
                       effort: CoachCues.Effort? = nil) {
        let current = store.entry(item.key)
        let wasTicked = index < current.sets.count && current.sets[index].ticked
        let ticking = !wasTicked || reps != nil
        let suggested = store.suggestion(for: item, in: session).weight
        store.update(item.key, sets: item.sets) { e in
            e.sets[index].ticked = ticking
            if let reps { e.sets[index].reps = reps }
            // Ticked with a blank reps box: log the suggested reps.
            if ticking, e.sets[index].reps == nil, let planned = e.sets[index].plannedReps { e.sets[index].reps = planned }
            if let weight { e.sets[index].weight = weight }
            if ticking, e.sets[index].weight == nil, item.equipment != .bw, let w = suggested {
                e.sets[index].weight = w
            }
        }
        guard ticking else { store.clearCoachCue(); return }
        store.carryForward(item, from: index)
        store.coachAfterSet(item, set: index, effort: effort, in: session)
        let done = store.entry(item.key).sets
        startRest(after: item, in: session, timer: timer, store: store,
                  reps: index < done.count ? done[index].reps : reps, effort: effort)
    }

    /// Superset partners get the 20 sec transition. Otherwise the item's rest, adjusted by smart rest:
    /// longer after a grinder or a short set, shorter after an easy top-of-range set.
    static func startRest(after item: SessionItem, in session: Session, timer: RestTimer, store: AppStore,
                          reps: Int?, effort: CoachCues.Effort?) {
        store.noteRestStart()
        if item.startsPair,
           let partner = session.items.first(where: { $0.pair == item.pair && $0.position == (item.position ?? 0) + 1 }) {
            timer.start(seconds: RestTimer.transitionSeconds, label: "Transition to \(partner.name)")
            return
        }
        guard store.adaptive.smartRest else {
            timer.start(seconds: item.restSeconds, label: "Rest")
            return
        }
        let r = RestRules.seconds(base: item.restSeconds, isMain: item.kind == .main, reps: reps,
                                  low: item.low, high: item.high, effort: effort)
        timer.start(seconds: r.seconds, label: r.reason.map { "Rest · \($0)" } ?? "Rest",
                    endsOnHeart: item.kind != .main && item.isLift)
    }
}
