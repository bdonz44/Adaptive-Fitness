import SwiftUI
import Hybrid12Engine

/// Every workout you've finished, this week's sessions, and why today is the session it is.
struct SessionHistoryView: View {
    @Environment(AppStore.self) private var store
    @State private var items: [HistoryItem] = []
    @State private var logging = false

    var body: some View {
        let look = Theme.look
        List {
            Section("Today") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.session.title).font(.headline)
                    Text(store.todayReason).font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section {
                ForEach(store.weekStatus, id: \.slot) { row in
                    HStack(spacing: 10) {
                        Image(systemName: icon(row.status))
                            .foregroundStyle(row.status == .toDo ? look.secondary : (row.status == .markedDone ? .orange : look.done))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(store.slotName(row.slot)).font(.subheadline.weight(.semibold))
                            Text(status(row.status)).font(.caption).foregroundStyle(look.secondary)
                        }
                        Spacer()
                        if row.slot == store.draft.slot && store.draft.custom == nil {
                            Text("TODAY").font(.caption2.weight(.heavy)).foregroundStyle(look.accent)
                        }
                    }
                }
            } header: { Text("This week (week \(store.program.weekInBlock))") } footer: {
                Text("Orange: counted as done with no workout saved (skipped, or marked done by hand). Fix it on Plan → Week sessions.")
            }
            ForEach(groups, id: \.start) { g in
                Section("Week of " + g.start.formatted(.dateTime.month(.abbreviated).day())) {
                    ForEach(g.items) { item in
                        NavigationLink { SessionDetailView(item: item) } label: { row(item) }
                    }
                }
            }
            if items.isEmpty {
                Text("No finished workouts yet.").foregroundStyle(look.secondary)
            }
        }
        .navigationTitle("Session history")
        .onAppear { items = store.history() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { logging = true } label: { Label("Log a past workout", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $logging, onDismiss: { items = store.history() }) { LogPastWorkoutView() }
    }

    private var groups: [(start: Date, items: [HistoryItem])] {
        var cal = Calendar.current
        cal.firstWeekday = 2
        let byWeek = Dictionary(grouping: items) { cal.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
        return byWeek.keys.sorted(by: >).map { (start: $0, items: byWeek[$0]!.sorted { $0.date > $1.date }) }
    }

    private func row(_ item: HistoryItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(item.title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(item.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            Text(summary(item)).font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private func summary(_ item: HistoryItem) -> String {
        var parts = ["Program week \(store.displayWeek(item.week))"]
        if item.sets > 0 { parts.append("\(item.sets) sets") }
        if item.pounds > 0 { parts.append("\(Volume.short(item.pounds)) lb") }
        if let a = item.heart?.average { parts.append("avg \(a) bpm") }
        if item.slot == Slot.R.rawValue { parts.append("extra") }
        return parts.joined(separator: " · ")
    }

    private func icon(_ s: Program.SlotStatus) -> String {
        switch s {
        case .logged: return "checkmark.circle.fill"
        case .markedDone: return "exclamationmark.circle"
        case .toDo: return "circle"
        }
    }

    private func status(_ s: Program.SlotStatus) -> String {
        switch s {
        case .logged(let d): return "Done " + d.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().hour().minute())
        case .markedDone: return "Counted as done, no workout saved"
        case .toDo: return "Still to do"
        }
    }
}

struct SessionDetailView: View {
    @Environment(AppStore.self) private var store
    let item: HistoryItem

    var body: some View {
        let look = Theme.look
        List {
            Section {
                Text(item.date.formatted(date: .complete, time: .shortened)).font(.subheadline)
                if item.pounds > 0 { Text("\(Int(item.pounds.rounded()).formatted()) lb lifted").font(.subheadline) }
                if let h = item.heart { Label(h.line, systemImage: "heart.fill").font(.subheadline) }
                if let t = item.heart?.trace, t.count >= 6 { HeartTraceChart(trace: t, height: 120) }
            }
            ForEach(Array(store.historyDetail(item).enumerated()), id: \.offset) { _, row in
                Section(row.name) {
                    ForEach(Array(row.sets.enumerated()), id: \.offset) { i, s in
                        HStack {
                            Text("Set \(i + 1)").foregroundStyle(look.secondary)
                            Spacer()
                            Text(s).monospacedDigit()
                        }
                    }
                }
            }
        }
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
