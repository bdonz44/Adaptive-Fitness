import SwiftUI
import Hybrid12Engine

/// Build your own workout: saved workouts to start, and an editor for new ones.
struct CustomWorkoutView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Called after a workout is started (Home uses it to jump to Today).
    var onStart: () -> Void = {}
    @State private var editing: CustomWorkout?
    @State private var confirmStart: CustomWorkout?

    var body: some View {
        let look = Theme.look
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        DesignWorkoutView(onStart: { dismiss(); onStart() })
                    } label: {
                        Label("Design one for me", systemImage: "wand.and.stars").font(.headline)
                    }
                    Button {
                        editing = CustomWorkout(name: "", items: [])
                    } label: {
                        Label("Build my own", systemImage: "plus.circle.fill").font(.headline)
                    }
                } footer: {
                    Text("Tell the app what you'd like to do and it designs the workout, or pick every exercise yourself. Either way it counts for all your stats: muscles, pounds, PRs, heart rate and history. It just doesn't use up one of the program's days.")
                }
                if !store.customWorkouts.isEmpty {
                    Section("My workouts") {
                        ForEach(store.customWorkouts) { w in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(w.name.isEmpty ? "Your workout" : w.name).font(.headline)
                                    Text((w.items.compactMap { store.catalog.exercise($0.exerciseID)?.name } + (w.cardio ?? []).map(\.name)).joined(separator: ", "))
                                        .font(.caption).foregroundStyle(look.secondary).lineLimit(2)
                                }
                                Spacer()
                                Button("Start") { start(w) }
                                    .buttonStyle(.borderedProminent).tint(look.accent)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { editing = w }
                            .swipeActions { Button("Delete", role: .destructive) { store.deleteCustom(w) } }
                        }
                    }
                }
            }
            .navigationTitle("Build your own")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(item: $editing) { w in
                CustomWorkoutEditor(workout: w) { saved, startNow in
                    store.saveCustom(saved)
                    editing = nil
                    if startNow { start(saved) }
                }
            }
            .confirmationDialog("Start \(confirmStart?.name ?? "")? What's logged in today's session is cleared.",
                                isPresented: Binding(get: { confirmStart != nil }, set: { if !$0 { confirmStart = nil } }),
                                titleVisibility: .visible) {
                Button("Start", role: .destructive) {
                    if let w = confirmStart { store.startCustom(w); dismiss(); onStart() }
                    confirmStart = nil
                }
            }
        }
    }

    private func start(_ w: CustomWorkout) {
        if store.draft.hasAnyInput { confirmStart = w } else { store.startCustom(w); dismiss(); onStart() }
    }
}

/// Name, exercises, and sets × reps and rest for each.
struct CustomWorkoutEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var workout: CustomWorkout
    let done: (CustomWorkout, Bool) -> Void
    @State private var picking = false
    @State private var pickingCardio = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Name (e.g. Arms + Abs)", text: $workout.name)
                }
                Section {
                    ForEach(Array(workout.items.enumerated()), id: \.offset) { i, item in
                        if let ex = store.catalog.exercise(item.exerciseID) {
                            row(i, ex)
                        }
                    }
                    .onDelete { workout.items.remove(atOffsets: $0); workout.tidy() }
                    .onMove { workout.items.move(fromOffsets: $0, toOffset: $1); workout.tidy() }
                    Button { picking = true } label: { Label("Add exercises", systemImage: "plus") }
                } header: { Text("Exercises") } footer: {
                    if workout.items.count > 1 {
                        Text("Superset: turn on \"Superset with ...\" to pair an exercise with the one above it. You go back and forth with a 20 sec switch and rest after each round. Link three or more for a tri-set or circuit.")
                    }
                }
                Section {
                    ForEach(Array((workout.cardio ?? []).enumerated()), id: \.offset) { i, pick in
                        cardioRow(i, pick)
                    }
                    .onDelete { offsets in
                        var c = workout.cardio ?? []
                        c.remove(atOffsets: offsets)
                        workout.cardio = c.isEmpty ? nil : c
                    }
                    Button { pickingCardio = true } label: { Label("Add conditioning", systemImage: "heart.circle") }
                } header: { Text("Conditioning") } footer: {
                    Text("VO2 max intervals, burn rounds, boxing, AMRAP and EMOM, or easy Zone 2. Done after the lifts, with the round timer and heart-rate targets.")
                }
                Section {
                    Button("Save and start") { done(workout, true) }.bold().disabled(workout.isEmpty)
                    Button("Save") { done(workout, false) }.disabled(workout.isEmpty)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(workout.name.isEmpty ? "New workout" : workout.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .sheet(isPresented: $pickingCardio) {
                CardioPickerSheet { o in
                    workout.cardio = (workout.cardio ?? []) + [CustomWorkout.CardioPick(name: o.name, rounds: o.defaultRounds)]
                }
            }
            .sheet(isPresented: $picking) {
                ExercisePicker(exclude: Set(workout.items.map(\.exerciseID))) { ids in
                    for id in ids {
                        if let ex = store.catalog.exercise(id) { workout.items.append(CustomWorkout.defaults(for: ex)) }
                    }
                }
            }
        }
    }

    private func cardioRow(_ i: Int, _ pick: CustomWorkout.CardioPick) -> some View {
        let o = CardioMenu.option(named: pick.name)
        let isMinutes = o?.unit == .min
        return VStack(alignment: .leading, spacing: 6) {
            Text(pick.name).font(.headline)
            Stepper(isMinutes ? "\(pick.rounds) min" : "\(pick.rounds) rounds · about \(o?.minutes(rounds: pick.rounds) ?? pick.rounds) min",
                    value: Binding(get: { workout.cardio?[i].rounds ?? pick.rounds },
                                   set: { workout.cardio?[i].rounds = min(90, max(1, $0)) }),
                    in: 1...90)
                .font(.subheadline)
        }
        .padding(.vertical, 4)
    }

    private func row(_ i: Int, _ ex: Exercise) -> some View {
        let item = workout.items[i]
        let unit = ex.unit == .sec ? " sec" : ex.unit == .yd ? " yd" : ""
        let tag = tags[i]
        let inSuperset = item.superset == true || workout.leadsSuperset(i)
        return VStack(alignment: .leading, spacing: 8) {
            if i > 0, let prev = store.catalog.exercise(workout.items[i - 1].exerciseID) {
                Toggle(isOn: Binding(get: { workout.items[i].superset == true },
                                     set: { on in workout.items[i].superset = on ? true : nil })) {
                    Label("Superset with \(prev.name)", systemImage: "link").font(.subheadline)
                }
                .tint(Theme.accent)
            }
            HStack(spacing: 8) {
                if let tag {
                    Text(tag).font(.caption.weight(.heavy)).foregroundStyle(inSuperset ? Theme.onAccent : Theme.secondary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(inSuperset ? Theme.accent : Theme.secondary.opacity(0.15), in: Capsule())
                }
                Text(ex.name).font(.headline)
            }
            HStack {
                Stepper("\(item.sets) sets", value: Binding(get: { workout.items[i].sets },
                                                             set: { workout.items[i].sets = min(10, max(1, $0)) }), in: 1...10)
                    .fixedSize()
                Spacer()
                Menu {
                    ForEach(Array(CustomWorkout.repChoices(ex.unit).enumerated()), id: \.offset) { _, c in
                        Button(c.low == c.high ? "\(c.low)\(unit)" : "\(c.low)-\(c.high)\(unit)") {
                            workout.items[i].low = c.low
                            workout.items[i].high = c.high
                        }
                    }
                } label: {
                    Text(item.low == item.high ? "× \(item.low)\(unit)" : "× \(item.low)-\(item.high)\(unit)").bold()
                }
            }
            if workout.leadsSuperset(i), let next = store.catalog.exercise(workout.items[i + 1].exerciseID) {
                Label("Then straight to \(next.name) (20 sec switch)", systemImage: "arrow.down")
                    .font(.subheadline).foregroundStyle(Theme.secondary)
            } else {
                Menu {
                    ForEach(CustomWorkout.restChoices, id: \.self) { r in
                        Button(r < 60 ? "\(r) sec rest" : "\(r / 60):\(String(format: "%02d", r % 60)) rest") { workout.items[i].rest = r }
                    }
                } label: {
                    Text("\(item.superset == true ? "Rest after the round" : "Rest") \(item.rest < 60 ? "\(item.rest) sec" : "\(item.rest / 60):\(String(format: "%02d", item.rest % 60))")")
                        .font(.subheadline)
                }
            }
            if ex.unit == .reps {
                warmUpEditor(i, ex)
            }
        }
        .padding(.vertical, 4)
        .padding(.leading, inSuperset ? 8 : 0)
        .overlay(alignment: .leading) {
            if inSuperset { Capsule().fill(Theme.accent).frame(width: 3) }
        }
    }

    /// "A", "B1", "B2", "C" for each exercise, like the program's supersets.
    private var tags: [Int: String] {
        var out: [Int: String] = [:]
        for (g, group) in workout.groups.enumerated() {
            let letter = String(UnicodeScalar(UInt8(65 + min(g, 25))))
            for (p, i) in group.enumerated() { out[i] = group.count > 1 ? "\(letter)\(p + 1)" : letter }
        }
        return out
    }

    /// Warm-up switch, number of warm-up sets, and each set's % of the work weight and reps.
    @ViewBuilder private func warmUpEditor(_ i: Int, _ ex: Exercise) -> some View {
        let on = workout.warmsUp(i, catalog: store.catalog)
        let barbell = ex.eq == .bb
        Toggle(isOn: Binding(get: { on }, set: { v in
            workout.items[i].warmup = v ? WarmUp.preset(barbell && ex.category == "main" ? 4 : 2, barbell: barbell) : []
        })) {
            Label("Warm-up sets", systemImage: "flame").font(.subheadline)
        }
        .tint(Theme.accent)
        if on {
            let plan = workout.items[i].warmup ?? WarmUp.preset(4, barbell: barbell)
            VStack(alignment: .leading, spacing: 6) {
                Stepper("\(plan.count) warm-up set\(plan.count == 1 ? "" : "s")",
                        value: Binding(get: { plan.count },
                                       set: { workout.items[i].warmup = WarmUp.preset(min(5, max(1, $0)), barbell: barbell) }),
                        in: 1...5)
                    .font(.subheadline)
                ForEach(Array(plan.enumerated()), id: \.offset) { k, step in
                    HStack {
                        Text("\(k + 1).").font(.caption).foregroundStyle(Theme.secondary).frame(width: 20, alignment: .leading)
                        Menu {
                            Button(barbell ? "Empty bar" : "Light") { setStep(i, k, plan) { $0.percent = nil } }
                            ForEach(WarmUp.percentChoices, id: \.self) { p in
                                Button("\(p)% of work weight") { setStep(i, k, plan) { $0.percent = p } }
                            }
                        } label: {
                            Text(step.percent.map { "\($0)%" } ?? (barbell ? "Empty bar" : "Light")).bold()
                        }
                        Spacer()
                        Stepper("× \(step.reps)", value: Binding(get: { step.reps },
                                                                  set: { r in setStep(i, k, plan) { $0.reps = min(30, max(1, r)) } }),
                                in: 1...30)
                            .fixedSize()
                    }
                    .font(.subheadline)
                }
                Text(ex.eq == .bw ? "Easy reps before the work sets." : "Weights fill in from the work weight on the day.")
                    .font(.caption).foregroundStyle(Theme.secondary)
            }
            .padding(10)
            .background(Theme.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func setStep(_ i: Int, _ k: Int, _ plan: [WarmUpSet], _ change: (inout WarmUpSet) -> Void) {
        var p = plan
        guard p.indices.contains(k) else { return }
        change(&p[k])
        workout.items[i].warmup = p
    }
}

/// Pick exercises you have the gear for, grouped like Add exercises.
struct ExercisePicker: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let exclude: Set<String>
    let picked: ([String]) -> Void
    @State private var search = ""
    @State private var chosen: [String] = []

    private var groups: [(title: String, exercises: [Exercise])] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        func keep(_ e: Exercise) -> Bool {
            store.gear.has(e) && !exclude.contains(e.id) && (q.isEmpty || e.name.lowercased().contains(q))
        }
        var out: [(String, [Exercise])] = []
        let mains = store.catalog.mainLifts.filter(keep)
        if !mains.isEmpty { out.append(("Main lifts", mains)) }
        var order: [String] = []
        for e in store.catalog.accessories where !order.contains(e.category) { order.append(e.category) }
        for c in order {
            let list = store.catalog.accessories(in: c).filter(keep).sorted { $0.name < $1.name }
            if !list.isEmpty { out.append((AddExerciseSheet.title(c), list)) }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.title) { g in
                    Section(g.title) {
                        ForEach(g.exercises, id: \.id) { ex in
                            Button {
                                if let i = chosen.firstIndex(of: ex.id) { chosen.remove(at: i) } else { chosen.append(ex.id) }
                            } label: {
                                HStack {
                                    Text(ex.name).foregroundStyle(Theme.text)
                                    Spacer()
                                    if let n = chosen.firstIndex(of: ex.id) {
                                        Text("\(n + 1)").font(.caption.weight(.heavy)).foregroundStyle(Theme.onAccent)
                                            .frame(width: 24, height: 24).background(Theme.accent, in: Circle())
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $search)
            .navigationTitle("Add exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(chosen.isEmpty ? "Add" : "Add \(chosen.count)") { picked(chosen); dismiss() }.disabled(chosen.isEmpty)
                }
            }
        }
    }
}

/// Pick a conditioning piece, grouped: VO2 max, burn rounds, boxing, AMRAP/EMOM, easy cardio.
struct CardioPickerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let picked: (CardioMenu.Option) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(CardioMenu.Group.allCases, id: \.self) { g in
                    let options = CardioMenu.options(g, gear: store.gear)
                    if !options.isEmpty {
                        Section(g.name) {
                            ForEach(options) { o in
                                Button {
                                    picked(o)
                                    dismiss()
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(o.name).font(.headline).foregroundStyle(Theme.text)
                                            Spacer()
                                            Text("~\(o.minutes(rounds: o.defaultRounds)) min").font(.caption).foregroundStyle(Theme.secondary)
                                        }
                                        Text(o.detail).font(.caption).foregroundStyle(Theme.secondary).lineLimit(3)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add conditioning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
