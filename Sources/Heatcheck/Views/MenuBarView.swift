import SwiftUI

/// Compact panel that drops down from the menu bar.
struct MenuBarView: View {
    @Environment(Monitor.self) private var m
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Heatcheck").font(.headline)
                Spacer()
                StatusPill(text: m.isThrottled ? "Throttled" : "Full speed", level: m.isThrottled ? .warning : .good)
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                ForEach(m.fans) { f in
                    row("fan", f.name, f.isFaulty ? "Not spinning" : "\(f.rpm.rpm) RPM", f.isFaulty ? .red : .primary)
                }
                if let s = m.speedLimit {
                    row("speedometer", "CPU speed allowed", "\(s)%", m.isThrottled ? .orange : .primary)
                } else {
                    row("speedometer", "Heat level", m.heatLevel, m.isThrottled ? .orange : .primary)
                }
                row("thermometer.medium", "Hottest core", m.hottestCPU.map { "\($0.whole) °C" } ?? "—",
                    m.hottestCPU.map { temperatureLevel($0).color } ?? .primary)
                if m.battery != nil { row("powerplug", "Charger", m.charger.map { "\($0.negotiatedWatts) W" } ?? "Unplugged",
                    m.charger?.isLimited == true ? .orange : .primary) }
                if let b = m.battery { row("battery.75percent", "Battery", "\(b.percent.whole)%", .primary) }
                row("memorychip", "Swap", "\(m.memory.swapUsedGB.oneDecimal) GB", m.memory.swapUsedGB > 3 ? .orange : .primary)
            }
            if let top = m.apps.first {
                Divider()
                HStack(spacing: 8) {
                    AppIcon(path: top.bundlePath, name: top.name)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Busiest right now").font(.caption).foregroundStyle(.secondary)
                        Text(top.name)
                    }
                    Spacer()
                    Text("\(top.cpu.whole)%").monospacedDigit().foregroundStyle(.secondary)
                }
            }
            Divider()
            HStack {
                Button("Open Heatcheck") {
                    openWindow(id: "main")
                    NSApp.activate()
                }
                .keyboardShortcut("o")
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
        }
        .padding(16)
        .frame(width: 300)
        .task { await m.refreshProcesses() }
    }

    private func row(_ symbol: String, _ label: String, _ value: String, _ color: Color) -> some View {
        GridRow {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
            Text(label)
            Text(value).monospacedDigit().foregroundStyle(color).gridColumnAlignment(.trailing)
        }
    }
}

/// The menu bar label: the CPU speed allowed (Intel) or the hottest processor temperature (Apple Silicon).
struct MenuBarLabel: View {
    let monitor: Monitor
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: monitor.isThrottled ? "thermometer.high" : "thermometer.medium")
            if let s = monitor.speedLimit {
                Text("\(s)%").monospacedDigit()
            } else if let t = monitor.hottestCPU {
                Text("\(t.whole)°").monospacedDigit()
            }
        }
    }
}
