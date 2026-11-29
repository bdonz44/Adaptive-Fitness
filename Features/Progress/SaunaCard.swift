import SwiftUI
import Hybrid12Engine

/// Infrared sauna: start a timer or log one, this week against 3, streak, and what it does to recovery.
struct SaunaCard: View {
    @Environment(AppStore.self) private var store
    @State private var logging = false
    @State private var editing: SaunaSession?
    @State private var showAll = false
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
            if let timing = store.saunaTiming {
                Label(timing, systemImage: "clock.badge.checkmark").font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let advice = store.saunaEventAdvice {
                Label(advice, systemImage: "flag.checkered").font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(Sauna.tip(lastSession: sessions.last, trainedToday: store.loggedToday, now: Date()))
                .font(.caption).foregroundStyle(look.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(sessions.suffix(3).reversed()) { s in
                SaunaRow(session: s) { editing = s }
            }
            if sessions.count > 3 {
                Button("All \(sessions.count) sessions") { showAll = true }.font(.subheadline.weight(.semibold))
            }
            if !sessions.isEmpty {
                Text("Tap a session to change or delete it.").font(.caption2).foregroundStyle(look.secondary)
            }
        }
        .onAppear { minutes = store.saunaPlannedMinutes }
        .sheet(isPresented: $logging) { SaunaLogSheet() }
        .sheet(item: $editing) { SaunaLogSheet(existing: $0) }
        .sheet(isPresented: $showAll) { SaunaHistorySheet() }
    }
}

struct SaunaRow: View {
    let session: SaunaSession
    let tap: () -> Void
    var body: some View {
        let s = session
        Button(action: tap) {
            HStack {
                Text(s.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                Spacer()
                Text("\(s.minutes) min" + (s.tempF.map { " · \($0)°F" } ?? "") + (s.fromWhoop ? " · WHOOP" : ""))
                    .foregroundStyle(Theme.look.secondary)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.look.secondary)
            }
            .font(.subheadline)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SaunaHistorySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing: SaunaSession?
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.saunaSessions.reversed()) { s in
                    SaunaRow(session: s) { editing = s }
                        .swipeActions { Button("Delete", role: .destructive) { store.deleteSauna(s.id) } }
                }
            }
            .navigationTitle("Sauna sessions")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $editing) { SaunaLogSheet(existing: $0) }
        }
    }
}

struct SaunaLogSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var existing: SaunaSession? = nil
    @State private var date = Date()
    @State private var minutes = 25
    @State private var temp = ""
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("When", selection: $date, in: ...Date())
                Stepper("\(minutes) minutes", value: $minutes, in: 1...120)
                TextField("Temperature °F (optional)", text: $temp).keyboardType(.numberPad)
                if let existing {
                    if existing.fromWhoop {
                        Text("From WHOOP. Changes are kept here; deleting it won't bring it back.")
                            .font(.caption).foregroundStyle(Theme.look.secondary)
                    }
                    Button("Delete this session", role: .destructive) {
                        store.deleteSauna(existing.id)
                        dismiss()
                    }
                }
            }
            .navigationTitle(existing == nil ? "Log a sauna" : "Edit sauna")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var s = SaunaSession(id: existing?.id ?? UUID().uuidString, date: date, minutes: minutes,
                                             tempF: Int(temp), fromWhoop: existing?.fromWhoop ?? false)
                        s.fromWhoop = existing?.fromWhoop ?? false
                        store.updateSauna(s)
                        dismiss()
                    }.bold()
                }
            }
            .onAppear {
                guard !loaded, let e = existing else { return }
                loaded = true
                date = e.date; minutes = e.minutes; temp = e.tempF.map(String.init) ?? ""
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Shown on the weigh-in screens within 12 hours of a sauna.
struct SaunaWeighInWarning: View {
    var body: some View {
        Label(Sauna.weighInWarning, systemImage: "drop.triangle")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Finish screen: sauna now?
struct SaunaAfterTraining: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        if !store.saunaToday {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "flame.fill").font(.title2).foregroundStyle(Theme.look.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sauna?").font(.headline)
                    Text(store.saunaEventAdvice ?? "Right after training is the best time: 20-30 minutes, water first. Start the timer on the sauna card.")
                        .font(.subheadline).foregroundStyle(Theme.look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { store.startSauna(minutes: store.saunaPlannedMinutes) } label: {
                        Label("Start a \(store.saunaPlannedMinutes)-min sauna", systemImage: "timer").font(.subheadline.weight(.semibold))
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lookCard()
        }
    }
}
