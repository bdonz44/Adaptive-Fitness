import CoreData
import Foundation
import Observation
import os
import SwiftData
import UserNotifications
import WidgetKit
import Hybrid12Engine

struct FinishSummary: Identifiable {
    struct PR: Identifiable {
        let id: String
        let name: String
        let weight: Double
        let reps: Int
        let e1RM: Double
        let gain: Double
    }

    let id = UUID()
    let title: String
    let changes: [LiftChange]
    let cardioMinutes: Int
    let weekMessage: String?
    var minutes: Int? = nil
    var setsDone: Int = 0
    var volume: Double = 0
    var records: [PR] = []
    /// Sessions done this week after this one (0-5); 0 when the week just rolled over.
    var weekDone: Int = 0
    /// When this finish rolled the week over: the state to go back to.
    var undoState: ProgramState? = nil
    /// The session's time span (for matching WHOOP's workout) and live heart rate, if recorded.
    var startedAt: Date? = nil
    var finishedAt: Date = Date()
    var heart: HeartRate.Summary? = nil
    var milestones: [Milestone] = []
    /// "Norwegian 4×4: all 4 rounds. Next time 7.2 mph at 8% incline."
    var paceNotes: [String] = []
    /// Heart-rate recovery measured this session (bpm in the first minute).
    var recovery: Int? = nil
    /// Pounds lifted the last time this same session was done.
    var lastPounds: Double? = nil
    /// Heart rate every 10 seconds (the session graph).
    var trace: [Int]? = nil
    /// "~420 kcal" burned.
    var caloriesText: String? = nil
    /// "Tomorrow's recovery: about 58% (yellow)."
    var forecast: String? = nil
}

/// One row in "Recent sessions".
struct RecentLog: Identifiable, Equatable {
    let date: Date
    let title: String
    let week: Int
    var heart: SessionHeart? = nil
    var id: Date { date }
}

/// Connects the Engine's pure functions to SwiftData storage and the screens.
@Observable
final class AppStore {
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var programModel: StoredProgram
    @ObservationIgnored let catalog = Catalog.bundled

    private(set) var program: ProgramState
    private(set) var lifts: [String: LiftRecord]
    private(set) var logs: [LogStamp]
    private(set) var cardioByWeek: [Int: Int]
    private(set) var draft: SessionDraft
    private(set) var recentLogs: [RecentLog]
    /// Oldest first.
    private(set) var weighIns: [WeighIn]
    /// Oldest first.
    private(set) var waist: [WaistEntry]
    /// Every log's slot, week and date (for "This week" in the Plan tab).
    @ObservationIgnored private var weekLogs: [(slot: String, week: Int, date: Date)] = []
    /// The equipment you own (Plan > Equipment). Saved on this phone.
    var gear: GearProfile = AppStore.loadGear() {
        didSet { if let d = try? JSONEncoder().encode(gear) { UserDefaults.standard.set(d, forKey: "gearProfile") } }
    }

    static func loadGear() -> GearProfile {
        var gear = UserDefaults.standard.data(forKey: "gearProfile")
            .flatMap { try? JSONDecoder().decode(GearProfile.self, from: $0) } ?? .standard
        // Nov 27: Brandon has a pull-up bar and battle ropes. Switched on once; Plan > Equipment can turn them off.
        let migrated = "gear.pullupRopes.added"
        if !UserDefaults.standard.bool(forKey: migrated) {
            gear.pullupBar = true
            gear.ropes = true
            if let d = try? JSONEncoder().encode(gear) { UserDefaults.standard.set(d, forKey: "gearProfile") }
            UserDefaults.standard.set(true, forKey: migrated)
        }
        // Nov 28: a garage gym with a landmine and no room to walk carries. Once; Plan > Equipment changes it.
        let garage = "gear.garageLandmine.set"
        if !UserDefaults.standard.bool(forKey: garage) {
            gear.landmine = true
            gear.carrySpace = false
            if let d = try? JSONEncoder().encode(gear) { UserDefaults.standard.set(d, forKey: "gearProfile") }
            UserDefaults.standard.set(true, forKey: garage)
        }
        return gear
    }

    /// Adaptive-layer switches (Plan > Smart coaching). Saved on this phone.
    var adaptive: AdaptiveSettings = AppStore.loadAdaptive() {
        didSet {
            AppStore.saveAdaptive(adaptive)
            if adaptive.weeklyReview != oldValue.weeklyReview { WeeklyReviewNotice.schedule(adaptive.weeklyReview) }
        }
    }

    /// The last 7 days (Plan > Weekly review, and the Sunday notification).
    func weeklyReview(now: Date = Date()) -> WeeklyReview {
        let cutoff = now.addingTimeInterval(-8 * 86400)
        let stored = (try? context.fetch(FetchDescriptor<StoredLog>(predicate: #Predicate { $0.date >= cutoff }))) ?? []
        let logs = stored.map { log in
            WeeklyReview.Log(date: log.date, title: log.title, cardioMinutes: log.cardioMinutes,
                             heart: Self.heart(in: log), counts: log.slot != Slot.R.rawValue)
        }
        var review = WeeklyReview.build(now: now, logs: logs, lifts: lifts, weighIns: weighIns, waist: waist,
                                        state: program, catalog: catalog)
        review.cardioMinutes += WhoopCardio.minutes(whoopWorkouts, from: review.start, to: now,
                                                    sessionsFinished: stored.map(\.date))
        review.cardioMinutes += manualCardio.filter { $0.date >= review.start && $0.date <= now }.reduce(0) { $0 + $1.minutes }
        return review
    }
    /// Every saved session heart rate (for the weekly zone 4-5 chart).
    private(set) var heartLogs: [(week: Int, heart: SessionHeart)] = []
    /// Every saved session heart rate with its date (heart trends).
    private(set) var heartPoints: [HeartTrends.Point] = []
    /// The coach's call after the last set ticked.
    private(set) var coachCue: (key: String, cue: CoachCues.Cue)?
    /// A weight change applied automatically after a set: the weights it replaced, for Undo.
    private(set) var adjustUndo: (key: String, weights: [Int: Double?])?
    /// Treadmill paces for interval workouts, by workout name (synced with the lifts).
    private(set) var paces: [String: PaceRecord] = [:]
    /// Today's WHOOP recovery (nil when not fetched today).
    private(set) var recoveryToday: Int?
    /// Heart-rate recovery after interval sessions, oldest first.
    private(set) var recoveryLogs: [(date: Date, bpm: Int)] = []
    /// Live training load (Edwards) for the session that started at `start`.
    private(set) var liveLoad: (start: Date, load: Double)?
    /// Pounds lifted per logged session, oldest first.
    private(set) var sessionVolumes: [(date: Date, pounds: Double, title: String)] = []
    /// Muscle sets in the 7 days before today (stable all day, so balancing doesn't shift mid-session).
    @ObservationIgnored private var balanceCache: (day: String, sets: [Muscle: Double])?

    init(context: ModelContext) {
        self.context = context
        program = ProgramState()
        lifts = [:]
        logs = []
        cardioByWeek = [:]
        draft = SessionDraft(slot: .B, week: 1)
        recentLogs = []
        weighIns = []
        waist = []
        programModel = StoredProgram()
        // Built for You (the plan finder's made program) lives on this phone; load it before the program is read.
        MadePlan.current = Self.loadPlan(MadePlan.self, key: "plan.made")
        load()
        // iCloud delivers changes from other installs in the background; fold them in.
        NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { [weak self] _ in
            self?.load()
        }
    }

    /// Reads everything from storage, merging duplicate records first.
    func load() {
        let storedLogs = (try? context.fetch(FetchDescriptor<StoredLog>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let pm = canonicalProgram(newestLog: storedLogs.first)
        programModel = pm
        var state = ProgramState(week: pm.week, doneSlots: [], startDate: pm.startDate, runMinutes: pm.runMinutes)
        state.applyStored(doneSlots: pm.doneSlots)
        program = state
        weekLogs = storedLogs.map { (slot: $0.slot, week: $0.week, date: $0.date) }

        lifts = loadLifts()
        paces = loadPaces()
        balanceCache = nil

        let stamps = storedLogs.compactMap { log in Slot(rawValue: log.slot).map { LogStamp(slot: $0, date: log.date) } }
        logs = stamps
        recentLogs = storedLogs.prefix(Tracking.recentSessionLimit).map {
            RecentLog(date: $0.date, title: $0.title, week: $0.week, heart: Self.heart(in: $0))
        }
        heartLogs = storedLogs.compactMap { log in Self.heart(in: log).map { (week: log.week, heart: $0) } }
        heartPoints = storedLogs.compactMap { log in Self.heart(in: log).map { HeartTrends.Point(date: log.date, heart: $0) } }
        recoveryLogs = storedLogs.compactMap { log in Self.heart(in: log)?.recovery.map { (date: log.date, bpm: $0) } }
            .sorted { $0.date < $1.date }
        sessionVolumes = loadVolumes(storedLogs)

        weighIns = ((try? context.fetch(FetchDescriptor<StoredWeighIn>())) ?? [])
            .map { WeighIn(date: $0.date, pounds: $0.pounds) }.sorted { $0.date < $1.date }
        waist = ((try? context.fetch(FetchDescriptor<StoredWaist>())) ?? [])
            .map { WaistEntry(date: $0.date, inches: $0.inches) }.sorted { $0.date < $1.date }

        cardioByWeek = loadCardio()

        let saved = newestDraft().flatMap { Self.decode(SessionDraft.self, $0.json) }.map { d -> SessionDraft in
            var d = d
            d.repairCarriedReps()
            return d
        }
        if var saved {
            if saved.isCurrent(for: state) {
                draft = saved
            } else if saved.hasWork {
                // Never throw away logged sets: keep them on the current week.
                saved.week = state.week
                saved.program = state.program == .hybrid12 && state.days == 5 ? nil : state.program
                saved.days = saved.program == nil ? nil : state.days
                draft = saved
            } else {
                draft = SessionDraft(slot: Program.nextSlot(state: state, logs: stamps, now: Date()), state: state)
            }
        } else if !draft.hasWork || !draft.isCurrent(for: state) {
            draft = SessionDraft(slot: Program.nextSlot(state: state, logs: stamps, now: Date()), state: state)
        }
        try? context.save()
        restartWeekAfterBreak()
        if UserDefaults.standard.object(forKey: "milestones.known") == nil, !lifts.isEmpty { _ = takeNewMilestones() }
    }

    // MARK: Merging duplicates
    // A fresh install starts before iCloud has delivered the old data, so it can
    // create a second program, draft, lift or cardio record. Keep one of each.

    /// The program that matches the newest logged session (then the furthest along); others are deleted.
    private func canonicalProgram(newestLog: StoredLog?) -> StoredProgram {
        let all = (try? context.fetch(FetchDescriptor<StoredProgram>())) ?? []
        guard !all.isEmpty else {
            let fresh = StoredProgram()
            context.insert(fresh)
            return fresh
        }
        let ranked = all.sorted { a, b in
            func score(_ p: StoredProgram) -> (Int, Int, Int, Int) {
                let matchesLog = newestLog.map { log in p.week == log.week || p.week == log.week + 1 ? 1 : 0 } ?? 0
                let hasStart = p.startDate == nil ? 0 : 1
                return (matchesLog, hasStart, p.week, p.doneSlots.count)
            }
            return score(a) > score(b)
        }
        let keep = ranked[0]
        for extra in ranked.dropFirst() { context.delete(extra) }
        return keep
    }

    private func newestDraft() -> StoredDraft? {
        let all = (try? context.fetch(FetchDescriptor<StoredDraft>(sortBy: [SortDescriptor(\.updated, order: .reverse)]))) ?? []
        for extra in all.dropFirst() { context.delete(extra) }
        return all.first
    }

    /// One record per lift: the one with the newest history wins.
    private func loadLifts() -> [String: LiftRecord] {
        var best: [String: (StoredLift, LiftRecord)] = [:]
        for stored in (try? context.fetch(FetchDescriptor<StoredLift>())) ?? [] {
            if stored.exerciseID.hasPrefix(IntervalPace.storePrefix) { continue }   // interval paces, not lifts
            guard let rec = Self.decode(LiftRecord.self, stored.json) else { continue }
            if let current = best[stored.exerciseID] {
                let newer = (rec.history.last?.date ?? .distantPast, rec.history.count)
                    > (current.1.history.last?.date ?? .distantPast, current.1.history.count)
                if newer {
                    context.delete(current.0)
                    best[stored.exerciseID] = (stored, rec)
                } else {
                    context.delete(stored)
                }
            } else {
                best[stored.exerciseID] = (stored, rec)
            }
        }
        return best.mapValues(\.1)
    }

    /// Interval paces: one per workout, the one with the longest history wins.
    private func loadPaces() -> [String: PaceRecord] {
        var best: [String: (StoredLift, PaceRecord)] = [:]
        for stored in (try? context.fetch(FetchDescriptor<StoredLift>())) ?? [] where stored.exerciseID.hasPrefix(IntervalPace.storePrefix) {
            guard let rec = Self.decode(PaceRecord.self, stored.json) else { continue }
            if let current = best[rec.name] {
                if rec.history.count > current.1.history.count {
                    context.delete(current.0)
                    best[rec.name] = (stored, rec)
                } else {
                    context.delete(stored)
                }
            } else {
                best[rec.name] = (stored, rec)
            }
        }
        return best.mapValues(\.1)
    }

    /// One record per week; copies of the same week keep the larger total.
    private func loadCardio() -> [Int: Int] {
        var kept: [Int: StoredCardioWeek] = [:]
        for row in (try? context.fetch(FetchDescriptor<StoredCardioWeek>())) ?? [] {
            if let current = kept[row.week] {
                if row.minutes > current.minutes {
                    context.delete(current)
                    kept[row.week] = row
                } else {
                    context.delete(row)
                }
            } else {
                kept[row.week] = row
            }
        }
        return kept.mapValues(\.minutes)
    }

    // MARK: Reading

    /// The week within the running program.
    var week: ProgramWeek { program.programWeek }

    /// "Week 3" for a log's stored (absolute) week, counted in the running program when it's from it.
    func displayWeek(_ absolute: Int) -> Int {
        absolute >= program.startWeek ? (absolute - program.startWeek) % program.length + 1 : ProgramWeek(absolute).wk
    }

    func slotName(_ slot: Slot) -> String { program.slotName(slot) }

    /// Switch programs or days a week. Today's unfinished session is dropped.
    func chooseProgram(_ id: ProgramID, days: Int, length: Int? = nil) {
        setProgram(Program.switchTo(id, days: days, length: length, state: program))
        resetDraft()
        markLoggedThisWeek()
    }

    var session: Session {
        if let custom = draft.custom {
            var s = SessionBuilder.buildCustom(custom, week: program.programWeek, readiness: draft.readiness, catalog: catalog)
            SessionBuilder.appendExtras(&s, context: draft.context(for: program), catalog: catalog)
            SwapOptions.apply(draft.swaps, to: &s, catalog: catalog)
            return s
        }
        var context = draft.context(for: program)
        context.reEntry = reEntry
        context.gear = gear
        if adaptive.plateauBreaker {
            context.breakers = lifts.compactMapValues { $0.breaker }
        }
        var built = SessionBuilder.build(slot: draft.slot, context: context, catalog: catalog)
        let sore = Set(soreSpots.map(\.area))
        if !sore.isEmpty {
            PainMap.adjust(&built, sore: sore, keep: Set(draft.entries.filter { $0.value.hasCompletedWork }.keys),
                           catalog: catalog, gear: gear)
        }
        let planned = built
        if adaptive.muscleBalance { MuscleBalance.boost(&built, weekSets: setsBeforeToday(), catalog: catalog) }
        PlanFinder.prioritize(&built, muscles: priorityMuscles, keep: Set(draft.entries.filter { $0.value.hasCompletedWork }.keys), catalog: catalog)
        let loggedKeys = Set(draft.entries.filter { $0.value.hasCompletedWork }.keys)
        if adaptive.tasteLearning { Taste.apply(tasteScores, to: &built, keep: loggedKeys.union(draft.swaps.keys), gear: gear, catalog: catalog) }
        CheckIn.apply(weekAdjust, to: &built, keep: loggedKeys)
        if adaptive.jumpReadiness, let j = jumpCall { JumpReadiness.apply(j.call, to: &built, keep: loggedKeys) }
        if adaptive.trendVolume { TrendVolume.apply(trendCall, to: &built, keep: loggedKeys) }
        if adaptive.loadFinisher, let l = liveLoad, l.start == draft.startedAt {
            SessionLoad.sizeFinisher(&built, load: l.load, target: SessionLoad.target(recovery: recoveryToday), keep: loggedKeys)
        }
        // Stacked adjustments never move a lift more than one set from its plan.
        AdjustCap.cap(&built, base: planned)
        // Event mode goes after the cap: a taper is meant to cut more than one set.
        var easing = false
        if let e = raceEvent {
            EventPlan.apply(e, now: Date(), to: &built, keep: loggedKeys)
            easing = [.taper, .raceWeek, .recover].contains(EventPlan.phase(e, now: Date()))
        }
        if adaptive.powerPrimer {
            PowerPrimer.add(&built, state: program, catalog: catalog)
            PowerPrimer.speedCue(&built)
        }
        if let w = weatherAdvice { GarageWeather.apply(w, to: &built, keep: loggedKeys) }
        if adaptive.amrapTopSets && !easing { Amrap.mark(&built) }
        if let r = draft.rescues, !r.isEmpty, !easing { Rescue.add(&built, r, catalog: catalog) }
        SessionOrder.powerFirst(&built, catalog: catalog)
        guard adaptive.timeBox, let budget = draft.timeBudget else { return built }
        let logged = Set(draft.entries.filter { $0.value.hasCompletedWork }.keys)
        return TimeBox.fit(built, minutes: budget, keep: logged)
    }

    /// Coming back after missed days (adaptive 4), from the logged sessions. The optional run doesn't count.
    var reEntry: ReEntry.Plan? {
        guard adaptive.reEntry else { return nil }
        return ReEntry.plan(logDates: logs.map(\.date), now: Date())
    }

    /// First open after a 14+ day break: the week starts over at Day 1 (once per break).
    private func restartWeekAfterBreak() {
        guard let plan = reEntry, plan.restartWeek, let last = logs.first?.date else { return }
        let key = "reEntry.restarted"
        let mark = String(Int(last.timeIntervalSince1970))
        guard UserDefaults.standard.string(forKey: key) != mark else { return }
        UserDefaults.standard.set(mark, forKey: key)
        if !program.doneSlots.isEmpty {
            var s = program
            s.doneSlots = []
            setProgram(s)
        }
        if !draft.hasWork { resetDraft() }
    }

    /// "Restart the phase" (offered after 28+ days off): back to its first week.
    func restartPhase() {
        jump(toWeekInCycle: ProgramLength.phaseStart(week.phase, length: program.length))
    }

    /// "Time today": nil is the full session.
    func setTimeBudget(_ minutes: Int?) {
        draft.timeBudget = minutes
        saveDraft()
    }

    var nextSlot: Slot { nextPick.slot }

    /// The next session; with red WHOOP recovery an easier open day goes before a hard one.
    private var nextPick: (slot: Slot, note: String?) {
        guard adaptive.recoveryPicksDay else { return (Program.nextSlot(state: program, logs: logs, now: Date()), nil) }
        return DayPicker.pick(state: program, logs: logs, now: Date(), recovery: recoveryToday)
    }

    /// Why today's session was moved (red recovery), while it's the one showing.
    var dayNote: String? {
        let pick = nextPick
        return pick.note != nil && draft.slot == pick.slot ? pick.note : nil
    }

    /// Logged cardio this program week plus WHOOP activities (runs, walks, rides...) since it started.
    var cardioThisWeek: Int { (cardioByWeek[program.week] ?? 0) + whoopCardioThisWeek }

    // MARK: Milestones and standards

    /// Longest run of full weeks ever.
    var bestStreak: Int {
        let perWeek = program.order.count
        var byWeek: [Int: Set<String>] = [:]
        for l in weekLogs where l.slot != Slot.R.rawValue { byWeek[l.week, default: []].insert(l.slot) }
        var best = 0, run = 0
        let hi = max(program.week, byWeek.keys.max() ?? 1, 1)
        for w in min(byWeek.keys.min() ?? 1, hi)...hi {
            if (byWeek[w]?.count ?? 0) >= perWeek { run += 1; best = max(best, run) } else if w != program.week { run = 0 }
        }
        return best
    }

    var milestoneFacts: Milestones.Facts {
        Milestones.Facts(sessions: sessionsLoggedTotal, bestStreak: bestStreak, lifts: lifts, weighIns: weighIns,
                         blocksFinished: (program.position - 1) / program.length)
    }

    var milestones: [Milestone] { Milestones.all(milestoneFacts) }

    /// Milestones already celebrated (on this phone). The first look marks everything already
    /// achieved as known, so only new ones are celebrated.
    private var knownMilestones: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "milestones.known") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "milestones.known") }
    }

    func takeNewMilestones() -> [Milestone] {
        let achieved = milestones.filter(\.achieved)
        guard UserDefaults.standard.object(forKey: "milestones.known") != nil else {
            knownMilestones = Set(achieved.map(\.id))
            return []
        }
        let new = achieved.filter { !knownMilestones.contains($0.id) }
        knownMilestones.formUnion(new.map(\.id))
        return new
    }

    var birthDate: Date? {
        get { access(keyPath: \.birthDate); return UserDefaults.standard.object(forKey: "profile.birthDate") as? Date }
        set { withMutation(keyPath: \.birthDate) { UserDefaults.standard.set(newValue, forKey: "profile.birthDate") } }
    }

    var age: Int? { birthDate.map { StrengthStandards.age(born: $0, now: Date()) } }

    // MARK: Home

    /// Updates the Home Screen widget (only when something it shows changed).
    func refreshWidget(recovery: Int? = nil) {
        let s = session
        let snap = WidgetSnapshot(
            title: s.title,
            subtitle: "Day \((program.order.firstIndex(of: s.slot) ?? 0) + 1) of \(program.order.count) · Week \(program.weekInBlock)",
            done: program.doneCount, total: program.order.count, streak: streak,
            proteinEaten: nutritionAdvice == nil ? nil : proteinToday, proteinTarget: nutritionAdvice?.proteinGrams,
            recovery: recovery ?? WidgetSnapshot.read()?.recovery, doneToday: loggedToday, updated: Date())
        let saved = WidgetSnapshot.read()
        var old = saved
        old?.updated = snap.updated
        // Rewrite at least once a day: the widget resets "done today" for snapshots from an earlier day.
        guard old != snap || !Calendar.current.isDateInToday(saved?.updated ?? .distantPast) else { return }
        snap.write()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Full weeks in a row, every session logged.
    var streak: Int {
        HomeInsights.streak(logged: weekLogs.map { (slot: $0.slot, week: $0.week) }, currentWeek: program.week,
                            sessionsPerWeek: program.order.count)
    }

    var sessionsLoggedTotal: Int { weekLogs.count }

    /// A session (not the optional run) was finished today.
    var loggedToday: Bool { logs.contains { Calendar.current.isDateInToday($0.date) } }

    var hardMinutesThisWeek: Double {
        heartLogs.filter { $0.week == program.week }.reduce(0) { $0 + $1.heart.hardMinutes }
    }

    var homeFacts: HomeInsights.Facts {
        HomeInsights.Facts(cardioMinutes: cardioThisWeek, cardioGoal: Program.cardioGoalMinutes,
                           sessionsDone: program.doneCount, sessionsPerWeek: program.order.count, streak: streak,
                           liftsUpLately: HomeInsights.risingLifts(lifts, catalog: catalog),
                           hardMinutes: hardMinutesThisWeek, isDeload: week.isDeload, doneToday: loggedToday)
    }

    // MARK: What works for you

    /// WHOOP recovery and sleep by day (last 90 days), saved on the phone.
    private(set) var whoopDays: [Insights.Day] = {
        UserDefaults.standard.data(forKey: "whoop.days").flatMap { try? JSONDecoder().decode([Insights.Day].self, from: $0) } ?? []
    }()

    var insights: [Insights.Insight] {
        Insights.compute(sessions: Insights.sessions(lifts), days: whoopDays)
    }

    /// Refreshes the WHOOP history at most once a day.
    func refreshWhoopHistory(_ fetch: () async -> [Insights.Day]?, now: Date = Date()) async {
        let key = "whoop.daysFetched"
        if let last = UserDefaults.standard.object(forKey: key) as? Date, now.timeIntervalSince(last) < 20 * 3600 { return }
        guard let days = await fetch() else { return }
        whoopDays = days
        UserDefaults.standard.set(now, forKey: key)
        if let d = try? JSONEncoder().encode(days) { UserDefaults.standard.set(d, forKey: "whoop.days") }
    }

    // MARK: Sets per muscle

    /// Hard sets per muscle in the last 7 days, including today's session so far.
    func muscleSets(now: Date = Date(), days: Double = 7) -> [Muscle: Double] {
        let cutoff = now.addingTimeInterval(-days * 86400)
        let stored = (try? context.fetch(FetchDescriptor<StoredLog>(predicate: #Predicate { $0.date >= cutoff }))) ?? []
        var done: [(exerciseID: String, sets: Int)] = []
        for log in stored {
            guard let entries = Self.decode([String: LoggedItem].self, log.entries), let slot = Slot(rawValue: log.slot) else { continue }
            let needsRebuild = entries.contains { !$0.key.hasPrefix("_") && $0.value.exerciseID == nil }
            var rebuilt: Session? = nil
            if needsRebuild {
                var ctx = SessionDraft(slot: slot, state: program).context(for: program)
                ctx.week = log.week
                ctx.gear = gear
                rebuilt = SessionBuilder.build(slot: slot, context: ctx, catalog: catalog)
            }
            done += MuscleMap.done(entries: entries, session: rebuilt)
        }
        done += MuscleMap.done(entries: draft.entries, session: session)
        return MuscleMap.sets(done, catalog: catalog)
    }

    // MARK: Nutrition (adaptive 6)

    var nutritionSettings: Nutrition.Settings = {
        UserDefaults.standard.data(forKey: "nutrition.settings")
            .flatMap { try? JSONDecoder().decode(Nutrition.Settings.self, from: $0) } ?? .init()
    }() {
        didSet { if let d = try? JSONEncoder().encode(nutritionSettings) { UserDefaults.standard.set(d, forKey: "nutrition.settings") } }
    }

    /// Food logged on this phone (protein and calories), kept 60 days.
    private(set) var food: [FoodEntry] = {
        UserDefaults.standard.data(forKey: "nutrition.food")
            .flatMap { try? JSONDecoder().decode([FoodEntry].self, from: $0) } ?? []
    }()

    /// Daily totals from Apple Health (MyFitnessPal), last 60 days, saved on the phone.
    private(set) var healthFood: [HealthFoodDay] = {
        UserDefaults.standard.data(forKey: "nutrition.healthFood")
            .flatMap { SafeJSON.decode([HealthFoodDay].self, $0) } ?? []
    }()

    /// Typed food plus MyFitnessPal days (a day in Health replaces what was typed that day).
    var allFood: [FoodEntry] { Nutrition.merged(food, health: healthFood) }

    var foodToday: [FoodEntry] { allFood.filter { Calendar.current.isDateInToday($0.date) }.sorted { $0.date > $1.date } }
    var proteinToday: Int { Nutrition.totals(allFood, on: Date()).protein }
    var caloriesToday: Int { Nutrition.totals(allFood, on: Date()).calories }

    /// Food comes from Apple Health (asked once from the food screen, then on every open).
    var healthFoodConnected: Bool { UserDefaults.standard.bool(forKey: "nutrition.healthConnected") }

    /// Today's food from MyFitnessPal changes all day: refreshed on every open, at most every 5 minutes.
    func refreshHealthFood(force: Bool = false, _ fetch: () async -> [HealthFoodDay]?) async {
        guard force || healthFoodConnected else { return }
        let key = "nutrition.healthFetched"
        if !force, let last = UserDefaults.standard.object(forKey: key) as? Date, Date().timeIntervalSince(last) < 300 { return }
        guard let days = await fetch() else { return }
        UserDefaults.standard.set(true, forKey: "nutrition.healthConnected")
        UserDefaults.standard.set(Date(), forKey: key)
        healthFood = days.filter { $0.day >= Date().addingTimeInterval(-60 * 86400) }
        if let d = SafeJSON.encode(healthFood) { UserDefaults.standard.set(d, forKey: "nutrition.healthFood") }
        refreshWidget()
    }

    func logFood(protein: Int, calories: Int = 0, date: Date = Date()) {
        guard protein > 0 || calories > 0, protein <= 1_000, calories <= 20_000 else { return }
        food.append(FoodEntry(date: date, protein: max(0, protein), calories: max(0, calories)))
        food.removeAll { $0.date < date.addingTimeInterval(-60 * 86400) }
        saveFood()
        refreshWidget()
    }

    func removeFood(_ entry: FoodEntry) {
        guard !Nutrition.isFromHealth(entry) else { return }   // fix those in MyFitnessPal
        food.removeAll { $0.id == entry.id }
        saveFood()
    }

    private func saveFood() {
        if let d = try? JSONEncoder().encode(food) { UserDefaults.standard.set(d, forKey: "nutrition.food") }
    }

    /// Nil when nutrition is switched off.
    var nutritionAdvice: Nutrition.Advice? {
        guard adaptive.nutrition else { return nil }
        return Nutrition.advice(weighIns: weighIns, settings: nutritionSettings, now: Date(), food: allFood)
    }

    // MARK: Cardio typed in by hand

    /// Entries are listed from this phone; their minutes go into the synced weekly cardio total.
    private(set) var manualCardio: [ManualCardio] = {
        UserDefaults.standard.data(forKey: "cardio.manual")
            .flatMap { try? JSONDecoder().decode([ManualCardio].self, from: $0) } ?? []
    }()

    var manualCardioThisWeek: [ManualCardio] { manualCardio.filter { $0.week == program.week }.sorted { $0.date > $1.date } }

    func logCardio(_ kind: ManualCardio.Kind, minutes: Int, date: Date = Date()) {
        guard minutes > 0, minutes <= 24 * 60 else { return }
        let entry = ManualCardio(date: date, kind: kind, minutes: minutes, week: program.week)
        manualCardio.append(entry)
        saveManualCardio()
        addCardio(minutes, week: entry.week)
        save()
    }

    func removeCardio(_ entry: ManualCardio) {
        guard manualCardio.contains(where: { $0.id == entry.id }) else { return }
        manualCardio.removeAll { $0.id == entry.id }
        saveManualCardio()
        addCardio(-min(entry.minutes, cardioByWeek[entry.week] ?? 0), week: entry.week)
        save()
    }

    private func saveManualCardio() {
        if let data = try? JSONEncoder().encode(manualCardio) { UserDefaults.standard.set(data, forKey: "cardio.manual") }
    }

    // MARK: WHOOP cardio

    /// WHOOP workouts from the last 14 days (saved on the phone, refreshed with each WHOOP sync).
    private(set) var whoopWorkouts: [WhoopWorkout] = {
        UserDefaults.standard.data(forKey: "whoop.recentWorkouts")
            .flatMap { try? JSONDecoder().decode([WhoopWorkout].self, from: $0) } ?? []
    }()

    /// When the current program week began: the last session logged in an earlier week.
    var weekStartedAt: Date {
        let floor = Date().addingTimeInterval(-14 * 86400)
        let previous = weekLogs.filter { $0.week < program.week }.map(\.date).max()
        return max(previous ?? Date().addingTimeInterval(-7 * 86400), floor)
    }

    var whoopCardioThisWeek: Int {
        WhoopCardio.minutes(whoopWorkouts, from: weekStartedAt, to: Date(), sessionsFinished: logs.map(\.date))
    }

    var whoopCardioSports: [String] {
        WhoopCardio.sports(whoopWorkouts, from: weekStartedAt, to: Date(), sessionsFinished: logs.map(\.date))
    }

    func refreshWhoopCardio(_ fetch: (Date, Date) async -> [WhoopWorkout]?, now: Date = Date()) async {
        guard let list = await fetch(now.addingTimeInterval(-14 * 86400), now) else { return }
        whoopWorkouts = list
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: "whoop.recentWorkouts") }
        // WHOOP "Sauna" activities are kept for good (the fetch only covers 14 days).
        let known = Set(saunaLogged.map(\.id)).union(saunaHidden)
        let newSauna = Sauna.merged(saunaLogged, whoop: list).filter { $0.fromWhoop && !known.contains($0.id) }
        if !newSauna.isEmpty { saunaLogged += newSauna }
    }

    func coachNotes(now: Date = Date()) -> [CoachNote] {
        var cardio = cardioByWeek
        cardio[program.week, default: 0] += whoopCardioThisWeek
        return Coach.coachNotes(weighIns: weighIns, cardioByWeek: cardio, week: program.week,
                         lifts: lifts, now: now, catalog: catalog)
    }

    var workingWeights: [Tracking.WorkingWeight] { Tracking.workingWeights(lifts: lifts, catalog: catalog) }

    func suggestion(for item: SessionItem, in session: Session) -> Suggestion {
        Suggestions.suggest(item: item, lifts: lifts, lightenToday: session.isLightDay, catalog: catalog,
                            adaptive: adaptive, lightenFactor: session.lightenFactor, lightenNote: session.lightenNote,
                            gear: gear)
    }

    func entry(_ key: String) -> LoggedItem {
        draft.entries[key] ?? LoggedItem()
    }

    /// The next lift set to do (focus mode and the Now card).
    var nextOpenSet: SessionInsights.OpenSet? {
        SessionInsights.nextOpenSet(session: session, entries: draft.entries, after: draft.lastDone)
    }

    var sessionStats: SessionInsights.Stats {
        SessionInsights.stats(session: session, entries: draft.entries)
    }

    /// Weight for a set: what's typed, else the suggestion.
    func weight(for item: SessionItem, set index: Int, in session: Session) -> Double? {
        let sets = entry(item.key).sets
        if index < sets.count, let w = sets[index].weight { return w }
        return suggestion(for: item, in: session).weight
    }

    /// Next set and session progress for the Lock Screen.
    func restContext() -> RestContext {
        let s = session
        let stats = SessionInsights.stats(session: s, entries: draft.entries)
        var next = ""
        var nextIsLift = false
        if let open = SessionInsights.nextOpenSet(session: s, entries: draft.entries, after: draft.lastDone),
           let item = s.item(open.key) {
            nextIsLift = item.isLift
            if item.isCardio {
                next = "\(item.name) · \(item.rounds.map { item.unit == .min ? "\($0) min" : "\($0) rounds" } ?? "")"
            } else {
                let w = weight(for: item, set: open.set, in: s)
                let amount = w.map { "\(lb($0)) × \(item.high)" } ?? "\(item.high) \(unitWord(item.unit))"
                next = "\(item.name) set \(open.set + 1) · \(amount)"
            }
        }
        return RestContext(next: next, sessionTitle: s.title, setsDone: stats.setsDone, setsTotal: stats.setsPlanned,
                           tick: lockScreenWorkoutActive && nextIsLift)
    }

    // MARK: Draft changes (saved on every change)

    func select(_ slot: Slot) {
        guard slot != draft.slot else { return }
        // Picked by hand: recovery won't move it again today.
        UserDefaults.standard.set(Self.dayKey(Date()), forKey: "slotChosenDay")
        draft = SessionDraft(slot: slot, state: program)
        saveDraft()
    }

    func setReadiness(_ readiness: Readiness) {
        draft.setReadiness(readiness)
        saveDraft()
        // Picked by hand: WHOOP won't change it again today.
        UserDefaults.standard.set(Self.dayKey(Date()), forKey: "readinessChosenDay")
    }

    /// Sets readiness from WHOOP recovery, unless it was picked by hand today
    /// or the session has already started.
    func applyWhoop(_ t: WhoopToday?) {
        if let t { recordStrain(t) }
        if let t, WhoopReadiness.isCurrent(t, now: Date()) {
            recoveryToday = t.recovery
            pickDayForRecovery()
        }
        guard let t, WhoopReadiness.isCurrent(t, now: Date()), let r = WhoopReadiness.readiness(t) else { return }
        guard UserDefaults.standard.string(forKey: "readinessChosenDay") != Self.dayKey(Date()) else { return }
        // Not once anything is typed or the workout has started.
        guard !draft.hasAnyInput, draft.startedAt == nil, draft.readiness != r else { return }
        draft.setReadiness(r)
        saveDraft()
    }

    private static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    func update(_ key: String, sets count: Int = 0, _ change: (inout LoggedItem) -> Void) {
        var e = draft.entries[key] ?? LoggedItem()
        func progress(_ x: LoggedItem) -> Int {
            x.sets.filter(\.isDone).count + (x.ticked ? 1 : 0) + (x.rounds != nil ? 1 : 0)
        }
        let before = progress(e)
        e.ensureSets(count)
        change(&e)
        draft.entries[key] = e
        if progress(e) > before { draft.lastDone = key }
        saveDraft()
    }

    func setWeight(_ weight: Double?, item: SessionItem, set index: Int, applyToLater: Bool = false) {
        guard weight?.isUsableAmount ?? true else { return }
        draft.setWeight(weight, key: item.key, set: index, setCount: item.sets, applyToLaterUnfinished: applyToLater)
        saveDraft()
    }

    // MARK: This week

    /// The five sessions of the current week and why each counts as done.
    var weekStatus: [(slot: Slot, status: Program.SlotStatus)] {
        var logged: [Slot: Date] = [:]
        for log in weekLogs where log.week == program.week {
            if let slot = Slot(rawValue: log.slot), (logged[slot] ?? .distantPast) < log.date { logged[slot] = log.date }
        }
        return Program.weekStatus(state: program, logged: logged)
    }

    /// Mark or unmark a session by hand (fixes a wrong done list).
    func setDone(_ slot: Slot, _ done: Bool) {
        setProgram(Program.setDone(slot, done, state: program))
        if !draft.hasWork { resetDraft() }
    }

    /// The Finish screen's "Go back": the week before it rolled over, with today's session done.
    func undoWeekAdvance(_ previous: ProgramState) {
        setProgram(previous)
        resetDraft()
    }

    /// Sessions logged in the current week count as done (used after picking a week).
    private func markLoggedThisWeek() {
        let slots = weekLogs.filter { $0.week == program.week }.compactMap { Slot(rawValue: $0.slot) }
        let fixed = Program.addingLogged(slots, state: program)
        if fixed != program { setProgram(fixed) }
    }

    // MARK: Coach

    /// What to beat today for this lift.
    func coachTarget(for item: SessionItem, in session: Session) -> String? {
        guard let id = item.exerciseID else { return nil }
        let open = nextOpenSet
        let set = open?.key == item.key ? open!.set : 0
        return CoachCues.target(item: item, record: lifts[id], weight: weight(for: item, set: set, in: session),
                                lightDay: session.isLightDay)
    }

    /// The call after a set; shown on the rest screens until the next set.
    func coachAfterSet(_ item: SessionItem, set index: Int, effort: CoachCues.Effort?, in session: Session) {
        let sets = entry(item.key).sets
        guard index < sets.count else { return }
        if let effort {
            update(item.key, sets: item.sets) { $0.rir = effort.rir }
        }
        let left = sets.prefix(activeSets(item)).enumerated().filter { $0.offset > index && !$0.element.isDone }.count
        let cue = CoachCues.afterSet(item: item, reps: sets[index].reps, weight: sets[index].weight, effort: effort,
                                     setsLeft: left, lightDay: session.isLightDay, gear: gear)
        coachCue = (item.key, cue)
        adjustUndo = nil
        // Live adjustment: the new weight goes straight onto the sets left (Undo puts them back).
        if adaptive.liveAdjust, let w = cue.newWeight {
            var before: [Int: Double?] = [:]
            for (i, s) in entry(item.key).sets.enumerated() where !s.isDone { before[i] = s.weight }
            applyCoachWeight()
            adjustUndo = (item.key, before)
            let why = w < (sets[index].weight ?? w) ? "Short of \(item.low)." : "Too easy."
            coachCue = (item.key, CoachCues.Cue(tone: cue.tone, text: "\(why) Rest of the sets: \(lb(w)) lb. Make it count.", newWeight: nil))
        }
    }

    /// Puts back the weights a live adjustment replaced.
    func undoAdjust() {
        guard let (key, weights) = adjustUndo, let item = session.item(key) else { return }
        update(key, sets: item.sets) { e in
            for (i, w) in weights where i < e.sets.count && !e.sets[i].isDone { e.sets[i].weight = w }
        }
        adjustUndo = nil
        coachCue = (key, CoachCues.Cue(tone: .steady, text: "Back to the planned weight. Your call: own it.", newWeight: nil))
    }

    /// The coach's "Use 240" button: later unfinished sets take the new weight.
    func applyCoachWeight() {
        guard let (key, cue) = coachCue, let w = cue.newWeight, let item = session.item(key) else { return }
        update(key, sets: item.sets) { e in
            for i in e.sets.indices where !e.sets[i].isDone { e.sets[i].weight = w }
        }
        coachCue = (key, CoachCues.Cue(tone: cue.tone, text: "Set to \(lb(w)) lb. Make it count.", newWeight: nil))
    }

    func clearCoachCue() {
        coachCue = nil
        adjustUndo = nil
    }

    /// Fills the item's later blank sets from a finished set.
    func carryForward(_ item: SessionItem, from index: Int) {
        draft.carryForward(key: item.key, from: index, setCount: item.sets)
        saveDraft()
    }

    // MARK: Remove, skip, all done

    func activeSets(_ item: SessionItem) -> Int { entry(item.key).activeSets(planned: item.sets) }

    func removeSet(_ item: SessionItem) {
        draft.removeSet(key: item.key, planned: item.sets)
        saveDraft()
    }

    func restoreSets(_ item: SessionItem) {
        draft.restoreSets(key: item.key)
        saveDraft()
    }

    func skip(_ item: SessionItem, reason: String?) {
        draft.skip(key: item.key, reason: reason)
        if reason == "Other", item.kind == .accessory, let id = item.exerciseID { noteTaste(id, .skipped) }
        if coachCue?.key == item.key { coachCue = nil }
        saveDraft()
    }

    func markAllDone(_ item: SessionItem) {
        draft.markAllDone(key: item.key, planned: item.sets, weight: suggestion(for: item, in: session).weight)
        saveDraft()
    }

    /// Finish's "log them": every unticked set on exercises not skipped counts as done.
    func markEverythingDone() {
        for item in session.items where item.isLift && entry(item.key).skipped == nil {
            draft.markAllDone(key: item.key, planned: item.sets, weight: suggestion(for: item, in: session).weight)
        }
        saveDraft()
    }

    /// Why this lift was skipped last time, if it was.
    func lastSkip(_ item: SessionItem) -> String? { item.exerciseID.flatMap { lifts[$0]?.lastSkip } }

    /// Swaps one item to a chosen exercise (the AI coach).
    func draftSwap(_ key: String, to exerciseID: String) {
        draft.pinAccessories(of: session)
        draft.swaps[key] = exerciseID
        draft.entries[key] = nil
        saveDraft()
    }

    func swap(_ item: SessionItem) {
        draft.swap(item.key, in: session, catalog: catalog, gear: gear)
        saveDraft()
    }

    /// "Add exercise": puts an exercise at the end of today's session.
    func addExtra(_ exerciseID: String) {
        draft.addExtra(exerciseID)
        saveDraft()
    }

    /// Several at once, in the order picked.
    func addExtras(_ exerciseIDs: [String]) {
        for id in exerciseIDs { draft.addExtra(id) }
        saveDraft()
    }

    func addExtraCardio(_ pick: CustomWorkout.CardioPick) {
        draft.addExtraCardio(pick)
        saveDraft()
    }

    func removeExtra(_ item: SessionItem) {
        if item.key.hasPrefix(SessionItem.extraCardioPrefix) {
            draft.removeExtraCardio(String(item.key.dropFirst(SessionItem.extraCardioPrefix.count)))
            saveDraft()
            return
        }
        guard let id = item.exerciseID else { return }
        if coachCue?.key == item.key { coachCue = nil }
        draft.removeExtra(id)
        saveDraft()
    }

    func setWarmWeight(_ weight: Double?, step index: Int, item key: String = "main") {
        guard weight?.isUsableAmount ?? true else { return }
        draft.setWarmWeight(weight, step: index, item: key)
        saveDraft()
    }

    func toggleWarmTick(_ index: Int, item key: String = "main") {
        draft.toggleWarmTick(index, item: key)
        saveDraft()
    }

    /// "Start workout": starts the clock (also used for heart rate and the WHOOP match).
    func startWorkout(at date: Date = Date()) {
        guard draft.startedAt == nil else { return }
        draft.startedAt = date
        saveDraft()
        RestTimer.shared.showWorkout()
    }

    /// WHOOP scored the session: save its strain and zones with the log.
    func attachWhoop(_ workout: WhoopWorkout, toLogAt date: Date) {
        let all = (try? context.fetch(FetchDescriptor<StoredLog>())) ?? []
        guard let log = all.first(where: { abs($0.date.timeIntervalSince(date)) < 1 }) else { return }
        var entries = Self.decode([String: LoggedItem].self, log.entries) ?? [:]
        if SessionHeart.read(entries)?.strain == workout.strain && workout.strain != nil { return }
        var heart = SessionHeart.read(entries) ?? SessionHeart(whoop: workout)
        heart.apply(workout)
        SessionHeart.write(heart, into: &entries)
        guard let data = Self.encode(entries) else { return }
        log.entries = data
        save()
        if let i = recentLogs.firstIndex(where: { abs($0.date.timeIntervalSince(date)) < 1 }) { recentLogs[i].heart = heart }
        heartLogs = all.compactMap { l in Self.heart(in: l).map { (week: l.week, heart: $0) } }
        heartPoints = all.compactMap { l in Self.heart(in: l).map { HeartTrends.Point(date: l.date, heart: $0) } }
    }

    /// Fills in WHOOP's numbers for past sessions saved without heart rate (last 120 days).
    /// Sessions WHOOP has nothing for are remembered so they aren't asked about again.
    func backfillWhoop(_ fetch: (Date, Date) async -> [WhoopWorkout]?, now: Date = Date()) async {
        let checkedKey = "whoop.backfillChecked"
        var checked = Set(UserDefaults.standard.stringArray(forKey: checkedKey) ?? [])
        let all = (try? context.fetch(FetchDescriptor<StoredLog>())) ?? []
        let missing = all.filter { log in
            log.date > now.addingTimeInterval(-120 * 86400)
                && Self.heart(in: log) == nil && !checked.contains(String(Int(log.date.timeIntervalSince1970)))
        }
        guard let first = missing.map(\.date).min(), let last = missing.map(\.date).max(),
              let workouts = await fetch(first.addingTimeInterval(-3 * 3600), last.addingTimeInterval(3600)) else { return }
        for log in missing {
            if let w = WhoopWorkout.match(workouts, finishedAt: log.date) {
                attachWhoop(w, toLogAt: log.date)
            } else if now.timeIntervalSince(log.date) > 86400 {
                // WHOOP scores within hours; after a day, nothing is coming.
                checked.insert(String(Int(log.date.timeIntervalSince1970)))
            }
        }
        UserDefaults.standard.set(Array(checked), forKey: checkedKey)
    }

    private static func heart(in log: StoredLog) -> SessionHeart? {
        guard !log.entries.isEmpty, let e = decode([String: LoggedItem].self, log.entries) else { return nil }
        return SessionHeart.read(e)
    }

    /// Zone 4-5 minutes per week in the running program, oldest first (last 8 weeks with any).
    var hardMinutesByWeek: [(label: String, minutes: Double)] {
        // Labelled by the date the week started: program weeks restart at 1 after a switch.
        let starts = Dictionary(weekLogs.map { ($0.week, $0.date) }, uniquingKeysWith: min)
        return SessionHeart.hardMinutesByWeek(heartLogs).suffix(8).map { w in
            let label = w.week == program.week ? "This wk"
                : starts[w.week].map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? "Wk \(displayWeek(w.week))"
            return (label: label, minutes: w.minutes)
        }
    }

    /// Clears today's logging but keeps the slot and readiness.
    func restartSession() {
        let custom = draft.custom
        draft = SessionDraft(slot: draft.slot, state: program, readiness: draft.readiness)
        draft.custom = custom
        saveDraft()
        RestTimer.shared.endWorkout()
    }

    /// The workout clock starts again from now; logged sets stay.
    func restartClock(at date: Date = Date()) {
        draft.startedAt = date
        draft.restStarts = nil
        draft.workEnds = nil
        saveDraft()
        RestTimer.shared.showWorkout()
    }

    /// The clock was started more than 6 hours ago (left running from another day).
    var workoutIsStale: Bool {
        guard let start = draft.startedAt else { return false }
        return Date().timeIntervalSince(start) > 6 * 3600
    }

    // MARK: Finishing

    /// `heart` gives the live heart rate recorded between two times (from the heart-rate monitor).
    func finish(now: Date = Date(), heart: ((Date, Date) -> HeartRate.Summary?)? = nil,
                recovery: (([Date]) -> Int?)? = nil, samples: (() -> [HeartRate.Sample])? = nil) -> FinishSummary {
        let started = draft.startedAt
        let heartSummary = started.flatMap { heart?($0, now) }
        let s = session
        var savedEntries = draft.entries
        // Ticked warm-up sets go with the session so their pounds count (never as work sets).
        for (k, warm) in warmUpLogged { savedEntries[k] = warm }
        for item in s.items { if let id = item.exerciseID, savedEntries[item.key] != nil { savedEntries[item.key]?.exerciseID = id } }
        SessionHeart.write(heartSummary.map(SessionHeart.init(live:)), into: &savedEntries)
        // Heart-rate recovery after the interval rounds (needs the live strap).
        if let ends = draft.workEnds, !ends.isEmpty, let drop = recovery?(ends), var h = SessionHeart.read(savedEntries) {
            h.recovery = drop
            SessionHeart.write(h, into: &savedEntries)
            recoveryLogs.append((date: now, bpm: drop))
        }
        // The whole workout's heart rate: graph, recovery between sets, drift, heart rate at pace.
        if let start = started, let all = samples?(), var h = SessionHeart.read(savedEntries) {
            let inside = all.filter { $0.date >= start && $0.date <= now }
            let trace = HeartTrends.trace(inside, from: start, to: now)
            h.trace = trace.isEmpty ? nil : trace
            let rests = (draft.restStarts ?? []).filter { $0 >= start }
            h.restDrop = HeartTrends.restDrop(inside, restStarts: rests)
            h.drift = HeartTrends.drift(inside, restStarts: rests)
            if let ends = draft.workEnds, !ends.isEmpty,
               let item = s.items.first(where: { draft.entries[$0.key]?.speed != nil }),
               let speed = draft.entries[item.key]?.speed,
               let bpm = HeartTrends.paceHeart(inside, workEnds: ends, workSeconds: item.intervalWork ?? 0) {
                h.pace = PaceHeart(name: item.name, speed: speed, incline: draft.entries[item.key]?.incline ?? 0, bpm: bpm)
            }
            SessionHeart.write(h, into: &savedEntries)
        }
        // Calories burned: from live heart rate, else from the workout's length (WHOOP's replaces it once scored).
        if let start = started {
            let weight = weighIns.last?.pounds ?? 185
            let years = age ?? 45
            if var h = SessionHeart.read(savedEntries), h.calories == nil {
                if let kcal = samples.flatMap({ Calories.fromHeart($0(), from: start, to: now, weightLb: weight, age: years) }) {
                    h.calories = kcal; h.calorieSource = .heart
                } else {
                    h.calories = Calories.fromMinutes(now.timeIntervalSince(start) / 60, weightLb: weight); h.calorieSource = .time
                }
                SessionHeart.write(h, into: &savedEntries)
            } else if SessionHeart.read(savedEntries) == nil {
                let minutes = min(180, now.timeIntervalSince(start) / 60)
                if minutes >= 5 {
                    SessionHeart.write(SessionHeart(calories: Calories.fromMinutes(minutes, weightLb: weight), source: .time), into: &savedEntries)
                }
            }
        }
        let paceNotes = adaptive.intervalPace ? progressPaces(session: s, date: now) : []
        let sessionPounds = SessionInsights.stats(session: s, entries: draft.entries).volume
            + Volume.of(entries: savedEntries.filter { WarmUp.isEntryKey($0.key) })
        let lastSame = lastPounds(title: s.title, before: now)
        sessionVolumes.append((date: now, pounds: sessionPounds, title: s.title))
        cacheVolume(sessionPounds, for: now)
        balanceCache = nil
        let result = Progression.progress(session: s, entries: draft.entries, lifts: lifts, date: now,
                                          runMinutes: program.runMinutes, catalog: catalog, adaptive: adaptive, gear: gear)
        let workout = Workouts.record(session: s, entries: draft.entries, startedAt: draft.startedAt,
                                      finishedAt: now, cardioMinutes: result.cardioMinutes)
        if let workout { Task { await HealthService.shared.save(workout) } }
        coachCue = nil
        let stats = SessionInsights.stats(session: s, entries: draft.entries)
        let records = SessionInsights.records(lifts: result.lifts, date: now).map { r in
            FinishSummary.PR(id: r.exerciseID, name: catalog.exercise(r.exerciseID)?.name ?? r.exerciseID,
                             weight: r.weight, reps: r.reps, e1RM: r.e1RM, gain: r.gain)
        }
        let withSkips = Progression.applySkips(session: s, entries: draft.entries, lifts: result.lifts)
        for (id, rec) in withSkips where rec != lifts[id] {
            saveLift(id, rec)
        }
        lifts = withSkips

        if result.cardioMinutes > 0 { addCardio(result.cardioMinutes, week: program.week) }

        context.insert(StoredLog(date: now, week: program.week, phase: s.week.phase.rawValue, slot: s.slot.rawValue,
                                 title: s.title, readiness: s.readiness.rawValue,
                                 cardioMinutes: result.cardioMinutes, entries: Self.encode(savedEntries) ?? Data()))
        let savedHeart = SessionHeart.read(savedEntries)
        if let h = savedHeart {
            heartLogs.insert((week: program.week, heart: h), at: 0)
            heartPoints.append(HeartTrends.Point(date: now, heart: h))
        }
        logs.insert(LogStamp(slot: s.slot, date: now), at: 0)
        weekLogs.insert((slot: s.slot.rawValue, week: program.week, date: now), at: 0)
        recentLogs.insert(RecentLog(date: now, title: s.title, week: program.week, heart: savedHeart), at: 0)
        recentLogs = Array(recentLogs.prefix(Tracking.recentSessionLimit))

        var state = program
        state.runMinutes = result.runMinutes
        if state.startDate == nil { state.startDate = now }
        let advance = Program.markDone(s.slot, state: state)
        let undo = advance.finishedWeek == nil ? nil : Program.setDone(s.slot, true, state: state)
        setProgram(advance.state)
        resetDraft()
        Nudges.schedule(CoachCues.nudge(after: now, next: nextSlot, name: slotName(nextSlot)))

        refreshWidget()
        let newMilestones = takeNewMilestones()
        let forecast = forecastTomorrow(sessionStrain: savedHeart?.strain, now: now)
        return FinishSummary(title: s.title, changes: result.changes, cardioMinutes: result.cardioMinutes,
                             weekMessage: advance.message, minutes: workout?.minutes, setsDone: stats.setsDone,
                             volume: sessionPounds, records: records, weekDone: program.doneCount, undoState: undo,
                             startedAt: started, finishedAt: now, heart: heartSummary, milestones: newMilestones,
                             paceNotes: paceNotes, recovery: SessionHeart.read(savedEntries)?.recovery,
                             lastPounds: lastSame, trace: SessionHeart.read(savedEntries)?.trace,
                             caloriesText: SessionHeart.read(savedEntries)?.caloriesText, forecast: forecast)
    }

    /// Skip marks a slot done with no log.
    @discardableResult
    func skip(_ slot: Slot) -> String? {
        let saved = adaptive.missedRescue ? rescueLift(for: slot) : nil
        let advance = Program.markDone(slot, state: program)
        setProgram(advance.state)
        if slot == draft.slot || !draft.isCurrent(for: program) { resetDraft() }
        if let saved, advance.finishedWeek == nil, draft.custom == nil {
            draft.rescues = Array(((draft.rescues ?? []) + [saved]).suffix(2))
            saveDraft()
        }
        return advance.message
    }

    @discardableResult
    func startNextWeek() -> String? {
        let advance = Program.startNextWeek(program)
        setProgram(advance.state)
        resetDraft()
        return advance.message
    }

    // MARK: Progress tab

    func addWeighIn(_ pounds: Double, date: Date = Date()) {
        guard pounds.isFinite, pounds > 0 else { return }
        weighIns = Tracking.adding(WeighIn(date: date, pounds: pounds), to: weighIns)
        syncWeighIns()
    }

    func removeWeighIn(_ entry: WeighIn) {
        weighIns.removeAll { $0 == entry }
        syncWeighIns()
    }

    func addWaist(_ inches: Double, date: Date = Date()) {
        guard inches.isFinite, inches > 0 else { return }
        waist = Tracking.adding(WaistEntry(date: date, inches: inches), to: waist)
        syncWaist()
    }

    func removeWaist(_ entry: WaistEntry) {
        waist.removeAll { $0 == entry }
        syncWaist()
    }

    // MARK: Plan controls

    /// Jump to week 1-12 within the current cycle. Clears done and the draft.
    func jump(toWeekInCycle n: Int) {
        setProgram(Program.jump(toWeekInCycle: n, state: program))
        resetDraft()
        markLoggedThisWeek()  // sessions already logged in that week count as done
    }

    /// Erases the program state and every log: lifts, sessions, cardio, weigh-ins and waist.
    func startOver() {
        // One by one (not a batch delete) so iCloud is told about each deletion;
        // otherwise erased records come back from iCloud on the next sync.
        deleteAll(StoredLift.self)
        deleteAll(StoredLog.self)
        deleteAll(StoredDraft.self)
        deleteAll(StoredCardioWeek.self)
        deleteAll(StoredWeighIn.self)
        deleteAll(StoredWaist.self)
        lifts = [:]
        logs = []
        weekLogs = []
        heartLogs = []
        heartPoints = []
        recoveryLogs = []
        sessionVolumes = []
        UserDefaults.standard.removeObject(forKey: "volume.cache")
        paces = [:]
        recentLogs = []
        cardioByWeek = [:]
        weighIns = []
        waist = []
        coachCue = nil
        // Hand-typed cardio was counted in the erased weekly totals.
        manualCardio = []
        saveManualCardio()
        setProgram(ProgramState(program: program.program, days: program.days))
        resetDraft()
    }

    // MARK: Import

    /// Nothing logged yet (offer the web app import).
    var isEmpty: Bool { lifts.isEmpty && logs.isEmpty && weighIns.isEmpty && waist.isEmpty }

    /// Replaces everything with the web app's data.
    func importWebData(_ r: Importer.Result) {
        startOver()
        for (id, rec) in r.lifts { saveLift(id, rec) }
        lifts = r.lifts
        weighIns = r.weighIns
        syncWeighIns()
        waist = r.waist
        syncWaist()
        for (week, minutes) in r.cardioByWeek { addCardio(minutes, week: week) }
        for log in r.logs {
            context.insert(StoredLog(date: log.date, week: log.week, phase: log.phase, slot: log.slot.rawValue,
                                     title: log.title, readiness: log.readiness, cardioMinutes: 0,
                                     entries: Self.encode(log.entries) ?? Data()))
        }
        let newestFirst = r.logs.sorted { $0.date > $1.date }
        sessionVolumes = r.logs.map { (date: $0.date, pounds: Volume.of(entries: $0.entries), title: $0.title) }.sorted { $0.date < $1.date }
        logs = newestFirst.map { LogStamp(slot: $0.slot, date: $0.date) }
        weekLogs = newestFirst.map { (slot: $0.slot.rawValue, week: $0.week, date: $0.date) }
        recentLogs = newestFirst.prefix(Tracking.recentSessionLimit).map { RecentLog(date: $0.date, title: $0.title, week: $0.week) }
        setProgram(r.program)
        resetDraft()
    }

    // MARK: Saving

    /// Makes stored weigh-ins match `weighIns` (adds new ones, deletes removed or trimmed ones).
    private func syncWeighIns() {
        var keep = weighIns
        for stored in (try? context.fetch(FetchDescriptor<StoredWeighIn>())) ?? [] {
            if let i = keep.firstIndex(of: WeighIn(date: stored.date, pounds: stored.pounds)) {
                keep.remove(at: i)
            } else {
                context.delete(stored)
            }
        }
        for new in keep { context.insert(StoredWeighIn(date: new.date, pounds: new.pounds)) }
        save()
    }

    private func syncWaist() {
        var keep = waist
        for stored in (try? context.fetch(FetchDescriptor<StoredWaist>())) ?? [] {
            if let i = keep.firstIndex(of: WaistEntry(date: stored.date, inches: stored.inches)) {
                keep.remove(at: i)
            } else {
                context.delete(stored)
            }
        }
        for new in keep { context.insert(StoredWaist(date: new.date, inches: new.inches)) }
        save()
    }

    private func deleteAll<T: PersistentModel>(_ type: T.Type) {
        for row in (try? context.fetch(FetchDescriptor<T>())) ?? [] { context.delete(row) }
    }

    private func resetDraft() {
        draft = SessionDraft(slot: nextSlot, state: program)
        // The plan finder's session cap carries into each new day.
        if adaptive.timeBox, let m = planMinutes { draft.timeBudget = m }
        saveDraft()
        RestTimer.shared.endWorkout()
    }

    private func setProgram(_ state: ProgramState) {
        program = state
        programModel.week = state.week
        programModel.doneSlots = state.storedDoneSlots
        programModel.startDate = state.startDate
        programModel.runMinutes = state.runMinutes
        save()
    }

    private func saveDraft() {
        draft.noteStart(at: Date())
        guard let data = Self.encode(draft) else { return }
        if let stored = (try? context.fetch(FetchDescriptor<StoredDraft>()))?.first {
            stored.json = data
            stored.updated = Date()
        } else {
            context.insert(StoredDraft(json: data))
        }
        save()
    }

    private func saveLift(_ id: String, _ rec: LiftRecord) {
        guard let data = Self.encode(rec) else { return }
        saveLiftRow(id, data)
    }

    private func saveLiftRow(_ id: String, _ data: Data) {
        let descriptor = FetchDescriptor<StoredLift>(predicate: #Predicate { $0.exerciseID == id })
        if let stored = (try? context.fetch(descriptor))?.first {
            stored.json = data
        } else {
            context.insert(StoredLift(exerciseID: id, json: data))
        }
    }

    private func addCardio(_ minutes: Int, week: Int) {
        let descriptor = FetchDescriptor<StoredCardioWeek>(predicate: #Predicate { $0.week == week })
        if let stored = (try? context.fetch(descriptor))?.first {
            stored.minutes += minutes
        } else {
            context.insert(StoredCardioWeek(week: week, minutes: minutes))
        }
        cardioByWeek[week, default: 0] += minutes
    }

    private static let logger = Logger(subsystem: "com.bdonz44.hybrid12", category: "store")

    private func save() {
        do {
            try context.save()
        } catch {
            Self.logger.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Nil when the value can't be encoded: callers keep what was stored rather than blanking it.
    private static func encode<T: Encodable>(_ value: T) -> Data? {
        let data = SafeJSON.encode(value)
        if data == nil { logger.error("Could not encode \(String(describing: T.self), privacy: .public)") }
        return data
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) -> T? {
        SafeJSON.decode(type, data)
    }

    #if DEBUG
    /// Sample data for simulator screenshots (launch argument `-seedDemo`). Debug builds only.
    func seedDemo(now: Date = Date()) {
        startOver()
        let d: TimeInterval = 86400
        for (i, lb) in [246.0, 245.2, 244.6, 243.0, 242.4, 241.8, 240.6].enumerated() {
            addWeighIn(lb, date: now.addingTimeInterval(Double(i - 6) * 4 * d))
        }
        addWaist(42.5, date: now.addingTimeInterval(-21 * d))
        addWaist(41.75, date: now.addingTimeInterval(-7 * d))
        func rec(_ id: String, _ weights: [Double], reps: Int = 5) -> LiftRecord {
            let history = weights.enumerated().map { i, w in
                HistoryEntry(date: now.addingTimeInterval(Double(i - weights.count) * 7 * d), weight: w, reps: reps, targetHi: reps)
            }
            return LiftRecord(exerciseID: id, workingWeight: weights.last.map { $0 + 5 }, history: history, firstWeight: weights.first)
        }
        let seeded = [rec("squat", [205, 215, 225]), rec("bench", [165, 170, 175]), rec("ohp", [95, 100, 100]),
                      rec("deadlift", [255, 265, 275]), rec("kbswing", [35, 50], reps: 15)]
        for r in seeded { lifts[r.exerciseID] = r; saveLift(r.exerciseID, r) }
        setProgram(ProgramState(week: 3, doneSlots: ["B", "C"], startDate: now.addingTimeInterval(-16 * d), runMinutes: 30))
        addCardio(95, week: 2)
        addCardio(40, week: 3)
        for (i, slot) in [Slot.C, .B, .E, .D, .A].enumerated() {
            let date = now.addingTimeInterval(Double(-i - 1) * 1.6 * d)
            let title = Program.plan(slot).name
            let week = i < 2 ? 3 : 2
            context.insert(StoredLog(date: date, week: week, phase: 0, slot: slot.rawValue, title: title,
                                     readiness: "normal", cardioMinutes: 0, entries: Data()))
            logs.append(LogStamp(slot: slot, date: date))
            recentLogs.append(RecentLog(date: date, title: title, week: week))
        }
        resetDraft()
    }
    #endif
}

// MARK: Adaptive settings

extension AppStore {
    private static let adaptiveKey = "adaptiveSettings"

    /// Effort-based progression starts on: the Easy / Solid / Grinder buttons already feed it.
    static func loadAdaptive() -> AdaptiveSettings {
        if let data = UserDefaults.standard.data(forKey: adaptiveKey),
           let saved = try? JSONDecoder().decode(AdaptiveSettings.self, from: data) {
            return saved
        }
        return .starting
    }

    static func saveAdaptive(_ settings: AdaptiveSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: adaptiveKey)
        }
    }
}

// MARK: - Adaptive features (Nov 27)

extension AppStore {
    // MARK: 5. Muscle balancing

    /// Hard sets per muscle in the 7 days before today (logs only, not today's session).
    func setsBeforeToday(now: Date = Date()) -> [Muscle: Double] {
        let day = Self.dayKey(now)
        if let c = balanceCache, c.day == day { return c.sets }
        let today = Calendar.current.startOfDay(for: now)
        let from = today.addingTimeInterval(-7 * 86400)
        let stored = (try? context.fetch(FetchDescriptor<StoredLog>(predicate: #Predicate { $0.date >= from && $0.date < today }))) ?? []
        var done: [(exerciseID: String, sets: Int)] = []
        for log in stored {
            guard let entries = Self.decode([String: LoggedItem].self, log.entries), let slot = Slot(rawValue: log.slot) else { continue }
            var rebuilt: Session? = nil
            if entries.contains(where: { !$0.key.hasPrefix("_") && $0.value.exerciseID == nil }) {
                var ctx = SessionDraft(slot: slot, state: program).context(for: program)
                ctx.week = log.week
                ctx.gear = gear
                rebuilt = SessionBuilder.build(slot: slot, context: ctx, catalog: catalog)
            }
            done += MuscleMap.done(entries: entries, session: rebuilt)
        }
        let sets = MuscleMap.sets(done, catalog: catalog)
        balanceCache = (day, sets)
        return sets
    }

    /// What muscle balancing added to today's session (shown on Today).
    var balanceNotes: [String] {
        guard adaptive.muscleBalance else { return [] }
        var built = SessionBuilder.build(slot: draft.slot, context: draft.context(for: program), catalog: catalog)
        return MuscleBalance.boost(&built, weekSets: setsBeforeToday(), catalog: catalog)
    }

    // MARK: 2. Recovery picks the day

    /// Red recovery and today's session not started: put the easier day first.
    func pickDayForRecovery() {
        guard adaptive.recoveryPicksDay, !draft.hasAnyInput, draft.startedAt == nil,
              UserDefaults.standard.string(forKey: "slotChosenDay") != Self.dayKey(Date()) else { return }
        let plain = Program.nextSlot(state: program, logs: logs, now: Date())
        let pick = nextPick
        // Only when today shows the plain next session (not one picked by hand).
        guard pick.note != nil, pick.slot != draft.slot, draft.slot == plain else { return }
        draft = SessionDraft(slot: pick.slot, state: program, readiness: draft.readiness)
        saveDraft()
    }

    // MARK: 1. Interval paces

    func pace(for item: SessionItem) -> PaceRecord? { paces[item.name] }

    /// At Finish: each paced interval's speed and incline set next time's target.
    fileprivate func progressPaces(session s: Session, date: Date) -> [String] {
        var notes: [String] = []
        for item in s.items where IntervalPace.tracks(item) {
            guard let e = draft.entries[item.key], e.speed != nil || e.incline != nil else { continue }
            let planned = item.rounds ?? 0
            let rounds = e.rounds ?? (e.ticked ? planned : 0)
            let (rec, note) = IntervalPace.next(after: paces[item.name], name: item.name, speed: e.speed, incline: e.incline,
                                                rounds: rounds, planned: planned, rating: e.runRating, date: date)
            paces[item.name] = rec
            if let data = Self.encode(rec) { saveLiftRow(IntervalPace.storePrefix + item.name, data) }
            if let note { notes.append(note) }
        }
        return notes
    }

    // MARK: 9. Heart-rate recovery

    /// The round timer calls this as each work round ends.
    func noteWorkEnd(_ date: Date = Date()) {
        draft.workEnds = (draft.workEnds ?? []) + [date]
        saveDraft()
    }

    var latestRecovery: (date: Date, bpm: Int)? { recoveryLogs.last }

    // MARK: 4. VO2 max

    var vo2Readings: [VO2Reading] { (vo2Manual + vo2Health).sorted { $0.date < $1.date } }
    var latestVO2: VO2Reading? { vo2Readings.last }

    private var vo2Manual: [VO2Reading] {
        get { access(keyPath: \.vo2Readings); return Self.load([VO2Reading].self, key: "fitness.vo2") ?? [] }
        set { withMutation(keyPath: \.vo2Readings) { Self.store(newValue, key: "fitness.vo2") } }
    }

    private var vo2Health: [VO2Reading] {
        get { access(keyPath: \.vo2Readings); return Self.load([VO2Reading].self, key: "fitness.vo2Health") ?? [] }
        set { withMutation(keyPath: \.vo2Readings) { Self.store(newValue, key: "fitness.vo2Health") } }
    }

    /// A 12-minute run test. False when the distance isn't believable.
    @discardableResult
    func logCooper(miles: Double, date: Date = Date()) -> Bool {
        guard let v = Fitness.cooper(miles: miles) else { return false }
        vo2Manual.append(VO2Reading(date: date, value: v, source: "12-minute test"))
        return true
    }

    func removeVO2(_ r: VO2Reading) { vo2Manual.removeAll { $0.id == r.id } }

    /// Apple Health's VO2 max readings (WHOOP, a watch...). Asked once from the Progress card, then daily.
    var healthVO2Connected: Bool { UserDefaults.standard.bool(forKey: "fitness.healthVO2") }

    func refreshHealthVO2(force: Bool = false, _ fetch: () async -> [VO2Reading]?) async {
        guard force || healthVO2Connected else { return }
        let key = "fitness.vo2Fetched"
        if !force, let last = UserDefaults.standard.object(forKey: key) as? Date, Date().timeIntervalSince(last) < 20 * 3600 { return }
        guard let list = await fetch() else { return }
        UserDefaults.standard.set(true, forKey: "fitness.healthVO2")
        UserDefaults.standard.set(Date(), forKey: key)
        vo2Health = list.filter { $0.value.isFinite && $0.value > 10 && $0.value < 90 }
    }

    // MARK: 10. Goals

    var goal: Goal? {
        get { access(keyPath: \.goal); return Self.load(Goal.self, key: "goal") }
        set {
            withMutation(keyPath: \.goal) {
                if let newValue { Self.store(newValue, key: "goal") } else { UserDefaults.standard.removeObject(forKey: "goal") }
            }
        }
    }

    /// Where you are now for a goal of this kind.
    func goalValue(_ kind: Goal.Kind, liftID: String?) -> Double? {
        switch kind {
        case .vo2Max: return latestVO2?.value
        case .bodyweight: return weighIns.last?.pounds
        case .lift: return liftID.flatMap { Suggestions.best1RM(lifts[$0]) }.map { (Suggestions.round5($0)) }
        }
    }

    var goalStatus: GoalPlanner.Status? {
        guard let g = goal else { return nil }
        return GoalPlanner.status(g, current: goalValue(g.kind, liftID: g.liftID), now: Date())
    }

    var goalPlan: [GoalPlanner.Block] {
        guard let g = goal else { return [] }
        return GoalPlanner.plan(g, current: program.program, weeksLeftInBlock: program.length - program.weekInBlock + 1, now: Date())
    }

    // MARK: 6. Next block

    /// From week 10 of a 12-week block: what to run next, and why.
    var nextBlock: (program: ProgramID, reason: String)? {
        let wk = program.weekInBlock
        guard wk >= max(1, program.length - 2) else { return nil }
        return GoalPlanner.nextBlock(after: program.program, goal: goal, results: blockResults,
                                     aboveGoalWeight: nutritionSettings.goalWeight.map { (weighIns.last?.pounds ?? 0) > $0 + 1 } ?? true)
    }

    /// How this 12-week block went: sessions done, weight, main lifts, fitness.
    var blockResults: GoalPlanner.BlockResults {
        let blockStartWeek = program.week - (program.weekInBlock - 1)
        let inBlock = weekLogs.filter { $0.week >= blockStartWeek && $0.week <= program.week && $0.slot != Slot.R.rawValue }
        let weeks = max(1, program.week - blockStartWeek + 1)
        let adherence = min(1, Double(inBlock.count) / Double(weeks * program.order.count))
        let since = inBlock.map(\.date).min() ?? Date().addingTimeInterval(-Double(weeks) * 7 * 86400)
        let w = weighIns.filter { $0.date >= since }
        let weight = (w.first?.pounds).flatMap { f in w.last.map { ($0.pounds - f) / f * 100 } }
        var changes: [Double] = []
        for id in ["squat", "bench", "deadlift", "ohp"] {
            let h = (lifts[id]?.history ?? []).filter { $0.date >= since }.compactMap { e -> Double? in
                guard let wt = e.weight, let r = e.reps, wt > 0, r > 0 else { return nil }
                return Suggestions.e1RM(weight: wt, reps: r)
            }
            if let f = h.first, let l = h.last, h.count >= 2, f > 0 { changes.append((l - f) / f * 100) }
        }
        let strength = changes.isEmpty ? nil : changes.reduce(0, +) / Double(changes.count)
        let vo2 = Fitness.change(vo2Readings.map { (date: $0.date, value: $0.value) }, days: 120, now: Date())
        let hrr = Fitness.change(recoveryLogs.filter { $0.date >= since }.map { (date: $0.date, value: Double($0.bpm)) }, days: 120, now: Date())
        return GoalPlanner.BlockResults(adherence: adherence, weightChangePct: weight, strengthChangePct: strength,
                                        fitnessChange: vo2 ?? hrr)
    }

    // MARK: 11. Coach memory

    var coachNotes: [CoachMemoryNote] {
        get { access(keyPath: \.coachNotes); return Self.load([CoachMemoryNote].self, key: "coach.notes") ?? [] }
        set { withMutation(keyPath: \.coachNotes) { Self.store(newValue, key: "coach.notes") } }
    }

    /// The coach's "remember" tool.
    func remember(_ text: String) -> String {
        let before = coachNotes.count
        coachNotes = CoachMemory.adding(text, to: coachNotes, date: Date())
        return coachNotes.count >= before ? "Noted: \(text)" : "Nothing to note."
    }

    func forget(_ note: CoachMemoryNote) { coachNotes.removeAll { $0.id == note.id } }

    /// Notes plus lifts skipped last time (from the logs), for the coach's context.
    var coachMemoryLine: String? {
        let skips = lifts.values.compactMap { rec in
            rec.lastSkip.map { (name: catalog.exercise(rec.exerciseID)?.name ?? rec.exerciseID, reason: $0) }
        }.sorted { $0.name < $1.name }
        return CoachMemory.context(coachNotes, skips: skips)
    }

    // MARK: Small saved values (this phone)

    fileprivate static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { SafeJSON.decode(type, $0) }
    }

    fileprivate static func store<T: Encodable>(_ value: T, key: String) {
        if let d = SafeJSON.encode(value) { UserDefaults.standard.set(d, forKey: key) }
    }
}

// MARK: - Pain map, forecasts, fitness age, Lock Screen workout (Nov 28)

extension AppStore {
    // MARK: Pain map

    var soreSpots: [SoreSpot] {
        get { access(keyPath: \.soreSpots); return Self.load([SoreSpot].self, key: "pain.spots") ?? [] }
        set { withMutation(keyPath: \.soreSpots) { Self.store(newValue, key: "pain.spots") } }
    }

    func toggleSore(_ area: BodyArea) {
        if soreSpots.contains(where: { $0.area == area }) {
            soreSpots.removeAll { $0.area == area }
        } else {
            soreSpots.append(SoreSpot(area: area, since: Date()))
            noteSoreReport(area)
            coachNotes = CoachMemory.adding("\(area.name) sore (from \(Date().formatted(.dateTime.month(.abbreviated).day())))",
                                            to: coachNotes, date: Date())
        }
    }

    enum SoreAnswer { case better, same, worse }

    /// The every-3-days check: better clears it, same or worse keeps training around it.
    func checkSore(_ area: BodyArea, _ answer: SoreAnswer) {
        guard let i = soreSpots.firstIndex(where: { $0.area == area }) else { return }
        if answer == .better {
            soreSpots.remove(at: i)
        } else {
            soreSpots[i].lastCheck = Date()
        }
    }

    var soreToCheck: SoreSpot? { soreSpots.first { PainMap.needsCheck($0, now: Date()) } }

    /// What the pain map changed in today's session.
    var painNotes: [String] {
        let sore = Set(soreSpots.map(\.area))
        guard !sore.isEmpty else { return [] }
        var built = SessionBuilder.build(slot: draft.slot, context: draft.context(for: program), catalog: catalog)
        return PainMap.adjust(&built, sore: sore, keep: Set(draft.entries.filter { $0.value.hasCompletedWork }.keys),
                              catalog: catalog, gear: gear)
    }

    // MARK: Forecasts

    /// The lift history page's projection (next round number at the recent pace), for any lift.
    func forecast(_ exerciseID: String) -> (target: Double, date: Date)? {
        let stats = LiftStats(lifts[exerciseID])
        return HomeInsights.projection(stats.sessions.map { ($0.date, $0.e1RM) }, now: Date())
    }

    /// For a lift goal: when the trend reaches the target.
    var goalForecast: Date? {
        guard let g = goal, g.kind == .lift, let id = g.liftID else { return nil }
        return Forecast.date(lifts[id], reaching: g.target, now: Date())
    }

    // MARK: Fitness age

    var fitnessAge: Int? {
        guard let age, let vo2 = latestVO2?.value else { return nil }
        var tiers: [Double] = []
        if let bw = weighIns.last?.pounds {
            for id in StrengthStandards.lifts {
                guard let best = Suggestions.best1RM(lifts[id]) else { continue }
                let st = StrengthStandards.standing(id, e1RM: best, bodyweight: bw, age: age)
                if let t = st.tier, let i = StrengthStandards.tiers.firstIndex(of: t) { tiers.append(Double(i)) }
            }
        }
        let tier = tiers.isEmpty ? nil : tiers.reduce(0, +) / Double(tiers.count)
        return Fitness.fitnessAge(vo2: vo2, age: age, strengthTier: tier, recovery: latestRecovery?.bpm)
            .map { $0 + Longevity.ageNudge(longevityTests.last) }
    }

    // MARK: Lock Screen workout

    /// The Lock Screen "Done" button: ticks the next lift set and starts its rest.
    func tickNextFromLockScreen() {
        let s = session
        guard let open = nextOpenSet, let item = s.item(open.key), item.isLift else { return }
        SetTick.toggle(item, set: open.set, in: s, store: self, timer: RestTimer.shared)
    }

    var lockScreenWorkoutActive: Bool { adaptive.lockScreenWorkout && draft.startedAt != nil }
}

// MARK: - Pounds lifted (Nov 28)

extension AppStore {
    /// Each log's pounds, worked out once and remembered (keyed by the log's time).
    fileprivate func loadVolumes(_ logs: [StoredLog]) -> [(date: Date, pounds: Double, title: String)] {
        var cache = UserDefaults.standard.dictionary(forKey: "volume.cache") as? [String: Double] ?? [:]
        var changed = false
        var out: [(date: Date, pounds: Double, title: String)] = []
        for log in logs {   // includes workouts you built (slot R); runs come to 0
            let key = String(Int(log.date.timeIntervalSince1970))
            if let v = cache[key] { out.append((log.date, v, log.title)); continue }
            guard let entries = Self.decode([String: LoggedItem].self, log.entries) else { continue }
            var highs: [String: Int] = [:]
            let needsHighs = entries.values.contains { $0.sets.contains { $0.isDone && $0.reps == nil && $0.plannedReps == nil } }
            if needsHighs, let slot = Slot(rawValue: log.slot) {
                var ctx = SessionDraft(slot: slot, state: program).context(for: program)
                ctx.week = log.week
                ctx.gear = gear
                for item in SessionBuilder.build(slot: slot, context: ctx, catalog: catalog).items { highs[item.key] = item.high }
            }
            let v = Volume.of(entries: entries) { highs[$0] }
            cache[key] = v
            changed = true
            out.append((log.date, v, log.title))
        }
        if changed { UserDefaults.standard.set(cache, forKey: "volume.cache") }
        return out.sorted { $0.date < $1.date }
    }

    fileprivate func cacheVolume(_ pounds: Double, for date: Date) {
        var cache = UserDefaults.standard.dictionary(forKey: "volume.cache") as? [String: Double] ?? [:]
        cache[String(Int(date.timeIntervalSince1970))] = pounds
        UserDefaults.standard.set(cache, forKey: "volume.cache")
    }

    var poundsLifetime: Double { sessionVolumes.reduce(0) { $0 + $1.pounds } }
    var poundsByWeek: [(start: Date, pounds: Double)] {
        Volume.byWeek(sessionVolumes.map { (date: $0.date, pounds: $0.pounds) }, now: Date(), weeks: 12)
    }
    var poundsThisWeek: Double { poundsByWeek.last?.pounds ?? 0 }
    var poundsLastWeek: Double { poundsByWeek.dropLast().last?.pounds ?? 0 }
    var bestSessionPounds: (date: Date, pounds: Double)? {
        sessionVolumes.max { $0.pounds < $1.pounds }.map { (date: $0.date, pounds: $0.pounds) }
    }

    /// Pounds the last time this session (same title) was done, before `date`. Nil for 0 or never.
    func lastPounds(title: String, before date: Date = Date()) -> Double? {
        sessionVolumes.last { $0.title == title && $0.date < date && $0.pounds > 0 }?.pounds
    }

    /// Pounds for the log finished at `date` (recent sessions list).
    func pounds(at date: Date) -> Double? {
        sessionVolumes.first { abs($0.date.timeIntervalSince(date)) < 1 }?.pounds
    }

    /// Today's session so far, and the last time you did it.
    var poundsNow: (now: Double, last: Double?) {
        let s = session
        let warm = Volume.of(entries: warmUpLogged)
        return (SessionInsights.stats(session: s, entries: draft.entries).volume + warm, lastPounds(title: s.title))
    }
}

// MARK: - Build your own workout (Nov 28)

extension AppStore {
    /// Workouts you built and saved (this phone).
    var customWorkouts: [CustomWorkout] {
        get { access(keyPath: \.customWorkouts); return Self.load([CustomWorkout].self, key: "custom.workouts") ?? [] }
        set { withMutation(keyPath: \.customWorkouts) { Self.store(newValue, key: "custom.workouts") } }
    }

    func saveCustom(_ w: CustomWorkout) {
        if let i = customWorkouts.firstIndex(where: { $0.id == w.id }) { customWorkouts[i] = w } else { customWorkouts.append(w) }
    }

    func deleteCustom(_ w: CustomWorkout) { customWorkouts.removeAll { $0.id == w.id } }

    /// Today's session becomes this workout (an extra: it never counts toward the week).
    func startCustom(_ w: CustomWorkout) {
        RestTimer.shared.endWorkout()
        coachCue = nil
        draft = SessionDraft(slot: .R, state: program, readiness: draft.readiness)
        draft.custom = w
        saveDraft()
    }

    /// Back to the program's next session.
    func leaveCustom() {
        guard draft.custom != nil else { return }
        resetDraft()
    }
}

// MARK: - Weekly check-in (Nov 28)

extension AppStore {
    var checkIns: [WeeklyCheckIn] {
        get { access(keyPath: \.checkIns); return Self.load([WeeklyCheckIn].self, key: "checkins") ?? [] }
        set { withMutation(keyPath: \.checkIns) { Self.store(Array(newValue.suffix(60)), key: "checkins") } }
    }

    /// This program week's answers, if given.
    var currentCheckIn: WeeklyCheckIn? { checkIns.last { $0.week == program.week } }

    /// What this week's answers do to every session (normal when off or not answered).
    var weekAdjust: WeekAdjust {
        guard adaptive.weeklyCheckIn, let c = currentCheckIn else { return .normal }
        return CheckIn.adjust(c)
    }

    /// Ask until answered or skipped for this week.
    var needsCheckIn: Bool {
        adaptive.weeklyCheckIn && currentCheckIn == nil
            && !UserDefaults.standard.bool(forKey: "checkin.skipped.\(program.week)")
    }

    func saveCheckIn(sleep: Int, stress: Int, soreness: Int) {
        checkIns.removeAll { $0.week == program.week }
        checkIns.append(WeeklyCheckIn(week: program.week, sleep: sleep, stress: stress, soreness: soreness, date: Date()))
    }

    func skipCheckIn() {
        withMutation(keyPath: \.checkIns) { UserDefaults.standard.set(true, forKey: "checkin.skipped.\(program.week)") }
    }
}

// MARK: - Load-sized finishers and weight-trend volume (Nov 28)

extension AppStore {
    /// Today calls this every 30 seconds or so with the session's heart-rate zones.
    func setLiveLoad(start: Date, zoneSeconds: [Double]?) {
        guard let z = zoneSeconds else { return }
        let load = SessionLoad.edwards(z)
        if let l = liveLoad, l.start == start, abs(l.load - load) < 5 { return }   // small changes don't re-render
        liveLoad = (start, load)
    }

    /// Weight trend (last 28 days) → accessory volume.
    var trendCall: TrendVolume.Call {
        let rate = Nutrition.advice(weighIns: weighIns, settings: nutritionSettings, now: Date()).ratePerWeek
        return TrendVolume.call(ratePerWeek: rate, bodyweight: weighIns.last?.pounds)
    }

    /// Notes for Today: why the finisher or accessory sets changed.
    var loadNotes: [String] {
        guard draft.custom == nil else { return [] }
        var out: [String] = []
        var built = SessionBuilder.build(slot: draft.slot, context: draft.context(for: program), catalog: catalog)
        let keep = Set(draft.entries.filter { $0.value.hasCompletedWork }.keys)
        if adaptive.trendVolume, let n = TrendVolume.apply(trendCall, to: &built, keep: keep) { out.append(n) }
        if adaptive.loadFinisher, let l = liveLoad, l.start == draft.startedAt,
           let n = SessionLoad.sizeFinisher(&built, load: l.load, target: SessionLoad.target(recovery: recoveryToday), keep: keep) {
            out.append(n)
        }
        return out
    }
}

// MARK: - Customizable Home and Progress (Nov 28)

extension AppStore {
    var homeLayout: ScreenLayout {
        get { access(keyPath: \.homeLayout); return layout("layout.home", Layouts.home) }
        set { withMutation(keyPath: \.homeLayout) { Self.store(newValue, key: "layout.home") } }
    }

    var progressLayout: ScreenLayout {
        get { access(keyPath: \.progressLayout); return layout("layout.progress", Layouts.progress) }
        set { withMutation(keyPath: \.progressLayout) { Self.store(newValue, key: "layout.progress") } }
    }

    private func layout(_ key: String, _ cards: [LayoutCard]) -> ScreenLayout {
        (Self.load(ScreenLayout.self, key: key) ?? ScreenLayout(order: [])).fitted(to: cards.map(\.id))
    }
}

// MARK: - Research features (Nov 28)

extension AppStore {
    // MARK: Missed-session rescue and short weeks

    /// The main lift of a session, to save when it's skipped.
    fileprivate func rescueLift(for slot: Slot) -> RescueLift? {
        let built = SessionBuilder.build(slot: slot, context: SessionDraft(slot: slot, state: program).context(for: program), catalog: catalog)
        return Rescue.lift(from: built)
    }

    /// "Only N days this week": the other open sessions are skipped; their main lifts come along (up to 2).
    func shortenWeek(to count: Int) -> String {
        let open = program.order.filter { !program.isDone($0) }
        let keep = Rescue.keep(open, count: count) { slot in
            SessionBuilder.build(slot: slot, context: SessionDraft(slot: slot, state: program).context(for: program), catalog: catalog)
                .items.contains { $0.kind == .main }
        }
        let dropped = open.filter { !keep.contains($0) }
        guard !dropped.isEmpty else { return "Nothing to drop: \(open.count) sessions left this week." }
        let saved = dropped.compactMap { rescueLift(for: $0) }
        var state = program
        for slot in dropped { state = Program.setDone(slot, true, state: state) }
        setProgram(state)
        if !draft.hasAnyInput { resetDraft() }
        if adaptive.missedRescue, !saved.isEmpty {
            draft.rescues = Array(((draft.rescues ?? []) + saved).suffix(2))
            saveDraft()
        }
        return "This week: \(keep.map { program.slotName($0) }.joined(separator: ", "))." + (saved.isEmpty ? "" : " Main lifts from the others come along.")
    }

    // MARK: Steps

    var healthStepsConnected: Bool { UserDefaults.standard.bool(forKey: "health.steps") }
    var stepsByDay: [String: Int] {
        get { access(keyPath: \.stepsByDay); return Self.load([String: Int].self, key: "health.stepsByDay") ?? [:] }
        set { withMutation(keyPath: \.stepsByDay) { Self.store(newValue, key: "health.stepsByDay") } }
    }
    var stepsToday: Int? { stepsByDay[Habits.dayKey(Date())] }
    /// "whoop" once WHOOP has sent steps; then Apple Health steps are no longer used.
    var stepsFromWhoop: Bool { UserDefaults.standard.string(forKey: "steps.source") == "whoop" }

    /// WHOOP steps (per WHOOP day). Replace Apple Health steps for every day WHOOP has.
    func refreshWhoopSteps(today: Int?, _ fetch: () async -> [Date: Int]?) async {
        var out = stepsByDay
        let key = "whoop.stepsFetched"
        let stale = (UserDefaults.standard.object(forKey: key) as? Date).map { Date().timeIntervalSince($0) > 3600 } ?? true
        if stale, let days = await fetch() {
            UserDefaults.standard.set(Date(), forKey: key)
            for (d, n) in days { out[Habits.dayKey(d)] = n }
            UserDefaults.standard.set("whoop", forKey: "steps.source")
        }
        if let today {
            out[Habits.dayKey(Date())] = today
            UserDefaults.standard.set("whoop", forKey: "steps.source")
        }
        if out != stepsByDay { stepsByDay = out }
    }
    static let stepsTarget = 8000

    func refreshSteps(force: Bool = false, _ fetch: () async -> [Date: Int]?) async {
        guard force || healthStepsConnected, !stepsFromWhoop else { return }
        let key = "health.stepsFetched"
        if !force, let last = UserDefaults.standard.object(forKey: key) as? Date, Date().timeIntervalSince(last) < 300 { return }
        guard let days = await fetch() else { return }
        UserDefaults.standard.set(true, forKey: "health.steps")
        UserDefaults.standard.set(Date(), forKey: key)
        var out: [String: Int] = [:]
        for (d, n) in days { out[Habits.dayKey(d)] = n }
        stepsByDay = out
    }

    // MARK: Habit tags

    var habitLog: [String: [Habit]] {
        get { access(keyPath: \.habitLog); return Self.load([String: [Habit]].self, key: "habits") ?? [:] }
        set { withMutation(keyPath: \.habitLog) { Self.store(newValue.filter { !$0.value.isEmpty }, key: "habits") } }
    }

    /// Before noon the tags are for last night; after, for tonight.
    var habitDay: Date { Calendar.current.component(.hour, from: Date()) < 12 ? Date().addingTimeInterval(-86400) : Date() }

    func toggleHabit(_ h: Habit) {
        let key = Habits.dayKey(habitDay)
        var tags = habitLog[key] ?? []
        if let i = tags.firstIndex(of: h) { tags.remove(at: i) } else { tags.append(h) }
        habitLog[key] = tags
    }

    var habitEffects: [(habit: Habit, diff: Int)] { Habits.effects(habitLog, days: whoopDays) }

    // MARK: Longevity tests

    var longevityTests: [LongevityTest] {
        get { access(keyPath: \.longevityTests); return Self.load([LongevityTest].self, key: "longevity") ?? [] }
        set { withMutation(keyPath: \.longevityTests) { Self.store(newValue, key: "longevity") } }
    }

    // MARK: Zone 2 dose this week

    var zoneWeek: (easy: Double, moderate: Double, hard: Double, easyShare: Double?) {
        var zones = heartLogs.filter { $0.week == program.week }.map(\.heart.zoneSeconds)
        let logDates = logs.map(\.date)
        zones += whoopWorkouts.filter { $0.start >= weekStartedAt && WhoopCardio.counts($0, sessionsFinished: logDates) }.map(\.zoneSeconds)
        return Polarized.summary(zones)
    }

    // MARK: Backup and export

    /// Everything kept on this phone (settings, goals, notes, tests, layouts...) plus chest/arm measurements.
    func makeBackup() -> URL? {
        guard let domain = Bundle.main.bundleIdentifier.flatMap({ UserDefaults.standard.persistentDomain(forName: $0) }) else { return nil }
        var root: [String: Any] = ["version": 1, "date": Date(), "defaults": domain]
        if let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
           let m = try? Data(contentsOf: base.appendingPathComponent("Progress/measurements.json")) {
            root["measurements"] = m
        }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0) else { return nil }
        let name = "Hybrid12-backup-\(Habits.dayKey(Date())).plist"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try data.write(to: url, options: .atomic) } catch { return nil }
        return url
    }

    /// Puts a backup back. The app needs a fresh start afterwards to read it all.
    func restoreBackup(from url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let defaults = root["defaults"] as? [String: Any] else { return false }
        for (k, v) in defaults where !k.hasPrefix("Apple") && !k.hasPrefix("NS") { UserDefaults.standard.set(v, forKey: k) }
        if let m = root["measurements"] as? Data,
           let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let folder = base.appendingPathComponent("Progress", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? m.write(to: folder.appendingPathComponent("measurements.json"), options: .atomic)
        }
        return true
    }

    /// Every logged set as a spreadsheet: date, session, week, exercise, set, weight, reps.
    func workoutsCSV() -> URL? {
        let all = (try? context.fetch(FetchDescriptor<StoredLog>(sortBy: [SortDescriptor(\.date)]))) ?? []
        var rows = ["date,session,week,exercise,set,weight_lb,reps"]
        let f = ISO8601DateFormatter()
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        for log in all {
            guard let entries = Self.decode([String: LoggedItem].self, log.entries) else { continue }
            for (key, item) in entries.sorted(by: { $0.key < $1.key }) where key != SessionHeart.entryKey {
                let name = WarmUp.isEntryKey(key) ? "Warm-up" : item.exerciseID.flatMap { catalog.exercise($0)?.name } ?? key
                for (i, s) in item.sets.enumerated() where s.isDone {
                    rows.append([f.string(from: log.date), q(log.title), String(log.week), q(name), String(i + 1),
                                 s.weight.map { lb($0) } ?? "", s.reps.map(String.init) ?? ""].joined(separator: ","))
                }
            }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Hybrid12-workouts-\(Habits.dayKey(Date())).csv")
        do { try rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8) } catch { return nil }
        return url
    }
}

extension AppStore {
    /// Shown for two days after max heart rate moves.
    var learnedMaxNote: String? {
        get {
            access(keyPath: \.learnedMaxNote)
            guard let d = UserDefaults.standard.object(forKey: "hr.learnedAt") as? Date,
                  Date().timeIntervalSince(d) < 2 * 86400 else { return nil }
            return UserDefaults.standard.string(forKey: "hr.learnedNote")
        }
        set {
            withMutation(keyPath: \.learnedMaxNote) {
                UserDefaults.standard.set(newValue, forKey: "hr.learnedNote")
                UserDefaults.standard.set(Date(), forKey: "hr.learnedAt")
            }
        }
    }

    /// Lines for "Why today changed" from the research rules (jumps, AMRAP, rescued lifts, max HR).
    var todayChanges: [String] {
        let s = session
        var out: [String] = []
        if let jump = s.items.first(where: { $0.key == "jump" }) {
            out.append("\(jump.name) first: jumps before heavy legs make you faster and stronger.")
        }
        let amrap = s.items.filter(\.amrap).map(\.name)
        if !amrap.isEmpty {
            out.append("AMRAP week: last set of \(amrap.joined(separator: " and ")) as many good reps as you can. 3+ over the top of the range: double jump next time.")
        }
        if let r = draft.rescues, !r.isEmpty, draft.custom == nil {
            let names = r.compactMap { catalog.exercise($0.exerciseID)?.name }
            if !names.isEmpty { out.append("Saved from a skipped session: \(names.joined(separator: ", ")) (2 sets at the end).") }
        }
        if let note = learnedMaxNote { out.append(note) }
        return out
    }
}

// MARK: - Event mode, what changed, gym setup (Nov 28)

extension AppStore {
    var raceEvent: RaceEvent? {
        get { access(keyPath: \.raceEvent); return Self.load(RaceEvent.self, key: "event") }
        set {
            withMutation(keyPath: \.raceEvent) {
                if let newValue { Self.store(newValue, key: "event") } else { UserDefaults.standard.removeObject(forKey: "event") }
            }
        }
    }

    /// The event, until a week after it.
    var activeEvent: RaceEvent? {
        guard let e = raceEvent, EventPlan.phase(e, now: Date()) != .over else { return nil }
        return e
    }

    /// Today's session as the program wrote it (fitted to your gear), before any smart rule.
    var plannedSession: Session? {
        guard draft.custom == nil else { return nil }
        var context = draft.context(for: program); context.gear = gear
        return SessionBuilder.build(slot: draft.slot, context: context, catalog: catalog)
    }

    /// Every difference between the plan and today, lift by lift.
    var changeLines: [String] {
        guard let p = plannedSession else { return [] }
        var final = session
        // Time today trims are listed on their own.
        final.trims = []
        return SessionDiff.lines(planned: p, final: final)
    }

    /// Every reason behind today's changes, in one list.
    var changeReasons: [String] {
        var out: [String] = []
        if let day = dayNote { out.append(day) }
        if let e = activeEvent { out.append(EventPlan.headline(e, now: Date())) }
        if let r = recoveryToday {
            let tags = habitLog[Habits.dayKey(Date().addingTimeInterval(-86400))] ?? []
            if r < 67, !tags.isEmpty {
                out.append("Recovery \(r)% after last night's " + tags.map { $0.name.lowercased() }.joined(separator: ", ") + ".")
            }
        }
        if !soreSpots.isEmpty { out.append("Training around: " + soreSpots.map { $0.area.name.lowercased() }.joined(separator: ", ") + ".") }
        if weekAdjust != .normal { out.append("Weekly check-in: " + weekAdjust.headline) }
        out += painNotes + balanceNotes + loadNotes + todayChanges
        if adaptive.jumpReadiness, let j = jumpCall, j.call != .normal { out.append("Jump test: " + j.text) }
        if let w = weatherAdvice { out += w.lines }
        let trims = session.trims
        if !trims.isEmpty { out.append("Time today: " + trims.joined(separator: ", ") + " cut to fit.") }
        return out
    }

    /// The answers in "Set up your gym" become the gear profile.
    func applySetup(_ setup: GymSetup) {
        let keepHidden = gear.hidden
        gear = setup.profile
        gear.hidden = keepHidden
        UserDefaults.standard.set(true, forKey: "gym.setupDone")
    }

    var gymSetupDone: Bool { UserDefaults.standard.bool(forKey: "gym.setupDone") }
}

// MARK: - Infrared sauna (Nov 29)

extension AppStore {
    /// Sessions typed or timed in the app (WHOOP "Sauna" activities are added on top).
    var saunaLogged: [SaunaSession] {
        get { access(keyPath: \.saunaLogged); return Sauna.unique(Self.load([SaunaSession].self, key: "sauna.sessions") ?? []) }
        set { withMutation(keyPath: \.saunaLogged) { Self.store(newValue.sorted { $0.date < $1.date }.suffix(500), key: "sauna.sessions") } }
    }

    var saunaSessions: [SaunaSession] {
        let hidden = saunaHidden
        return Sauna.merged(saunaLogged, whoop: whoopWorkouts).filter { !hidden.contains($0.id) }
    }

    /// WHOOP saunas you deleted: never brought back.
    var saunaHidden: Set<String> {
        get { access(keyPath: \.saunaHidden); return Set(UserDefaults.standard.stringArray(forKey: "sauna.hidden") ?? []) }
        set { withMutation(keyPath: \.saunaHidden) { UserDefaults.standard.set(Array(newValue), forKey: "sauna.hidden") } }
    }

    func updateSauna(_ s: SaunaSession) {
        var list = saunaLogged
        if let i = list.firstIndex(where: { $0.id == s.id }) { list[i] = s } else { list.append(s) }
        saunaLogged = list
    }

    var saunaStartedAt: Date? {
        get { access(keyPath: \.saunaStartedAt); return UserDefaults.standard.object(forKey: "sauna.startedAt") as? Date }
        set { withMutation(keyPath: \.saunaStartedAt) { UserDefaults.standard.set(newValue, forKey: "sauna.startedAt") } }
    }

    var saunaPlannedMinutes: Int {
        get { access(keyPath: \.saunaPlannedMinutes); let m = UserDefaults.standard.integer(forKey: "sauna.minutes"); return m > 0 ? m : 25 }
        set { withMutation(keyPath: \.saunaPlannedMinutes) { UserDefaults.standard.set(newValue, forKey: "sauna.minutes") } }
    }

    /// Starts the clock and sets a "time's up" notification.
    func startSauna(minutes: Int) {
        saunaPlannedMinutes = minutes
        saunaStartedAt = Date()
        let content = UNMutableNotificationContent()
        content.title = "Sauna: \(minutes) minutes"
        content.body = "Time's up. Cool down slowly and drink some water. Open the app to log it."
        content.sound = .default
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        center.add(UNNotificationRequest(identifier: "sauna.end", content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(minutes * 60), repeats: false)))
    }

    /// Logs the time since the start (or the planned minutes if it ran long and you forgot).
    @discardableResult
    func finishSauna(now: Date = Date()) -> SaunaSession? {
        guard let start = saunaStartedAt else { return nil }
        var minutes = Int((now.timeIntervalSince(start) / 60).rounded())
        if minutes > saunaPlannedMinutes + 30 { minutes = saunaPlannedMinutes }
        cancelSauna()
        guard minutes >= 1 else { return nil }
        let s = SaunaSession(date: start, minutes: minutes)
        saunaLogged.append(s)
        return s
    }

    func cancelSauna() {
        saunaStartedAt = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["sauna.end"])
    }

    func logSauna(_ s: SaunaSession) { saunaLogged.append(s) }
    func deleteSauna(_ id: String) {
        saunaLogged.removeAll { $0.id == id }
        if id.hasPrefix("whoop-") { saunaHidden.insert(id) }
    }

    var saunaEffect: Int? { Sauna.recoveryEffect(saunaSessions, days: whoopDays) }
}

// MARK: - Sauna and training (Nov 29)

extension AppStore {
    var saunaToday: Bool { saunaSessions.contains { Calendar.current.isDateInToday($0.date) } || saunaStartedAt != nil }

    /// "Sauna after training" / "train first" for today (nil when nothing useful to say).
    var saunaTiming: String? {
        let trainingLeft = !loggedToday && (draft.startedAt != nil || draft.hasAnyInput)
        return Sauna.timing(trainedToday: loggedToday, trainingLeft: trainingLeft, inSaunaToday: saunaToday)
    }

    /// A weigh-in right now would read light after a recent sauna.
    var weighInAfterSauna: Bool { Sauna.skewsWeighIn(at: Date(), sessions: saunaSessions) != nil }

    func saunaReviewLine(from start: Date, to end: Date) -> String? {
        Sauna.reviewLine(saunaSessions, from: start, to: end, effect: saunaEffect)
    }

    var saunaEventAdvice: String? { activeEvent.flatMap { Sauna.eventAdvice($0, now: Date()) } }
}

// MARK: - Warm-up pounds (Dec 1)

extension AppStore {
    /// Today's ticked warm-up steps on every exercise, as saved entries ("_warmup", "_warmup:c2").
    var warmUpLogged: [String: LoggedItem] {
        guard !draft.warmTicks.isEmpty || !(draft.warmTicksByItem ?? [:]).isEmpty else { return [:] }
        let s = session
        return WarmUp.loggedAll(session: s, draft: draft) { weight(for: $0, set: 0, in: s) }
    }
}

// MARK: - Heart trends (Dec 1)

extension AppStore {
    /// A rest just started (recovery between sets is measured from here).
    func noteRestStart(_ date: Date = Date()) {
        guard draft.startedAt != nil else { return }
        draft.restStarts = Array(((draft.restStarts ?? []) + [date]).suffix(200))
        saveDraft()
    }

    var heartTrends: [HeartTrends.Trend] { HeartTrends.trends(heartPoints) }
    var heartPaceLines: [String] { HeartTrends.paceLines(heartPoints) }
    var heartFlags: [String] { HeartTrends.flags(heartPoints, now: Date()) }
    var heartWeeklyLoad: [(start: Date, load: Double)] { HeartTrends.weeklyLoad(heartPoints, now: Date()) }
}

// MARK: - Session history (Dec 3)

struct HistoryItem: Identifiable {
    let date: Date
    let title: String
    let week: Int
    let slot: String
    let sets: Int
    let pounds: Double
    let heart: SessionHeart?
    let entries: Data
    var id: Date { date }
}

extension AppStore {
    /// Every finished workout, newest first.
    func history() -> [HistoryItem] {
        let all = (try? context.fetch(FetchDescriptor<StoredLog>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        return all.map { log in
            let entries = Self.decode([String: LoggedItem].self, log.entries) ?? [:]
            let work = entries.filter { !$0.key.hasPrefix("_") && $0.value.skipped == nil }
            return HistoryItem(date: log.date, title: log.title, week: log.week, slot: log.slot,
                               sets: work.values.reduce(0) { $0 + $1.sets.filter(\.isDone).count },
                               pounds: Volume.of(entries: entries), heart: SessionHeart.read(entries), entries: log.entries)
        }
    }

    /// What was done in one workout: each exercise with its sets, in session order.
    func historyDetail(_ item: HistoryItem) -> [(name: String, sets: [String])] {
        guard let entries = Self.decode([String: LoggedItem].self, item.entries) else { return [] }
        var built: Session? = nil
        if let slot = Slot(rawValue: item.slot), slot != .R {
            var ctx = SessionDraft(slot: slot, state: program).context(for: program)
            ctx.week = item.week
            ctx.gear = gear
            built = SessionBuilder.build(slot: slot, context: ctx, catalog: catalog)
        }
        func line(_ e: LoggedItem, unit: ExerciseUnit?) -> [String] {
            var out = e.sets.filter(\.isDone).map { s -> String in
                let reps = s.reps ?? s.plannedReps
                let u = unit == .sec ? " sec" : unit == .yd ? " yd" : ""
                switch (s.weight, reps) {
                case let (w?, r?) where w > 0: return "\(lb(w)) × \(r)\(u)"
                case let (_, r?): return "\(r)\(u.isEmpty ? " reps" : u)"
                default: return "done"
                }
            }
            if out.isEmpty, let r = e.rounds { out = ["\(r) rounds"] }
            if out.isEmpty, e.ticked { out = ["done"] }
            if let sp = e.speed { out.append(String(format: "%.1f mph", sp) + (e.incline.map { String(format: " · %.0f%%", $0) } ?? "")) }
            if let why = e.skipped { out = ["skipped (\(why.lowercased()))"] }
            return out
        }
        var rows: [(name: String, sets: [String])] = []
        var used = Set<String>()
        for (key, w) in entries.sorted(by: { $0.key < $1.key }) where WarmUp.isEntryKey(key) {
            let itemKey = key == WarmUp.entryKey ? "main" : String(key.dropFirst(WarmUp.entryKey.count + 1))
            let name = entries[itemKey]?.exerciseID.flatMap { catalog.exercise($0)?.name }
            rows.append((name.map { "Warm-up · \($0)" } ?? "Warm-up", line(w, unit: .reps)))
            used.insert(key)
        }
        for i in built?.items ?? [] {
            guard let e = entries[i.key] else { continue }
            used.insert(i.key)
            let name = e.exerciseID.flatMap { catalog.exercise($0)?.name } ?? i.name
            let l = line(e, unit: i.unit)
            if !l.isEmpty { rows.append((name, l)) }
        }
        for (key, e) in entries.sorted(by: { $0.key < $1.key }) where !used.contains(key) && !key.hasPrefix("_") {
            let id = e.exerciseID ?? (key.hasPrefix(SessionItem.extraPrefix) ? String(key.dropFirst(SessionItem.extraPrefix.count)) : nil)
            let ex = id.flatMap { catalog.exercise($0) }
            let l = line(e, unit: ex?.unit)
            if !l.isEmpty { rows.append((ex?.name ?? key, l)) }
        }
        return rows
    }

    /// Why today shows the session it does.
    var todayReason: String {
        if draft.custom != nil { return "You're doing an extra workout: it counts for all your stats but doesn't use up one of the program's days." }
        if let note = dayNote { return note }
        return Program.pickReason(state: program, logs: logs, now: Date(), today: draft.slot) { slotName($0) }
    }
}

// MARK: - Workout designer (Dec 5)

extension AppStore {
    /// A workout designed from what you'd like to do, your gear, sore spots and this week's training.
    func designWorkout(_ r: DesignRequest) -> WorkoutDesigner.Result {
        WorkoutDesigner.design(r, catalog: catalog, gear: gear, sore: Set(soreSpots.map(\.area)),
                               recent: muscleSets(days: 2), week: muscleSets())
    }
}

// MARK: - Calories burned (Dec 5)

extension AppStore {
    /// Calories burned per workout (every saved workout that has a number).
    var burnedSessions: [(date: Date, kcal: Int)] {
        heartPoints.compactMap { p in p.heart.calories.map { (date: p.date, kcal: $0) } }
    }

    var burnedByWeek: [(start: Date, kcal: Int)] { Calories.byWeek(burnedSessions, now: Date()) }

    /// This calendar week (Monday on).
    var burnedThisWeek: Int { burnedByWeek.last?.kcal ?? 0 }

    var burnedToday: Int {
        burnedSessions.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.kcal }
    }
}

// MARK: - Log a past workout (Dec 19)

extension AppStore {
    /// Saves a workout done earlier (or away from the app) like any finished one: every stat counts it.
    /// It never moves the program's week or the working weights; the lifts' history gets each best set.
    func logPastWorkout(_ w: PastWorkout) {
        guard !w.isEmpty else { return }
        let week = PastWorkout.week(for: w.date, logs: weekLogs.map { (week: $0.week, date: $0.date) }, current: program.week)
        let entries = w.entries(weightLb: weighIns.last?.pounds ?? 185)
        if w.cardioMinutes > 0 { addCardio(w.cardioMinutes, week: week) }
        context.insert(StoredLog(date: w.date, week: week, phase: 0, slot: Slot.R.rawValue,
                                 title: w.title.isEmpty ? "Logged workout" : w.title, readiness: Readiness.normal.rawValue,
                                 cardioMinutes: w.cardioMinutes, entries: Self.encode(entries) ?? Data()))
        for (id, entry) in w.history() {
            var rec = lifts[id] ?? LiftRecord(exerciseID: id, workingWeight: entry.weight)
            rec.history.append(entry)
            rec.history.sort { $0.date < $1.date }
            if rec.history.count > 100 { rec.history.removeFirst(rec.history.count - 100) }
            lifts[id] = rec
            saveLift(id, rec)
        }
        save()
        load()
    }
}

// MARK: - Exercise library: never use (Dec 26)

extension AppStore {
    /// Takes an exercise out of plans (stand-ins take its place), swaps, the designer and every list.
    func hideExercise(_ id: String) {
        var g = gear
        g.hidden.insert(id)
        gear = g
    }

    func unhideExercise(_ id: String) {
        var g = gear
        g.hidden.remove(id)
        gear = g
    }
}

// MARK: - Smart features (Dec 26): plateaus, rep ranges, jump test, garage weather, injury watch,
// recovery forecast, taste, swap options. All saved on this phone (UserDefaults).

struct SavedWeather: Codable, Equatable {
    var tempF: Double
    var humidity: Double
    var date: Date
}

struct TasteRecord: Codable, Equatable {
    var id: String
    var event: Taste.Event
    var date: Date
}

struct SoreReport: Codable, Equatable {
    var area: BodyArea
    var date: Date
}

extension AppStore {
    // MARK: Plateau detective

    /// Lifts that have stopped moving, with the likely reasons.
    var plateaus: [PlateauDetective.Diagnosis] {
        guard adaptive.smartInsights else { return [] }
        let recent = whoopDays.filter { $0.date >= Date().addingTimeInterval(-14 * 86400) }
        let sleeps = recent.compactMap(\.sleepHours), recs = recent.compactMap(\.recovery)
        let sleep = sleeps.isEmpty ? nil : sleeps.reduce(0, +) / Double(sleeps.count)
        let rec = recs.isEmpty ? nil : Double(recs.reduce(0, +)) / Double(recs.count)
        var gap: Double? = nil
        if let m = Nutrition.maintenance(weighIns: weighIns, food: allFood, now: Date()) {
            let from = Calendar.current.startOfDay(for: Date().addingTimeInterval(-14 * 86400))
            var byDay: [Date: Int] = [:]
            for f in allFood where f.date >= from { byDay[Calendar.current.startOfDay(for: f.date), default: 0] += f.calories }
            if byDay.count >= 5 { gap = Double(byDay.values.reduce(0, +)) / Double(byDay.count) - Double(m.calories) }
        }
        let sets = muscleSets()
        return lifts.values.compactMap { r in
            guard let ex = catalog.exercise(r.exerciseID), ex.unit == .reps, ex.eq != .bw else { return nil }
            let m = SwapOptions.mainMuscle(ex)
            return PlateauDetective.diagnose(r, name: ex.name, context: .init(sleepHours: sleep, recovery: rec, calorieGap: gap,
                                                                             weeklySets: m.flatMap { sets[$0] }, muscle: m))
        }.sorted { $0.name < $1.name }
    }

    /// "Reset 10%": the working weight drops and builds back up.
    func applyPlateauReset(_ exerciseID: String, fraction: Double) {
        guard var r = lifts[exerciseID], let w = r.workingWeight else { return }
        r.workingWeight = PlateauDetective.reset(w, by: fraction)
        r.fails = 0
        r.note = "Reset \(Int(fraction * 100))% to break the plateau. Build back up."
        saveLift(exerciseID, r)
        lifts[exerciseID] = r
    }

    // MARK: What works for you (rep ranges)

    var repRangeFindings: [WhatWorks.Finding] {
        WhatWorks.findings(Array(lifts.values)) { [catalog] id in catalog.exercise(id)?.name ?? id }
    }

    // MARK: Jump readiness

    var jumpTests: [JumpTest] {
        get { access(keyPath: \.jumpTests); return Self.loadSmart([JumpTest].self, key: "jump.tests") ?? [] }
        set { withMutation(keyPath: \.jumpTests) { Self.storeSmart(Array(newValue.suffix(60)), key: "jump.tests") } }
    }

    /// Today's test, if taken.
    var jumpToday: JumpTest? { jumpTests.last.flatMap { Calendar.current.isDateInToday($0.date) ? $0 : nil } }

    /// The call for today's test against the earlier ones.
    var jumpCall: (call: JumpReadiness.Call, ratio: Double?, text: String)? {
        guard let t = jumpToday else { return nil }
        return JumpReadiness.call(t.inches, history: jumpTests.filter { !Calendar.current.isDateInToday($0.date) })
    }

    func saveJump(inches: Double, at date: Date = Date()) {
        guard inches.isFinite, inches > 1, inches < 60 else { return }
        var all = jumpTests.filter { !Calendar.current.isDate($0.date, inSameDayAs: date) }
        all.append(JumpTest(date: date, inches: inches))
        jumpTests = all.sorted { $0.date < $1.date }
    }

    // MARK: Garage weather

    var weather: SavedWeather? {
        get { access(keyPath: \.weather); return Self.loadSmart(SavedWeather.self, key: "weather.now") }
        set { withMutation(keyPath: \.weather) { if let v = newValue { Self.storeSmart(v, key: "weather.now") } } }
    }

    /// Advice from weather fetched in the last 3 hours.
    var weatherAdvice: GarageWeather.Advice? {
        guard adaptive.garageWeather, let w = weather, Date().timeIntervalSince(w.date) < 3 * 3600 else { return nil }
        let a = GarageWeather.advice(tempF: w.tempF, humidity: w.humidity)
        return a.lines.isEmpty ? nil : a
    }

    /// Fetches the current temperature (Open-Meteo, free, no account) at most every 30 minutes.
    func refreshWeather(latitude: Double, longitude: Double) async {
        if let w = weather, Date().timeIntervalSince(w.date) < 1800 { return }
        guard let url = GarageWeather.url(latitude: latitude, longitude: longitude),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let now = GarageWeather.parse(data) else { return }
        weather = SavedWeather(tempF: now.tempF, humidity: now.humidity, date: Date())
    }

    // MARK: Injury early warning

    var soreReports: [SoreReport] {
        get { access(keyPath: \.soreReports); return Self.loadSmart([SoreReport].self, key: "pain.history") ?? [] }
        set { withMutation(keyPath: \.soreReports) { Self.storeSmart(Array(newValue.suffix(100)), key: "pain.history") } }
    }

    func noteSoreReport(_ area: BodyArea) { soreReports = soreReports + [SoreReport(area: area, date: Date())] }

    var injuryWarnings: [InjuryWatch.Warning] {
        guard adaptive.smartInsights else { return [] }
        let cutoff = Date().addingTimeInterval(-29 * 86400)
        let stored = (try? context.fetch(FetchDescriptor<StoredLog>(predicate: #Predicate { $0.date >= cutoff }))) ?? []
        let days: [InjuryWatch.Day] = stored.compactMap { log in
            guard let entries = Self.decode([String: LoggedItem].self, log.entries) else { return nil }
            var sets: [String: Int] = [:]
            for (k, e) in entries where !k.hasPrefix("_") && e.skipped == nil {
                guard let id = e.exerciseID else { continue }
                sets[id, default: 0] += e.sets.filter(\.isDone).count
            }
            return InjuryWatch.Day(date: log.date, sets: sets)
        }
        return InjuryWatch.warnings(days, soreReports: soreReports.map { ($0.area, $0.date) }, now: Date(), catalog: catalog)
    }

    // MARK: Recovery forecast

    /// WHOOP day strain by day ("2026-12-26"), recorded as it comes in.
    var strainByDay: [String: Double] {
        get { access(keyPath: \.strainByDay); return Self.loadSmart([String: Double].self, key: "whoop.strainByDay") ?? [:] }
        set { withMutation(keyPath: \.strainByDay) { Self.storeSmart(newValue, key: "whoop.strainByDay") } }
    }

    /// Forecasts made at Finish, keyed by the day they were for.
    var forecastsMade: [String: Int] {
        get { access(keyPath: \.forecastsMade); return Self.loadSmart([String: Int].self, key: "forecast.made") ?? [:] }
        set { withMutation(keyPath: \.forecastsMade) { Self.storeSmart(newValue, key: "forecast.made") } }
    }

    static func smartDayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func recordStrain(_ t: WhoopToday) {
        guard let s = t.strain, s.isFinite, s >= 0, s <= 21 else { return }
        var all = strainByDay
        all[Self.smartDayKey(t.cycleStart ?? Date())] = s
        if all.count > 120 { for k in all.keys.sorted().prefix(all.count - 120) { all[k] = nil } }
        strainByDay = all
    }

    var forecastModel: RecoveryForecast.Model {
        var recByDay: [String: Int] = [:]
        for d in whoopDays { if let r = d.recovery { recByDay[Self.smartDayKey(d.date)] = r } }
        let pairs: [RecoveryForecast.Pair] = strainByDay.compactMap { k, s in
            guard let date = Self.smartDate(k), let next = Calendar.current.date(byAdding: .day, value: 1, to: date),
                  let r = recByDay[Self.smartDayKey(next)] else { return nil }
            return RecoveryForecast.Pair(strain: s, nextRecovery: r)
        }
        let recs = whoopDays.suffix(14).compactMap(\.recovery)
        return RecoveryForecast.model(pairs, baseline: recs.isEmpty ? nil : Double(recs.reduce(0, +)) / Double(recs.count))
    }

    static func smartDate(_ key: String) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    /// Tomorrow's recovery after today's training (saved so its accuracy can be checked).
    func forecastTomorrow(sessionStrain: Double?, now: Date = Date()) -> String? {
        guard adaptive.smartInsights else { return nil }
        let today = strainByDay[Self.smartDayKey(now)] ?? 0
        let load = liveLoad.map { RecoveryForecast.strain(fromLoad: $0.load) }
        let strain = max(today, sessionStrain ?? load ?? 0, 6)
        let r = RecoveryForecast.predict(strain: strain, model: forecastModel)
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now) {
            var made = forecastsMade
            made[Self.smartDayKey(tomorrow)] = r
            if made.count > 60 { for k in made.keys.sorted().prefix(made.count - 60) { made[k] = nil } }
            forecastsMade = made
        }
        return RecoveryForecast.line(r) + (forecastModel.learned ? " Learned from your own days." : " Gets smarter as WHOOP data comes in.")
    }

    /// "Forecasts have been within 6 points on average (9 days)."
    var forecastAccuracyText: String? {
        var recByDay: [String: Int] = [:]
        for d in whoopDays { if let r = d.recovery { recByDay[Self.smartDayKey(d.date)] = r } }
        let pairs = forecastsMade.compactMap { k, p in recByDay[k].map { (predicted: p, actual: $0) } }
        guard pairs.count >= 3, let miss = RecoveryForecast.accuracy(pairs) else { return nil }
        return String(format: "Recovery forecasts have been within %.0f points on average (%d days).", miss, pairs.count)
    }

    // MARK: Taste

    var tasteRecords: [TasteRecord] {
        get { access(keyPath: \.tasteRecords); return Self.loadSmart([TasteRecord].self, key: "taste.events") ?? [] }
        set { withMutation(keyPath: \.tasteRecords) { Self.storeSmart(Array(newValue.suffix(400)), key: "taste.events") } }
    }

    var tasteScores: [String: Double] { Taste.scores(tasteRecords.map { ($0.id, $0.event) }) }

    func noteTaste(_ id: String, _ event: Taste.Event) {
        var all = tasteRecords
        // Love and dislike replace each other.
        if event == .love || event == .dislike { all.removeAll { $0.id == id && ($0.event == .love || $0.event == .dislike) } }
        all.append(TasteRecord(id: id, event: event, date: Date()))
        tasteRecords = all
    }

    func tasteRating(_ id: String) -> Taste.Event? {
        tasteRecords.last { $0.id == id && ($0.event == .love || $0.event == .dislike) }?.event
    }

    func clearTasteRating(_ id: String) {
        tasteRecords = tasteRecords.filter { !($0.id == id && ($0.event == .love || $0.event == .dislike)) }
    }

    // MARK: Swap options

    func swapGroups(for item: SessionItem) -> [SwapOptions.Group] {
        SwapOptions.groups(for: item, in: session, gear: gear, sore: Set(soreSpots.map(\.area)), taste: tasteScores, catalog: catalog)
    }

    /// Swap to a picked exercise; remembered as a taste signal.
    func swap(_ item: SessionItem, to exerciseID: String) {
        if let old = item.exerciseID { noteTaste(old, .swappedAway) }
        noteTaste(exerciseID, .swappedTo)
        draftSwap(item.key, to: exerciseID)
    }

    // MARK: Saved values

    fileprivate static func loadSmart<T: Decodable>(_ type: T.Type, key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { SafeJSON.decode(type, $0) }
    }

    fileprivate static func storeSmart<T: Encodable>(_ value: T, key: String) {
        if let d = SafeJSON.encode(value) { UserDefaults.standard.set(d, forKey: key) }
    }
}


// MARK: - Plan finder (Dec 27)

extension AppStore {
    /// The last answers, so the questions start where you left off.
    var planAnswers: PlanFinder.Answers? {
        get { access(keyPath: \.planAnswers); return Self.loadPlan(PlanFinder.Answers.self, key: "plan.answers") }
        set { withMutation(keyPath: \.planAnswers) { if let v = newValue { Self.storePlan(v, key: "plan.answers") } } }
    }

    /// Muscles to give an extra set (from the plan finder).
    var priorityMuscles: Set<Muscle> {
        get { access(keyPath: \.priorityMuscles); return Self.loadPlan(Set<Muscle>.self, key: "plan.priority") ?? [] }
        set { withMutation(keyPath: \.priorityMuscles) { Self.storePlan(newValue, key: "plan.priority") } }
    }

    /// Session cap in minutes applied to each new day (nil: full sessions).
    var planMinutes: Int? {
        get {
            access(keyPath: \.planMinutes)
            let m = UserDefaults.standard.integer(forKey: "plan.minutes")
            return m > 0 ? m : nil
        }
        set { withMutation(keyPath: \.planMinutes) { UserDefaults.standard.set(newValue ?? 0, forKey: "plan.minutes") } }
    }

    func findPlan(_ a: PlanFinder.Answers) -> PlanFinder.Plan? {
        PlanFinder.plan(a, gear: gear, catalog: catalog)
    }

    /// Starts the plan: program, days and length, the session cap, priority muscles, joints and the event.
    func applyPlan(_ p: PlanFinder.Plan, program override: ProgramID? = nil) {
        let id = override ?? p.program
        let days = id.dayOptions.contains(p.days) ? p.days : id.defaultDays
        priorityMuscles = Set(p.priority)
        planMinutes = p.minutes
        if !adaptive.timeBox && p.minutes != nil { adaptive.timeBox = true }
        for area in p.joints where !soreSpots.contains(where: { $0.area == area }) { toggleSore(area) }
        if let kind = p.event, let date = p.eventDate { raceEvent = RaceEvent(kind: kind, date: date) }
        guard id == .custom else {
            chooseProgram(id, days: days, length: p.length)
            return
        }
        // A newly made program: save it and start it at week 1, even if an older one was running.
        madePlan = p.made
        var st = program
        st.resumeWeeks[ProgramID.custom.rawValue] = nil
        if st.program == .custom {
            st.week += 1
            st.startWeek = st.week
            st.days = p.made.days.count
            st.length = ProgramLength.valid(p.length)
            st.doneSlots = []
            setProgram(st)
            resetDraft()
            markLoggedThisWeek()
        } else {
            setProgram(st)
            chooseProgram(.custom, days: p.made.days.count, length: p.length)
        }
    }

    /// The made-to-measure program (Built for You), or nil if none has been made.
    var madePlan: MadePlan? {
        get { access(keyPath: \.madePlan); return MadePlan.current }
        set {
            withMutation(keyPath: \.madePlan) {
                MadePlan.current = newValue
                if let v = newValue { Self.storePlan(v, key: "plan.made") } else { UserDefaults.standard.removeObject(forKey: "plan.made") }
            }
        }
    }

    func madeSessions(_ plan: MadePlan, week: Int) -> [Session] {
        PlanMaker.sessions(plan, week: week, gear: gear, catalog: catalog)
    }

    fileprivate static func loadPlan<T: Decodable>(_ type: T.Type, key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { SafeJSON.decode(type, $0) }
    }

    fileprivate static func storePlan<T: Encodable>(_ value: T, key: String) {
        if let d = SafeJSON.encode(value) { UserDefaults.standard.set(d, forKey: key) }
    }
}
