import AuthenticationServices
import SwiftUI
import Hybrid12Engine

/// Today's WHOOP recovery at the top of Today (when connected).
struct WhoopCard: View {
    @Environment(WhoopService.self) private var whoop

    var body: some View {
        if whoop.isConnected, let t = whoop.today, let r = t.recovery {
            let look = Theme.look
            let color = zoneColor(WhoopReadiness.zone(r))
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel(text: "WHOOP recovery", color: color)
                    Spacer()
                    if let strain = t.strain {
                        Text("Strain \(String(format: "%.1f", strain))").font(.caption).foregroundStyle(look.secondary)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(r)%").font(look.number(look.readinessFirst ? 56 : 40)).foregroundStyle(color)
                    Text(WhoopReadiness.summary(t).replacingOccurrences(of: "Recovery \(r)% · ", with: ""))
                        .font(.subheadline).foregroundStyle(look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let line = WhoopReadiness.coachLine(t) {
                    Text(line).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                }
                if !WhoopReadiness.isCurrent(t, now: Date()) {
                    Text("From \(t.fetchedAt.formatted(.relative(presentation: .named))). Open WHOOP to sync, then come back.")
                        .font(.caption).foregroundStyle(look.secondary)
                }
            }
            .padding(16)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: look.radius))
            .overlay(RoundedRectangle(cornerRadius: look.radius).stroke(color.opacity(0.5)))
        } else if whoop.isConnected, whoop.today != nil {
            Text("WHOOP hasn't scored today's recovery yet.")
                .font(.caption).foregroundStyle(Theme.secondary)
        }
    }
}

func zoneColor(_ z: WhoopReadiness.Zone) -> Color {
    switch z {
    case .green: return Color(hex: 0x22C55E)
    case .yellow: return Color(hex: 0xEAB308)
    case .red: return Color(hex: 0xEF4444)
    }
}

/// Connect or disconnect WHOOP.
struct WhoopSettingsView: View {
    @Environment(WhoopService.self) private var whoop
    @Environment(AppStore.self) private var store
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var working = false

    var body: some View {
        let look = Theme.look
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Hybrid 12 reads your WHOOP recovery, sleep and strain each time you open the app. Recovery sets \"How do you feel?\" (green Great, yellow Normal, red Beat up) and how hard the coach pushes. You can still change it by hand.")
                    .font(.subheadline).foregroundStyle(look.secondary)
                if !whoop.isConfigured {
                    Text("This build doesn't have the WHOOP keys. Ask Claude to rebuild it.")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.red)
                } else if whoop.isConnected {
                    WhoopCard()
                    if let t = whoop.today {
                        Text("Last synced \(t.fetchedAt.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).foregroundStyle(look.secondary)
                    }
                    Button {
                        Task {
                            await whoop.sync(force: true); store.applyWhoop(whoop.today)
                            await store.refreshWhoopCardio { [whoop] start, end in await whoop.workouts(from: start, to: end) }
                        }
                    } label: { Text(whoop.isSyncing ? "Syncing…" : "Sync now").accentButton() }
                        .buttonStyle(.plain)
                        .disabled(whoop.isSyncing)
                    if !whoop.recentActivity.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recent WHOOP activities").font(.subheadline.weight(.semibold))
                            ForEach(whoop.recentActivity, id: \.self) { line in
                                Text(line).font(.caption.monospaced()).foregroundStyle(look.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button("Disconnect WHOOP", role: .destructive) { whoop.disconnect() }
                        .frame(maxWidth: .infinity)
                } else {
                    Button { Task { await connect() } } label: {
                        Text(working ? "Opening WHOOP…" : "Connect WHOOP").accentButton(height: 60)
                    }
                    .buttonStyle(.plain)
                    .disabled(working)
                    Text("You'll sign in to WHOOP once. Hybrid 12 only reads your data.")
                        .font(.caption).foregroundStyle(look.secondary)
                }
                if let error = whoop.lastError {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
                LiveHeartSettings()
            }
            .padding()
        }
        .background(look.background)
        .navigationTitle("WHOOP")
    }

    private func connect() async {
        working = true
        defer { working = false }
        let state = UUID().uuidString
        guard let url = whoop.authorizeURL(state: state) else { return }
        do {
            let callback = try await webAuth.authenticate(using: url, callbackURLScheme: "hybrid12",
                                                         preferredBrowserSession: .shared)
            await whoop.complete(callback: callback, state: state)
            store.applyWhoop(whoop.today)
        } catch {
            // Cancelled by the user: nothing to do.
        }
    }
}

/// Plan > WHOOP > Live heart rate: on/off, connection, and max heart rate for zones.
struct LiveHeartSettings: View {
    @Environment(HeartRateMonitor.self) private var heart

    var body: some View {
        @Bindable var heart = heart
        let look = Theme.look
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Live heart rate", color: look.accent)
            Toggle(isOn: Binding(get: { heart.isEnabled }, set: { heart.setEnabled($0) })) {
                Text("Show my heart rate during workouts").font(.headline)
            }
            Picker("Heart rate from", selection: Binding(get: { heart.source }, set: { heart.source = $0 })) {
                ForEach(HeartSource.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(heart.source == .bluetooth
                 ? "Works with anything that broadcasts heart rate: WHOOP, Garmin, Polar, Coros, Suunto, Wahoo and chest straps. The app shows your live heart rate and zone on the round timer, the rest screen and Today, and changes rests and finishers from it."
                 : "Start a Strength or HIIT workout on your Apple Watch when you train. Readings come through Apple Health a few seconds behind, which is fine for rests, finishers and zones.")
                .font(.subheadline).foregroundStyle(look.secondary)
                .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup("How to turn on broadcasting") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(HeartSource.setupSteps, id: \.brand) { step in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.brand).font(.subheadline.weight(.semibold))
                            Text(step.steps).font(.caption).foregroundStyle(look.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 6)
            }
            .font(.subheadline.weight(.semibold))
            if heart.isEnabled, heart.source == .bluetooth {
                Button { heart.chooseDevice() } label: {
                    Label(heart.choosing ? "Looking…" : "Choose a device", systemImage: "antenna.radiowaves.left.and.right")
                        .font(.subheadline.weight(.semibold))
                }
                .disabled(heart.choosing)
                if heart.choosing || !heart.found.isEmpty {
                    if heart.found.isEmpty {
                        Text("Nothing yet. Make sure broadcasting is on and the device is close.")
                            .font(.caption).foregroundStyle(look.secondary)
                    }
                    ForEach(heart.found) { f in
                        Button { heart.use(f) } label: {
                            HStack {
                                Image(systemName: "heart.fill").foregroundStyle(look.accent)
                                Text(f.name).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("Use").font(.subheadline.weight(.bold)).foregroundStyle(look.accent)
                            }
                            .padding(10)
                            .background(look.field, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if heart.isEnabled {
                HStack {
                    Text(status).font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Find again") { heart.findAgain() }.font(.subheadline)
                }
                LiveHeartBar()
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Max heart rate").font(.headline)
                        Text("Zones are % of this. The estimate for 45 is 176; if your strap has shown you higher in a hard workout, use that. With Learn max heart rate on, it moves up by itself.")
                            .font(.caption).foregroundStyle(look.secondary)
                    }
                    Spacer()
                    Button { heart.maxHR -= 1 } label: { Image(systemName: "minus").frame(width: 40, height: 40).background(look.field, in: Circle()) }
                        .buttonStyle(.plain).accessibilityLabel("Lower max heart rate")
                    Text("\(heart.maxHR)").font(look.number(30)).monospacedDigit().frame(minWidth: 60)
                    Button { heart.maxHR += 1 } label: { Image(systemName: "plus").frame(width: 40, height: 40).background(look.field, in: Circle()) }
                        .buttonStyle(.plain).accessibilityLabel("Raise max heart rate")
                }
                .padding(14)
                .lookCard()
            }
        }
        .padding(.top, 8)
    }

    private var status: String {
        switch heart.state {
        case .off: return "Off"
        case .bluetoothOff: return "Bluetooth is off"
        case .notAllowed: return "Allow Bluetooth for Hybrid 12 in Settings"
        case .searching: return heart.source == .appleWatch ? "Waiting for Apple Watch readings…" : "Looking for a heart-rate device…"
        case .connecting(let n): return "Connecting to \(n)…"
        case .connected(let n): return "Connected: \(n)"
        }
    }
}

