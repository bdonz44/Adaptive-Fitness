import SwiftUI
import Hybrid12Engine

/// "Design one for me": focus, goal and minutes in; a full workout out, ready to start or save.
struct DesignWorkoutView: View {
    @Environment(AppStore.self) private var store
    var onStart: () -> Void = {}
    @State private var request = DesignRequest()
    @State private var result: WorkoutDesigner.Result?
    @State private var saved = false

    static let minuteChoices = [20, 30, 45, 60, 75]

    var body: some View {
        let look = Theme.look
        Form {
            Section("What would you like to train?") {
                Picker("Focus", selection: $request.focus) {
                    ForEach(DesignRequest.Focus.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                if request.focus == .muscles {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        ForEach(Muscle.allCases, id: \.self) { m in
                            let on = request.muscles.contains(m)
                            Button {
                                if on { request.muscles.remove(m) } else { request.muscles.insert(m) }
                            } label: {
                                Text(m.name).font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .foregroundStyle(on ? look.onAccent : look.text)
                                    .background(on ? look.accent : look.accent.opacity(0.1), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Section("Goal") {
                Picker("Goal", selection: $request.goal) {
                    ForEach(DesignRequest.Goal.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Finish with") {
                Picker("Conditioning", selection: $request.conditioning) {
                    Text(request.focus == .conditioning ? "Burn rounds (default)" : "No conditioning").tag(CardioMenu.Group?.none)
                    ForEach(CardioMenu.Group.allCases, id: \.self) { Text($0.name).tag(CardioMenu.Group?.some($0)) }
                }
            }
            Section("Time") {
                Picker("Minutes", selection: $request.minutes) {
                    ForEach(Self.minuteChoices, id: \.self) { Text("\($0) min").tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                Button {
                    request.seed = result == nil ? request.seed : request.seed + 1
                    result = store.designWorkout(request)
                    saved = false
                } label: {
                    Label(result == nil ? "Design my workout" : "Shuffle exercises", systemImage: result == nil ? "wand.and.stars" : "shuffle")
                        .font(.headline)
                }
                .disabled(request.focus == .muscles && request.muscles.isEmpty)
            } footer: {
                Text("Built from your gear, around any sore spots, and resting muscles you've worked hard in the last 2 days. Muscles with the fewest sets this week go first.")
            }
            if let r = result {
                if !r.notes.isEmpty {
                    Section("Why") {
                        ForEach(r.notes, id: \.self) { Text($0).font(.subheadline) }
                    }
                }
                Section(r.workout.name) {
                    ForEach(Array(r.workout.items.enumerated()), id: \.offset) { i, it in
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(i + 1)").foregroundStyle(look.secondary).frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.catalog.exercise(it.exerciseID)?.name ?? it.exerciseID).font(.subheadline.weight(.semibold))
                                Text(line(it)).font(.caption).foregroundStyle(look.secondary)
                            }
                        }
                    }
                    ForEach(Array((r.workout.cardio ?? []).enumerated()), id: \.offset) { _, c in
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: "heart.circle.fill").foregroundStyle(look.accent).frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.subheadline.weight(.semibold))
                                Text(cardioLine(c)).font(.caption).foregroundStyle(look.secondary)
                            }
                        }
                    }
                    if r.workout.isEmpty {
                        Text("Nothing fits those choices with your gear. Try another focus.").foregroundStyle(look.secondary)
                    }
                }
                if !r.workout.isEmpty {
                    Section {
                        Button {
                            store.startCustom(r.workout)
                            onStart()
                        } label: {
                            Label("Start this workout", systemImage: "play.fill").font(.headline)
                        }
                        Button {
                            store.saveCustom(r.workout)
                            saved = true
                        } label: {
                            Label(saved ? "Saved to My workouts" : "Save to My workouts", systemImage: saved ? "checkmark" : "tray.and.arrow.down")
                        }
                        .disabled(saved)
                    } footer: {
                        Text("Saved workouts can be changed exercise by exercise under My workouts.")
                    }
                }
            }
        }
        .navigationTitle("Design a workout")
        .onChange(of: request.focus) { _, _ in result = nil }
        .onChange(of: request.goal) { _, _ in result = nil }
        .onChange(of: request.minutes) { _, _ in result = nil }
        .onChange(of: request.muscles) { _, _ in result = nil }
        .onChange(of: request.conditioning) { _, _ in result = nil }
    }

    private func cardioLine(_ c: CustomWorkout.CardioPick) -> String {
        guard let o = CardioMenu.option(named: c.name) else { return "" }
        return o.unit == .min ? "\(c.rounds) min" : "\(c.rounds) rounds · about \(o.minutes(rounds: c.rounds)) min"
    }

    private func line(_ it: CustomWorkout.Item) -> String {
        let unit = store.catalog.exercise(it.exerciseID)?.unit
        let reps = it.low == it.high ? "\(it.high)" : "\(it.low)-\(it.high)"
        let u = unit == .sec ? " sec" : unit == .yd ? " yd" : ""
        return "\(it.sets) × \(reps)\(u) · rest \(RestTimer.clock(TimeInterval(it.rest)))"
    }
}
