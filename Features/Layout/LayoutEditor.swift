import SwiftUI
import Hybrid12Engine

/// One card on a customizable screen.
struct LayoutCard: Identifiable {
    let id: String
    let name: String
}

enum Layouts {
    static let home: [LayoutCard] = [
        .init(id: "checkin", name: "Weekly check-in"), .init(id: "mission", name: "Today's workout"),
        .init(id: "readiness", name: "WHOOP readiness"), .init(id: "week", name: "This week and streak"),
        .init(id: "quick", name: "Quick log buttons"), .init(id: "build", name: "Build your own workout"),
        .init(id: "scoreboard", name: "Number tiles"), .init(id: "lifted", name: "Pounds lifted"),
        .init(id: "coach", name: "Coach line and Ask the coach"), .init(id: "muscles", name: "Muscles this week"),
        .init(id: "insights", name: "What works for you"), .init(id: "calendar", name: "Training days"),
        .init(id: "trends", name: "Lift trends"), .init(id: "since", name: "Since you started"),
        .init(id: "habits", name: "Last night / tonight tags"), .init(id: "event", name: "Event countdown"),
        .init(id: "sauna", name: "Infrared sauna"),
    ]

    static let progress: [LayoutCard] = [
        .init(id: "checkin", name: "Weekly check-in"), .init(id: "review", name: "Weekly review"),
        .init(id: "coach", name: "Coach check"), .init(id: "insights", name: "What works for you"),
        .init(id: "fitness", name: "Fitness (VO2 max, recovery, fitness age)"), .init(id: "cardio", name: "Cardio"),
        .init(id: "nutrition", name: "Nutrition"), .init(id: "hard", name: "Zone 4-5 minutes"),
        .init(id: "muscles", name: "Sets per muscle"), .init(id: "bodyweight", name: "Bodyweight"),
        .init(id: "waist", name: "Waist"), .init(id: "measurements", name: "Chest and arms"),
        .init(id: "lifted", name: "Pounds lifted"), .init(id: "weights", name: "Working weights"),
        .init(id: "standards", name: "Strength standards"), .init(id: "trophies", name: "Milestones"),
        .init(id: "recent", name: "Recent sessions"),
        .init(id: "easyhard", name: "Easy vs hard (Zone 2)"), .init(id: "longevity", name: "Longevity tests"),
        .init(id: "sauna", name: "Infrared sauna"),
        .init(id: "hearttrends", name: "Heart trends"),
        .init(id: "burned", name: "Calories burned"),
    ]
}

/// Show or hide each card and drag to reorder.
struct LayoutEditor: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let cards: [LayoutCard]
    @Binding var layout: ScreenLayout

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(layout.order, id: \.self) { id in
                        Toggle(isOn: Binding(
                            get: { !layout.hidden.contains(id) },
                            set: { on in if on { layout.hidden.remove(id) } else { layout.hidden.insert(id) } }
                        )) {
                            Text(cards.first { $0.id == id }?.name ?? id)
                        }
                    }
                    .onMove { layout.order.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Switch a card off to hide it. Drag the handles to change the order.")
                }
                Section {
                    Button("Reset to the original layout") { layout = ScreenLayout(order: cards.map(\.id)) }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
