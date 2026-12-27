import SwiftUI
import Hybrid12Engine

/// The 12-week plan, jump to week and start over.
struct PlanTab: View {
    @Environment(AppStore.self) private var store
    @Environment(RestTimer.self) private var timer
    @Environment(\.openLook) private var openLook
    @State private var jumpTarget: Int?
    @State private var findPlan = false
    @State private var confirmStartOver = false
    @State private var confirmStartOverAgain = false

    private var smartDetail: String {
        let all = SmartCoachingView.switches
        let on = all.filter { store.adaptive[keyPath: $0.path] }.count
        return on == 0 ? "All off" : "\(on) of \(all.count) on · tap to switch any off"
    }

    var body: some View {
        let week = store.week
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(week)
                    VStack(spacing: 10) {
                        Button { openLook() } label: {
                            linkRow("Look", detail: "\(Theme.look.name) · Lock Screen · app icon", icon: "paintpalette.fill")
                        }
                        NavigationLink { WhoopSettingsView() } label: {
                            linkRow("WHOOP and heart rate", detail: "Recovery, live heart rate from any strap", icon: "heart.text.square.fill")
                        }
                        NavigationLink { SmartCoachingView() } label: {
                            linkRow("Smart coaching", detail: smartDetail,
                                    icon: "brain.head.profile")
                        }
                        NavigationLink { SmartInsightsView() } label: {
                            linkRow("Smart insights", detail: "Plateaus, best reps, injury warning, jump test", icon: "sparkles")
                        }
                        NavigationLink { EquipmentView() } label: {
                            linkRow("Equipment", detail: { var g = store.gear; g.hidden = []; return g == .standard }() ? "Standard home gym" : "Your gear",
                                    icon: "dumbbell.fill")
                        }
                        NavigationLink { ExerciseLibraryView() } label: {
                            linkRow("Exercise library", detail: store.gear.hidden.isEmpty
                                    ? "\(store.catalog.mainLifts.count + store.catalog.accessories.count) exercises · remove ones you'll never use"
                                    : "\(store.gear.hidden.count) never used", icon: "books.vertical.fill")
                        }
                        Button { findPlan = true } label: {
                            linkRow("Find my plan", detail: "Answer about 20 questions, get the program that fits you", icon: "questionmark.bubble.fill")
                        }
                        NavigationLink { ProgramsView() } label: {
                            linkRow("Programs", detail: programDetail, icon: "square.stack.3d.up.fill")
                        }
                        NavigationLink { GoalView() } label: {
                            linkRow("Goal", detail: store.goalStatus?.text ?? (store.goal == nil ? "Set a target and a date" : "Set"),
                                    icon: "flag.checkered")
                        }
                        NavigationLink { EventView() } label: {
                            linkRow("Event", detail: store.activeEvent.map { "\($0.title): \(EventPlan.phase($0, now: Date()).name)" }
                                        ?? "Train toward a race or a date", icon: "calendar.badge.clock")
                        }
                        NavigationLink { PrivacyView() } label: {
                            linkRow("Privacy", detail: "Your data stays yours", icon: "lock.shield.fill")
                        }
                    }
                    .buttonStyle(.plain)
                    NextBlockCard()
                    thisWeekCard(week)
                    ShortWeekCard()
                    weeksCard(week)
                    Card(title: "\(id.phaseName(week.phase)) sessions") {
                        ForEach(sessionLines(week), id: \.self) { line in
                            Text(line).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Card(title: "Phases") {
                        ForEach(Phase.allCases, id: \.self) { phase in
                            phaseRow(phase, current: phase == week.phase)
                        }
                    }
                    Card(title: "How it works") {
                        Text(id.howItWorks)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    BackupCard()
                    Card(title: "Web app data") {
                        Text("Bring over your week, weights, sessions, weigh-ins, waist and cardio from the web app's export file.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ImportButton()
                    }
                    startOverButton
                }
                .padding()
                .readableWidth()
            }
            .background(Theme.background)
            .navigationTitle(Theme.look.uppercaseTitles ? "PLAN" : "Plan")
            .sheet(isPresented: $findPlan) { PlanFinderView() }
            .confirmationDialog(jumpTarget.map { "Jump to week \($0)?" } ?? "",
                                isPresented: Binding(get: { jumpTarget != nil }, set: { if !$0 { jumpTarget = nil } }),
                                titleVisibility: .visible) {
                Button("Jump to week \(jumpTarget ?? 1)") {
                    if let n = jumpTarget {
                        timer.done()
                        store.jump(toWeekInCycle: n)
                    }
                    jumpTarget = nil
                }
            } message: {
                Text("This week's finished sessions and today's unsaved session are cleared. Your lifts and logs stay.")
            }
        }
    }

    private var id: ProgramID { store.program.program }

    private var programDetail: String {
        store.program.program == .hybrid12 ? "Hybrid 12 · switch any time"
            : "\(store.program.program.name) · \(store.program.days) days"
    }

    private func sessionLines(_ week: ProgramWeek) -> [String] {
        id == .hybrid12
            ? PlanText.sessions(week.phase, runMinutes: store.program.runMinutes, catalog: store.catalog)
            : PlanText.programSessions(state: store.program, catalog: store.catalog)
    }

    private func linkRow(_ title: String, detail: String, icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Theme.onAccent)
                .frame(width: 40, height: 40)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(Theme.secondary)
        }
        .padding(14)
        .lookCard()
        .contentShape(Rectangle())
    }

    private func header(_ week: ProgramWeek) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(id.name) · Week \(store.program.weekInBlock) of \(store.program.length) · \(id.phaseName(week.phase))").font(.headline)
            Text("Cycle \(week.cycle) · \(store.program.doneCount) of \(store.program.order.count) sessions done this week")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
        }
    }

    /// Which sessions count as done this week, and why. Tap to fix a wrong one.
    private func thisWeekCard(_ week: ProgramWeek) -> some View {
        Card(title: "Week \(store.program.weekInBlock) sessions") {
            Text("Tap Mark to fix a session that's wrong.")
                .font(.caption).foregroundStyle(Theme.secondary)
            NavigationLink { SessionHistoryView() } label: {
                Label("Session history and why today", systemImage: "list.bullet.rectangle")
                    .font(.subheadline.weight(.semibold))
            }
            ForEach(store.weekStatus, id: \.slot) { row in
                HStack(spacing: 10) {
                    Image(systemName: icon(row.status))
                        .foregroundStyle(row.status == .toDo ? Theme.secondary : Theme.done)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.slotName(row.slot)).font(.subheadline.weight(.semibold))
                        Text(statusText(row.status)).font(.caption).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Button(row.status == .toDo ? "Mark done" : "Mark not done") {
                        store.setDone(row.slot, row.status == .toDo)
                    }
                    .font(.caption.weight(.bold))
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func icon(_ s: Program.SlotStatus) -> String {
        switch s {
        case .logged: return "checkmark.circle.fill"
        case .markedDone: return "checkmark.circle"
        case .toDo: return "circle"
        }
    }

    private func statusText(_ s: Program.SlotStatus) -> String {
        switch s {
        case .logged(let d): return "Logged \(d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))"
        case .markedDone: return "Marked done, nothing logged"
        case .toDo: return "To do"
        }
    }

    private func weeksCard(_ week: ProgramWeek) -> some View {
        Card(title: "This program (\(store.program.length) weeks)") {
            Text("Tap a week to jump to it.")
                .font(.caption)
                .foregroundStyle(Theme.secondary)
            NavigationLink { ProgramPreviewView(id: store.program.program) } label: {
                Label("Preview every week's workouts", systemImage: "eye").font(.subheadline.weight(.semibold))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(PlanText.programWeeks(store.program)) { w in
                    Button {
                        if w.status != .current { jumpTarget = w.wk }
                    } label: {
                        weekCell(w)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func weekCell(_ w: PlanText.PlanWeek) -> some View {
        let current = w.status == .current
        return VStack(spacing: 2) {
            HStack(spacing: 3) {
                if w.status == .past {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Theme.done)
                }
                Text("\(w.wk)").font(.title3.weight(.bold)).monospacedDigit()
            }
            Text(w.isDeload ? "Back-off" : id.phaseName(w.phase))
                .font(.caption2)
                .foregroundStyle(w.isDeload ? Color.blue : Theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(current ? Theme.accent.opacity(0.3) : Theme.field, in: RoundedRectangle(cornerRadius: max(Theme.look.radius - 8, 2)))
        .overlay(RoundedRectangle(cornerRadius: max(Theme.look.radius - 8, 2)).stroke(current ? Theme.accent : .clear, lineWidth: 1.5))
        .accessibilityLabel("Week \(w.wk), \(w.isDeload ? "back-off week" : id.phaseName(w.phase))\(current ? ", current" : "")")
    }

    private func phaseRow(_ phase: Phase, current: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(id.phaseName(phase)).font(.headline)
                Text(PlanText.weeks(phase)).font(.subheadline).foregroundStyle(Theme.secondary)
                Spacer()
                if current {
                    Text("Now").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                }
            }
            if id == .hybrid12 {
                Text(PlanText.focus(phase)).font(.subheadline)
                Text(PlanText.scheme(phase)).font(.caption).foregroundStyle(Theme.secondary)
            } else {
                Text(id.phaseBlurb(phase)).font(.subheadline)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var startOverButton: some View {
        Button("Start over", role: .destructive) { confirmStartOver = true }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .confirmationDialog("Start over from week 1?", isPresented: $confirmStartOver, titleVisibility: .visible) {
                Button("Start over", role: .destructive) { confirmStartOverAgain = true }
            } message: {
                Text("This erases your weights, sessions, cardio, weigh-ins and waist entries.")
            }
            .alert("Erase everything?", isPresented: $confirmStartOverAgain) {
                Button("Cancel", role: .cancel) {}
                Button("Erase", role: .destructive) {
                    timer.done()
                    store.startOver()
                }
            } message: {
                Text("This can't be undone.")
            }
    }
}
