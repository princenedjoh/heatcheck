import Foundation
import SwiftUI
import Observation
import CSensors

enum Section: String, CaseIterable, Identifiable, Hashable {
    case overview, cooling, power, activity, sleep, storage, fixes, guide, history
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .cooling: "Cooling"
        case .power: "Battery & Charger"
        case .activity: "Activity"
        case .sleep: "Sleep & Wake"
        case .storage: "Storage & Memory"
        case .fixes: "Fix List"
        case .guide: "Guide"
        case .history: "History"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.50percent"
        case .cooling: "fan"
        case .power: "battery.75percent"
        case .activity: "cpu"
        case .sleep: "moon.zzz"
        case .storage: "internaldrive"
        case .fixes: "checklist"
        case .guide: "book"
        case .history: "chart.xyaxis.line"
        }
    }
}

struct SpotlightStatus: Equatable {
    var appsFound: Int
    var appsInstalled: Int
    var rebuilding: Bool { appsInstalled > 5 && Double(appsFound) < Double(appsInstalled) * 0.5 }
}

@MainActor @Observable
final class Monitor {
    // Navigation
    var section: Section? = .overview
    var guideTopic: GuideTopic.ID?

    // Live readings (every 5 s)
    var fans: [Fan] = []
    var temperatures: [Temperature] = []
    var speedLimit: Int?
    var thermalState: ProcessInfo.ThermalState = .nominal
    var chargerInputW: Double?
    var systemW: Double?
    var battery: Battery?
    var charger: Charger?
    var memory = MemoryInfo(totalGB: 16, freePercent: 0, swapUsedGB: 0, swapTotalGB: 0)
    var disk: (total: Double, free: Double)?
    var load: Double = 0
    var updated = Date()
    var recent: [Sample] = []           // last 15 minutes at 5-s resolution

    // Slower readings
    var apps: [AppUsage] = []
    var sessions: [AgentSession] = []
    var settings = PowerSettings()
    var events: [PowerEvent] = []
    var eventsLoaded = false
    var spotlight: SpotlightStatus?
    var history: [Sample] = []
    var folderSizes: [String: Double] = [:]     // path → GB
    var measuring: Set<String> = []

    // Things the user confirms by hand (macOS doesn't let apps read them)
    var confirmed: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "confirmed") ?? []) {
        didSet { UserDefaults.standard.set(Array(confirmed), forKey: "confirmed") }
    }

    var activityVisible = false
    private var started = false
    private var tick = 0

    init() {
        // `open Heatcheck.app --args -startSection cooling` opens on a given page (used for screenshots)
        if let s = UserDefaults.standard.string(forKey: "startSection").flatMap(Section.init) { section = s }
        if let saved = UserDefaults.standard.dictionary(forKey: "folderSizes") as? [String: Double] { folderSizes = saved }
    }

    func start() {
        guard !started else { return }
        started = true
        _ = vt_smc_open()
        sampleFast()
        Task { await refreshSlow() }
        Task { await loadHistory() }
        Task { await refreshEvents() }
        Task {
            while true {
                try? await Task.sleep(for: .seconds(5))
                tick += 1
                sampleFast()
                if activityVisible || tick % 6 == 0 { await refreshProcesses() }
                if tick % 6 == 0 { record() }
                if tick % 60 == 0 { await refreshSlow() }
            }
        }
    }

    // MARK: Sampling

    private func sampleFast() {
        let count = Int(SMC.read("FNum") ?? 0)
        // Two-fan MacBook Pros: fan 0 is the left one, fan 1 the right one.
        let names = count == 2 ? ["Left fan", "Right fan"] : count == 1 ? ["Fan"] : []
        fans = (0..<count).compactMap { i in
            guard let rpm = SMC.read("F\(i)Ac") else { return nil }
            return Fan(id: i, name: i < names.count ? names[i] : "Fan \(i + 1)", rpm: rpm,
                       target: SMC.read("F\(i)Tg") ?? 0, min: SMC.read("F\(i)Mn") ?? 0, max: SMC.read("F\(i)Mx") ?? 6000)
        }
        temperatures = Sensors.temperatures()
        // Only Intel Macs report a CPU speed limit. Apple Silicon reports a heat level (thermalState) instead.
        let sl = Sensors.isAppleSilicon ? -1 : Int(vt_cpu_speed_limit())
        speedLimit = sl >= 0 ? sl : nil
        thermalState = ProcessInfo.processInfo.thermalState
        chargerInputW = SMC.read("PDTR")
        systemW = SMC.read("PSTR")
        (battery, charger) = PowerSource.read()
        memory = SystemInfo.memory()
        disk = SystemInfo.disk()
        load = SystemInfo.load()
        updated = Date()

        var s = Sample(t: updated)
        s.speedLimit = speedLimit.map(Double.init)
        s.fanLeft = fans.first?.rpm; s.fanRight = fans.dropFirst().first?.rpm; s.fanRightTarget = fans.dropFirst().first?.target
        s.cpu = hottestCPU; s.cpuNear = temp("TC0P"); s.gpu = temp("TGDD")
        s.battery = temperatures.first { $0.group == "Battery" }?.celsius
        s.chargerW = chargerInputW; s.systemW = systemW
        s.batteryPct = battery?.percent; s.onCharger = battery?.onCharger; s.load = load
        recent.append(s)
        recent.removeAll { updated.timeIntervalSince($0.t) > 15 * 60 }
    }

    private func record() {
        guard var s = recent.last else { return }
        if let top = apps.first { s.topProcess = top.name; s.topCPU = top.cpu }
        History.append(s)
        history.append(s)
    }

    func temp(_ key: String) -> Double? { temperatures.first { $0.key == key }?.celsius }

    func refreshProcesses() async {
        let rows = await Task.detached(priority: .utility) { Processes.snapshot() }.value
        apps = Processes.group(rows)
        sessions = Processes.agentSessions(rows)
    }

    func refreshSlow() async {
        settings = await Task.detached(priority: .utility) { PowerSettings.read() }.value
        spotlight = await Task.detached(priority: .utility) { () -> SpotlightStatus? in
            let found = Int(Shell.run("/usr/bin/mdfind", ["-onlyin", "/Applications", "-count",
                                                          "kMDItemContentType == 'com.apple.application-bundle'"])
                .trimmingCharacters(in: .whitespacesAndNewlines))
            let installed = ((try? FileManager.default.contentsOfDirectory(atPath: "/Applications")) ?? [])
                .filter { $0.hasSuffix(".app") }.count
            return found.map { SpotlightStatus(appsFound: $0, appsInstalled: installed) }
        }.value
        await refreshProcesses()
    }

    /// `pmset -g log` is large and takes several seconds of CPU, so it's read at launch and on request only.
    func refreshEvents() async {
        events = await Task.detached(priority: .background) { PowerLog.read() }.value
        eventsLoaded = true
    }

    func loadHistory() async {
        history = await Task.detached(priority: .utility) { History.load() }.value
    }

    // MARK: Storage

    func measure(_ path: String) {
        guard !measuring.contains(path) else { return }
        measuring.insert(path)
        Task {
            let kb = await Task.detached(priority: .background) { () -> Double? in
                guard FileManager.default.fileExists(atPath: path) else { return 0 }
                let out = Shell.run("/usr/bin/nice", ["-n", "15", "/usr/bin/du", "-sk", path])
                return out.split(separator: "\t").first.flatMap { Double($0) }
            }.value
            measuring.remove(path)
            if let kb { folderSizes[path] = kb / 1_048_576 }
            UserDefaults.standard.set(folderSizes, forKey: "folderSizes")
        }
    }

    // MARK: Derived

    var leftFan: Fan? { fans.first }
    var rightFan: Fan? { fans.dropFirst().first }
    var faultyFans: [Fan] { fans.filter(\.isFaulty) }
    var hottestCPU: Double? { temperatures.filter { $0.group == "Processor" }.map(\.celsius).max() }
    var sensorsAvailable: Bool { !temperatures.isEmpty || !fans.isEmpty }
    var totalCPU: Double { apps.reduce(0) { $0 + $1.cpu } }

    var isThrottled: Bool { (speedLimit ?? 100) < 70 || thermalState == .serious || thermalState == .critical }

    var heatLevel: String {
        switch thermalState {
        case .nominal: "Normal"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Critical"
        @unknown default: "—"
        }
    }

    func events(within days: Int) -> [PowerEvent] {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        return events.filter { $0.date >= cutoff }
    }

    func show(_ topic: GuideTopic.ID) {
        guideTopic = topic
        section = .guide
    }
}
