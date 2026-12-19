import SwiftUI
import Hybrid12Engine

/// "Log a past workout": a date, then exercises with sets (weight × reps) and/or cardio minutes.
/// It counts for every stat like a workout done in the app.
struct LogPastWorkoutView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var date = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
    @State private var title = ""
    @State private var exercises: [PastWorkout.Exercise] = []
    @State private var cardio = 0
    @State private var minutes = ""
    @State private var calories = ""
    @State private var picking = false

    private var workout: PastWorkout {
        PastWorkout(date: date, title: title.trimmingCharacters(in: .whitespaces), exercises: exercises,
                    cardioMinutes: cardio, minutes: Int(minutes), calories: Int(calories))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("When", selection: $date, in: ...Date())
                    TextField("Name (e.g. Gym with Mike, Spin class)", text: $title)
                }
                Section {
                    ForEach(Array(exercises.enumerated()), id: \.offset) { i, e in
                        exerciseRows(i, e)
                    }
                    Button { picking = true } label: { Label("Add exercises", systemImage: "plus") }
                } header: { Text("Lifting") } footer: {
                    Text("Type the weight and reps for each set you did. Your lifts' history and PRs get them; your working weights don't change.")
                }
                Section("Cardio") {
                    Stepper(cardio == 0 ? "No cardio" : "\(cardio) min of cardio", value: $cardio, in: 0...300, step: 5)
                }
                Section {
                    TextField("Total minutes (optional)", text: $minutes).keyboardType(.numberPad)
                    TextField("Calories burned, if you know (optional)", text: $calories).keyboardType(.numberPad)
                } footer: {
                    Text("Without calories, the app estimates them from the minutes.")
                }
                Section {
                    Button("Save workout") {
                        store.logPastWorkout(workout)
                        dismiss()
                    }
                    .bold()
                    .disabled(workout.isEmpty)
                } footer: {
                    Text("Counts for pounds lifted, sets per muscle, cardio minutes, calories, history and the weekly review. It doesn't use up a program day.")
                }
            }
            .navigationTitle("Log a past workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .sheet(isPresented: $picking) {
                ExercisePicker(exclude: Set(exercises.map(\.exerciseID))) { ids in
                    for id in ids { exercises.append(.init(exerciseID: id, sets: [LoggedSet(), LoggedSet(), LoggedSet()])) }
                }
            }
        }
    }

    @ViewBuilder
    private func exerciseRows(_ i: Int, _ e: PastWorkout.Exercise) -> some View {
        let ex = store.catalog.exercise(e.exerciseID)
        let weighted = ex.map { $0.eq != .bw } ?? true
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(ex?.name ?? e.exerciseID).font(.headline)
                Spacer()
                Button(role: .destructive) { exercises.remove(at: i) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
            }
            ForEach(Array(e.sets.enumerated()), id: \.offset) { j, s in
                HStack(spacing: 8) {
                    Text("\(j + 1)").foregroundStyle(Theme.secondary).frame(width: 18)
                    if weighted {
                        NumberField(placeholder: "lb", value: s.weight) { exercises[i].sets[j].weight = $0 }
                        Text("×").foregroundStyle(Theme.secondary)
                    }
                    NumberField(placeholder: ex?.unit == .sec ? "sec" : "reps", value: s.reps.map(Double.init), decimal: false) {
                        exercises[i].sets[j].reps = $0.map { Int($0) }
                    }
                    Spacer()
                }
            }
            HStack {
                Button { exercises[i].sets.append(LoggedSet(weight: e.sets.last?.weight)) } label: { Label("Set", systemImage: "plus") }
                if e.sets.count > 1 {
                    Button(role: .destructive) { exercises[i].sets.removeLast() } label: { Label("Set", systemImage: "minus") }
                }
            }
            .buttonStyle(.borderless)
            .font(.subheadline)
        }
        .padding(.vertical, 4)
    }
}
