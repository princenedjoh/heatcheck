import SwiftUI

struct OverviewView: View {
    @Environment(Monitor.self) private var m

    var body: some View {
        let model = MacModel.current
        let os = ProcessInfo.processInfo.operatingSystemVersion
        Page(model.name, subtitle: "\(model.chip) · \(model.cores) cores · \(m.memory.totalGB.whole) GB · macOS \(os.majorVersion).\(os.minorVersion)",
             navTitle: "Overview") {
            if !m.sensorsAvailable {
                Label("Heatcheck couldn't read this Mac's fan and temperature sensors. Power, battery, sleep and activity still work. If this is an Apple Silicon Mac, please open an issue on GitHub with your model.",
                      systemImage: "exclamationmark.triangle")
                    .padding(14)
                    .background(.orange.opacity(0.1), in: .rect(cornerRadius: 12))
            }
            headline
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 14)], spacing: 14) {
                tile(.cooling, "Fans", level: m.faultyFans.isEmpty ? .good : .critical) {
                    if m.fans.isEmpty { Metric(value: "None", caption: "This Mac is cooled without fans") }
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(m.fans) { f in
                            HStack {
                                Text(f.name).foregroundStyle(.secondary)
                                Spacer()
                                Text(f.isFaulty ? "Not spinning" : "\(f.rpm.rpm) RPM")
                                    .monospacedDigit()
                                    .foregroundStyle(f.isFaulty ? .red : .primary)
                            }
                        }
                    }
                    .font(.title3)
                }
                if let s = m.speedLimit {
                    tile(.cooling, "CPU speed allowed", level: speedLevel) {
                        Metric(value: "\(s)", unit: "%",
                               caption: m.isThrottled ? "Slowed down to stay cool" : "Full speed available", level: speedLevel)
                    }
                } else {
                    tile(.cooling, "Heat level", level: speedLevel) {
                        Metric(value: m.heatLevel, caption: m.isThrottled ? "macOS is slowing the Mac down" : "As reported by macOS", level: speedLevel)
                    }
                }
                tile(.cooling, "Processor temperature", level: m.hottestCPU.map(temperatureLevel) ?? .neutral) {
                    Metric(value: m.hottestCPU?.whole ?? "—", unit: "°C",
                           caption: "Hottest core", level: m.hottestCPU.map(temperatureLevel) ?? .neutral)
                }
                tile(.power, "Charger", level: chargerLevel) {
                    if let c = m.charger {
                        Metric(value: "\(c.negotiatedWatts)", unit: "W",
                               caption: c.ratedWatts.map { "of the charger's \($0) W" } ?? c.name, level: chargerLevel)
                    } else if m.battery == nil {
                        Metric(value: "Mains", caption: "Desktop Mac")
                    } else {
                        Metric(value: "—", caption: "Not plugged in")
                    }
                }
                tile(.power, "Battery", level: batteryLevel) {
                    if let b = m.battery {
                        Metric(value: b.percent.whole, unit: "%",
                               caption: String(format: "Health %.0f%% · %d cycles", b.health, b.cycles), level: .neutral)
                    } else {
                        Metric(value: "None", caption: "Desktop Mac")
                    }
                }
                tile(.storage, "Memory", level: m.memory.swapUsedGB > 3 ? .warning : .good) {
                    Metric(value: "\(m.memory.freePercent)", unit: "% free",
                           caption: String(format: "%.1f GB swapped to disk", m.memory.swapUsedGB))
                }
                tile(.storage, "Disk", level: (m.disk?.free ?? 99) < 30 ? .warning : .good) {
                    Metric(value: m.disk.map { $0.free.whole } ?? "—", unit: "GB free",
                           caption: m.disk.map { "of \($0.total.whole) GB" } ?? "")
                }
                tile(.sleep, "Forced sleeps, 30 days", level: forcedSleeps > 0 ? .warning : .good) {
                    Metric(value: m.eventsLoaded ? "\(forcedSleeps)" : "…",
                           caption: m.eventsLoaded ? "Thermal and low-power sleeps" : "Reading the power log")
                }
            }

            if !m.openItems.isEmpty {
                Card("Needs attention", symbol: "checklist") {
                    Button("See Fix List") { m.section = .fixes }.buttonStyle(.link)
                } content: {
                    VStack(spacing: 0) {
                        ForEach(Array(m.openItems.prefix(5).enumerated()), id: \.element.id) { i, item in
                            if i > 0 { Divider() }
                            HStack(spacing: 12) {
                                Image(systemName: item.state.symbol)
                                    .foregroundStyle(item.state == .needsRepair ? .orange : .secondary)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                    Text(item.detail).font(.callout).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(item.cost).font(.callout).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
        }
    }

    // MARK: Headline

    private var headline: some View {
        let (title, detail, level) = verdict
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: level.symbol)
                .font(.system(size: 26))
                .foregroundStyle(level.color)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title2.weight(.semibold))
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(level.color.opacity(0.08), in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(level.color.opacity(0.25), lineWidth: 0.5))
    }

    private var verdict: (String, String, Level) {
        var parts: [String] = []
        if let f = m.faultyFans.first { parts.append("The \(f.name.lowercased()) isn't spinning.") }
        if m.isThrottled {
            if let s = m.speedLimit { parts.append("macOS has slowed the processor to \(s)% to keep it cool.") }
            else { parts.append("macOS reports the heat level as \(m.heatLevel.lowercased()) and is slowing the Mac down.") }
        }
        if let c = m.charger, c.isLimited {
            parts.append("The charger is delivering \(c.negotiatedWatts) W" + (c.ratedWatts.map { " of its \($0) W" } ?? "") + ".")
        }
        if m.isThrottled { return ("Running hot and slowed down", parts.joined(separator: " "), .critical) }
        if !m.faultyFans.isEmpty {
            return ("Fine for now, but one fan is broken",
                    (parts + ["It's running at full speed because it isn't working hard. Heavy work will slow it down."]).joined(separator: " "),
                    .warning)
        }
        if !parts.isEmpty { return ("Mostly fine", parts.joined(separator: " "), .warning) }
        return ("Running normally", "Cooling, temperature and power all look fine.", .good)
    }

    private var speedLevel: Level {
        guard let s = m.speedLimit else {
            switch m.thermalState { case .critical: return .critical; case .serious, .fair: return .warning; default: return .good }
        }
        return s < 50 ? .critical : s < 80 ? .warning : .good
    }
    private var chargerLevel: Level {
        guard let c = m.charger else { return .neutral }
        return c.isLimited ? .warning : .good
    }
    private var batteryLevel: Level {
        guard let b = m.battery else { return .neutral }
        return b.cycles > b.designCycles || b.health < 80 ? .warning : .good
    }
    private var forcedSleeps: Int { m.events(within: 30).count }

    private func tile<C: View>(_ target: Section, _ title: String, level: Level, @ViewBuilder _ content: () -> C) -> some View {
        Button { m.section = target } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Circle().fill(level.color).frame(width: 7, height: 7)
                    Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                content()
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(.quinary.opacity(0.55), in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
