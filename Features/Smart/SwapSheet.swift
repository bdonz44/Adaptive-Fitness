import SwiftUI
import Hybrid12Engine

/// Swap: every exercise you could do instead, grouped (same kind of move, then anything that works
/// the same muscle). Only gear you have; liked and sore-friendly moves first.
struct SwapSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: SessionItem
    @State private var search = ""

    var body: some View {
        let look = Theme.look
        let groups = store.swapGroups(for: item)
        NavigationStack {
            List {
                if groups.isEmpty {
                    Text("Nothing else fits your equipment. Check Plan > Equipment.").foregroundStyle(look.secondary)
                }
                ForEach(groups) { g in
                    let options = g.options.filter { search.isEmpty || $0.exercise.name.localizedCaseInsensitiveContains(search) }
                    if !options.isEmpty {
                        Section("\(g.title) (\(options.count))") {
                            ForEach(options) { o in
                                Button {
                                    store.swap(item, to: o.exercise.id)
                                    dismiss()
                                } label: {
                                    HStack(alignment: .top) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(o.exercise.name).font(.body.weight(.semibold)).foregroundStyle(look.text)
                                            Text(gearName(o.exercise)).font(.caption).foregroundStyle(look.secondary)
                                            if !o.tags.isEmpty {
                                                HStack(spacing: 6) {
                                                    ForEach(o.tags, id: \.self) { t in
                                                        Text(t).font(.caption2.weight(.semibold))
                                                            .padding(.horizontal, 7).padding(.vertical, 3)
                                                            .foregroundStyle(t.hasPrefix("Loads") ? Color.orange : look.accent)
                                                            .background((t.hasPrefix("Loads") ? Color.orange : look.accent).opacity(0.14), in: Capsule())
                                                    }
                                                }
                                            }
                                        }
                                        Spacer()
                                        HowToButton(exerciseID: o.exercise.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search \(groups.reduce(0) { $0 + $1.options.count }) options")
            .navigationTitle("Swap \(item.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func gearName(_ e: Exercise) -> String {
        switch e.eq {
        case .bb: return "Barbell"
        case .db: return "Dumbbells"
        case .kb: return "Kettlebell"
        case .bw: return "Bodyweight"
        }
    }
}
