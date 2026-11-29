import SwiftUI
import Hybrid12Engine

// MARK: - Gym setup in 60 seconds

struct GymSetupView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var setup = GymSetup()
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Barbell") {
                    Picker("Barbell", selection: $setup.plates) {
                        ForEach(GymSetup.Plates.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    if setup.plates != .none {
                        Picker("Smallest plates", selection: $setup.smallestPlate) {
                            Text("2.5 lb").tag(2.5)
                            Text("5 lb").tag(5.0)
                        }
                        Toggle("Landmine", isOn: $setup.landmine)
                    }
                }
                Section("Dumbbells") {
                    Picker("Dumbbells", selection: $setup.dumbbells) {
                        ForEach(GymSetup.Dumbbells.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                }
                Section("Kettlebells (tap each one you own)") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                        ForEach(GymSetup.bellChoices, id: \.self) { w in
                            let on = setup.kettlebells.contains(w)
                            Button {
                                if on { setup.kettlebells.removeAll { $0 == w } } else { setup.kettlebells = (setup.kettlebells + [w]).sorted() }
                            } label: {
                                Text(lb(w)).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 36)
                                    .foregroundStyle(on ? Theme.look.onAccent : Theme.look.text)
                                    .background(on ? Theme.look.accent : Theme.look.accent.opacity(0.1), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Section("Everything else") {
                    Toggle("Bench", isOn: $setup.bench)
                    Toggle("Pull-up bar", isOn: $setup.pullupBar)
                    Toggle("TRX or suspension straps", isOn: $setup.trx)
                    Toggle("Heavy bag", isOn: $setup.bag)
                    Toggle("Treadmill", isOn: $setup.treadmill)
                    Toggle("Battle ropes", isOn: $setup.ropes)
                }
                Section {
                    Toggle("Room to walk 40 yards (carries, crawls)", isOn: $setup.carrySpace)
                    Toggle("Low ceiling (no standing overhead barbell)", isOn: $setup.lowCeiling)
                } header: { Text("Your space") } footer: {
                    Text("Anything your gear or space can't do is swapped for something it can. You can fine-tune it all later on Plan → Equipment.")
                }
                Section("Programs that fit") {
                    Text(setup.suggestedPrograms().prefix(3).map(\.name).joined(separator: " · "))
                        .font(.subheadline)
                }
            }
            .navigationTitle("Set up your gym")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { store.applySetup(setup); dismiss() }.bold()
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if store.gymSetupDone || store.gear != .standard { setup = GymSetup(store.gear) }
            }
        }
    }
}

/// Home, first run: set up the gym before anything else.
struct SetupPromptCard: View {
    @State private var open = false
    var body: some View {
        let look = Theme.look
        VStack(alignment: .leading, spacing: 10) {
            Text("Set up your gym").font(.title3.bold())
            Text("60 seconds: what you own and how much room you have. Every workout is then built for your gym.")
                .font(.subheadline).foregroundStyle(look.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { open = true } label: {
                Text("Start").font(.headline).frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent).tint(look.accent)
        }
        .padding(16)
        .lookCard()
        .sheet(isPresented: $open) { GymSetupView() }
    }
}

// MARK: - Event mode

struct EventView: View {
    @Environment(AppStore.self) private var store
    @State private var kind: RaceEvent.Kind = .hyrox
    @State private var date = Calendar.current.date(byAdding: .day, value: 56, to: Date()) ?? Date()
    @State private var name = ""
    @State private var loaded = false

    var body: some View {
        let look = Theme.look
        let event = RaceEvent(kind: kind, date: date, name: name)
        Form {
            Section {
                Picker("Event", selection: $kind) {
                    ForEach(RaceEvent.Kind.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                DatePicker("Date", selection: $date, in: Date()..., displayedComponents: .date)
                TextField("Name (optional)", text: $name)
            } footer: {
                Text("The app counts down and shapes training: normal building until 6 weeks out, then finishers become race practice, then a 10-day taper (fewer sets, same heavy weights), then a short, sharp race week and an easy week after.")
            }
            Section("Your timeline") {
                ForEach(timeline(event), id: \.0) { row in
                    HStack {
                        Text(row.0).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(row.1).font(.subheadline).foregroundStyle(look.secondary)
                    }
                }
                Text("Race practice finisher: " + kind.simulation.detail)
                    .font(.caption).foregroundStyle(look.secondary)
            }
            Section {
                if store.program.program != kind.program {
                    Button("Switch to \(kind.program.name) (best for this)") {
                        store.chooseProgram(kind.program, days: kind.program.defaultDays)
                    }
                } else {
                    Label("You're on \(kind.program.name), the best fit.", systemImage: "checkmark.circle.fill")
                }
            }
            Section {
                Button(store.raceEvent == nil ? "Train for this" : "Save changes") { store.raceEvent = event }.bold()
                if store.raceEvent != nil {
                    Button("Remove event", role: .destructive) { store.raceEvent = nil }
                }
            }
        }
        .navigationTitle("Event")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let e = store.raceEvent { kind = e.kind; date = e.date; name = e.name }
        }
    }

    private func timeline(_ e: RaceEvent) -> [(String, String)] {
        let cal = Calendar.current
        func at(_ d: Int) -> String {
            (cal.date(byAdding: .day, value: -d, to: e.date) ?? e.date).formatted(.dateTime.month(.abbreviated).day())
        }
        return [("Sharpen", "from \(at(42))"), ("Taper", "from \(at(10))"), ("Race week", "from \(at(3))"),
                (e.title, e.date.formatted(.dateTime.month(.abbreviated).day()))]
    }
}

struct EventCountdownCard: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        let look = Theme.look
        if let e = store.activeEvent {
            let days = EventPlan.days(to: e, now: Date())
            HStack(alignment: .center, spacing: 14) {
                VStack(spacing: 0) {
                    Text("\(max(0, days))").font(look.number(40)).monospacedDigit()
                    Text(days == 1 ? "day" : "days").font(.caption).foregroundStyle(look.secondary)
                }
                .frame(minWidth: 70)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(e.title) · \(EventPlan.phase(e, now: Date()).name)").font(.headline)
                    Text(EventPlan.headline(e, now: Date())).font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let heat = store.saunaEventAdvice {
                        Label(heat, systemImage: "flame").font(.caption).foregroundStyle(look.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lookCard()
        }
    }
}

// MARK: - What changed and why

struct WhatChangedSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let look = Theme.look
        NavigationStack {
            List {
                Section("Why") {
                    let reasons = store.changeReasons
                    if reasons.isEmpty { Text("Small changes from your own choices (swaps, added exercises).") }
                    ForEach(reasons, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                }
                Section("What changed from the plan") {
                    ForEach(store.changeLines, id: \.self) { Text($0) }
                }
                Section {
                    Text("Each rule has a switch on Plan → Smart coaching. Turn one off and the program's own plan comes back.")
                        .font(.caption).foregroundStyle(look.secondary)
                }
            }
            .navigationTitle("Today vs the plan")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Privacy

struct PrivacyView: View {
    var body: some View {
        let look = Theme.look
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                row("iphone", "On your phone and your iCloud",
                    "Workouts sync through your own private iCloud. There's no Hybrid 12 account and no Hybrid 12 server.")
                row("brain.head.profile", "The coach runs on the phone",
                    "Ask the coach uses Apple Intelligence on the device. Your questions and training never leave it.")
                row("heart.text.square", "Health and WHOOP stay private",
                    "Apple Health and WHOOP data are read on the phone to set your training. Nothing is sold, shared or used for ads.")
                row("chart.bar.xaxis", "No tracking",
                    "No analytics, no ads, no third-party trackers.")
                row("square.and.arrow.up", "Yours to take",
                    "Plan → Backup and export saves everything to a file, and every set as a spreadsheet.")
            }
            .padding()
        }
        .background(look.background)
        .navigationTitle("Privacy")
    }

    private func row(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundStyle(Theme.look.accent).frame(width: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Theme.look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .lookCard()
    }
}
