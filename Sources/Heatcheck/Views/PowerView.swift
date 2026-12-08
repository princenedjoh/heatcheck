import SwiftUI

struct PowerView: View {
    @Environment(Monitor.self) private var m

    var body: some View {
        Page("Battery & Charger", subtitle: "How much power comes in, where it goes, and how worn the battery is.") {
            if m.battery == nil {
                Card {
                    ContentUnavailableView("No battery", systemImage: "desktopcomputer",
                                           description: Text("This is a desktop Mac, so there's no battery or charger to check."))
                }
            } else {
                chargerCard
                flowCard
                batteryCard
            }
            HStack(spacing: 18) {
                LearnMore(topic: "watts")
                LearnMore(topic: "cable")
                LearnMore(topic: "ports")
                LearnMore(topic: "battery")
            }
        }
    }

    // MARK: Charger

    @ViewBuilder private var chargerCard: some View {
        Card("Charger", symbol: "powerplug") {
            if let c = m.charger {
                StatusPill(text: c.isLimited ? "Limited to \(c.negotiatedWatts) W" : "Full power",
                           level: c.isLimited ? .warning : .good)
            }
        } content: {
            if let c = m.charger {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .firstTextBaseline, spacing: 28) {
                        Metric(value: "\(c.negotiatedWatts)", unit: "W", caption: "Agreed with the Mac")
                        if let r = c.ratedWatts { Metric(value: "\(r)", unit: "W", caption: "Charger can give") }
                        if let s = MacModel.current.shippedChargerWatts {
                            Metric(value: "\(s)", unit: "W", caption: "Shipped with this Mac")
                        }
                    }
                    let marks = Set([c.ratedWatts, MacModel.current.shippedChargerWatts].compactMap { $0 })
                    ScaleBar(value: Double(c.negotiatedWatts), max: Double((marks.max() ?? c.negotiatedWatts) + 10),
                             color: c.isLimited ? .orange : .green,
                             markers: marks.sorted().map { .init(value: Double($0), label: "\($0) W") })
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                        GridRow { Text("Charger").foregroundStyle(.secondary); Text(c.name) }
                        GridRow {
                            Text("Agreed").foregroundStyle(.secondary)
                            Text("\(c.volts.whole) V × \(c.amps.oneDecimal) A = \(c.negotiatedWatts) W").monospacedDigit()
                        }
                    }
                    if c.looksCableLimited {
                        Label("3 A is the limit for USB-C cables without a 5 A chip. A cable labelled 5 A, 100 W or 240 W should unlock \(c.ratedWatts.map { "the full \($0) W" } ?? "more power").",
                              systemImage: "lightbulb")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("Running on battery. Plug in the charger to see what it delivers.").foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Flow

    private var flowCard: some View {
        Card("Where the power is going right now", symbol: "arrow.triangle.branch") {
            Text("Live").font(.callout).foregroundStyle(.secondary)
        } content: {
            HStack(spacing: 0) {
                flowNode("powerplug.fill", "Charger", m.chargerInputW, .green)
                flowArrow
                flowNode("laptopcomputer", "Mac is using", m.systemW, .blue)
                flowArrow
                flowNode(batterySymbol, batteryFlowLabel, m.battery.map { abs($0.watts) }, batteryFlowColor)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func flowNode(_ symbol: String, _ label: String, _ watts: Double?, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(color).frame(height: 32)
            Text(watts.map { "\($0.oneDecimal) W" } ?? "—").font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
            Text(label).font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var flowArrow: some View {
        Image(systemName: "arrow.right").foregroundStyle(.tertiary).font(.title3)
    }

    private var batterySymbol: String {
        guard let b = m.battery else { return "battery.0percent" }
        return b.milliamps > 0 ? "battery.100percent.bolt" : "battery.50percent"
    }
    private var batteryFlowLabel: String {
        guard let b = m.battery else { return "Battery" }
        if b.milliamps > 20 { return "Into the battery" }
        if b.milliamps < -20 { return b.onCharger ? "From the battery, while plugged in" : "From the battery" }
        return "Battery idle"
    }
    private var batteryFlowColor: Color {
        guard let b = m.battery else { return .secondary }
        return b.milliamps < -20 && b.onCharger ? .orange : b.milliamps > 20 ? .green : .secondary
    }

    // MARK: Battery

    @ViewBuilder private var batteryCard: some View {
        if let b = m.battery {
            let worn = b.cycles > b.designCycles || b.health < 80
            Card("Battery", symbol: "battery.75percent") {
                StatusPill(text: worn ? "Worn out" : "Healthy", level: worn ? .warning : .good)
            } content: {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .firstTextBaseline, spacing: 28) {
                        Metric(value: b.percent.whole, unit: "%", caption: stateText(b))
                        Metric(value: b.health.whole, unit: "%", caption: "Health (of its original capacity)", level: b.health < 80 ? .warning : .neutral)
                        Metric(value: b.cycles.formatted(), caption: "Charge cycles (rated \(b.designCycles.formatted()))",
                               level: b.cycles > b.designCycles ? .warning : .neutral)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Capacity").font(.subheadline).foregroundStyle(.secondary)
                        ScaleBar(value: Double(b.fullChargeMAh), max: Double(b.designMAh), color: b.health < 80 ? .orange : .green,
                                 markers: [.init(value: Double(b.designMAh) * 0.8, label: "80%: Apple's service threshold")])
                    }
                    Divider()
                    Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                        GridRow { Text("Holds").foregroundStyle(.secondary); Text("\(b.fullChargeMAh.formatted()) of \(b.designMAh.formatted()) mAh").monospacedDigit() }
                        GridRow { Text("Temperature").foregroundStyle(.secondary); Text("\(b.celsius.oneDecimal) °C").monospacedDigit() }
                        GridRow { Text("Voltage").foregroundStyle(.secondary); Text("\(String(format: "%.2f", b.volts)) V").monospacedDigit() }
                        GridRow { Text("Current").foregroundStyle(.secondary); Text("\(b.milliamps.formatted()) mA").monospacedDigit() }
                    }
                    if worn {
                        Label("A worn battery's voltage dips when you start something heavy. macOS then forces a \"Low Power Sleep\", which looks like the Mac switching off.",
                              systemImage: "exclamationmark.triangle")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func stateText(_ b: Battery) -> String {
        if b.fullyCharged { return "Charged" }
        if b.isCharging { return "Charging" }
        return b.onCharger ? "Plugged in, not charging" : "On battery"
    }
}
