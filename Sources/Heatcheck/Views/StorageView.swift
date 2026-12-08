import SwiftUI

struct StorageView: View {
    @Environment(Monitor.self) private var m

    var body: some View {
        Page("Storage & Memory", subtitle: "A nearly full disk and heavy swapping both add heat and slow the Mac down.") {
            HStack(alignment: .top, spacing: 14) {
                Card("Disk", symbol: "internaldrive") {
                    Button("Storage Settings") { Open.settings(Open.storage) }
                } content: {
                    if let d = m.disk {
                        let used = d.total - d.free
                        VStack(alignment: .leading, spacing: 12) {
                            Metric(value: d.free.whole, unit: "GB free", caption: "of \(d.total.whole) GB",
                                   level: d.free < 30 ? .warning : .neutral)
                            ScaleBar(value: used, max: d.total, color: d.free < 30 ? .orange : .blue)
                                .frame(height: 12).padding(.top, 4)
                            Text(d.free < 30 ? "Below 30 GB free, macOS has little room for swap and updates." : "Plenty of room.")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
                Card("Memory", symbol: "memorychip") {
                    LearnMore(topic: "swap", label: "What swap is")
                } content: {
                    VStack(alignment: .leading, spacing: 12) {
                        Metric(value: "\(m.memory.freePercent)", unit: "% free", caption: "of \(m.memory.totalGB.whole) GB, as macOS counts it")
                        HStack(spacing: 6) {
                            Text("Swapped to disk:").foregroundStyle(.secondary)
                            Text("\(m.memory.swapUsedGB.oneDecimal) GB").monospacedDigit()
                                .foregroundStyle(m.memory.swapUsedGB > 3 ? .orange : .primary)
                        }
                        Text(m.memory.swapUsedGB > 3 ? "Heavy swapping. Closing Chrome tabs helps most." : "Normal.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }

            Card("Biggest folders", symbol: "folder") {
                Button {
                    Folders.big.forEach { m.measure($0.path) }
                } label: {
                    Label("Measure all", systemImage: "ruler")
                }
                .disabled(!m.measuring.isEmpty)
            } content: {
                VStack(spacing: 0) {
                    ForEach(Array(sortedFolders.enumerated()), id: \.element.path) { i, f in
                        if i > 0 { Divider() }
                        folderRow(f.name, f.path, f.note)
                    }
                }
                Text("Measuring reads every file in a folder, so it runs at low priority and can take a minute.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Card("Spotlight", symbol: "magnifyingglass") {
                Button("Spotlight Settings") { Open.settings(Open.spotlight) }
            } content: {
                VStack(alignment: .leading, spacing: 8) {
                    if let s = m.spotlight {
                        if s.rebuilding {
                            Label("Spotlight is rebuilding its index", systemImage: "arrow.triangle.2.circlepath")
                                .font(.headline).foregroundStyle(.orange)
                            Text("It can only find \(s.appsFound) of your \(s.appsInstalled) apps right now. This often happens after the privacy list changes, and keeps the Mac busy for a few hours. Search works again when it's done.")
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        } else {
                            Label("Index is up to date", systemImage: "checkmark.circle").foregroundStyle(.green)
                        }
                    } else {
                        Text("Checking…").foregroundStyle(.secondary)
                    }
                    LearnMore(topic: "spotlight")
                }
            }
        }
    }

    private var sortedFolders: [(name: String, path: String, note: String)] {
        Folders.big.sorted { (m.folderSizes[$0.path] ?? -1) > (m.folderSizes[$1.path] ?? -1) }
    }

    private func folderRow(_ name: String, _ path: String, _ note: String) -> some View {
        let gb = m.folderSizes[path]
        let exists = FileManager.default.fileExists(atPath: path)
        return HStack(spacing: 12) {
            Image(systemName: "folder.fill").foregroundStyle(.blue.opacity(0.8)).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if m.measuring.contains(path) {
                ProgressView().controlSize(.small)
            } else if !exists {
                Text("Not on this Mac").foregroundStyle(.tertiary)
            } else if let gb {
                Text(gb >= 1 ? "\(gb.oneDecimal) GB" : "\((gb * 1024).whole) MB")
                    .monospacedDigit().font(.body.weight(.medium))
                    .foregroundStyle(gb >= 10 ? .orange : .primary)
            } else {
                Button("Measure") { m.measure(path) }.controlSize(.small)
            }
            if exists {
                Button { Open.reveal(path) } label: { Image(systemName: "arrow.right.circle") }
                    .buttonStyle(.borderless).help("Show in Finder")
            }
        }
        .padding(.vertical, 8)
    }
}
