import SwiftUI
import Charts
import Hybrid12Engine

/// One workout's heart rate (a point every 10 seconds), shaded by zone.
struct HeartTraceChart: View {
    @Environment(HeartRateMonitor.self) private var heart
    let trace: [Int]
    var height: CGFloat = 140

    var body: some View {
        let maxHR = heart.maxHR
        let hard = HeartRate.bpm(percent: 80, max: maxHR)
        Chart {
            ForEach(Array(trace.enumerated()), id: \.offset) { i, bpm in
                LineMark(x: .value("Minute", Double(i) * HeartTrends.traceStep / 60), y: .value("bpm", bpm))
                    .foregroundStyle(Theme.accent)
                    .interpolationMethod(.monotone)
            }
            RuleMark(y: .value("Zone 4", hard))
                .foregroundStyle(Theme.secondary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: .top, alignment: .leading) {
                    Text("80% · \(hard)").font(.caption2).foregroundStyle(Theme.secondary)
                }
        }
        .chartXAxisLabel("minutes")
        .chartYScale(domain: max(40, (trace.min() ?? 60) - 10)...max(hard + 10, (trace.max() ?? 150) + 5))
        .frame(height: height)
    }
}

/// Progress: how your heart responds to training over the weeks.
struct HeartTrendsCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let look = Theme.look
        let trends = store.heartTrends
        let flags = store.heartFlags
        let pace = store.heartPaceLines
        let load = store.heartWeeklyLoad
        Card(title: "Heart trends") {
            if trends.isEmpty && pace.isEmpty && load.allSatisfy({ $0.load == 0 }) {
                Text("Wear your strap with heart-rate broadcast on and tap Start workout. After a few workouts this shows how fast you recover, how your heart handles the same pace, and your weekly load.")
                    .font(.subheadline).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(flags, id: \.self) { f in
                Label(f, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(trends, id: \.title) { t in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(t.title).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(t.latest).font(.subheadline).monospacedDigit()
                    }
                    if let c = t.change {
                        Text(c).font(.caption.weight(.semibold))
                            .foregroundStyle(t.good == true ? look.done : (t.good == false ? .orange : look.secondary))
                    } else {
                        Text("A few more workouts to see the trend.").font(.caption).foregroundStyle(look.secondary)
                    }
                    if t.values.count >= 2 {
                        Chart(Array(t.values.enumerated()), id: \.offset) { _, v in
                            LineMark(x: .value("Date", v.date), y: .value("Value", v.value)).foregroundStyle(Theme.accent)
                            PointMark(x: .value("Date", v.date), y: .value("Value", v.value)).foregroundStyle(Theme.accent).symbolSize(16)
                        }
                        .chartXAxis(.hidden)
                        .frame(height: 60)
                    }
                }
            }
            if !pace.isEmpty {
                Text("Same pace, heart rate").font(.subheadline.weight(.semibold))
                ForEach(pace, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
            }
            if load.contains(where: { $0.load > 0 }) {
                Text("Weekly heart-rate load").font(.subheadline.weight(.semibold))
                Chart(Array(load.enumerated()), id: \.offset) { i, w in
                    BarMark(x: .value("Week", w.start, unit: .weekOfYear), y: .value("Load", w.load))
                        .foregroundStyle(i == load.count - 1 ? Theme.accent : Theme.accent.opacity(0.45))
                }
                .frame(height: 110)
                Text("Minutes in each zone × the zone (1-5). Keep week-to-week jumps under about 1.5×.")
                    .font(.caption).foregroundStyle(look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
