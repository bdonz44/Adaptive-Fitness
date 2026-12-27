import SwiftUI
import Hybrid12Engine

/// "Find my plan": one question per screen (about 20, skipping ones that don't apply), then the best
/// program set up for you: days, length, session time, priority muscles, joints and event. Shows why,
/// what was tailored, cautions, a week preview and the runners-up.
struct PlanFinderView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var a = PlanFinder.Answers()
    @State private var step = 0
    @State private var showResult = false
    @State private var loaded = false

    enum Q: CaseIterable {
        case aim, second, lift, event, experience, recent, age, days, minutes, weeks, place,
             likes, dislikes, cardio, intensity, joints, sleep, stress, weight, variety, priority
    }

    private var questions: [Q] {
        Q.allCases.filter { q in
            switch q {
            case .lift: return a.aim == .specificLift || a.secondAim == .specificLift
            case .event: return a.aim == .event || a.secondAim == .event
            default: return true
            }
        }
    }

    var body: some View {
        let look = Theme.look
        let qs = questions
        let q = qs[min(step, qs.count - 1)]
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ProgressView(value: Double(min(step, qs.count - 1) + 1), total: Double(qs.count))
                    .tint(look.accent).padding(.horizontal).padding(.top, 8)
                Text("Question \(min(step, qs.count - 1) + 1) of \(qs.count)")
                    .font(.caption).foregroundStyle(look.secondary).padding(.horizontal).padding(.top, 4)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(title(q)).font(look.title(28)).fixedSize(horizontal: false, vertical: true)
                        if let sub = subtitle(q) {
                            Text(sub).font(.subheadline).foregroundStyle(look.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        content(q)
                    }
                    .padding()
                    .readableWidth()
                }
                HStack(spacing: 12) {
                    if step > 0 {
                        Button { withAnimation { step -= 1 } } label: {
                            Text("Back").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.bordered)
                    }
                    Button {
                        if step >= qs.count - 1 { store.planAnswers = a; showResult = true } else { withAnimation { step += 1 } }
                    } label: {
                        Text(step >= qs.count - 1 ? "See my plan" : "Next").accentButton(height: 52)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canGo(q))
                    .opacity(canGo(q) ? 1 : 0.4)
                }
                .padding()
                .readableWidth()
            }
            .background(look.background)
            .navigationTitle("Find my plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .navigationDestination(isPresented: $showResult) { PlanResultView(answers: a, close: { dismiss() }) }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let saved = store.planAnswers { a = saved }
            }
        }
    }

    // MARK: Questions

    private func title(_ q: Q) -> String {
        switch q {
        case .aim: return "What's your main goal?"
        case .second: return "Anything else that matters?"
        case .lift: return "Which lift?"
        case .event: return "What's the event, and when?"
        case .experience: return "How long have you been lifting?"
        case .recent: return "How often have you trained in the last 3 months?"
        case .age: return "How old are you?"
        case .days: return "How many days a week can you train?"
        case .minutes: return "How long can a session be?"
        case .weeks: return "How many weeks do you want to commit?"
        case .place: return "Where will you train?"
        case .likes: return "What do you enjoy?"
        case .dislikes: return "Anything you'd rather avoid?"
        case .cardio: return "How much conditioning do you want?"
        case .intensity: return "How hard do you want to push?"
        case .joints: return "Any joints that give you trouble?"
        case .sleep: return "How much do you usually sleep?"
        case .stress: return "How's your stress lately?"
        case .weight: return "What do you want your weight to do?"
        case .variety: return "Same lifts or lots of variety?"
        case .priority: return "Any muscles you want to bring up?"
        }
    }

    private func subtitle(_ q: Q) -> String? {
        switch q {
        case .second: return "Optional. It breaks ties between programs."
        case .minutes: return "Including warm-up. Longer programs get capped to fit; the least important work goes first."
        case .weeks: return "Longer blocks get better results. Pick \"You pick\" and the app chooses from your experience."
        case .place: return "Your equipment comes from Plan > Equipment. Programs you can't do are left out."
        case .likes, .dislikes: return "Pick as many as you like, or none."
        case .joints: return "The plan avoids lifts that load them, and the app trains around them."
        case .sleep, .stress: return "Recovery decides how much hard work pays off."
        case .priority: return "Each gets an extra set most sessions. Pick up to three."
        default: return nil
        }
    }

    private func canGo(_ q: Q) -> Bool {
        switch q {
        case .lift: return a.lift != nil
        case .event: return a.event != nil
        default: return true
        }
    }

    @ViewBuilder
    private func content(_ q: Q) -> some View {
        switch q {
        case .aim:
            ForEach(PlanFinder.Aim.allCases) { x in choice(x.name, a.aim == x) { a.aim = x } }
        case .second:
            choice("Nothing else", a.secondAim == nil) { a.secondAim = nil }
            ForEach(PlanFinder.Aim.allCases.filter { $0 != a.aim }) { x in choice(x.name, a.secondAim == x) { a.secondAim = x } }
        case .lift:
            ForEach(PlanFinder.Lift.allCases) { x in choice(x.name, a.lift == x) { a.lift = x } }
        case .event:
            ForEach(RaceEvent.Kind.allCases, id: \.self) { x in choice(x.name, a.event == x) { a.event = x } }
            DatePicker("Event date", selection: Binding(get: { a.eventDate ?? Date().addingTimeInterval(84 * 86400) },
                                                        set: { a.eventDate = $0 }),
                       in: Date()..., displayedComponents: .date)
                .padding(14).lookCard()
        case .experience:
            ForEach(PlanFinder.Experience.allCases) { x in choice(x.name, a.experience == x) { a.experience = x } }
        case .recent:
            ForEach(PlanFinder.Recent.allCases) { x in choice(x.name, a.recent == x) { a.recent = x } }
        case .age:
            ForEach(PlanFinder.AgeBand.allCases) { x in choice(x.name, a.age == x) { a.age = x } }
        case .days:
            ForEach([3, 4, 5, 6], id: \.self) { d in choice(d == 6 ? "6 or more" : "\(d) days", a.days == d) { a.days = d } }
        case .minutes:
            ForEach([20, 30, 45, 60, 75, 90], id: \.self) { m in choice(m == 90 ? "90+ minutes" : "\(m) minutes", a.minutes == m) { a.minutes = m } }
        case .weeks:
            choice("You pick", a.weeks == nil) { a.weeks = nil }
            ForEach(ProgramLength.options, id: \.self) { w in choice("\(w) weeks", a.weeks == w) { a.weeks = w } }
        case .place:
            ForEach(PlanFinder.Place.allCases) { x in choice(x.name, a.place == x) { a.place = x } }
        case .likes:
            ForEach(PlanFinder.Style.allCases) { x in
                multi(x.name, a.styles.contains(x)) { toggle(&a.styles, x); a.dislikes.remove(x) }
            }
        case .dislikes:
            ForEach(PlanFinder.Style.allCases) { x in
                multi(x.name, a.dislikes.contains(x)) { toggle(&a.dislikes, x); a.styles.remove(x) }
            }
        case .cardio:
            choice("Minimal: mostly lifting", a.cardio == .low) { a.cardio = .low }
            choice("Some: a finisher most days", a.cardio == .medium) { a.cardio = .medium }
            choice("Lots: intervals and runs", a.cardio == .high) { a.cardio = .high }
        case .intensity:
            choice("Easy-going: steady, sustainable", a.intensity == .low) { a.intensity = .low }
            choice("Solid: hard but not crushing", a.intensity == .medium) { a.intensity = .medium }
            choice("I want to grind", a.intensity == .high) { a.intensity = .high }
        case .joints:
            multi("None", a.joints.isEmpty) { a.joints = [] }
            ForEach(BodyArea.allCases, id: \.self) { x in multi(x.name, a.joints.contains(x)) { toggle(&a.joints, x) } }
        case .sleep:
            choice("Under 6 hours", a.sleep == .low) { a.sleep = .low }
            choice("6 to 7 hours", a.sleep == .medium) { a.sleep = .medium }
            choice("7+ hours", a.sleep == .high) { a.sleep = .high }
        case .stress:
            choice("Low", a.stress == .low) { a.stress = .low }
            choice("Normal", a.stress == .medium) { a.stress = .medium }
            choice("High", a.stress == .high) { a.stress = .high }
        case .weight:
            ForEach(PlanFinder.Weight.allCases) { x in choice(x.name, a.weight == x) { a.weight = x } }
        case .variety:
            choice("Same main lifts so I can track progress", a.sameLifts) { a.sameLifts = true }
            choice("Mix it up so I don't get bored", !a.sameLifts) { a.sameLifts = false }
        case .priority:
            multi("None, keep it balanced", a.priority.isEmpty) { a.priority = [] }
            ForEach(Muscle.allCases, id: \.self) { m in
                multi(m.name, a.priority.contains(m)) {
                    if a.priority.contains(m) { a.priority.remove(m) } else if a.priority.count < 3 { a.priority.insert(m) }
                }
            }
        }
    }

    private func toggle<T: Hashable>(_ set: inout Set<T>, _ x: T) {
        if set.contains(x) { set.remove(x) } else { set.insert(x) }
    }

    private func choice(_ text: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        row(text, on, icon: on ? "largecircle.fill.circle" : "circle", tap)
    }

    private func multi(_ text: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        row(text, on, icon: on ? "checkmark.square.fill" : "square", tap)
    }

    private func row(_ text: String, _ on: Bool, icon: String, _ tap: @escaping () -> Void) -> some View {
        let look = Theme.look
        return Button(action: tap) {
            HStack {
                Text(text).font(.body.weight(on ? .semibold : .regular)).foregroundStyle(look.text)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: icon).font(.title3).foregroundStyle(on ? look.accent : look.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .lookCard(highlight: on)
        }
        .buttonStyle(.plain)
    }
}

/// The recommendation, with a one-tap start. When no built-in program fits, the top pick is a program
/// made from the answers (Built for You); otherwise that's one tap away.
struct PlanResultView: View {
    @Environment(AppStore.self) private var store
    let answers: PlanFinder.Answers
    let close: () -> Void
    @State private var found: PlanFinder.Plan?
    @State private var chosen: ProgramID?
    @State private var confirm = false
    @State private var previewWeek = 1

    var body: some View {
        let look = Theme.look
        Group {
            if let base = found {
                let plan = chosen == .custom && !base.madeIsBest ? PlanFinder.useMade(base, answers: answers) : base
                let id = chosen ?? plan.program
                content(plan: plan, base: base, id: id, look: look)
            } else {
                ProgressView("Building your plan…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(look.background)
        .navigationTitle("Your plan")
        .task {
            guard found == nil else { return }
            found = store.findPlan(answers)
        }
    }

    @ViewBuilder
    private func content(plan: PlanFinder.Plan, base: PlanFinder.Plan, id: ProgramID, look: Look) -> some View {
        let made = id == .custom
        let days = made ? plan.made.days.count : (id.dayOptions.contains(plan.days) ? plan.days : id.defaultDays)
        let name = made ? plan.made.title : id.name
        let minutesText = made ? "about \(plan.typicalMinutes) min"
            : plan.minutes.map { "up to \($0) min" } ?? "about \(PlanFinder.typicalMinutes(id, days: days, gear: store.gear)) min"
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: made ? (base.madeIsBest ? "Made for you" : "Your own plan") : (chosen == nil ? "Your best match" : "Your pick"),
                                 color: look.accent)
                    Text(look.uppercaseTitles ? name.uppercased() : name).font(look.title(38)).minimumScaleFactor(0.6)
                    Text("\(days) days a week · \(plan.length) weeks · \(minutesText) a session")
                        .font(.subheadline.weight(.semibold))
                    Text(made ? plan.made.summary : id.blurb).font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).lookCard(highlight: true)

                if made {
                    if base.madeIsBest && !base.issues.isEmpty {
                        section("Why not \(base.bestBuiltIn.name)", icon: "xmark.seal.fill", base.issues)
                    }
                    section("How it's built", icon: "hammer.fill", plan.made.notes)
                } else if chosen == nil {
                    section("Why this one", icon: "checkmark.seal.fill", plan.reasons)
                    if !plan.issues.isEmpty { section("Small trade-offs", icon: "minus.circle", plan.issues) }
                } else if let alt = plan.alternatives.first(where: { $0.program == id }), !alt.reasons.isEmpty {
                    section("Why it fits", icon: "checkmark.seal.fill", alt.reasons)
                }
                if !plan.tailoring.isEmpty { section("Tailored for you", icon: "slider.horizontal.3", plan.tailoring) }
                if !plan.cautions.isEmpty { section("Keep in mind", icon: "exclamationmark.triangle.fill", plan.cautions) }

                if made {
                    madePreview(plan.made, look: look)
                } else {
                    NavigationLink { ProgramPreviewView(id: id) } label: {
                        Label("Preview every week and day", systemImage: "calendar").font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.bordered)
                    Button { chosen = .custom } label: {
                        VStack(spacing: 2) {
                            Label("Build one just for me instead", systemImage: "hammer.fill").font(.headline)
                            Text("A new program made from your answers").font(.caption).foregroundStyle(look.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(.bordered)
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: made ? "Or a ready-made program" : "Also a good fit", color: look.accent)
                    if chosen != nil && !base.madeIsBest && base.program != .custom {
                        altRow(base.program, line: base.reasons.first ?? base.program.blurb) { chosen = nil }
                    }
                    if chosen != nil && chosen != .custom && base.madeIsBest {
                        altRow(nil, line: "Back to the plan made for you") { chosen = nil }
                    }
                    ForEach(plan.alternatives.filter { $0.program != id && !(chosen != nil && $0.program == base.program && !base.madeIsBest) }) { alt in
                        altRow(alt.program, line: alt.issues.first.map { "Fits, but: " + $0.lowercased() } ?? alt.reasons.first ?? alt.program.blurb) {
                            chosen = alt.program
                        }
                    }
                }

                Button { confirm = true } label: { Text("Start \(name)").accentButton() }
                    .buttonStyle(.plain)
                Text("Starting switches your program now. Today's unfinished session is dropped; your history and lift weights stay.\(made ? " You can change any exercise on Today with Swap." : "")")
                    .font(.caption).foregroundStyle(look.secondary)
            }
            .padding()
            .readableWidth()
        }
        .confirmationDialog("Start \(name), \(days) days a week for \(plan.length) weeks?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Start") {
                store.applyPlan(plan, program: id)
                close()
            }
        }
    }

    /// Every day of the made program for a chosen week.
    private func madePreview(_ made: MadePlan, look: Look) -> some View {
        let weeks = ProgramLength.weeks(length: 12)
        let sessions = store.madeSessions(made, week: previewWeek)
        return VStack(alignment: .leading, spacing: 10) {
            Label("Your week", systemImage: "calendar").font(.headline).foregroundStyle(look.accent)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(weeks, id: \.week) { w in
                        Button { previewWeek = w.week } label: {
                            Text("Wk \(w.week)").font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(previewWeek == w.week ? look.accent : look.field, in: Capsule())
                                .foregroundStyle(previewWeek == w.week ? Color.black : look.text)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let w = weeks.first(where: { $0.week == previewWeek }) {
                Text("\(ProgramID.custom.phaseName(w.phase))\(w.isDeload ? " · back-off week" : "")")
                    .font(.caption).foregroundStyle(look.secondary)
            }
            ForEach(Array(sessions.enumerated()), id: \.offset) { i, s in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Day \(i + 1) · \(s.title)").font(.subheadline.weight(.bold))
                        Spacer()
                        Text("~\(TimeBox.minutes(s)) min").font(.caption).foregroundStyle(look.secondary)
                    }
                    ForEach(s.items, id: \.key) { item in
                        HStack(alignment: .top) {
                            Text(item.tag.isEmpty ? "•" : item.tag).font(.caption.monospaced()).foregroundStyle(look.secondary)
                                .frame(width: 26, alignment: .leading)
                            Text(item.name).font(.caption)
                            Spacer()
                            Text(ProgramPreview.line(item)).font(.caption).foregroundStyle(look.secondary)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).lookCard()
            }
        }
    }

    private func section(_ title: String, icon: String, _ lines: [String]) -> some View {
        let look = Theme.look
        return VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.headline).foregroundStyle(look.accent)
            ForEach(lines, id: \.self) { l in
                HStack(alignment: .top, spacing: 8) {
                    Text("•").foregroundStyle(look.secondary)
                    Text(l).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).lookCard()
    }

    private func altRow(_ id: ProgramID?, line: String, tap: @escaping () -> Void) -> some View {
        let look = Theme.look
        return Button(action: tap) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(id?.name ?? "Built for You").font(.headline).foregroundStyle(look.text)
                    Text(line).font(.caption).foregroundStyle(look.secondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer()
                Text("Use this").font(.caption.weight(.semibold)).foregroundStyle(look.accent)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).lookCard()
        }
        .buttonStyle(.plain)
    }
}
