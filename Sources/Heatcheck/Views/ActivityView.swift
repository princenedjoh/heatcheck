import SwiftUI
import AppKit

struct ActivityView: View {
    @Environment(Monitor.self) private var m
    @State private var sort = [KeyPathComparator(\AppUsage.cpu, order: .reverse)]

    var body: some View {
        let cores = SystemInfo.logicalCPUs
        let max = Double(cores * 100)
        Page("Activity", subtitle: "What's keeping the processor busy, grouped by app. Updates every 5 s.") {
            Card("Processor use", symbol: "cpu") {
                LearnMore(topic: "cpu-percent", label: "Why it can go over 100%")
            } content: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 28) {
                        Metric(value: m.totalCPU.whole, unit: "%", caption: "All apps together, out of \(Int(max).formatted())%")
                        Metric(value: (m.totalCPU / 100).oneDecimal, unit: "cores", caption: "Busy, out of \(cores)")
                        Metric(value: m.load.oneDecimal, caption: "Tasks waiting to run (load)")
                    }
                    ScaleBar(value: m.totalCPU, max: max, color: m.totalCPU > max * 0.5 ? .orange : .blue)
                        .frame(height: 12).padding(.top, 4)
                }
            }

            Card("Apps", symbol: "square.grid.2x2") {
                Text("Top \(min(rows.count, 25)) by processor use").font(.callout).foregroundStyle(.secondary)
            } content: {
                Table(Array(rows.prefix(25)), sortOrder: $sort) {
                    TableColumn("App", value: \.name) { a in
                        HStack(spacing: 8) {
                            AppIcon(path: a.bundlePath, name: a.name)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(a.name)
                                if let note = a.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .width(min: 220, ideal: 340)
                    TableColumn("CPU", value: \.cpu) { a in
                        Text("\(a.cpu.oneDecimal)%").monospacedDigit()
                            .foregroundStyle(a.cpu >= 50 ? .orange : .primary)
                    }
                    .width(80).alignment(.trailing)
                    TableColumn("Memory", value: \.memGB) { a in
                        Text(a.memGB >= 1 ? "\(a.memGB.oneDecimal) GB" : "\((a.memGB * 1024).whole) MB").monospacedDigit()
                    }
                    .width(90).alignment(.trailing)
                    TableColumn("Processes", value: \.processes) { a in
                        Text("\(a.processes)").monospacedDigit().foregroundStyle(.secondary)
                    }
                    .width(80).alignment(.trailing)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .frame(height: 430)
                .scrollContentBackground(.hidden)
            }

            if !m.sessions.isEmpty {
                Card("Claude Code sessions", symbol: "terminal") {
                    LearnMore(topic: "idle-sessions", label: "Idle vs working")
                } content: {
                    VStack(spacing: 0) {
                        ForEach(Array(m.sessions.enumerated()), id: \.element.id) { i, s in
                            if i > 0 { Divider() }
                            HStack(spacing: 12) {
                                Circle().fill(s.isWorking ? Color.orange : Color.green.opacity(0.7)).frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text((s.folder as NSString).lastPathComponent)
                                    Text(s.folder.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(s.isWorking ? "Working" : "Idle").foregroundStyle(s.isWorking ? .orange : .secondary)
                                    .frame(width: 70, alignment: .trailing)
                                Text("\(s.cpu.oneDecimal)%").monospacedDigit().frame(width: 60, alignment: .trailing)
                                Text("\(s.memMB.whole) MB").monospacedDigit().foregroundStyle(.secondary).frame(width: 70, alignment: .trailing)
                                Text(s.running).foregroundStyle(.secondary).frame(width: 80, alignment: .trailing)
                            }
                            .padding(.vertical, 7)
                        }
                    }
                }
            }

            HStack(spacing: 18) {
                LearnMore(topic: "kernel-task")
                LearnMore(topic: "swap")
                Spacer()
                Button("Open Activity Monitor") { Open.app(bundleID: "com.apple.ActivityMonitor") }
            }
        }
        .onAppear { m.activityVisible = true; Task { await m.refreshProcesses() } }
        .onDisappear { m.activityVisible = false }
    }

    private var rows: [AppUsage] { m.apps.filter { $0.cpu >= 0.1 || $0.memGB >= 0.2 }.sorted(using: sort) }
}

struct AppIcon: View {
    let path: String?
    let name: String
    var body: some View {
        Group {
            if let path, let img = IconCache.shared.icon(path) {
                Image(nsImage: img).resizable()
            } else {
                Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(.quaternary, in: .rect(cornerRadius: 5))
            }
        }
        .frame(width: 22, height: 22)
    }
    private var symbol: String {
        switch name {
        case "Spotlight": "magnifyingglass"
        case "kernel_task": "snowflake"
        case "WindowServer": "macwindow"
        case "Claude Code": "terminal"
        case "Node.js": "server.rack"
        default: "gearshape"
        }
    }
}

final class IconCache {
    static let shared = IconCache()
    private var cache: [String: NSImage] = [:]
    func icon(_ path: String) -> NSImage? {
        if let i = cache[path] { return i }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let i = NSWorkspace.shared.icon(forFile: path)
        cache[path] = i
        return i
    }
}
