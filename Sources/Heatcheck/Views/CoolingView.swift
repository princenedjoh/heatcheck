import SwiftUI
import Charts

struct CoolingView: View {
    @Environment(Monitor.self) private var m

    var body: some View {
        Page("Cooling", subtitle: "Fans, temperatures and how much macOS is holding the processor back.") {
            HStack(alignment: .top, spacing: 14) {
                if m.fans.isEmpty {
                    Card("Fans", symbol: "fan") {
                        Text("This Mac has no fans. It cools through its case, and slows down when it gets too warm.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                ForEach(m.fans) { FanCard(fan: $0) }
                SpeedCard(limit: m.speedLimit, state: m.thermalState)
            }

            Card("Last 15 minutes", symbol: "waveform.path.ecg") {
                Text("Updates every 5 s").font(.callout).foregroundStyle(.secondary)
            } content: {
                RecentCharts(samples: m.recent)
            }

            Card("Temperatures", symbol: "thermometer.medium") {
                Text("°C").foregroundStyle(.secondary)
            } content: {
                let groups = Dictionary(grouping: m.temperatures, by: \.group)
                let order = ["Processor", "Graphics", "Inside the case", "Surfaces you touch", "Battery"]
                Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 6) {
                    ForEach(order.filter { groups[$0] != nil }, id: \.self) { g in
                        GridRow {
                            Text(g).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                                .gridCellColumns(3).padding(.top, g == order.first ? 0 : 10)
                        }
                        ForEach(groups[g]!) { t in
                            GridRow {
                                Text(t.label)
                                TempBar(celsius: t.celsius).frame(width: 180)
                                Text(t.celsius.whole).monospacedDigit()
                                    .foregroundStyle(temperatureLevel(t.celsius).color)
                                    .gridColumnAlignment(.trailing)
                            }
                        }
                    }
                }
            }

            HStack(spacing: 18) {
                LearnMore(topic: "throttling")
                LearnMore(topic: "speed-limit")
                LearnMore(topic: "kernel-task")
                LearnMore(topic: "cpu-percent")
            }
        }
    }
}

private struct FanCard: View {
    let fan: Fan
    var body: some View {
        Card(fan.name, symbol: "fan") {
            if fan.isFaulty { StatusPill(text: "Fault", level: .critical) }
            else { StatusPill(text: "Working", level: .good) }
        } content: {
            HStack(spacing: 16) {
                ZStack {
                    Ring(fraction: fan.fraction, color: fan.isFaulty ? .red : .blue, lineWidth: 9)
                    VStack(spacing: 0) {
                        Text(min(fan.rpm, 99_999).rpm).font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit()
                        Text("RPM").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 100, height: 100)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Asked for **\(fan.target.rpm)** RPM").monospacedDigit()
                    Text("Range \(fan.min.rpm)–\(fan.max.rpm)").monospacedDigit().foregroundStyle(.secondary)
                    Text(explanation).padding(.top, 4).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var explanation: String {
        if fan.rpm > fan.max * 1.3 { return "Reporting an impossible speed: a sign of a bad connector or motor." }
        if fan.isFaulty { return "macOS is asking it to spin, but it isn't." }
        if fan.rpm >= fan.max * 0.95 { return "Running flat out." }
        return "Spinning normally."
    }
}

private struct SpeedCard: View {
    let limit: Int?
    let state: ProcessInfo.ThermalState

    var body: some View {
        if let limit { speed(limit) } else { heat }
    }

    /// Intel: the CPU speed limit macOS has set.
    private func speed(_ limit: Int) -> some View {
        let v = Double(limit)
        let level: Level = v < 50 ? .critical : v < 80 ? .warning : .good
        return Card("CPU speed", symbol: "speedometer") {
            StatusPill(text: v < 80 ? "Throttled" : "Full speed", level: level)
        } content: {
            HStack(spacing: 18) {
                dial(fraction: v / 100, color: level.color, value: "\(limit)", unit: "%")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Heat level **\(stateName)**")
                    Text("100% is full speed. Lower means macOS is slowing the processor down.").padding(.top, 4)
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Apple Silicon: macOS only reports a heat level.
    private var heat: some View {
        let (fraction, level): (Double, Level) = switch state {
            case .nominal: (0.25, .good)
            case .fair: (0.5, .warning)
            case .serious: (0.75, .warning)
            case .critical: (1, .critical)
            @unknown default: (0, .neutral)
        }
        return Card("Heat level", symbol: "thermometer.medium") {
            StatusPill(text: fraction > 0.5 ? "Slowing down" : "Full speed", level: level)
        } content: {
            HStack(spacing: 18) {
                dial(fraction: fraction, color: level.color, value: stateName, unit: "")
                Text("This Mac doesn't report a speed limit, so this is macOS's own heat level. At Hot or Critical it slows the Mac down.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dial(fraction: Double, color: Color, value: String, unit: String) -> some View {
        ZStack {
            Ring(fraction: fraction, color: color, lineWidth: 9)
            VStack(spacing: 0) {
                Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                    .minimumScaleFactor(0.6).lineLimit(1)
                if !unit.isEmpty { Text(unit).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 14)
        }
        .frame(width: 100, height: 100)
    }

    private var stateName: String {
        switch state { case .nominal: "Normal"; case .fair: "Warm"; case .serious: "Hot"; case .critical: "Critical"; @unknown default: "—" }
    }
}

private struct TempBar: View {
    let celsius: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(temperatureLevel(celsius).color.gradient)
                    .frame(width: g.size.width * min(max((celsius - 20) / 80, 0.03), 1))
                    .animation(.smooth, value: celsius)
            }
        }
        .frame(height: 6)
    }
}

struct RecentCharts: View {
    let samples: [Sample]
    var body: some View {
        if samples.count < 2 {
            Text("Collecting readings…").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 120)
        } else {
            HStack(alignment: .top, spacing: 22) {
                if samples.contains(where: { $0.fanLeft != nil }) {
                    MiniChart(title: "Fans (RPM)", samples: samples, series: [
                        ("Left", \.fanLeft, .blue), ("Right", \.fanRight, .red)], clampTop: 6500)
                }
                if samples.contains(where: { $0.speedLimit != nil }) {
                    MiniChart(title: "CPU speed allowed (%)", samples: samples, series: [("Speed", \.speedLimit, .orange)], yDomain: 0...100)
                }
                MiniChart(title: "Processor (°C)", samples: samples, series: [("CPU", \.cpu, .pink)])
            }
        }
    }
}

struct MiniChart: View {
    let title: String
    let samples: [Sample]
    let series: [(String, KeyPath<Sample, Double?>, Color)]
    var yDomain: ClosedRange<Double>? = nil
    var clampTop: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(title).foregroundStyle(.secondary)
                if series.count > 1 {
                    ForEach(series, id: \.0) { name, _, color in
                        HStack(spacing: 4) { Circle().fill(color).frame(width: 6, height: 6); Text(name) }
                    }
                }
            }
            .font(.subheadline)
            Chart {
                ForEach(series, id: \.0) { name, key, color in
                    ForEach(samples) { s in
                        if let v = s[keyPath: key] {
                            LineMark(x: .value("Time", s.t), y: .value(name, min(v, clampTop ?? v)), series: .value("Series", name))
                                .foregroundStyle(color)
                                .lineStyle(StrokeStyle(lineWidth: 2))
                                .interpolationMethod(.monotone)
                        }
                    }
                }
            }
            .modifier(YDomain(domain: yDomain))
            .chartXScale(domain: (samples.last?.t ?? Date()).addingTimeInterval(-15 * 60)...(samples.last?.t ?? Date()))
            .chartXAxis {
                AxisMarks(values: .stride(by: .minute, count: 5)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .chartLegend(.hidden)
            .frame(height: 130)
        }
        .frame(maxWidth: .infinity)
    }
}

struct YDomain: ViewModifier {
    let domain: ClosedRange<Double>?
    func body(content: Content) -> some View {
        if let domain { content.chartYScale(domain: domain) }
        else { content.chartYScale(domain: .automatic(includesZero: false)) }
    }
}
