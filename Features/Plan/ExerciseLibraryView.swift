import SwiftUI
import Hybrid12Engine

/// Every exercise in the app, grouped like Add exercise, with "Never use" to take one out of
/// your plans and lists for good (and Bring back to undo).
struct ExerciseLibraryView: View {
    @Environment(AppStore.self) private var store
    @State private var search = ""
    @State private var showNew = false

    private var hidden: [Exercise] {
        store.gear.hidden.compactMap { store.catalog.exercise($0) }.sorted { $0.name < $1.name }
    }

    private func matches(_ e: Exercise) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty || e.name.lowercased().contains(q)
    }

    var body: some View {
        List {
            Section {
                Text("Swipe left on an exercise and tap **Never use** to take it out of every plan, swap list, the workout designer and Add exercise. Plans put a stand-in in its place. Bring it back any time from the list at the top.")
                    .font(.footnote).foregroundStyle(Theme.secondary)
                Toggle("Only new exercises", isOn: $showNew).tint(Theme.accent)
            }
            if !hidden.filter(matches).isEmpty {
                Section("Never used (\(hidden.count))") {
                    ForEach(hidden.filter(matches), id: \.id) { e in
                        HStack {
                            Text(e.name).foregroundStyle(Theme.secondary).strikethrough()
                            Spacer()
                            Button("Bring back") { store.unhideExercise(e.id) }
                                .buttonStyle(.bordered).tint(Theme.accent)
                        }
                    }
                }
            }
            ForEach(ExerciseGroups.groups(store.catalog, keep: { e in
                !store.gear.hidden.contains(e.id) && matches(e) && (!showNew || Catalog.families[e.category] != nil || e.category == "calves")
            }), id: \.title) { g in
                Section(g.title) {
                    ForEach(g.exercises, id: \.id) { e in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).foregroundStyle(Theme.text)
                                Text(store.gear.has(e) ? AddExerciseSheet.equipment(e.eq) : "Needs gear you don't have")
                                    .font(.caption).foregroundStyle(Theme.secondary)
                            }
                            Spacer()
                            HowToButton(exerciseID: e.id).buttonStyle(.borderless)
                        }
                        .swipeActions {
                            Button("Never use", role: .destructive) { store.hideExercise(e.id) }
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Search exercises")
        .navigationTitle("Exercise library")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Exercises grouped for lists: main lifts, then each family ("Chest" includes the library additions).
enum ExerciseGroups {
    static func groups(_ catalog: Catalog, keep: (Exercise) -> Bool) -> [(title: String, exercises: [Exercise])] {
        var out: [(String, [Exercise])] = []
        let mains = catalog.mainLifts.filter(keep)
        if !mains.isEmpty { out.append(("Main lifts", mains)) }
        var order: [String] = []
        for e in catalog.accessories {
            let f = Catalog.family(e.category)
            if !order.contains(f) { order.append(f) }
        }
        for f in order {
            let list = catalog.categories(inFamily: f).flatMap { catalog.accessories(in: $0) }.filter(keep).sorted { $0.name < $1.name }
            if !list.isEmpty { out.append((AddExerciseSheet.title(f), list)) }
        }
        return out
    }
}
