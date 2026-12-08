import Foundation
import AppKit
import IOKit
import CSensors

// Everything here is read-only. Heatcheck never changes a setting, a fan or a file outside its own folder.
// Sources: the SMC (fans; temperatures on Intel), the HID event system (temperatures on Apple Silicon),
// IOKit power management (CPU speed limit, Intel only), the battery's IORegistry entry, ps, pmset and mdfind.

enum Shell {
    /// Runs a tool and returns stdout. Blocking: call from a background task.
    static func run(_ path: String, _ args: [String] = []) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    static func background(_ path: String, _ args: [String] = []) async -> String {
        await Task.detached(priority: .utility) { run(path, args) }.value
    }
}

// MARK: - Sensors (SMC)

enum SMC {
    static func read(_ key: String) -> Double? {
        var v = 0.0
        return key.withCString { vt_smc_read($0, &v) } ? v : nil
    }
}

struct Fan: Identifiable, Equatable {
    let id: Int
    let name: String
    var rpm: Double
    var target: Double
    var min: Double
    var max: Double

    /// Asked to spin but reading (almost) nothing, or reporting impossible speeds.
    var isFaulty: Bool { (target >= min && rpm < min * 0.6) || rpm > max * 1.3 }
    var fraction: Double { max > 0 ? Swift.min(Swift.max(rpm / max, 0), 1) : 0 }
}

struct Temperature: Identifiable, Equatable {
    var id: String { key }
    let key: String
    let label: String
    let group: String
    var celsius: Double
}

enum TemperatureCatalog {
    /// SMC keys used by Intel MacBook Pros, with plain names. Keys a Mac doesn't have are skipped.
    static let entries: [(key: String, label: String, group: String)] = [
        ("TCMX", "Hottest core", "Processor"),
        ("TCXC", "Processor package", "Processor"),
        ("TC0P", "Next to the processor", "Processor"),
        ("TC1C", "Core 1", "Processor"), ("TC2C", "Core 2", "Processor"), ("TC3C", "Core 3", "Processor"),
        ("TC4C", "Core 4", "Processor"), ("TC5C", "Core 5", "Processor"), ("TC6C", "Core 6", "Processor"),
        ("TG0P", "Next to the graphics chip", "Graphics"),
        ("TGDD", "Graphics chip", "Graphics"),
        ("TM0P", "Memory", "Inside the case"),
        ("TW0P", "Wi-Fi", "Inside the case"),
        ("TH0a", "Heat pipe", "Inside the case"),
        ("TA0V", "Air coming in", "Inside the case"),
        ("Ts0P", "Palm rest", "Surfaces you touch"),
        ("Ts1P", "Palm rest (second sensor)", "Surfaces you touch"),
        ("TB0T", "Battery", "Battery"),
    ]
}

enum Sensors {
    static let isAppleSilicon = vt_is_arm()

    static func temperatures() -> [Temperature] {
        if !isAppleSilicon {
            let smc = TemperatureCatalog.entries.compactMap { e -> Temperature? in
                guard let v = SMC.read(e.key), v > 1, v < 130 else { return nil }
                return Temperature(key: e.key, label: e.label, group: e.group, celsius: v)
            }
            if !smc.isEmpty { return smc }
        }
        return hidTemperatures()
    }

    /// Apple Silicon: sensors from the HID event system, named like "PMU tdie3" or "gas gauge battery".
    /// Experimental: written from public references, not yet tested on an Apple Silicon Mac.
    static func hidTemperatures() -> [Temperature] {
        let len = 64, max = 128
        var names = [CChar](repeating: 0, count: len * max)
        var values = [Double](repeating: 0, count: max)
        let n = Int(vt_hid_temps(&names, Int32(len), &values, Int32(max)))
        var raw: [(String, Double)] = []
        names.withUnsafeBufferPointer { b in
            for i in 0..<n { raw.append((String(cString: b.baseAddress! + i * len), values[i])) }
        }
        var items: [(key: String, label: String, group: String, v: Double)] = []
        for (name, v) in raw.sorted(by: { $0.0.localizedStandardCompare($1.0) == .orderedAscending }) {
            let lower = name.lowercased()
            if lower.contains("tcal") { continue }                       // calibration constant, not a reading
            let (label, group): (String, String) =
                lower.contains("tdie") ? ("Processor die", "Processor") :
                lower.contains("tdev") ? ("Chip package", "Inside the case") :
                lower.contains("battery") ? ("Battery", "Battery") :
                lower.contains("nand") ? ("Storage (SSD)", "Inside the case") : (name, "Inside the case")
            items.append(("hid:\(name)", label, group, v))
        }
        // number repeated labels: "Processor die 1", "Processor die 2", …
        let totals = Dictionary(grouping: items, by: \.label).mapValues(\.count)
        var seen: [String: Int] = [:]
        var out: [Temperature] = []
        for i in items {
            seen[i.label, default: 0] += 1
            let label = totals[i.label]! > 1 ? "\(i.label) \(seen[i.label]!)" : i.label
            out.append(Temperature(key: i.key, label: label, group: i.group, celsius: i.v))
        }
        return out
    }
}

// MARK: - Battery & charger (IORegistry)

struct Charger: Equatable {
    var name: String            // e.g. "87W USB-C Power Adapter"
    var ratedWatts: Int?        // what the charger head can give (parsed from its name)
    var negotiatedWatts: Int    // what the Mac and charger agreed on
    var volts: Double
    var amps: Double

    /// Getting noticeably less than the charger (or, if its rating is unknown, the Mac's own charger) can give.
    var isLimited: Bool {
        if let r = ratedWatts { return negotiatedWatts < r - 3 }
        if let s = MacModel.current.shippedChargerWatts { return negotiatedWatts < s - 3 }
        return false
    }
    /// 3 A is the most a USB-C cable without a 5 A e-marker chip can carry.
    var looksCableLimited: Bool { isLimited && amps > 0 && amps <= 3.05 }
}

struct Battery: Equatable {
    var percent: Double
    var cycles: Int
    var designCycles: Int
    var fullChargeMAh: Int
    var designMAh: Int
    var celsius: Double
    var volts: Double
    var milliamps: Int          // + charging, - draining
    var isCharging: Bool
    var onCharger: Bool
    var fullyCharged: Bool
    var health: Double { designMAh > 0 ? Double(fullChargeMAh) / Double(designMAh) * 100 : 0 }
    var watts: Double { volts * Double(milliamps) / 1000 }
}

enum PowerSource {
    static func read() -> (Battery?, Charger?) {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return (nil, nil) }
        defer { IOObjectRelease(svc) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = props?.takeRetainedValue() as? [String: Any] else { return (nil, nil) }

        func int(_ k: String) -> Int {
            if let n = d[k] as? NSNumber { return Int(truncatingIfNeeded: n.int64Value) }
            return 0
        }
        // Intel reports CurrentCapacity/MaxCapacity in mAh, Apple Silicon in percent; the ratio works for both.
        let cur = int("CurrentCapacity"), max = int("MaxCapacity")
        let rawMax = int("AppleRawMaxCapacity") > 0 ? int("AppleRawMaxCapacity") : int("NominalChargeCapacity")
        let battery = Battery(
            percent: max > 0 ? Double(cur) / Double(max) * 100 : 0,
            cycles: int("CycleCount"),
            designCycles: int("DesignCycleCount9C") > 0 ? int("DesignCycleCount9C") : 1000,
            fullChargeMAh: rawMax > 0 ? rawMax : max,
            designMAh: int("DesignCapacity"),
            celsius: Double(int("Temperature")) / 100,
            volts: Double(int("Voltage")) / 1000,
            milliamps: int("Amperage"),
            isCharging: (d["IsCharging"] as? Bool) ?? false,
            onCharger: (d["ExternalConnected"] as? Bool) ?? false,
            fullyCharged: (d["FullyCharged"] as? Bool) ?? false)

        var charger: Charger?
        if battery.onCharger, let a = d["AdapterDetails"] as? [String: Any] {
            let name = (a["Name"] as? String) ?? "Power adapter"
            let rated = name.range(of: #"\d+(?=W)"#, options: .regularExpression).flatMap { Int(name[$0]) }
            charger = Charger(name: name, ratedWatts: rated,
                              negotiatedWatts: (a["Watts"] as? NSNumber)?.intValue ?? 0,
                              volts: ((a["AdapterVoltage"] as? NSNumber)?.doubleValue ?? 0) / 1000,
                              amps: ((a["Current"] as? NSNumber)?.doubleValue ?? 0) / 1000)
        }
        return (battery, charger)
    }
}

// MARK: - Memory, disk, load

struct MemoryInfo: Equatable {
    var totalGB: Double
    var freePercent: Int        // macOS's own "memory free" figure (kern.memorystatus_level)
    var swapUsedGB: Double
    var swapTotalGB: Double
}

enum SystemInfo {
    static func memory() -> MemoryInfo {
        var level: Int32 = 0
        var n = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_level", &level, &n, nil, 0)
        var total = 0.0, used = 0.0
        _ = vt_swap(&total, &used)
        return MemoryInfo(totalGB: Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824,
                          freePercent: Int(level), swapUsedGB: used / 1024, swapTotalGB: total / 1024)
    }

    static func disk() -> (total: Double, free: Double)? {
        let url = URL(fileURLWithPath: "/")
        guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let t = v.volumeTotalCapacity, let f = v.volumeAvailableCapacityForImportantUsage else { return nil }
        return (Double(t) / 1e9, Double(f) / 1e9)
    }

    static func load() -> Double {
        var l = [Double](repeating: 0, count: 3)
        return getloadavg(&l, 3) > 0 ? l[0] : 0
    }

    static var logicalCPUs: Int { ProcessInfo.processInfo.activeProcessorCount }

    static func sysctlString(_ name: String) -> String {
        var size = 0
        sysctlbyname(name, nil, &size, nil, 0)
        guard size > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname(name, &buf, &size, nil, 0)
        return String(cString: buf)
    }

    static func sysctlInt(_ name: String) -> Int {
        var v: Int32 = 0
        var n = MemoryLayout<Int32>.size
        return sysctlbyname(name, &v, &n, nil, 0) == 0 ? Int(v) : 0
    }
}

struct MacModel {
    let identifier: String      // e.g. "MacBookPro16,1"
    let name: String            // e.g. "MacBook Pro (16-inch, 2019)"
    let chip: String            // e.g. "Intel Core i7-9750H" or "Apple M2 Pro"
    let cores: Int

    static let current = MacModel.detect()

    var isLaptop: Bool { identifier.contains("Book") || name.contains("MacBook") }

    /// Wattage of the charger Apple shipped with some models (used when the charger's own rating is unknown).
    var shippedChargerWatts: Int? {
        let table: [String: Int] = [
            "MacBookPro16,1": 96, "MacBookPro16,4": 96, "MacBookPro15,1": 87, "MacBookPro15,3": 87,
            "MacBookPro14,3": 87, "MacBookPro13,3": 85, "MacBookPro15,2": 61, "MacBookPro15,4": 61,
            "MacBookPro16,2": 61, "MacBookPro16,3": 61, "MacBookPro17,1": 61,
        ]
        return table[identifier]
    }

    private static func detect() -> MacModel {
        let id = SystemInfo.sysctlString("hw.model")
        var name = ""
        // Apple Silicon: the device tree carries the marketing name.
        let product = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        if product != 0 {
            if let data = IORegistryEntryCreateCFProperty(product, "product-name" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Data {
                name = String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
            }
            IOObjectRelease(product)
        }
        // Intel: macOS caches it after About This Mac has been opened once.
        if name.isEmpty, let d = UserDefaults(suiteName: "com.apple.SystemProfiler")?.dictionary(forKey: "CPU Names"),
           let first = d.values.first as? String {
            name = first
        }
        if name.isEmpty { name = id.hasPrefix("MacBookPro") ? "MacBook Pro" : id.hasPrefix("MacBookAir") ? "MacBook Air" : "Mac" }

        var chip = SystemInfo.sysctlString("machdep.cpu.brand_string")
        for junk in ["(R)", "(TM)", " CPU", "Intel Core", "  "] where chip.contains(junk) {
            chip = chip.replacingOccurrences(of: junk, with: junk == "Intel Core" ? "Intel Core" : junk == "  " ? " " : "")
        }
        if let at = chip.range(of: " @") { chip = String(chip[..<at.lowerBound]) }
        return MacModel(identifier: id, name: name, chip: chip.trimmingCharacters(in: .whitespaces),
                        cores: SystemInfo.sysctlInt("hw.physicalcpu"))
    }
}

// MARK: - Processes

struct ProcessRow {
    let pid: Int32
    let cpu: Double
    let memMB: Double
    let elapsed: String
    let path: String
}

struct AppUsage: Identifiable, Equatable {
    var id: String { name }
    let name: String
    var cpu: Double
    var memGB: Double
    var processes: Int
    var bundlePath: String?
    var note: String?
}

struct AgentSession: Identifiable, Equatable {
    var id: Int32 { pid }
    let pid: Int32
    let folder: String
    let cpu: Double
    let memMB: Double
    let running: String
    var isWorking: Bool { cpu >= 5 }
}

enum Processes {
    static func snapshot() -> [ProcessRow] {
        let out = Shell.run("/bin/ps", ["-Ao", "pid=,pcpu=,rss=,etime=,comm="])
        return out.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard parts.count == 5, let pid = Int32(parts[0]), let cpu = Double(parts[1]), let rss = Double(parts[2]) else { return nil }
            return ProcessRow(pid: pid, cpu: cpu, memMB: rss / 1024, elapsed: String(parts[3]), path: String(parts[4]))
        }
    }

    static let notes: [String: String] = [
        "Spotlight": "Mac search, reading files to keep its index up to date",
        "kernel_task": "macOS holding the CPU back to cool down. A symptom, not a cause",
        "WindowServer": "Draws everything on screen",
        "Claude Code": "Terminal AI sessions",
        "Node.js": "Dev servers and scripts",
    ]

    /// Folds helper processes into the app they belong to ("Google Chrome Helper (Renderer)" → "Google Chrome").
    static func group(_ rows: [ProcessRow]) -> [AppUsage] {
        var by: [String: AppUsage] = [:]
        for r in rows {
            var bundle: String?
            var name: String
            if let range = r.path.range(of: ".app/") ?? (r.path.hasSuffix(".app") ? r.path.range(of: ".app") : nil) {
                let appPath = String(r.path[..<range.upperBound]).replacingOccurrences(of: ".app/", with: ".app")
                bundle = appPath
                name = ((appPath as NSString).lastPathComponent as NSString).deletingPathExtension
            } else {
                name = (r.path as NSString).lastPathComponent
            }
            switch name {
            case "mds", "mds_stores", "mdworker_shared", "mdworker", "mdsync", "mdbulkimport": name = "Spotlight"; bundle = nil
            case "claude": name = "Claude Code"
            case "node": name = "Node.js"
            default: break
            }
            var u = by[name] ?? AppUsage(name: name, cpu: 0, memGB: 0, processes: 0, bundlePath: bundle, note: notes[name])
            u.cpu += r.cpu; u.memGB += r.memMB / 1024; u.processes += 1
            if u.bundlePath == nil { u.bundlePath = bundle }
            by[name] = u
        }
        return by.values.sorted { $0.cpu > $1.cpu }
    }

    static func agentSessions(_ rows: [ProcessRow]) -> [AgentSession] {
        rows.filter { ($0.path as NSString).lastPathComponent == "claude" }.map { r in
            var buf = [CChar](repeating: 0, count: 1024)
            let n = vt_proc_cwd(r.pid, &buf, Int32(buf.count))
            let cwd = n > 0 ? String(cString: buf) : "—"
            return AgentSession(pid: r.pid, folder: cwd, cpu: r.cpu, memMB: r.memMB, running: humanElapsed(r.elapsed))
        }.sorted { $0.cpu > $1.cpu }
    }

    /// ps etime "[[dd-]hh:]mm:ss" → "2 d 3 h", "45 min".
    static func humanElapsed(_ s: String) -> String {
        var days = 0, rest = s
        if let dash = s.firstIndex(of: "-") { days = Int(s[..<dash]) ?? 0; rest = String(s[s.index(after: dash)...]) }
        let p = rest.split(separator: ":").compactMap { Int($0) }
        let (h, m) = p.count == 3 ? (p[0], p[1]) : (0, p.first ?? 0)
        if days > 0 { return "\(days) d \(h) h" }
        if h > 0 { return "\(h) h \(m) min" }
        return "\(m) min"
    }
}

// MARK: - Power settings & power log

struct PowerSettings: Equatable {
    var powerNapCharger: Bool?
    var powerNapBattery: Bool?
    var wakeNetworkCharger: Bool?
    var wakeNetworkBattery: Bool?

    var powerNapOff: Bool? { combine(powerNapCharger, powerNapBattery) }
    var wakeNetworkOff: Bool? { combine(wakeNetworkCharger, wakeNetworkBattery) }
    private func combine(_ a: Bool?, _ b: Bool?) -> Bool? {
        guard a != nil || b != nil else { return nil }
        return !(a ?? false) && !(b ?? false)
    }

    static func read() -> PowerSettings {
        var s = PowerSettings(), section = ""
        for line in Shell.run("/usr/bin/pmset", ["-g", "custom"]).split(separator: "\n") {
            if line.hasPrefix("Battery Power") { section = "batt"; continue }
            if line.hasPrefix("AC Power") { section = "ac"; continue }
            let p = line.split(separator: " ", omittingEmptySubsequences: true)
            guard p.count >= 2 else { continue }
            let on = p[1] != "0"
            switch (p[0], section) {
            case ("powernap", "ac"): s.powerNapCharger = on
            case ("powernap", "batt"): s.powerNapBattery = on
            case ("womp", "ac"): s.wakeNetworkCharger = on
            case ("womp", "batt"): s.wakeNetworkBattery = on
            default: break
            }
        }
        return s
    }
}

struct PowerEvent: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        case thermal = "Thermal emergency sleep"
        case lowPowerCharger = "Low-power sleep on the charger"
        case lowPowerBattery = "Low-power sleep on battery"
        var symbol: String {
            switch self { case .thermal: "thermometer.high"; case .lowPowerCharger: "powerplug"; case .lowPowerBattery: "battery.0percent" }
        }
    }
    let id = UUID()
    let date: Date
    let kind: Kind
    let charge: Int?
}

enum PowerLog {
    static func read() -> [PowerEvent] {
        let log = Shell.run("/usr/bin/pmset", ["-g", "log"])
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        var out: [PowerEvent] = []
        for line in log.split(separator: "\n") where line.count > 26 {
            let s = String(line)
            let kind: PowerEvent.Kind
            if s.contains("Thermal Emergency") { kind = .thermal }
            else if s.contains("Low Power Sleep") { kind = s.contains("Using AC") ? .lowPowerCharger : .lowPowerBattery }
            else { continue }
            guard let date = fmt.date(from: String(s.prefix(25))) else { continue }
            let charge = s.range(of: #"Charge:\s*(\d+)%"#, options: .regularExpression).flatMap {
                Int(s[$0].filter(\.isNumber))
            }
            out.append(PowerEvent(date: date, kind: kind, charge: charge))
        }
        return out
    }
}

// MARK: - Spotlight

enum Spotlight {
    /// True when Spotlight returns nothing for a folder that certainly contains files, i.e. it's on the privacy list.
    static func isExcluded(_ folder: String) -> Bool? {
        guard FileManager.default.fileExists(atPath: folder) else { return nil }
        let out = Shell.run("/usr/bin/mdfind", ["-onlyin", folder, "-count", "kMDItemFSName == '*'"])
        guard let n = Int(out.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return n == 0
    }
}

// MARK: - Opening things

enum Open {
    static func settings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
    }
    static let battery = "com.apple.Battery-Settings.extension"
    static let spotlight = "com.apple.Spotlight-Settings.extension"
    static let storage = "com.apple.settings.Storage"

    static func reveal(_ path: String) {
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path)
    }
    static func app(bundleID: String) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}
