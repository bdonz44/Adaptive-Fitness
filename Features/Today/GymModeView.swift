import SwiftUI
import Hybrid12Engine

/// Gym mode: the current set huge and high-contrast, readable from across the garage.
/// Black background, one bright accent, a giant DONE button; during rest the countdown fills the screen.
/// The screen stays awake while it's open.
struct GymModeView: View {
    @Environment(AppStore.self) private var store
    @Environment(RestTimer.self) private var timer
    @Environment(HoldTimer.self) private var hold
    @Environment(\.dismiss) private var dismiss
    @State private var reps: Int?
    @State private var weight: Double?
    @State private var shownKey = ""

    private let ink = Color.white
    private let dim = Color(white: 0.6)
    private var accent: Color { Theme.look.scheme == .dark ? Theme.accent : Color(hex: 0xC6FF3D) }

    var body: some View {
        let session = store.session
        VStack(spacing: 0) {
            topBar
            if hold.isActive {
                HoldTimerView()
            } else if timer.isActive {
                restScreen(session)
            } else if let open = store.nextOpenSet, let item = session.item(open.key), !item.isCardio {
                setScreen(item, open: open, session: session)
            } else if let open = store.nextOpenSet, let item = session.item(open.key) {
                CardioNow(item: item, big: true).padding(20)
                Spacer()
            } else {
                Spacer()
                Text("ALL DONE").font(.system(size: 64, weight: .black)).foregroundStyle(accent)
                Text("Back to the list and tap Finish.").font(.title3).foregroundStyle(dim)
                Spacer()
            }
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Label("List", systemImage: "list.bullet").font(.headline).foregroundStyle(ink)
                    .padding(.horizontal, 16).frame(height: 48)
                    .background(Color(white: 0.15), in: Capsule())
            }
            Spacer()
            WorkoutClock(compact: true).fixedSize()
        }
        .padding(.horizontal, 20).padding(.top, 8)
    }

    private func setScreen(_ item: SessionItem, open: SessionInsights.OpenSet, session: Session) -> some View {
        let key = "\(open.key)#\(open.set)"
        let w = weight ?? store.weight(for: item, set: open.set, in: session)
        let set = store.entry(item.key).sets[safe: open.set]
        let r = reps ?? set?.reps ?? set?.plannedReps ?? item.high
        return GeometryReader { g in
            // Sideways on the big screen: the numbers on the left, a tall DONE on the right.
            if g.size.width > g.size.height * 1.15 {
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        heading(item, open: open)
                        Spacer(minLength: 0)
                        numbers(item, w: w, r: r)
                        Spacer(minLength: 0)
                    }
                    VStack(spacing: 10) {
                        doneButton(item, open: open, session: session, w: w, r: r, height: max(150, g.size.height - 90))
                        nextText(item, open: open, session: session)
                    }
                    .frame(width: g.size.width * 0.36)
                }
                .padding(20)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    heading(item, open: open)
                    Spacer(minLength: 0)
                    numbers(item, w: w, r: r)
                    Spacer(minLength: 0)
                    doneButton(item, open: open, session: session, w: w, r: r, height: 150)
                    nextText(item, open: open, session: session)
                }
                .padding(20)
            }
        }
        .onAppear { shownKey = key }
        .onChange(of: key) { _, k in if k != shownKey { reps = nil; weight = nil; shownKey = k } }
    }

    private func heading(_ item: SessionItem, open: SessionInsights.OpenSet) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.name.uppercased()).font(.system(size: 34, weight: .black)).foregroundStyle(ink)
                .lineLimit(2).minimumScaleFactor(0.5)
            Text("SET \(open.set + 1) OF \(store.activeSets(item))").font(.system(size: 24, weight: .heavy)).foregroundStyle(accent)
        }
    }

    @ViewBuilder
    private func numbers(_ item: SessionItem, w: Double?, r: Int) -> some View {
        if item.equipment != .bw, let w {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(lb(w)).font(.system(size: 160, weight: .black).width(.compressed)).monospacedDigit()
                Text("LB").font(.system(size: 30, weight: .heavy)).foregroundStyle(dim)
            }
            .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.4)
            .frame(maxWidth: .infinity)
            HStack(spacing: 12) {
                big("−5") { weight = max(0, w - 5) }
                big("+5") { weight = w + 5 }
            }
        }
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("× \(r)").font(.system(size: item.equipment == .bw ? 160 : 96, weight: .black).width(.compressed)).monospacedDigit()
            Text(unitWord(item.unit).uppercased()).font(.system(size: 24, weight: .heavy)).foregroundStyle(dim)
        }
        .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.4)
        .frame(maxWidth: .infinity)
        HStack(spacing: 12) {
            big("−1") { reps = max(0, r - 1) }
            big("+1") { reps = r + 1 }
        }
    }

    private func doneButton(_ item: SessionItem, open: SessionInsights.OpenSet, session: Session, w: Double?, r: Int, height: CGFloat) -> some View {
        Button {
            if item.unit == .sec {
                HoldStart.start(item, set: open.set, store: store, hold: hold, seconds: r)
                return
            }
            SetTick.toggle(item, set: open.set, in: session, store: store, timer: timer,
                           reps: r, weight: item.equipment == .bw ? nil : w, effort: nil)
            reps = nil; weight = nil
        } label: {
            Text(item.unit == .sec ? "START" : "DONE")
                .font(.system(size: 54, weight: .black))
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(accent, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func nextText(_ item: SessionItem, open: SessionInsights.OpenSet, session: Session) -> some View {
        if let next = nextLine(after: item, set: open.set, session: session) {
            Text(next).font(.headline).foregroundStyle(dim).frame(maxWidth: .infinity)
        }
    }

    private func restScreen(_ session: Session) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            restBody(left: timer.remaining(at: ctx.date))
        }
    }

    private func restBody(left: TimeInterval) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Text("REST").font(.system(size: 30, weight: .heavy)).foregroundStyle(dim)
            Text(RestTimer.clock(left))
                .font(.system(size: 190, weight: .black).width(.compressed)).monospacedDigit()
                .foregroundStyle(left <= 10 ? accent : ink)
                .lineLimit(1).minimumScaleFactor(0.4)
            let next = timer.contextProvider().next
            if !timer.label.isEmpty {
                Text(timer.label).font(.headline).foregroundStyle(dim).multilineTextAlignment(.center)
            }
            if !next.isEmpty {
                Text("Next: " + next).font(.title2.weight(.bold)).foregroundStyle(ink)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            HStack(spacing: 12) {
                big("+30") { timer.addThirty() }
                Button { timer.done() } label: {
                    Text("GO").font(.system(size: 40, weight: .black)).foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity, minHeight: 96)
                        .background(accent, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
    }

    private func nextLine(after item: SessionItem, set: Int, session: Session) -> String? {
        if set + 1 < store.activeSets(item) { return "Then set \(set + 2)" }
        let lifts = session.items.filter(\.isLift)
        guard let i = lifts.firstIndex(where: { $0.key == item.key }), i + 1 < lifts.count else { return nil }
        return "Up next: \(lifts[i + 1].name)"
    }

    private func big(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 30, weight: .heavy)).foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: 72)
                .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
