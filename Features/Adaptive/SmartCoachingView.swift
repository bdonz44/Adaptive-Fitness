import SwiftUI
import Hybrid12Engine

/// Plan > Smart coaching: one switch per adaptive feature.
struct SmartCoachingView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var store = store
        let look = Theme.look
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Extra rules on top of the program. Each one can be turned off, and the program's own rules take over. How each works is further down.")
                    .font(.subheadline).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Card(title: "All switches") {
                    HStack {
                        Text("\(Self.switches.filter { store.adaptive[keyPath: $0.path] }.count) of \(Self.switches.count) on")
                            .font(.subheadline).foregroundStyle(look.secondary)
                        Spacer()
                        Button("All on") { store.adaptive = .starting }.font(.subheadline.weight(.semibold))
                        Button("All off") { store.adaptive = .off }.font(.subheadline.weight(.semibold))
                    }
                    ForEach(Self.groups, id: \.self) { group in
                        Text(group.uppercased()).font(.caption.weight(.bold)).foregroundStyle(look.accent)
                            .padding(.top, 6)
                        ForEach(Self.switches.filter { $0.group == group }) { s in
                            Toggle(isOn: Binding(get: { store.adaptive[keyPath: s.path] },
                                                 set: { store.adaptive[keyPath: s.path] = $0 })) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(s.title).font(.subheadline.weight(.semibold))
                                    Text(s.detail).font(.caption).foregroundStyle(look.secondary)
                                }
                            }
                        }
                    }
                }

                Card(title: "Effort counts") {
                    Toggle(isOn: $store.adaptive.effortProgression) {
                        Text("Use Easy / Solid / Grinder").font(.headline)
                    }
                    Text("After your last set, tap how it felt. Next time:")
                        .font(.subheadline).foregroundStyle(look.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        rule("Easy at the top of the range", "double jump")
                        rule("Solid at the top", "normal jump")
                        rule("Grinder at the top", "same weight")
                        rule("Easy but short of the top", "normal jump anyway")
                        rule("Missed reps", "the usual miss rules")
                    }
                    Text("Reps you had left also count toward your estimated max, so new weights start closer to right.")
                        .font(.caption).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Recovery picks the day") {
                    Toggle(isOn: $store.adaptive.recoveryPicksDay) {
                        Text("Move hard days on red recovery").font(.headline)
                    }
                    Text("When WHOOP recovery is red (under 34%) and the next session is a hard one (intervals or heavy legs), an easier open session goes first. The hard day stays open for your next good day. Nothing changes once you've started.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Interval paces") {
                    Toggle(isOn: $store.adaptive.intervalPace) {
                        Text("Progress treadmill speed and incline").font(.headline)
                    }
                    Text("On 4×4s, 30/30s and hill sprints, type your speed and incline and tap how it felt. Next time:")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 6) {
                        rule("All rounds, solid", "+0.2 mph")
                        rule("All rounds, easy", "+0.4 mph")
                        rule("At 10 mph", "+1% incline instead")
                        rule("Missed rounds or too hard", "same pace")
                        rule("Twice in a row", "−0.2 mph")
                    }
                }

                Card(title: "Heart-rate intervals") {
                    Toggle(isOn: $store.adaptive.heartIntervals) {
                        Text("Rest follows your heart rate").font(.headline)
                    }
                    Text("With your strap connected, on intervals with rests of a minute or more: the rest ends early once your heart rate is 15% of max under the work zone (never before half the rest), and waits up to a minute if it isn't. If two late rounds can't reach the zone, the timer suggests calling it. Every interval session also measures your heart-rate recovery (Progress > Fitness).")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Weekly check-in") {
                    Toggle(isOn: $store.adaptive.weeklyCheckIn) {
                        Text("Three taps at the start of each week").font(.headline)
                    }
                    Text("Sleep, stress and soreness. Any answer at the bottom, or a low average: accessories one set lighter and no finishers that week (main lifts stay). All good: one extra set on each main lift (not on back-off weeks or light days). Anything already logged stays as it is.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Smarter rest") {
                    Toggle(isOn: $store.adaptive.smartRest) {
                        Text("Rest follows the set").font(.headline)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        rule("Grinder or short of the reps", "+30% (up to 1 min)")
                        rule("Easy at the top of the range", "−25%")
                        rule("Main lifts", "never under 2 min")
                        rule("Accessories, strap on", "ends 5 sec after HR < 65% of max")
                    }
                    Text("The heart-rate early end only comes after 60% of the rest, and only for accessories. The Lock Screen shows why a rest changed.")
                        .font(.caption).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Finishers sized to the day") {
                    Toggle(isOn: $store.adaptive.loadFinisher) {
                        Text("Finisher follows the session's load").font(.headline)
                    }
                    Text("With your strap on and the workout started, the app adds up the session's load from heart rate (minutes in each zone × the zone). The target is set by WHOOP recovery: red 70, yellow 100, green 130. Already at the target when the finisher comes up: about half the rounds. Under 60% of it: a few more rounds. Once you've logged the finisher it stays put.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Volume follows your weight") {
                    Toggle(isOn: $store.adaptive.trendVolume) {
                        Text("Accessory sets follow the weight trend").font(.headline)
                    }
                    Text("From the last 28 days of weigh-ins: losing more than 1% of your weight a week, every accessory is a set lighter (never under 2) so strength holds while you diet hard. Holding or gaining (0.25%+ a week), two accessories get an extra set to build. Main lifts never change, and not on light days.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Live adjustments") {
                    Toggle(isOn: $store.adaptive.liveAdjust) {
                        Text("Change the weight mid-workout").font(.headline)
                    }
                    Text("When a set comes in short of the reps, or way too easy, the rest of that exercise's sets change weight right away (one step down or up, using your plates and bells). The coach card shows it with an Undo button.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Lock Screen workout") {
                    Toggle(isOn: $store.adaptive.lockScreenWorkout) {
                        Text("Whole workout on the Lock Screen").font(.headline)
                    }
                    Text("Once you start a workout, the Lock Screen and Dynamic Island show the next set (weight × reps) and sets done, with a ✓ Done button that logs the set at the planned weight and reps and starts the rest. Live heart rate stays in the app: the Lock Screen can't refresh every second.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Muscle balancing") {
                    Toggle(isOn: $store.adaptive.muscleBalance) {
                        Text("Top up muscles under 10 sets").font(.headline)
                    }
                    Text("Any muscle with fewer than 10 hard sets in the last 7 days gets one extra set on today's accessory for it (up to 3, never on light days). Today's note says which.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Plateau breaker") {
                    Toggle(isOn: $store.adaptive.plateauBreaker) {
                        Text("Break stalls with heavy triples").font(.headline)
                    }
                    Text("When a main lift sits in the range three sessions running, the next 3 sessions are 5 × 3 off your estimated max with 3 minutes rest, then it goes back to normal reps at a weight from your new max. Off: the old 5% reset.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Coming back") {
                    Toggle(isOn: $store.adaptive.reEntry) {
                        Text("Ramp back after missed days").font(.headline)
                    }
                    Text("Weeks only move when you finish sessions, never by the calendar. Time off makes the first sessions back lighter:")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 6) {
                        rule("7-13 days off", "90%, 1 session")
                        rule("14-27 days off", "85%, 2 sessions, week restarts")
                        rule("28+ days off", "80%, 2 sessions, option to redo the phase")
                    }
                    Text("No weight increases on those sessions.")
                        .font(.caption).foregroundStyle(look.secondary)
                }

                Card(title: "Nutrition") {
                    Toggle(isOn: $store.adaptive.nutrition) {
                        Text("Protein and calorie numbers").font(.headline)
                    }
                    Text("Protein: 1 g per lb of your goal weight, every day. Calories adjust themselves: after 2 weeks of logging food and weighing in, the app works out what you really burn and sets a target to lose 0.75% of your weight a week (never under 10 calories per lb), updated as you log. Before that, from the weigh-in trend: flat for 2 weeks, cut 300 a day; losing over 1% a week, add 200. Log food from the protein tile on Home or Progress > Nutrition > Log food. Off hides every nutrition number.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Sunday review") {
                    Toggle(isOn: $store.adaptive.weeklyReview) {
                        Text("Weekly review notification").font(.headline)
                    }
                    Text("Sunday at 6:41 pm: sessions done, cardio, zone 4-5 minutes, WHOOP strain, what went up, PRs, weight and waist change, and what's next. Open it any time from the Progress tab.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Time today") {
                    Toggle(isOn: $store.adaptive.timeBox) {
                        Text("Fit the workout to my time").font(.headline)
                    }
                    Text("Pick 20, 30, 45 or 60 minutes on Today. The workout is cut in this order until it fits:")
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(["The finisher", "The third superset pair", "One set off each accessory",
                                       "The second superset pair", "Main lift sets, never below 2",
                                       "Engine rounds, never below half"].enumerated()), id: \.offset) { i, step in
                            Text("\(i + 1). \(step)").font(.subheadline)
                        }
                    }
                    Text("Anything you've already logged, and exercises you added, stay put.")
                        .font(.caption).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding()
            .readableWidth()
        }
        .background(look.background)
        .navigationTitle("Smart coaching")
    }

    /// Every switch, in one list.
    struct Switch: Identifiable {
        let title: String
        let detail: String
        let path: WritableKeyPath<AdaptiveSettings, Bool>
        let group: String
        var id: String { title }
        init(_ group: String, _ title: String, _ detail: String, _ path: WritableKeyPath<AdaptiveSettings, Bool>) {
            self.group = group; self.title = title; self.detail = detail; self.path = path
        }
    }

    static let groups = ["Recovery", "Progression", "The session", "Conditioning", "Food and extras"]

    static let switches: [Switch] = [
        Switch("Recovery", "Weekly check-in", "Sleep, stress, soreness shape the week", \.weeklyCheckIn),
        Switch("Recovery", "Recovery picks the day", "Red WHOOP recovery moves a hard day back", \.recoveryPicksDay),
        Switch("Recovery", "Coming back", "Lighter sessions after time off", \.reEntry),
        Switch("Recovery", "Smarter rest", "Rest follows the set and your heart rate", \.smartRest),
        Switch("Recovery", "Jump readiness", "A low jump test takes a main set off", \.jumpReadiness),
        Switch("Recovery", "Smart insights", "Plateau detective, injury warnings, recovery forecast", \.smartInsights),
        Switch("Progression", "Effort counts", "Easy / Solid / Grinder move the weights", \.effortProgression),
        Switch("Progression", "Plateau breaker", "Heavy triples when a lift stalls", \.plateauBreaker),
        Switch("Progression", "AMRAP top sets", "Weeks 3, 7, 11: last main set max reps", \.amrapTopSets),
        Switch("Progression", "Live adjustments", "Weight changes mid-workout, with Undo", \.liveAdjust),
        Switch("Progression", "Muscle balancing", "Extra sets for muscles under 10 a week", \.muscleBalance),
        Switch("The session", "Jumps and speed", "Jumps before the first two leg days; drive up fast", \.powerPrimer),
        Switch("The session", "Missed-session rescue", "A skipped session's main lift comes along", \.missedRescue),
        Switch("The session", "Smart warm-up", "Warm-up fitted to the day, time and sore spots", \.smartWarmup),
        Switch("The session", "Garage weather", "Cold: longer warm-up. Hot: shorter finisher", \.garageWeather),
        Switch("The session", "Learn what you like", "Accessories you dislike get swapped out", \.tasteLearning),
        Switch("The session", "Time today", "Fit the session to your minutes", \.timeBox),
        Switch("The session", "Volume follows your weight", "Losing fast: fewer sets; holding: more", \.trendVolume),
        Switch("The session", "Lock Screen workout", "Next set and Done on the Lock Screen", \.lockScreenWorkout),
        Switch("Conditioning", "Finishers sized to the day", "Hard session so far: shorter finisher", \.loadFinisher),
        Switch("Conditioning", "Interval paces", "Treadmill speed and incline progress", \.intervalPace),
        Switch("Conditioning", "Heart-rate intervals", "Interval rest follows your heart rate", \.heartIntervals),
        Switch("Conditioning", "Learn max heart rate", "Raises max HR when you go past it", \.learnMaxHR),
        Switch("Food and extras", "Nutrition", "Protein and self-adjusting calories", \.nutrition),
        Switch("Food and extras", "Sunday review", "Weekly review notification", \.weeklyReview),
    ]

    private func rule(_ when: String, _ then: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(when).font(.subheadline)
            Spacer(minLength: 8)
            Text(then).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.look.accent)
        }
    }
}
