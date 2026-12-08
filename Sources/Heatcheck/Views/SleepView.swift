import SwiftUI
import Charts

struct SleepView: View {
    @Environment(Monitor.self) private var m
    @State private var days = 30

    var body: some View {
        Page("Sleep & Wake", subtitle: "What can wake this Mac, and every time macOS forced it to sleep.") {
            Card("Wake-up settings", symbol: "alarm") {
                Button("Open Battery Settings") { Open.settings(Open.battery) }
            } content: {
                VStack(spacing: 0) {
                    settingRow("Power Nap", "The Mac wakes itself to check mail, sync and back up.",
                               m.settings.powerNapCharger, m.settings.powerNapBattery)
                    Divider().padding(.vertical, 8)
                    settingRow("Wake for network access", "Other devices on your Wi-Fi can wake the Mac.",
                               m.settings.wakeNetworkCharger, m.settings.wakeNetworkBattery)
                }
            }

            let list = m.events(within: days)
            Card("Forced sleeps", symbol: "moon.zzz") {
                Picker("Range", selection: $days) {
                    Text("7 days").tag(7); Text("30 days").tag(30); Text("All").tag(3650)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            } content: {
                if !m.eventsLoaded {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Reading the power log…").foregroundStyle(.secondary) }
                        .frame(maxWidth: .infinity, minHeight: 80)
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 28) {
                            ForEach(PowerEvent.Kind.allCases, id: \.self) { k in
                                Metric(value: "\(list.filter { $0.kind == k }.count)", caption: k.rawValue,
                                       level: list.contains { $0.kind == k } ? .warning : .neutral)
                            }
                        }
                        if !list.isEmpty {
                            Chart(list) { e in
                                BarMark(x: .value("Day", e.date, unit: .day), y: .value("Count", 1))
                                    .foregroundStyle(by: .value("Kind", e.kind.rawValue))
                            }
                            .chartForegroundStyleScale([
                                PowerEvent.Kind.thermal.rawValue: Color.red,
                                PowerEvent.Kind.lowPowerCharger.rawValue: Color.orange,
                                PowerEvent.Kind.lowPowerBattery.rawValue: Color.yellow,
                            ])
                            .frame(height: 150)
                        } else {
                            Label("No forced sleeps in this period.", systemImage: "checkmark.circle")
                                .foregroundStyle(.green)
                        }
                    }
                }
            }

            if m.eventsLoaded && !list.isEmpty {
                Card("Every event", symbol: "list.bullet") {
                    Button("Reload") { Task { m.eventsLoaded = false; await m.refreshEvents() } }
                } content: {
                    VStack(spacing: 0) {
                        ForEach(Array(list.reversed().enumerated()), id: \.element.id) { i, e in
                            if i > 0 { Divider() }
                            HStack(spacing: 12) {
                                Image(systemName: e.kind.symbol)
                                    .foregroundStyle(e.kind == .thermal ? .red : .orange)
                                    .frame(width: 20)
                                Text(e.kind.rawValue)
                                Spacer()
                                if let c = e.charge { Text("at \(c)%").foregroundStyle(.secondary).monospacedDigit() }
                                Text(e.date.formatted(date: .abbreviated, time: .shortened))
                                    .foregroundStyle(.secondary).monospacedDigit()
                                    .frame(width: 170, alignment: .trailing)
                            }
                            .padding(.vertical, 7)
                        }
                    }
                }
            }

            HStack(spacing: 18) {
                LearnMore(topic: "power-nap")
                LearnMore(topic: "thermal-sleep")
                LearnMore(topic: "battery")
            }
        }
    }

    private func settingRow(_ title: String, _ detail: String, _ charger: Bool?, _ battery: Bool?) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            onOff("On charger", charger)
            onOff("On battery", battery)
        }
    }

    private func onOff(_ label: String, _ on: Bool?) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(on.map { $0 ? "On" : "Off" } ?? "—")
                .font(.callout.weight(.semibold))
                .foregroundStyle(on == true ? .orange : on == false ? .green : .secondary)
        }
        .frame(width: 84, alignment: .trailing)
    }
}
