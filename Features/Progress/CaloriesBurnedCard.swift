import SwiftUI
import Charts
import Hybrid12Engine

/// Calories burned in workouts: this week, today, per workout, and the last 8 weeks.
struct CaloriesBurnedCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let look = Theme.look
        let weeks = store.burnedByWeek
        let sessions = store.burnedSessions
        Card(title: "Calories burned") {
            if sessions.isEmpty {
                Text("Every workout you finish with the clock running gets a number: WHOOP's once it scores the workout, otherwise an estimate from your heart rate (strap on) or the workout's length.")
                    .font(.subheadline).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    stat(store.burnedThisWeek.formatted(), "This week")
                    stat(store.burnedToday.formatted(), "Today")
                    let recent = sessions.suffix(10).map(\.kcal)
                    stat((recent.reduce(0, +) / max(1, recent.count)).formatted(), "Per workout (last 10)")
                }
                Chart(Array(weeks.enumerated()), id: \.offset) { i, w in
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("kcal", w.kcal))
                        .foregroundStyle(i == weeks.count - 1 ? Theme.accent : Theme.accent.opacity(0.45))
                }
                .frame(height: 120)
                Text("Training only (not your whole day). Numbers marked ~ are estimates; WHOOP's replace them once it scores the workout. Your food targets already account for training, so don't eat these back on top.")
                    .font(.caption).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Theme.look.number(26)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
