import SwiftUI
import Hybrid12Engine

/// Start of the week: sleep, stress, soreness. A rough week trims accessories; a great one adds a main set.
struct WeeklyCheckInCard: View {
    @Environment(AppStore.self) private var store
    @State private var sleep = 3
    @State private var stress = 3
    @State private var soreness = 3

    var body: some View {
        let look = Theme.look
        if store.needsCheckIn {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(text: "Week \(store.program.weekInBlock) check-in", color: look.accent)
                Text("Three taps and this week's sessions fit how you're doing.")
                    .font(.subheadline).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                question("Sleep this week", $sleep, ["Awful", "Poor", "OK", "Good", "Great"])
                question("Stress", $stress, ["Maxed", "High", "Some", "Low", "Calm"])
                question("Soreness", $soreness, ["Wrecked", "Sore", "Some", "Little", "Fresh"])
                HStack {
                    Button("Skip this week") { store.skipCheckIn() }
                        .font(.subheadline)
                    Spacer()
                    Button("Save") { store.saveCheckIn(sleep: sleep, stress: stress, soreness: soreness) }
                        .buttonStyle(.borderedProminent).tint(look.accent)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lookCard(highlight: true)
        } else if store.currentCheckIn != nil, store.weekAdjust != .normal {
            Label(store.weekAdjust.headline, systemImage: store.weekAdjust == .easier ? "tortoise.fill" : "flame.fill")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(look.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: max(look.radius - 4, 2)))
        }
    }

    private func question(_ title: String, _ value: Binding<Int>, _ labels: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            Picker(title, selection: value) {
                ForEach(1...5, id: \.self) { i in Text(labels[i - 1]).tag(i) }
            }
            .pickerStyle(.segmented)
        }
    }
}
