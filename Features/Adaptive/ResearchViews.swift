import SwiftUI
import UniformTypeIdentifiers
import Hybrid12Engine

// MARK: - Today: smart warm-up

/// A warm-up fitted to today's lifts, the time of day and any sore spot. Hidden once work is logged.
struct SmartWarmUpCard: View {
    @Environment(AppStore.self) private var store
    let session: Session
    @State private var open = true

    var body: some View {
        let look = Theme.look
        let started = store.draft.entries.values.contains { $0.hasCompletedWork }
        let moves = WarmUpPrep.moves(session, sore: Set(store.soreSpots.map(\.area)),
                                     hour: Calendar.current.component(.hour, from: Date()), catalog: store.catalog)
        if store.adaptive.smartWarmup, !started, !moves.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Button { withAnimation { open.toggle() } } label: {
                    HStack {
                        Label("Warm-up · about 6 min", systemImage: "flame").font(.headline)
                        Spacer()
                        Text(open ? "Hide" : "Show").font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(.plain)
                if open {
                    ForEach(moves, id: \.self) { m in
                        Label(m, systemImage: "circle").font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Then the ramp-up sets on your first lift.").font(.caption).foregroundStyle(look.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lookCard()
        }
    }
}

// MARK: - Plan: short week

/// "Only N days this week": the other sessions are marked done, their main lifts come along.
struct ShortWeekCard: View {
    @Environment(AppStore.self) private var store
    @State private var message: String?
    @State private var confirm: Int?

    var body: some View {
        let open = store.program.order.filter { !store.program.isDone($0) }
        Card(title: "Short on days this week?") {
            if open.count <= 1 {
                Text("One session or less left this week.").font(.subheadline).foregroundStyle(Theme.secondary)
            } else {
                Text("\(open.count) sessions left. Pick how many you can do: the app keeps the ones with the main lifts and brings the other main lifts along as 2 extra sets (with the rescue switch on).")
                    .font(.subheadline).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    ForEach(1..<open.count, id: \.self) { n in
                        Button("Only \(n)") { confirm = n }.buttonStyle(.bordered)
                    }
                }
            }
            if let message {
                Text(message).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .confirmationDialog("Only \(confirm ?? 0) this week?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible) {
            Button("Shorten this week") { if let n = confirm { message = store.shortenWeek(to: n) }; confirm = nil }
            Button("Cancel", role: .cancel) { confirm = nil }
        } message: {
            Text("The other sessions are marked done for this week. You can undo it on the Week sessions card.")
        }
    }
}

// MARK: - Home: habit tags

/// Tag last night (before noon) or tonight; over time, shows what each does to next-day recovery.
struct HabitsCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let look = Theme.look
        let key = Habits.dayKey(store.habitDay)
        let tags = store.habitLog[key] ?? []
        let morning = Calendar.current.component(.hour, from: Date()) < 12
        VStack(alignment: .leading, spacing: 10) {
            Text(morning ? "Last night" : "Tonight").font(.headline)
            FlowTags(items: Habit.allCases.map { h in (h.name, tags.contains(h), { store.toggleHabit(h) }) })
            let effects = store.habitEffects
            if effects.isEmpty {
                Text("Tag a few weeks of nights and the app shows what each one does to your WHOOP recovery.")
                    .font(.caption).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(effects, id: \.habit) { e in
                    Text("\(e.habit.name): recovery \(e.diff > 0 ? "+" : "")\(e.diff) the next day")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(e.diff < 0 ? look.text : look.done)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lookCard()
    }
}

/// Wrapping row of on/off chips.
struct FlowTags: View {
    let items: [(String, Bool, () -> Void)]
    var body: some View {
        let look = Theme.look
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                let (name, on, tap) = items[i]
                Button(action: tap) {
                    Text(name).font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(on ? look.onAccent : look.text)
                        .background(on ? look.accent : look.accent.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Progress: easy vs hard

struct EasyHardCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let z = store.zoneWeek
        if z.easy + z.moderate + z.hard > 0 {
            Card(title: "Easy vs hard this week") {
                HStack {
                    stat(Int(z.easy.rounded()), "easy min\n(zones 1-2)")
                    stat(Int(z.moderate.rounded()), "middle min\n(zone 3)")
                    stat(Int(z.hard.rounded()), "hard min\n(zones 4-5)")
                }
                ProgressView(value: min(z.easy, Polarized.easyTarget), total: Polarized.easyTarget)
                    .tint(Theme.accent)
                Text(advice(z)).font(.caption).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func stat(_ v: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(v)").font(Theme.look.number(28)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func advice(_ z: (easy: Double, moderate: Double, hard: Double, easyShare: Double?)) -> String {
        let left = max(0, Int((Polarized.easyTarget - z.easy).rounded()))
        var s = left > 0 ? "\(left) easy minutes to the 150 a week target (Zone 2: you can talk in full sentences). "
                         : "Easy target hit. "
        if let share = z.easyShare, share < 0.6 {
            s += "Most of your cardio is in the middle or hard zones: keep easy days easy so the hard days can be hard."
        } else {
            s += "Aim for about 80% easy, 20% hard."
        }
        return s
    }
}

// MARK: - Progress: longevity tests

struct LongevityCard: View {
    @Environment(AppStore.self) private var store
    @State private var adding = false

    var body: some View {
        let look = Theme.look
        Card(title: "Longevity tests") {
            if let last = store.longevityTests.last {
                Text(last.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(look.secondary)
                ForEach(Longevity.lines(last), id: \.self) { line in
                    Text(line).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Four quick tests linked to living longer and better: sit-to-rise, one-leg stand, dead hang and a farmer hold (no walking room needed). Every 3 months.")
                    .font(.subheadline).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { adding = true } label: {
                Label(store.longevityTests.isEmpty ? "Take the tests" : "Test again", systemImage: "stopwatch")
                    .font(.headline)
            }
        }
        .sheet(isPresented: $adding) { LongevityTestSheet() }
    }
}

struct LongevityTestSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sit = 8
    @State private var left = true
    @State private var right = true
    @State private var hang = ""
    @State private var farmer = ""
    @State private var farmerWeight = "35"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Score: \(sit) / 10", value: $sit, in: 0...10)
                } header: { Text("Sit-to-rise") } footer: {
                    Text("Cross your legs, sit down on the floor and stand back up without using your hands. Start at 10: take 1 off for each hand, knee or forearm you use (down and up together).")
                }
                Section {
                    Toggle("Left leg: 10 seconds", isOn: $left)
                    Toggle("Right leg: 10 seconds", isOn: $right)
                } header: { Text("One-leg stand") } footer: {
                    Text("Barefoot, eyes open, other foot behind the standing calf, arms at your sides.")
                }
                Section("Dead hang (seconds)") {
                    TextField("e.g. 45", text: $hang).keyboardType(.numberPad)
                }
                Section {
                    TextField("Seconds", text: $farmer).keyboardType(.numberPad)
                    TextField("Pounds in each hand", text: $farmerWeight).keyboardType(.decimalPad)
                } header: { Text("Farmer hold") } footer: {
                    Text("Stand tall holding heavy dumbbells or kettlebells at your sides until your grip goes. Same weight each time.")
                }
            }
            .navigationTitle("Longevity tests")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.longevityTests.append(LongevityTest(
                            date: Date(), sitToRise: sit, oneLegLeft: left, oneLegRight: right,
                            hangSeconds: Int(hang).map { min(600, max(0, $0)) },
                            farmerSeconds: Int(farmer).map { min(600, max(0, $0)) },
                            farmerWeight: typedNumber(farmerWeight)))
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Plan: backup and export

struct BackupCard: View {
    @Environment(AppStore.self) private var store
    @State private var backupURL: URL?
    @State private var csvURL: URL?
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        let look = Theme.look
        Card(title: "Backup and export") {
            Text("Workouts sync through iCloud. Settings, goals, food, tests, notes and measurements live only on this phone: save a backup to Files now and then.")
                .font(.subheadline).foregroundStyle(look.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let backupURL {
                ShareLink(item: backupURL) { Label("Save backup file", systemImage: "square.and.arrow.up").font(.headline) }
            } else {
                Button { backupURL = store.makeBackup(); if backupURL == nil { message = "Couldn't make the backup." } } label: {
                    Label("Make a backup", systemImage: "externaldrive.badge.plus").font(.headline)
                }
            }
            Button { importing = true } label: {
                Label("Restore from a backup", systemImage: "arrow.counterclockwise").font(.headline)
            }
            if let csvURL {
                ShareLink(item: csvURL) { Label("Share workouts spreadsheet", systemImage: "tablecells").font(.headline) }
            } else {
                Button { csvURL = store.workoutsCSV() } label: {
                    Label("Export every set (CSV)", systemImage: "tablecells").font(.headline)
                }
            }
            if let message {
                Text(message).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.propertyList, .data]) { result in
            if case .success(let url) = result {
                message = store.restoreBackup(from: url)
                    ? "Restored. Close the app fully (swipe it away) and open it again to load everything."
                    : "That file isn't a Hybrid 12 backup."
            }
        }
    }
}
