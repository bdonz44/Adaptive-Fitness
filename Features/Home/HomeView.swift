import Charts
import SwiftUI
import Hybrid12Engine

/// Opens every time: am I ready, what am I doing today, am I winning. Then one button to go.
struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(WhoopService.self) private var whoop
    let go: () -> Void
    @State private var logFood = false
    @State private var quick: QuickAction?
    @State private var askCoach = false
    @State private var buildOwn = false
    @State private var editLayout = false
    @AppStorage(HomeStyle.key) private var homeStyle = HomeStyle.cards.rawValue

    enum QuickAction: String, Identifiable { case weight, cardio, time; var id: String { rawValue } }

    var body: some View {
        let look = Theme.look
        let session = store.session
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    greeting
                    if !store.gymSetupDone && store.isEmpty { SetupPromptCard() }
                    switch HomeStyle(rawValue: homeStyle) ?? .cards {
                    case .cards:
                        CardColumns(ids: store.homeLayout.visible) { id in card(id, session) }
                    case .timeline:
                        DayTimeline(go: go)
                        CardColumns(ids: store.homeLayout.visible.filter { $0 != "readiness" }) { id in card(id, session) }
                    case .day:
                        dayPlan(session)
                    case .tiles:
                        tileDashboard(session)
                        CardColumns(ids: store.homeLayout.visible.filter { !["readiness", "mission", "scoreboard"].contains($0) }) { id in
                            card(id, session)
                        }
                    }
                    Picker("Home style", selection: $homeStyle) {
                        ForEach(HomeStyle.allCases) { Text($0.name).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Button { editLayout = true } label: {
                        Label("Customize Home", systemImage: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .tint(look.accent)
                }
                .padding()
            }
            .background(look.background)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { store.refreshWidget(recovery: whoop.today?.recovery) }
            .sheet(isPresented: $askCoach) { CoachChatView() }
            .sheet(isPresented: $buildOwn) { CustomWorkoutView(onStart: go) }
            .sheet(isPresented: $editLayout) {
                LayoutEditor(title: "Customize Home", cards: Layouts.home,
                             layout: Binding(get: { store.homeLayout }, set: { store.homeLayout = $0 }))
            }
            .sheet(isPresented: $logFood) { FoodLogSheet() }
            .sheet(item: $quick) { action in
                switch action {
                case .weight: QuickWeightSheet()
                case .cardio: QuickCardioSheet()
                case .time: QuickTimeSheet()
                }
            }
        }
    }

    /// One Home card, by layout id.
    @ViewBuilder
    private func card(_ id: String, _ session: Session) -> some View {
        switch id {
        case "checkin": WeeklyCheckInCard()
        case "mission": missionCard(session)
        case "readiness": ReadinessRing()
        case "week": weekStrip
        case "quick": quickActions
        case "build":
            Button { buildOwn = true } label: {
                Label("Design or build a workout", systemImage: "wand.and.stars")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.bordered)
            .tint(Theme.look.accent)
        case "scoreboard": scoreboard
        case "lifted": LiftedCard()
        case "coach": coachLine
        case "muscles": muscleLine
        case "insights": InsightsCard(limit: 2)
        case "calendar": heatmap
        case "trends": liftTrends
        case "since": sinceStart
        case "habits": HabitsCard()
        case "event": EventCountdownCard()
        case "sauna": SaunaCard()
        default: EmptyView()
        }
    }

    // MARK: Greeting

    private var greeting: some View {
        let look = Theme.look
        let hour = Calendar.current.component(.hour, from: Date())
        let line = hour < 12 ? "Let's work, Brandon." : hour < 17 ? "Still time. Let's go, Brandon." : "Finish strong, Brandon."
        return VStack(alignment: .leading, spacing: 2) {
            Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                .font(.caption.weight(.heavy)).tracking(1.5).foregroundStyle(look.accent)
            Text(line).font(look.title(34)).minimumScaleFactor(0.6).lineLimit(2)
        }
        .padding(.top, 8)
    }

    // MARK: Mission

    @ViewBuilder
    private func missionCard(_ session: Session) -> some View {
        let look = Theme.look
        let week = store.week
        let program = store.program
        let day = (program.order.firstIndex(of: session.slot) ?? 0) + 1
        let main = session.items.first { $0.kind == .main } ?? session.items.first(where: \.isLift)
        VStack(alignment: .leading, spacing: 12) {
            if store.loggedToday && store.draft.startedAt == nil {
                SectionLabel(text: "Today", color: look.accent)
                Text(look.uppercaseTitles ? "DONE TODAY" : "Done today").font(look.title(40))
                Text("Recover like it's part of the program: walk 30 minutes\(store.nutritionAdvice?.proteinGrams.map { ", hit \($0) g protein" } ?? ""), sleep 7+ hours.")
                    .font(.subheadline).foregroundStyle(look.secondary).fixedSize(horizontal: false, vertical: true)
                Text("Next up: \(store.slotName(store.nextSlot))").font(.headline)
            } else {
                SectionLabel(text: store.draft.startedAt == nil ? "Today's mission" : "In progress", color: look.accent)
                Text(look.uppercaseTitles ? session.title.uppercased() : session.title)
                    .font(look.title(44)).minimumScaleFactor(0.5).lineLimit(2)
                Text("Day \(day) of \(program.order.count) · Week \(program.weekInBlock) · \(program.program.phaseName(week.phase)) · about \(TimeBox.minutes(session)) min")
                    .font(.subheadline).foregroundStyle(look.secondary)
                if let note = store.dayNote {
                    Label(note, systemImage: "heart.text.square.fill").font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !store.soreSpots.isEmpty {
                    Label("Training around: " + store.soreSpots.map { $0.area.name.lowercased() }.joined(separator: ", "),
                          systemImage: "bandage.fill").font(.subheadline)
                }
                if let main, let id = main.exerciseID {
                    let w = store.suggestion(for: main, in: session).weight
                    let last = store.lifts[id]?.history.last
                    VStack(alignment: .leading, spacing: 4) {
                        Text(w.map { "\(main.name) \(lb($0)) × \(main.high)" } ?? "\(main.name) \(main.sets) × \(main.high)")
                            .font(.title3.weight(.bold))
                        if let pr = HomeInsights.prChase(item: main, weight: w, record: store.lifts[id]) {
                            Label(pr, systemImage: "trophy.fill").font(.subheadline.weight(.semibold)).foregroundStyle(look.accent)
                        } else if let l = last, let lw = l.weight, let lr = l.reps {
                            Text("Last time \(lb(lw)) × \(lr). Beat it.").font(.subheadline).foregroundStyle(look.secondary)
                        }
                    }
                }
                Button {
                    store.startWorkout()
                    go()
                } label: {
                    Label(store.draft.startedAt == nil ? "START WORKOUT" : "BACK TO IT", systemImage: "play.fill")
                        .font(.system(size: 22, weight: .black, design: look.bodyDesign))
                        .foregroundStyle(look.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(look.accent, in: RoundedRectangle(cornerRadius: max(look.radius - 2, 2)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lookCard(highlight: true)
    }

    // MARK: Week

    private var weekStrip: some View {
        let look = Theme.look
        let program = store.program
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(program.doneCount) of \(program.order.count) this week").font(.subheadline.weight(.semibold))
                Spacer()
                if store.streak > 0 {
                    Text("🔥 \(store.streak) week\(store.streak == 1 ? "" : "s") in a row").font(.subheadline.weight(.bold))
                }
            }
            HStack(spacing: 6) {
                ForEach(program.order, id: \.self) { slot in
                    VStack(spacing: 4) {
                        Capsule()
                            .fill(program.isDone(slot) ? look.accent : slot == store.draft.slot ? look.text : look.field)
                            .frame(height: 10)
                        let n = (program.order.firstIndex(of: slot) ?? 0) + 1
                        Text(program.isDone(slot) ? "Day \(n) ✓" : "Day \(n)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(slot == store.draft.slot && !program.isDone(slot) ? look.text : look.secondary)
                            .lineLimit(1)
                    }
                }
            }
            ProgressView(value: Double(program.weekInBlock - 1) + Double(program.doneCount) / Double(max(1, program.order.count)), total: Double(program.length))
                .tint(look.accent)
            let finish = HomeInsights.finishLine(week: store.week, doneThisWeek: program.doneCount, perWeek: program.order.count,
                                                 recentLogDates: store.logs.filter { $0.slot != .R }.map(\.date), now: Date(),
                                                 weekInBlock: program.weekInBlock, length: program.length)
            Text("\(program.program.name) · week \(program.weekInBlock) of \(program.length) · \(finish.left) sessions to go"
                 + (finish.date.map { " · done around \($0.formatted(.dateTime.month(.abbreviated).day()))" } ?? ""))
                .font(.caption).foregroundStyle(look.secondary)
        }
        .padding(16)
        .lookCard()
    }

    // MARK: Scoreboard

    private struct Tile: Identifiable {
        let id: String
        let value: String
        let label: String
        let icon: String
        var good = false
        var tap: (() -> Void)? = nil
    }

    /// Always four tiles (no gaps): the first four that have something to show.
    private var tiles: [Tile] {
        let out = allTiles
        return Array(out.prefix(out.count >= 6 ? 6 : 4))
    }

    private var allTiles: [Tile] {
        var out: [Tile] = [
            Tile(id: "zone", value: "\(Int(store.hardMinutesThisWeek.rounded()))", label: "Zone 4-5 min this week", icon: "heart.fill"),
            Tile(id: "cardio", value: "\(store.cardioThisWeek)/\(Program.cardioGoalMinutes)", label: "Cardio min this week",
                 icon: "figure.run", good: store.cardioThisWeek >= Program.cardioGoalMinutes),
        ]
        if let steps = store.stepsToday {
            out.append(Tile(id: "steps", value: steps.formatted(),
                            label: (store.stepsFromWhoop ? "WHOOP steps today" : "Steps today") + " (goal \(AppStore.stepsTarget.formatted()))",
                            icon: "shoeprints.fill", good: steps >= AppStore.stepsTarget))
        } else if !store.healthStepsConnected && !whoop.isConnected {
            out.append(Tile(id: "steps", value: "–", label: "Steps · tap to connect Apple Health", icon: "shoeprints.fill",
                            tap: { Task { await store.refreshSteps(force: true) { await HealthService.shared.stepDays(since: Date().addingTimeInterval(-30 * 86400)) } } }))
        }
        if let p = store.nutritionAdvice?.proteinGrams {
            out.append(Tile(id: "protein", value: "\(store.proteinToday)/\(p) g", label: "Protein eaten · tap to log",
                            icon: "fork.knife", good: store.proteinToday >= p, tap: { logFood = true }))
        }
        if store.burnedThisWeek > 0 {
            out.append(Tile(id: "burned", value: store.burnedThisWeek.formatted(), label: "Calories burned training this week",
                            icon: "flame.fill"))
        }
        if let strain = whoop.today?.strain {
            out.append(Tile(id: "strain", value: String(format: "%.1f", strain), label: "WHOOP strain today", icon: "bolt.fill"))
        }
        if let last = store.weighIns.last {
            let weekAgo = store.weighIns.last { $0.date <= last.date.addingTimeInterval(-6 * 86400) }
            let change = weekAgo.map { " (\(Tracking.changeText(last.pounds - $0.pounds, unit: "lb")))" } ?? ""
            out.append(Tile(id: "weight", value: "\(lb(last.pounds))", label: "Bodyweight lb" + change + " · tap to log",
                            icon: "scalemass.fill", tap: { quick = .weight }))
        }
        out.append(Tile(id: "sessions", value: "\(store.sessionsLoggedTotal)", label: "Sessions logged all time", icon: "checkmark.seal.fill"))
        out.append(Tile(id: "streak", value: "\(store.streak)", label: "Full weeks in a row", icon: "flame.fill"))
        if store.poundsThisWeek > 0 {
            out.append(Tile(id: "pounds", value: Volume.short(store.poundsThisWeek), label: "Pounds lifted this week", icon: "scalemass"))
        }
        out.append(Tile(id: "sauna", value: store.saunaToday ? "Done" : "–", label: "Sauna today", icon: "flame", good: store.saunaToday))
        return out
    }

    private var scoreboard: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(tiles) { t in
                if let tap = t.tap {
                    Button(action: tap) { tile(t.value, t.label, icon: t.icon, good: t.good) }.buttonStyle(.plain)
                } else {
                    tile(t.value, t.label, icon: t.icon, good: t.good)
                }
            }
        }
    }

    private func tile(_ value: String, _ label: String, icon: String, good: Bool = false) -> some View {
        let look = Theme.look
        return VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon).foregroundStyle(look.accent)
            Text(value).font(look.number(30)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                .foregroundStyle(good ? look.done : look.text)
            Text(label).font(.caption).foregroundStyle(look.secondary).lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .lookCard()
    }

    // MARK: Coach and progress

    @ViewBuilder
    private var coachLine: some View {
        let since = HomeInsights.daysSince(store.logs.map(\.date), now: Date())
        VStack(spacing: 8) {
            if let since, since >= 2, !store.loggedToday {
                CoachCallout(text: "\(since) days since you trained. Today. No negotiating.")
            } else {
                CoachCallout(text: HomeInsights.lineOfTheDay(store.homeFacts, date: Date()))
            }
            Button { askCoach = true } label: {
                Label("Ask the coach", systemImage: "bubble.left.and.text.bubble.right.fill")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered).tint(Theme.accent)
        }
    }

    // MARK: Brief and quick actions

    private var quickActions: some View {
        let look = Theme.look
        return HStack(spacing: 8) {
            quickButton("Weight", icon: "scalemass.fill") { quick = .weight }
            if store.adaptive.nutrition { quickButton("Food", icon: "fork.knife") { logFood = true } }
            quickButton("Cardio", icon: "figure.run") { quick = .cardio }
            if store.adaptive.timeBox { quickButton("Time", icon: "timer") { quick = .time } }
        }
        .foregroundStyle(look.text)
    }

    private func quickButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        let look = Theme.look
        return Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.title3).foregroundStyle(look.accent)
                Text(title).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(look.card, in: RoundedRectangle(cornerRadius: max(look.radius - 6, 2)))
            .overlay(RoundedRectangle(cornerRadius: max(look.radius - 6, 2)).stroke(look.line))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(title.lowercased())")
    }

    @ViewBuilder
    private var muscleLine: some View {
        let sets = store.muscleSets()
        let short = MuscleMap.short(sets).prefix(3)
        if store.logs.count >= 1 {
            let look = Theme.look
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "Muscles this week", color: look.accent)
                BodyMap(sets: sets, compact: true)
                if !short.isEmpty {
                    Text("Under 10 sets: " + short.map(\.name).joined(separator: ", ") + ". Add a few with Add exercises.")
                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lookCard()
        }
    }

    // MARK: Heatmap and lift trends

    /// Training calendar: one row per week (this week on top), Monday to Sunday.
    private var heatmap: some View {
        let look = Theme.look
        let weeks = HomeInsights.trainingCalendar(store.logs.map(\.date), now: Date(), weeks: 8)
        let full = weeks.dropFirst()
        let avg = full.isEmpty ? 0 : Double(full.map(\.count).reduce(0, +)) / Double(full.count)
        let best = weeks.map(\.count).max() ?? 0
        let todayIndex = (Calendar.current.component(.weekday, from: Date()) + 5) % 7   // Monday = 0
        return VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Training days", color: look.accent)
            Text("Each row is a week, Monday to Sunday. Filled = you trained that day.")
                .font(.caption).foregroundStyle(look.secondary)
            HStack(spacing: 6) {
                Text("").frame(width: 70, alignment: .leading)
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).font(.caption2.weight(.bold)).foregroundStyle(look.secondary).frame(maxWidth: .infinity)
                }
                Text("").frame(width: 22)
            }
            ForEach(Array(weeks.enumerated()), id: \.offset) { row, week in
                HStack(spacing: 6) {
                    Text(row == 0 ? "This week" : row == 1 ? "Last week" : week.start.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption.weight(row == 0 ? .bold : .regular))
                        .foregroundStyle(row == 0 ? look.text : look.secondary)
                        .frame(width: 70, alignment: .leading)
                    ForEach(0..<7, id: \.self) { d in
                        let mark = week.days[d]
                        RoundedRectangle(cornerRadius: 5)
                            .fill(mark == .trained ? look.accent : mark == .future ? Color.clear : look.field)
                            .overlay(RoundedRectangle(cornerRadius: 5)
                                .stroke(row == 0 && d == todayIndex ? look.text : (mark == .future ? look.line : .clear),
                                        lineWidth: row == 0 && d == todayIndex ? 2 : 1))
                            .frame(maxWidth: .infinity)
                            .frame(height: 22)
                    }
                    Text("\(week.count)").font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(week.count >= store.program.order.count ? look.done : look.text)
                        .frame(width: 22, alignment: .trailing)
                }
                .accessibilityElement()
                .accessibilityLabel("\(row == 0 ? "This week" : "Week of \(week.start.formatted(date: .abbreviated, time: .omitted))"): \(week.count) days trained")
            }
            Text("Average \(String(format: "%.1f", avg)) days a week · best week \(best)")
                .font(.caption.weight(.semibold)).foregroundStyle(look.secondary)
        }
        .padding(16)
        .lookCard()
    }

    @ViewBuilder
    private var liftTrends: some View {
        let ids = ["squat", "bench", "deadlift"].filter { HomeInsights.e1RMSeries(store.lifts[$0]).count >= 2 }
        if !ids.isEmpty {
            let look = Theme.look
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(text: "Estimated max", color: look.accent)
                ForEach(ids, id: \.self) { id in
                    let series = HomeInsights.e1RMSeries(store.lifts[id])
                    let name = store.catalog.exercise(id)?.name ?? id
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(.subheadline.weight(.semibold))
                            Text("\(lb(Suggestions.round5(series.map(\.e1RM).max() ?? 0))) lb").font(look.number(24)).monospacedDigit()
                            if let p = HomeInsights.projection(series, now: Date()) {
                                Text("On pace for \(lb(p.target)) by \(p.date.formatted(.dateTime.month(.abbreviated).day()))")
                                    .font(.caption.weight(.semibold)).foregroundStyle(look.accent)
                            }
                        }
                        .frame(width: 150, alignment: .leading)
                        Chart(Array(series.suffix(12).enumerated()), id: \.offset) { _, p in
                            LineMark(x: .value("Date", p.date), y: .value("Max", p.e1RM))
                                .foregroundStyle(look.accent)
                                .interpolationMethod(.catmullRom)
                        }
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 50)
                    }
                }
            }
            .padding(16)
            .lookCard()
        }
    }

    @ViewBuilder
    private var sinceStart: some View {
        let lines = HomeInsights.sinceStart(lifts: store.lifts, weighIns: store.weighIns, waist: store.waist, catalog: store.catalog)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Since you started", color: Theme.accent)
                Text(lines.joined(separator: " · ")).font(.headline)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lookCard()
        }
    }
}

/// WHOOP on Home: recovery ring, sleep, HRV, resting heart rate, strain, and the last 7 days.
/// Not connected: a card to connect.
struct ReadinessRing: View {
    @Environment(WhoopService.self) private var whoop
    @Environment(AppStore.self) private var store
    @State private var connecting = false

    static func color(_ r: Int) -> Color {
        let zone = WhoopReadiness.zone(r)
        return zone == .green ? Color(hex: 0x22C55E) : zone == .yellow ? Color(hex: 0xFACC15) : Color(hex: 0xEF4444)
    }

    var body: some View {
        let look = Theme.look
        Group {
            if !whoop.isConnected {
                Button { connecting = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "heart.text.square.fill").font(.system(size: 34)).foregroundStyle(look.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Connect WHOOP").font(.headline)
                            Text(whoop.isConfigured ? "See recovery, sleep, HRV and strain here, and let recovery set how hard you go."
                                 : "This build doesn't have the WHOOP keys. Install the newest TestFlight build.")
                                .font(.subheadline).foregroundStyle(look.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(look.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lookCard(highlight: true)
                }
                .buttonStyle(.plain)
            } else if let t = whoop.today, let r = t.recovery {
                connected(t, r)
            } else {
                HStack {
                    ProgressView()
                    Text(whoop.isSyncing ? "Getting today's WHOOP numbers…" : "No WHOOP recovery yet today. Open WHOOP to sync, then come back.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lookCard()
            }
        }
        .sheet(isPresented: $connecting) { NavigationStack { WhoopSettingsView() } }
    }

    private func connected(_ t: WhoopToday, _ r: Int) -> some View {
        let look = Theme.look
        let color = Self.color(r)
        let zone = WhoopReadiness.zone(r)
        let week = Array(store.whoopDays.suffix(7))
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(look.field, lineWidth: 12)
                    Circle().trim(from: 0, to: CGFloat(r) / 100)
                        .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(r)%").font(look.number(30)).monospacedDigit()
                        Text("recovery").font(.caption2).foregroundStyle(look.secondary)
                    }
                }
                .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text(zone == .green ? "Green. Go heavy." : zone == .yellow ? "Yellow. Hit your numbers." : "Red. Get it done, no heroics.")
                        .font(.headline).foregroundStyle(color)
                    if let line = WhoopReadiness.coachLine(t) {
                        Text(line).font(.caption).foregroundStyle(look.secondary).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                stat(t.sleepHours.map { h in let m = Int((h * 60).rounded()); return "\(m / 60):\(String(format: "%02d", m % 60))" } ?? "--",
                     "Sleep", t.sleepPerformance.map { "\($0)%" })
                stat(t.hrv.map { "\(Int($0.rounded()))" } ?? "--", "HRV ms", nil)
                stat(t.restingHR.map(String.init) ?? "--", "RHR", nil)
                stat(t.strain.map { String(format: "%.1f", $0) } ?? "--", "Strain", nil)
            }
            if week.count >= 3 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Last 7 days").font(.caption.weight(.heavy)).foregroundStyle(look.secondary)
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, d in
                            VStack(spacing: 3) {
                                Text(d.recovery.map { "\($0)" } ?? "").font(.system(size: 10, weight: .bold)).monospacedDigit()
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(d.recovery.map(Self.color) ?? look.field)
                                    .frame(height: CGFloat(max(6, d.recovery ?? 6)) * 0.6)
                                Text(d.sleepHours.map { String(format: "%.1fh", $0) } ?? "")
                                    .font(.system(size: 9)).foregroundStyle(look.secondary).monospacedDigit()
                                Text(d.date.formatted(.dateTime.weekday(.narrow))).font(.caption2.weight(.semibold))
                                    .foregroundStyle(look.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 100, alignment: .bottom)
                    Text("Bars: recovery %. Below: hours slept.").font(.caption2).foregroundStyle(look.secondary)
                }
            }
            if !WhoopReadiness.isCurrent(t, now: Date()) {
                Text("From \(t.fetchedAt.formatted(.relative(presentation: .named))). Open WHOOP to sync, then come back.")
                    .font(.caption).foregroundStyle(look.secondary)
            }
        }
        .padding(16)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: look.radius))
        .overlay(RoundedRectangle(cornerRadius: look.radius).stroke(color.opacity(0.5), lineWidth: 1))
    }

    private func stat(_ value: String, _ label: String, _ sub: String?) -> some View {
        let look = Theme.look
        return VStack(spacing: 2) {
            Text(value).font(look.number(22)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.caption2).foregroundStyle(look.secondary)
            if let sub { Text(sub).font(.caption2.weight(.semibold)).foregroundStyle(look.secondary) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(look.field, in: RoundedRectangle(cornerRadius: 10))
    }
}


// MARK: - Home styles (Dec 26): cards, day timeline, tile dashboard

enum HomeStyle: String, CaseIterable, Identifiable {
    case cards, day, timeline, tiles
    static let key = "home.style"
    var id: String { rawValue }
    var name: String {
        switch self {
        case .cards: return "Cards"
        case .day: return "Day"
        case .timeline: return "Timeline"
        case .tiles: return "Tiles"
        }
    }
    var blurb: String {
        switch self {
        case .cards: return "Big cards, one under the other"
        case .day: return "Cards on a timeline: morning, now, tonight, this week"
        case .timeline: return "Your day in time order: sleep, recovery, training, sauna, food"
        case .tiles: return "Widget-style tiles, every number at a glance"
        }
    }
}

extension HomeView {
    /// Widget-style grid: recovery and today side by side, every stat as a tile, protein as a wide bar.
    @ViewBuilder
    func tileDashboard(_ session: Session) -> some View {
        let look = Theme.look
        let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        VStack(spacing: 10) {
            LazyVGrid(columns: cols, spacing: 10) {
                recoveryTile
                todayTile(session)
                ForEach(allTiles.filter { $0.id != "protein" }) { t in
                    if let tap = t.tap {
                        Button(action: tap) { tile(t.value, t.label, icon: t.icon, good: t.good) }.buttonStyle(.plain)
                    } else {
                        tile(t.value, t.label, icon: t.icon, good: t.good)
                    }
                }
            }
            if let p = store.nutritionAdvice?.proteinGrams, p > 0 {
                Button { logFood = true } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Protein", systemImage: "fork.knife").font(.headline)
                            Spacer()
                            Text("\(store.proteinToday) / \(p) g").font(look.number(20)).monospacedDigit()
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(look.field)
                                Capsule().fill(store.proteinToday >= p ? look.done : look.accent)
                                    .frame(width: g.size.width * min(1, Double(store.proteinToday) / Double(p)))
                            }
                        }
                        .frame(height: 10)
                    }
                    .padding(14)
                    .lookCard()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var recoveryTile: some View {
        let look = Theme.look
        let r = whoop.today?.recovery
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Circle().stroke(look.field, lineWidth: 10)
                Circle().trim(from: 0, to: Double(r ?? 0) / 100)
                    .stroke(r.map(ReadinessRing.color) ?? look.secondary, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(r.map { "\($0)%" } ?? "–").font(look.number(26)).monospacedDigit()
            }
            .frame(width: 92, height: 92)
            .frame(maxWidth: .infinity)
            Text(whoop.today?.sleepHours.map { String(format: "Recovery · slept %.1f h", $0) } ?? "Recovery")
                .font(.caption).foregroundStyle(look.secondary).lineLimit(2, reservesSpace: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .lookCard()
    }

    private func todayTile(_ session: Session) -> some View {
        let look = Theme.look
        let done = store.loggedToday && store.draft.startedAt == nil
        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: done ? "Done today" : "Today", color: look.accent)
            Text(done ? store.slotName(store.nextSlot) : session.title).font(look.title(22)).lineLimit(2).minimumScaleFactor(0.6)
            Text(done ? "Next up" : "about \(TimeBox.minutes(session)) min").font(.caption).foregroundStyle(look.secondary)
            Spacer(minLength: 0)
            if !done {
                Button {
                    store.startWorkout()
                    go()
                } label: {
                    Label(store.draft.startedAt == nil ? "START" : "BACK TO IT", systemImage: "play.fill")
                        .font(.system(size: 15, weight: .black, design: look.bodyDesign))
                        .foregroundStyle(look.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(look.accent, in: RoundedRectangle(cornerRadius: max(look.radius - 6, 2)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .lookCard(highlight: !done)
    }
}

/// Home as today's timeline: sleep, recovery, training, sauna, food and steps, in time order.
/// Things still to come are greyed out.
struct DayTimeline: View {
    @Environment(AppStore.self) private var store
    @Environment(WhoopService.self) private var whoop
    let go: () -> Void

    struct Entry: Identifiable {
        let time: Date
        let icon: String
        let title: String
        let detail: String
        var upcoming = false
        var id: String { title + time.description }
    }

    var entries: [Entry] {
        let now = Date()
        let cal = Calendar.current
        let morning = whoop.today?.cycleStart.flatMap { cal.isDateInToday($0) ? $0 : nil }
            ?? cal.date(bySettingHour: 6, minute: 30, second: 0, of: now) ?? now
        var out: [Entry] = []
        if let h = whoop.today?.sleepHours {
            out.append(Entry(time: morning.addingTimeInterval(-60), icon: "bed.double.fill",
                             title: "Slept \(Int(h))h \(Int((h - Double(Int(h))) * 60))m",
                             detail: whoop.today?.sleepPerformance.map { "Sleep performance \($0)%" } ?? "From WHOOP"))
        }
        if let r = whoop.today?.recovery {
            out.append(Entry(time: morning, icon: "heart.circle.fill", title: "Recovery \(r)%",
                             detail: [whoop.today?.hrv.map { "HRV \(Int($0)) ms" }, whoop.today?.restingHR.map { "resting HR \($0)" }]
                                .compactMap { $0 }.joined(separator: " · ")))
        }
        for log in store.recentLogs where cal.isDateInToday(log.date) {
            let parts = [log.heart?.caloriesText, log.heart?.strain.map { String(format: "strain %.1f", $0) }].compactMap { $0 }
            out.append(Entry(time: log.date, icon: "dumbbell.fill", title: log.title, detail: parts.isEmpty ? "Done" : parts.joined(separator: " · ")))
        }
        if let started = store.draft.startedAt {
            out.append(Entry(time: started, icon: "timer", title: "\(store.session.title) in progress", detail: "Tap to get back to it"))
        }
        for s in store.saunaSessions where cal.isDateInToday(s.date) {
            out.append(Entry(time: s.date, icon: "flame.fill", title: "Sauna \(s.minutes) min", detail: s.tempF.map { "\($0)°F" } ?? ""))
        }
        if store.proteinToday > 0 || store.caloriesToday > 0 {
            let target = store.nutritionAdvice?.proteinGrams.map { " of \($0)" } ?? ""
            out.append(Entry(time: now.addingTimeInterval(-2), icon: "fork.knife", title: "Protein \(store.proteinToday) g\(target) so far",
                             detail: "\(store.caloriesToday) calories eaten"))
        }
        if let steps = store.stepsToday {
            out.append(Entry(time: now.addingTimeInterval(-1), icon: "shoeprints.fill", title: "\(steps.formatted()) steps",
                             detail: "Goal \(AppStore.stepsTarget.formatted())"))
        }
        // Still to come.
        if !store.loggedToday && store.draft.startedAt == nil {
            out.append(Entry(time: now, icon: "dumbbell", title: store.session.title,
                             detail: "about \(TimeBox.minutes(store.session)) min · tap to start", upcoming: true))
        }
        if !store.saunaToday {
            out.append(Entry(time: now.addingTimeInterval(1), icon: "flame", title: "Sauna", detail: "Best right after training", upcoming: true))
        }
        let bed = cal.date(bySettingHour: 22, minute: 0, second: 0, of: now) ?? now
        if now < bed {
            out.append(Entry(time: bed, icon: "moon.fill", title: "Wind down", detail: "In bed by 10:30 for 7+ hours", upcoming: true))
        }
        return out.sorted { $0.time < $1.time }
    }

    var body: some View {
        let look = Theme.look
        let list = entries
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: "Your day", color: look.accent).padding(.bottom, 10)
            ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                let isWorkout = e.icon == "dumbbell" || e.icon == "timer"
                Button {
                    if isWorkout { store.startWorkout(); go() }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Text(e.upcoming && e.icon != "moon.fill" ? "Next" : e.time.formatted(date: .omitted, time: .shortened))
                            .font(.caption.monospacedDigit()).foregroundStyle(look.secondary)
                            .frame(width: 62, alignment: .trailing)
                        VStack(spacing: 0) {
                            Image(systemName: e.icon).font(.system(size: 13, weight: .bold))
                                .foregroundStyle(e.upcoming ? look.secondary : look.onAccent)
                                .frame(width: 28, height: 28)
                                .background(e.upcoming ? look.field : look.accent, in: Circle())
                            if i < list.count - 1 {
                                Rectangle().fill(look.line).frame(width: 2).frame(maxHeight: .infinity)
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title).font(.headline).foregroundStyle(e.upcoming ? look.secondary : look.text)
                            if !e.detail.isEmpty {
                                Text(e.detail).font(.caption).foregroundStyle(look.secondary)
                            }
                        }
                        .padding(.bottom, 16)
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(.plain)
                .disabled(!isWorkout)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lookCard()
    }
}


// MARK: - Day style (Dec 27): cards hung on a timeline

extension HomeView {
    /// Where each Home card sits on the day. Anything new goes under "This week".
    static func dayStop(_ id: String) -> Int {
        switch id {
        case "readiness", "habits", "checkin": return 0
        case "mission", "quick", "build", "event": return 1
        case "sauna", "coach": return 2
        default: return 3
        }
    }

    struct DayStop {
        let time: String
        let icon: String
        let title: String
        var lines: [String]
        var now = false
        var cards: [String]
    }

    func dayStops(_ session: Session) -> [DayStop] {
        let cal = Calendar.current
        let now = Date()
        let visible = store.homeLayout.visible
        func cards(_ stop: Int) -> [String] { visible.filter { Self.dayStop($0) == stop } }
        let t = whoop.today
        let wake = t?.cycleStart.flatMap { cal.isDateInToday($0) ? $0 : nil }

        var morning: [String] = []
        if let h = t?.sleepHours { morning.append("Slept \(Int(h))h \(Int((h - Double(Int(h))) * 60))m" + (t?.sleepPerformance.map { " · \($0)% sleep performance" } ?? "")) }
        if let r = t?.recovery {
            morning.append("Recovery \(r)%" + ([t?.hrv.map { "HRV \(Int($0))" }, t?.restingHR.map { "RHR \($0)" }].compactMap { $0 }.map { " · " + $0 }.joined()))
        }

        var today: [String] = []
        for log in store.recentLogs where cal.isDateInToday(log.date) {
            let extra = [log.heart?.caloriesText, log.heart?.strain.map { String(format: "strain %.1f", $0) }].compactMap { $0 }
            today.append("Done \(log.date.formatted(date: .omitted, time: .shortened)): \(log.title)" + (extra.isEmpty ? "" : " · " + extra.joined(separator: " · ")))
        }
        if let started = store.draft.startedAt {
            today.append("\(session.title) running since \(started.formatted(date: .omitted, time: .shortened))")
        } else if !store.loggedToday {
            today.append("Next: \(session.title) · about \(TimeBox.minutes(session)) min")
        }
        if store.proteinToday > 0 || store.caloriesToday > 0 {
            let target = store.nutritionAdvice?.proteinGrams.map { " of \($0)" } ?? ""
            today.append("Protein \(store.proteinToday) g\(target) · \(store.caloriesToday) cal")
        }
        if let steps = store.stepsToday { today.append("\(steps.formatted()) steps of \(AppStore.stepsTarget.formatted())") }

        var tonight: [String] = []
        for sn in store.saunaSessions where cal.isDateInToday(sn.date) {
            tonight.append("Sauna \(sn.minutes) min at \(sn.date.formatted(date: .omitted, time: .shortened))")
        }
        if !store.saunaToday { tonight.append("Sauna: best right after training") }
        tonight.append("Wind down by 10:00 PM for 7+ hours")

        let p = store.program
        let done = p.order.filter { p.doneSlots.contains($0.rawValue) }.count
        let week = ["Week \(p.weekInBlock) of \(p.length) · \(done) of \(p.order.count) sessions done"]

        return [
            DayStop(time: wake?.formatted(date: .omitted, time: .shortened) ?? "Morning", icon: "sunrise.fill", title: "Morning",
                    lines: morning, cards: cards(0)),
            DayStop(time: now.formatted(date: .omitted, time: .shortened), icon: "bolt.fill", title: "Now",
                    lines: today, now: true, cards: cards(1)),
            DayStop(time: "Tonight", icon: "moon.fill", title: "Tonight", lines: tonight, cards: cards(2)),
            DayStop(time: "Week", icon: "calendar", title: "This week", lines: week, cards: cards(3)),
        ].filter { !$0.lines.isEmpty || !$0.cards.isEmpty }
    }

    /// Cards and timeline together: each stop on the line has its time, a few one-line facts, then its cards.
    @ViewBuilder
    func dayPlan(_ session: Session) -> some View {
        let look = Theme.look
        let stops = dayStops(session)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: stop.icon).font(.system(size: 13, weight: .bold))
                            .foregroundStyle(stop.now ? look.onAccent : look.accent)
                            .frame(width: 30, height: 30)
                            .background(stop.now ? look.accent : look.field, in: Circle())
                            .overlay(Circle().stroke(look.accent, lineWidth: stop.now ? 0 : 1.5))
                        Text(look.uppercaseTitles ? stop.title.uppercased() : stop.title).font(look.title(22))
                        Spacer()
                        Text(stop.time).font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(look.secondary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        if !stop.lines.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(stop.lines, id: \.self) { line in
                                    Text(line).font(.subheadline).foregroundStyle(look.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        if !stop.cards.isEmpty {
                            CardColumns(ids: stop.cards) { id in card(id, session) }
                        }
                    }
                    .padding(.leading, 42)
                    .padding(.bottom, i < stops.count - 1 ? 22 : 0)
                }
                .background(alignment: .topLeading) {
                    if i < stops.count - 1 {
                        Rectangle().fill(stop.now ? look.accent : look.line).frame(width: 2)
                            .padding(.leading, 14).padding(.top, 30)
                    }
                }
            }
        }
    }
}
