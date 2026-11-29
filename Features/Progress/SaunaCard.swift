import SwiftUI
import Hybrid12Engine

/// Infrared sauna: start a timer or log one, this week against 3, streak, and what it does to recovery.
struct SaunaCard: View {
    @Environment(AppStore.self) private var store
    @State private var logging = false
    @State private var minutes = 25

    var body: some View {
        let look = Theme.look
        let sessions = store.saunaSessions
        let week = Sauna.lastSevenDays(sessions, now: Date())
        let streak = Sauna.streak(sessions, now: Date())
        Card(title: "Infrared sauna") {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(week.count)/\(Sauna.weeklyTarget)").font(look.number(32)).monospacedDigit()
                        .foregroundStyle(week.count >= Sauna.weeklyTarget ? look.done : look.text)
                    Text("Sessions, last 7 days").font(.caption).foregroundStyle(look.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(week.minutes)").font(look.number(32)).monospacedDigit()
                    Text("Minutes").font(.caption).foregroundStyle(look.secondary)
                }
            }
            if let start = store.saunaStartedAt {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let elapsed = ctx.date.timeIntervalSince(start)
                    let left = Double(store.saunaPlannedMinutes * 60) - elapsed
                    VStack(alignment: .leading, spacing: 6) {
                        Text(left > 0 ? RestTimer.clock(left) + " left" : "Time's up · " + RestTimer.clock(elapsed))
                            .font(look.number(40)).monospacedDigit()
                        Text("In the sauna since \(start.formatted(date: .omitted, time: .shortened)).")
                            .font(.caption).foregroundStyle(look.secondary)
                    }
                }
                HStack {
                    Button { store.finishSauna() } label: {
                        Text("Done: log it").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent).tint(look.accent)
                    Button("Cancel", role: .destructive) { store.cancelSauna() }.buttonStyle(.bordered)
                }
            } else {
                Picker("Minutes", selection: $minutes) {
                    ForEach(Sauna.minuteChoices, id: \.self) { Text("\($0) min").tag($0) }
                }
                .pickerStyle(.segmented)
                HStack {
                    Button { store.startSauna(minutes: minutes) } label: {
                        Label("Start sauna", systemImage: "flame.fill").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent).tint(look.accent)
                    Button("Log one") { logging = true }.buttonStyle(.bordered)
                }
            }
            if streak > 0 {
                Label("\(streak) week\(streak == 1 ? "" : "s") in a row at \(Sauna.weeklyTarget)+", systemImage: "flame")
                    .font(.subheadline.weight(.semibold))
            }
            if let e = store.saunaEffect {
                Text("Your WHOOP recovery the morning after a sauna: \(e >= 0 ? "+" : "")\(e)% vs other days.")
                    .font(.subheadline.weight(.semibold))
            }
            Text(Sauna.tip(lastSession: sessions.last, trainedToday: store.loggedToday, now: Date()))
                .font(.caption).foregroundStyle(look.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(sessions.suffix(3).reversed()) { s in
                HStack {
                    Text(s.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    Spacer()
                    Text("\(s.minutes) min" + (s.tempF.map { " · \($0)°F" } ?? "") + (s.fromWhoop ? " · WHOOP" : ""))
                        .foregroundStyle(look.secondary)
                }
                .font(.subheadline)
                .contextMenu {
                    if !s.fromWhoop { Button("Delete", role: .destructive) { store.deleteSauna(s.id) } }
                }
            }
        }
        .onAppear { minutes = store.saunaPlannedMinutes }
        .sheet(isPresented: $logging) { SaunaLogSheet() }
    }
}

struct SaunaLogSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var minutes = 25
    @State private var temp = ""

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("When", selection: $date, in: ...Date())
                Stepper("\(minutes) minutes", value: $minutes, in: 5...90, step: 5)
                TextField("Temperature °F (optional)", text: $temp).keyboardType(.numberPad)
            }
            .navigationTitle("Log a sauna")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.logSauna(SaunaSession(date: date, minutes: minutes, tempF: Int(temp)))
                        dismiss()
                    }.bold()
                }
            }
        }
        .presentationDetents([.medium])
    }
}
