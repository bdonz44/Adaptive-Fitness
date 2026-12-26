import SwiftUI
import Hybrid12Engine

/// Plan > Smart insights: plateau detective, which rep range works for you, injury early warning,
/// recovery forecast accuracy, jump test, garage weather and the exercises you like or don't.
struct SmartInsightsView: View {
    @Environment(AppStore.self) private var store
    @State private var showJump = false
    @State private var resetDone: Set<String> = []

    var body: some View {
        let look = Theme.look
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !store.adaptive.smartInsights {
                    Text("Smart insights are off. Turn them on in Plan > Smart coaching.").foregroundStyle(look.secondary)
                }
                InjuryWarningCard()
                card("Plateau detective", icon: "magnifyingglass") {
                    let p = store.plateaus
                    if p.isEmpty {
                        Text("No stuck lifts. A lift counts as stuck when 3 sessions over 2+ weeks beat nothing before them.")
                            .font(.subheadline).foregroundStyle(look.secondary)
                    }
                    ForEach(p, id: \.exerciseID) { d in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(d.name).font(.headline)
                            Text(d.headline).font(.caption).foregroundStyle(look.secondary)
                            ForEach(Array(d.causes.enumerated()), id: \.offset) { i, c in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(i == 0 ? "Most likely" : "Also"): \(c.title)").font(.subheadline.weight(.semibold))
                                        .foregroundStyle(i == 0 ? look.accent : look.text)
                                    Text(c.detail).font(.subheadline)
                                    Text("Fix: " + c.fix).font(.subheadline).foregroundStyle(look.secondary)
                                }
                            }
                            if case let .resetWeight(f)? = d.causes.first(where: { if case .resetWeight = $0.action { return true } else { return false } })?.action {
                                if resetDone.contains(d.exerciseID) {
                                    Label("Reset. Next session starts lighter.", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(Theme.done)
                                } else {
                                    Button("Reset \(d.name) \(Int(f * 100))%") {
                                        store.applyPlateauReset(d.exerciseID, fraction: f)
                                        resetDone.insert(d.exerciseID)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                card("Which reps grow you", icon: "chart.line.uptrend.xyaxis") {
                    let f = store.repRangeFindings
                    if let s = WhatWorks.summary(f) { Text(s).font(.subheadline.weight(.semibold)) }
                    if f.isEmpty {
                        Text("Needs about 6 sessions of a lift in at least two rep ranges. Programs with different rep ranges fill this in.")
                            .font(.subheadline).foregroundStyle(look.secondary)
                    }
                    ForEach(f, id: \.exerciseID) { Text($0.line).font(.subheadline) }
                }
                card("Recovery forecast", icon: "moon.stars.fill") {
                    Text("After each workout the Finish screen predicts tomorrow's WHOOP recovery from how hard today was, learned from your own days.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                    let m = store.forecastModel
                    Text(m.learned
                         ? String(format: "Each point of strain costs you about %.1f recovery points.", -m.slope)
                         : "Still learning: needs 5 days of WHOOP strain and next-morning recovery.")
                        .font(.subheadline)
                    if let a = store.forecastAccuracyText { Text(a).font(.subheadline.weight(.semibold)) }
                }
                card("Jump test", icon: "figure.jumprope") {
                    if let c = store.jumpCall { Text(c.text).font(.subheadline.weight(.semibold)) }
                    else { Text("30 seconds, 3 jumps with the phone on your chest. Shows if your legs are fresh or flat today.").font(.subheadline).foregroundStyle(look.secondary) }
                    Button("Take the jump test") { showJump = true }.buttonStyle(.bordered)
                }
                card("Garage weather", icon: "thermometer.medium") {
                    if let w = store.weather {
                        Text("\(Int(w.tempF.rounded()))°F, \(Int(w.humidity))% humidity (\(w.date.formatted(date: .omitted, time: .shortened))).")
                            .font(.subheadline)
                        ForEach(store.weatherAdvice?.lines ?? ["Nothing to change for the temperature."], id: \.self) {
                            Text($0).font(.subheadline).foregroundStyle(look.secondary)
                        }
                    } else {
                        Text(store.adaptive.garageWeather
                             ? "Allow location when asked (city level is enough). Free weather from Open-Meteo, no account."
                             : "Garage weather is off (Smart coaching).")
                            .font(.subheadline).foregroundStyle(look.secondary)
                    }
                }
                TasteCard()
            }
            .padding(16)
            .readableWidth()
        }
        .background(look.background)
        .navigationTitle("Smart insights")
        .sheet(isPresented: $showJump) { JumpTestView() }
    }

    private func card<C: View>(_ title: String, icon: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.headline).foregroundStyle(Theme.look.accent)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lookCard()
    }
}

/// Joints loaded much more than usual, or sore again and again. Shown on Today too.
struct InjuryWarningCard: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        let w = store.injuryWarnings
        if !w.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Injury early warning", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange)
                ForEach(w, id: \.text) { Text($0.text).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lookCard()
        }
    }
}

/// Exercises you marked, plus what the app picked up from your swaps and skips.
struct TasteCard: View {
    @Environment(AppStore.self) private var store
    var body: some View {
        let look = Theme.look
        let scores = store.tasteScores.filter { abs($0.value) >= 2 }.sorted { $0.value > $1.value }
        VStack(alignment: .leading, spacing: 8) {
            Label("What you like", systemImage: "hand.thumbsup.fill").font(.headline).foregroundStyle(look.accent)
            Text("Mark exercises with Love it / Not for me in a lift's ⋯ menu. Swaps and skips count too. With \"Learn what you like\" on, accessories you clearly dislike are swapped for ones you like.")
                .font(.subheadline).foregroundStyle(look.secondary)
            ForEach(scores, id: \.key) { id, score in
                HStack {
                    Image(systemName: score > 0 ? "heart.fill" : "hand.thumbsdown.fill").foregroundStyle(score > 0 ? look.accent : .orange)
                    Text(store.catalog.exercise(id)?.name ?? id).font(.subheadline)
                    Spacer()
                    if store.tasteRating(id) != nil {
                        Button("Clear") { store.clearTasteRating(id) }.font(.caption)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lookCard()
    }
}

/// Today, before anything is logged: the jump test, or today's result.
struct JumpPrompt: View {
    @Environment(AppStore.self) private var store
    @State private var show = false
    var body: some View {
        if store.adaptive.jumpReadiness, store.draft.custom == nil {
            Button { show = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "figure.jumprope").font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.jumpCall == nil ? "30-second jump test" : "Jump test done").font(.subheadline.weight(.semibold))
                        Text(store.jumpCall?.text ?? "See if your legs are fresh before you lift (optional).")
                            .font(.caption).foregroundStyle(Theme.look.secondary).multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.look.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lookCard()
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $show) { JumpTestView() }
        }
    }
}
