import SwiftUI
import ServiceManagement

@main
struct HeatcheckApp: App {
    @State private var monitor = Monitor()

    var body: some Scene {
        Window("Heatcheck", id: "main") {
            ContentView()
                .environment(monitor)
                .frame(minWidth: 940, minHeight: 620)
                .onAppear { monitor.start() }
        }
        .defaultSize(width: 1160, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Go") {
                ForEach(Array(Section.allCases.enumerated()), id: \.element) { i, s in
                    Button(s.title) { monitor.section = s }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                }
            }
        }

        MenuBarExtra {
            MenuBarView()
                .environment(monitor)
                .onAppear { monitor.start() }
        } label: {
            MenuBarLabel(monitor: monitor)
                .onAppear { monitor.start() }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView().environment(monitor)
        }
    }
}

struct ContentView: View {
    @Environment(Monitor.self) private var m

    var body: some View {
        @Bindable var m = m
        NavigationSplitView {
            List(selection: $m.section) {
                SwiftUI.Section {
                    row(.overview)
                }
                SwiftUI.Section("Hardware") {
                    row(.cooling)
                    row(.power)
                }
                SwiftUI.Section("System") {
                    row(.activity)
                    row(.sleep)
                    row(.storage)
                }
                SwiftUI.Section("Help") {
                    row(.fixes, badge: m.openItems.count)
                    row(.guide)
                    row(.history)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            Group {
                switch m.section ?? .overview {
                case .overview: OverviewView()
                case .cooling: CoolingView()
                case .power: PowerView()
                case .activity: ActivityView()
                case .sleep: SleepView()
                case .storage: StorageView()
                case .fixes: FixListView()
                case .guide: GuideView()
                case .history: HistoryView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await m.refreshSlow() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .help("Re-read settings, Spotlight and apps")
                }
            }
        }
    }

    private func row(_ s: Section, badge: Int = 0) -> some View {
        Label(s.title, systemImage: s.symbol)
            .badge(badge)
            .tag(s)
    }
}

struct SettingsView: View {
    @AppStorage("codeFolder") private var codeFolder = ""
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    private var shown: String {
        if !codeFolder.isEmpty { return codeFolder }
        return Folders.code.map { $0 + " (found automatically)" } ?? "None"
    }

    var body: some View {
        Form {
            SwiftUI.Section {
                Toggle("Open Heatcheck at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                            openAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
                Text("Heatcheck records history only while it's running. It stays in the menu bar after you close the window.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            SwiftUI.Section("Code folder") {
                HStack {
                    Text(shown.replacingOccurrences(of: NSHomeDirectory(), with: "~")).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(codeFolder.isEmpty ? .secondary : .primary)
                    if !codeFolder.isEmpty { Button("Clear") { codeFolder = "" } }
                    Spacer()
                    Button("Choose…") {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true; p.canChooseFiles = false
                        if p.runModal() == .OK, let u = p.url { codeFolder = u.path }
                    }
                }
                Text("Optional. If you write code, the Fix List suggests excluding this folder from Spotlight.").font(.caption).foregroundStyle(.secondary)
            }
            SwiftUI.Section("Data") {
                LabeledContent("History file") {
                    Button("Show in Finder") { Open.reveal(History.file.path) }
                }
                Text("Heatcheck only reads from your Mac. It never changes settings, fans or files outside its own folder.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .padding(.vertical, 8)
    }
}
