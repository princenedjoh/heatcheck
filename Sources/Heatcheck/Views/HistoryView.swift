import SwiftUI
import Charts

struct HistoryView: View {
    @Environment(Monitor.self) private var m
    @State private var range: Range = .day
    @State private var hover: Date?

    enum Range: String, CaseIterable, Identifiable {
        case hour = "1 hour", six = "6 hours", day = "24 hours", week = "7 days", month = "30 days"
        var id: String { rawValue }
        var seconds: Double {
            switch self { case .hour: 3600; case .six: 21600; case .day: 86400; case .week: 604800; case .month: 2_592_000 }
        }
    }

    var body: some View {
        let data = visible
        Page("History", subtitle: "Recorded every 30 s while Heatcheck is running.") {
            HStack {
                Picker("Range", selection: $range) {
                    ForEach(Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                Text("\(data.count.formatted()) points").font(.callout).foregroundStyle(.secondary)
                Button { Open.reveal(History.file.path) } label: { Label("Show file", systemImage: "doc.text") }
            }

            if data.count < 2 {
                Card {
                    ContentUnavailableView("Not enough readings yet", systemImage: "chart.xyaxis.line",
                                           description: Text("Leave Heatcheck running (it lives in the menu bar too) and this fills in."))
                }
            } else {
                if data.contains(where: { $0.fanLeft != nil }) {
                chart("Fan speed", unit: "RPM", data: data, series: [
                    .init(name: "Left fan", key: \.fanLeft, color: .blue),
                    .init(name: "Right fan", key: \.fanRight, color: .red, clamp: 6500)],
                    rule: data.last?.fanRightTarget.flatMap { $0 > 0 ? ($0, "Right fan target") : nil })
                }
                if data.contains(where: { $0.speedLimit != nil }) {
                    chart("CPU speed allowed", unit: "%", data: data, series: [.init(name: "Speed allowed", key: \.speedLimit, color: .orange)],
                          domain: 0...100)
                }
                chart("Processor temperature", unit: "°C", data: data, series: [.init(name: "Processor", key: \.cpu, color: .pink)])
                chart("Power from the charger", unit: "W", data: data, series: [.init(name: "Charger", key: \.chargerW, color: .green)],
                      domain: 0...100, rule: MacModel.current.shippedChargerWatts.map { (Double($0), "\($0) W: what this Mac shipped with") })
                chart("Battery charge", unit: "%", data: data, series: [.init(name: "Battery", key: \.batteryPct, color: .teal)],
                      domain: 0...100)
            }
        }
    }

    private var visible: [Sample] {
        let cutoff = Date().addingTimeInterval(-range.seconds)
        let points = 600.0
        return m.history.filter { $0.t >= cutoff }.downsampled(to: Int(points))
            .segmented(gap: Swift.max(300, range.seconds / points * 3))
    }

    struct Series: Identifiable {
        var id: String { name }
        let name: String
        let key: KeyPath<Sample, Double?>
        let color: Color
        var clamp: Double? = nil
    }

    private func chart(_ title: String, unit: String, data: [Sample], series: [Series],
                       domain: ClosedRange<Double>? = nil, rule: (Double, String)? = nil) -> some View {
        let hovered = hover.flatMap { h in data.min { abs($0.t.timeIntervalSince(h)) < abs($1.t.timeIntervalSince(h)) } }
        return Card(title, symbol: nil) {
            if let s = hovered {
                HStack(spacing: 12) {
                    ForEach(series) { se in
                        if let v = s[keyPath: se.key] {
                            HStack(spacing: 4) {
                                Circle().fill(se.color).frame(width: 7, height: 7)
                                Text("\(v.rpmOrDecimal(unit)) \(unit)").monospacedDigit()
                            }
                        }
                    }
                    Text(s.t.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                }
                .font(.callout)
            } else if series.count > 1 {
                HStack(spacing: 12) {
                    ForEach(series) { se in
                        HStack(spacing: 4) {
                            Circle().fill(se.color).frame(width: 7, height: 7)
                            Text(se.name)
                        }
                    }
                    Text(unit).foregroundStyle(.secondary)
                }
                .font(.callout)
            } else {
                Text(unit).font(.callout).foregroundStyle(.secondary)
            }
        } content: {
            Chart {
                ForEach(series) { se in
                    ForEach(data) { s in
                        if let v = s[keyPath: se.key] {
                            LineMark(x: .value("Time", s.t), y: .value(unit, min(v, se.clamp ?? v)), series: .value("Series", "\(se.name)-\(s.segment)"))
                                .foregroundStyle(se.color)
                                .lineStyle(StrokeStyle(lineWidth: 1.6))
                        }
                    }
                }
                if let rule {
                    RuleMark(y: .value("Reference", rule.0))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(.secondary)
                        .annotation(position: .top, alignment: .leading) {
                            Text(rule.1).font(.caption).foregroundStyle(.secondary)
                        }
                }
                if let s = hovered {
                    RuleMark(x: .value("Selected", s.t)).foregroundStyle(.secondary.opacity(0.5))
                }
            }
            .chartXSelection(value: $hover)
            .modifier(YDomain(domain: domain))
            .chartLegend(.hidden)
            .frame(height: 170)
        }
    }
}

private extension Double {
    func rpmOrDecimal(_ unit: String) -> String { unit == "RPM" ? rpm : unit == "%" ? whole : oneDecimal }
}
