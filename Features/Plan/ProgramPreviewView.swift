import SwiftUI
import Hybrid12Engine

/// Look through any program before starting it: every week and day with its exercises,
/// sets, reps, rest and conditioning. Fitted to your equipment.
struct ProgramPreviewView: View {
    @Environment(AppStore.self) private var store
    @Environment(RestTimer.self) private var timer
    @Environment(\.dismiss) private var dismiss
    let id: ProgramID
    @State private var days = 4
    @State private var length = 12
    @State private var week = 1
    @State private var loaded = false
    @State private var confirmStart = false
    @State private var showHow = false

    var body: some View {
        let look = Theme.look
        let weeks = ProgramLength.weeks(length: length)
        let current = weeks.first { $0.week == week } ?? weeks[0]
        let sessions = ProgramPreview.sessions(id, days: days, length: length, week: week, gear: store.gear, catalog: store.catalog)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(id.blurb).font(.subheadline).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                DisclosureGroup("How it works", isExpanded: $showHow) {
                    Text(id.howItWorks).font(.subheadline).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                }
                .font(.subheadline.weight(.semibold))

                if id.dayOptions.count > 1 {
                    Picker("Days a week", selection: $days) {
                        ForEach(id.dayOptions, id: \.self) { Text("\($0) days").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Picker("Length", selection: $length) {
                    ForEach(ProgramLength.options, id: \.self) { Text("\($0) wk").tag($0) }
                }
                .pickerStyle(.segmented)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(weeks, id: \.week) { w in
                            Button { week = w.week } label: {
                                VStack(spacing: 2) {
                                    Text("Wk \(w.week)").font(.subheadline.weight(.bold))
                                    Text(w.isDeload ? "Back-off" : id.phaseName(w.phase)).font(.caption2).lineLimit(1)
                                }
                                .frame(minWidth: 70, minHeight: 48)
                                .padding(.horizontal, 6)
                                .foregroundStyle(w.week == week ? look.onAccent : look.text)
                                .background(w.week == week ? look.accent : look.card, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Text("Week \(week) · \(id.phaseName(current.phase))" + (current.isDeload ? " · back-off week (lighter)" : ""))
                    .font(.headline)
                if !id.phaseBlurb(current.phase).isEmpty {
                    Text(id.phaseBlurb(current.phase)).font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(Array(sessions.enumerated()), id: \.offset) { i, s in
                    dayCard(i + 1, s)
                }

                Button { confirmStart = true } label: {
                    Text(id == store.program.program ? "Use these settings" : "Start \(id.name)").accentButton()
                }
                .buttonStyle(.plain)
            }
            .padding()
            .readableWidth()
        }
        .background(look.background)
        .navigationTitle(id.name)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let mine = id == store.program.program
            days = mine ? store.program.days : id.defaultDays
            length = mine ? store.program.length : 12
            week = mine ? min(store.program.weekInBlock, length) : 1
        }
        .onChange(of: length) { _, l in week = min(week, l) }
        .confirmationDialog(id == store.program.program ? "Change to \(days) days, \(length) weeks?" : "Start \(id.name)?",
                            isPresented: $confirmStart, titleVisibility: .visible) {
            Button(id == store.program.program ? "Change" : "Start \(id.name)") {
                timer.done()
                store.chooseProgram(id, days: days, length: length)
                dismiss()
            }
        } message: {
            Text("\(days) days a week for \(length) weeks." + (store.draft.hasWork ? " Today's unfinished session is cleared." : ""))
        }
    }

    private func dayCard(_ n: Int, _ s: Session) -> some View {
        let look = Theme.look
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Day \(n) · \(s.title)").font(.headline)
                Spacer()
                Text("~\(TimeBox.minutes(s)) min").font(.caption).foregroundStyle(look.secondary)
            }
            ForEach(Array(s.blocks.enumerated()), id: \.offset) { _, block in
                Text(block.kind.title.uppercased()).font(.caption2.weight(.heavy)).foregroundStyle(look.accent).padding(.top, 2)
                ForEach(Array(block.items.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.name).font(.subheadline.weight(.semibold))
                            Spacer(minLength: 8)
                            Text(ProgramPreview.line(item)).font(.caption).foregroundStyle(look.secondary).multilineTextAlignment(.trailing)
                        }
                        if item.isCardio {
                            Text(item.detail).font(.caption).foregroundStyle(look.secondary).lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lookCard()
    }
}
