import CoreMotion
import SwiftUI
import Hybrid12Engine

/// 30-second readiness check: hold the phone flat against your chest and do 3 max jumps.
/// The motion sensor times each flight; height = g·t²/8.
struct JumpTestView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .ready
    @State private var heights: [Double] = []
    @State private var countdown = 3
    @State private var typed = ""
    private let motion = CMMotionManager()
    @State private var samples: [(t: Double, g: Double)] = []

    enum Phase { case ready, countdown, jumping, done }

    var body: some View {
        let look = Theme.look
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("A tired nervous system jumps lower before you feel it. Jumping 3-4% under your usual is the earliest sign; the app then takes a main set off today.")
                        .font(.subheadline).foregroundStyle(look.secondary)
                    switch phase {
                    case .ready:
                        VStack(alignment: .leading, spacing: 8) {
                            step(1, "Warm up 2 minutes (a few squats and hops).")
                            step(2, "Hold the phone flat against your chest with both hands.")
                            step(3, "Tap Start. After the countdown do 3 max jumps, hands staying on your chest, landing softly. Pause 3 seconds between jumps.")
                        }
                        Button { start() } label: {
                            Text("Start").font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!motion.isAccelerometerAvailable)
                    case .countdown:
                        Text("\(countdown)").font(.system(size: 120, weight: .heavy, design: .rounded))
                            .frame(maxWidth: .infinity).foregroundStyle(look.accent)
                    case .jumping:
                        VStack(spacing: 10) {
                            Text("JUMP!").font(.system(size: 64, weight: .heavy, design: .rounded)).foregroundStyle(look.accent)
                            Text("Jumps counted: \(liveCount)").font(.title3.weight(.semibold))
                            Button("Done") { stop() }.buttonStyle(.bordered)
                        }
                        .frame(maxWidth: .infinity)
                    case .done:
                        result
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Or type a jump height").font(.headline)
                        Text("From a jump app or a wall mark, in inches.").font(.caption).foregroundStyle(look.secondary)
                        HStack {
                            TextField("Inches", text: $typed).keyboardType(.decimalPad).textFieldStyle(.roundedBorder).frame(width: 110)
                            Button("Save") {
                                if let v = typedNumber(typed), v > 1, v < 60 { store.saveJump(inches: v); typed = ""; phase = .done; heights = [v] }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    if store.jumpTests.count > 1 { history }
                }
                .padding(16)
            }
            .background(look.background)
            .navigationTitle("Jump test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Close") { stop(); dismiss() } } }
            .onDisappear { motion.stopAccelerometerUpdates() }
        }
    }

    private var liveCount: Int { JumpReadiness.flightTimes(samples).count }

    @ViewBuilder private var result: some View {
        let look = Theme.look
        if let best = heights.max(), let call = store.jumpCall {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(format: "%.1f in", best)).font(.system(size: 54, weight: .heavy, design: .rounded))
                Text(call.text).font(.body.weight(.semibold))
                    .foregroundStyle(call.call == .low ? Color.orange : call.call == .high ? look.accent : look.text)
                if heights.count > 1 {
                    Text("Jumps: " + heights.map { String(format: "%.1f", $0) }.joined(separator: " · ")).font(.caption).foregroundStyle(look.secondary)
                }
                Button("Test again") { heights = []; phase = .ready }.buttonStyle(.bordered)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("No jumps picked up. Keep the phone tight to your chest and jump as high as you can.").foregroundStyle(look.secondary)
                Button("Try again") { phase = .ready }.buttonStyle(.bordered)
            }
        }
    }

    private var history: some View {
        let look = Theme.look
        return VStack(alignment: .leading, spacing: 4) {
            Text("Recent tests").font(.headline)
            ForEach(store.jumpTests.suffix(8).reversed(), id: \.date) { t in
                HStack {
                    Text(t.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    Spacer()
                    Text(String(format: "%.1f in", t.inches)).monospacedDigit()
                }
                .font(.subheadline).foregroundStyle(look.secondary)
            }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.subheadline.weight(.bold)).frame(width: 24, height: 24)
                .background(Theme.look.accent.opacity(0.2), in: Circle())
            Text(text).font(.subheadline)
        }
    }

    private func start() {
        samples = []
        countdown = 3
        phase = .countdown
        Task { @MainActor in
            for i in stride(from: 3, through: 1, by: -1) {
                countdown = i
                try? await Task.sleep(for: .seconds(1))
            }
            guard phase == .countdown else { return }
            phase = .jumping
            let t0 = Date()
            motion.accelerometerUpdateInterval = 1.0 / 100
            motion.startAccelerometerUpdates(to: .main) { data, _ in
                guard let a = data?.acceleration else { return }
                samples.append((Date().timeIntervalSince(t0), (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()))
                if JumpReadiness.flightTimes(samples).count >= 3 || Date().timeIntervalSince(t0) > 25 { stop() }
            }
        }
    }

    private func stop() {
        guard phase == .jumping else { if phase == .countdown { phase = .ready }; return }
        motion.stopAccelerometerUpdates()
        heights = JumpReadiness.flightTimes(samples).map(JumpReadiness.inches(flight:)).filter { $0 > 2 && $0 < 40 }
        if let best = heights.max() { store.saveJump(inches: best) }
        phase = .done
    }
}
