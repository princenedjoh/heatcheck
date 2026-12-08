import Foundation

/// One reading, stored every 30 s. Same columns as the overnight logger (tools/logger.sh); its night was imported once.
struct Sample: Identifiable, Equatable {
    var id: Date { t }
    var t: Date
    var speedLimit: Double?
    var fanLeft: Double?
    var fanRight: Double?
    var fanRightTarget: Double?
    var cpu: Double?
    var cpuNear: Double?
    var gpu: Double?
    var battery: Double?
    var chargerW: Double?
    var systemW: Double?
    var batteryPct: Double?
    var onCharger: Bool?
    var load: Double?
    var topProcess: String?
    var topCPU: Double?
    /// Run of readings without a gap (the Mac asleep or Heatcheck closed). Lines aren't drawn across gaps.
    var segment = 0

    static let header = "ts,speed_limit,fan0_rpm,fan1_rpm,fan1_target,cpu_c,cpu_prox_c,gpu_c,batt_c,dc_in_w,sys_w,batt_pct,charging,load1,top_proc,top_cpu"

    var csv: String {
        func f(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "" }
        let name = (topProcess ?? "").replacingOccurrences(of: ",", with: " ")
        return [History.iso.string(from: t), f(speedLimit), f(fanLeft), f(fanRight), f(fanRightTarget), f(cpu), f(cpuNear),
                f(gpu), f(battery), f(chargerW), f(systemW), f(batteryPct), onCharger.map { $0 ? "ac" : "batt" } ?? "",
                f(load), name, f(topCPU)].joined(separator: ",")
    }

    init(t: Date) { self.t = t }

    init?(csv line: Substring) {
        let c = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard c.count >= 14, let t = History.iso.date(from: c[0]) else { return nil }
        func d(_ i: Int) -> Double? { i < c.count ? Double(c[i]) : nil }
        self.t = t
        speedLimit = d(1); fanLeft = d(2); fanRight = d(3); fanRightTarget = d(4); cpu = d(5); cpuNear = d(6)
        gpu = d(7); battery = d(8); chargerW = d(9); systemW = d(10); batteryPct = d(11)
        onCharger = c[12].isEmpty ? nil : c[12] == "ac"
        load = d(13)
        // top process may have been written with a comma in it by the shell logger; cpu is always last
        if c.count >= 16 { topProcess = c[14..<(c.count - 1)].joined(separator: " "); topCPU = Double(c[c.count - 1]) }
    }
}

enum History {
    static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static var folder: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Heatcheck")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static var file: URL { folder.appendingPathComponent("history.csv") }

    static func load(days: Int = 30) -> [Sample] {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        var all: [Sample] = []
        for url in [file] {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for line in text.split(separator: "\n").dropFirst() {
                if let s = Sample(csv: line), s.t >= cutoff { all.append(s) }
            }
        }
        all.sort { $0.t < $1.t }
        // two loggers may run side by side: keep at most one reading per 20 s
        var out: [Sample] = []
        for s in all where out.last.map({ s.t.timeIntervalSince($0.t) >= 20 }) ?? true { out.append(s) }
        return out
    }

    static func append(_ s: Sample) {
        let line = s.csv + "\n"
        if !FileManager.default.fileExists(atPath: file.path) {
            try? (Sample.header + "\n" + line).write(to: file, atomically: true, encoding: .utf8)
            return
        }
        if let h = try? FileHandle(forWritingTo: file) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        }
    }
}

extension Array where Element == Sample {
    func segmented(gap: TimeInterval) -> [Sample] {
        var seg = 0
        var out = self
        for i in out.indices {
            if i > 0, out[i].t.timeIntervalSince(out[i - 1].t) > gap { seg += 1 }
            out[i].segment = seg
        }
        return out
    }

    /// Averages readings into at most `buckets` points so long ranges stay fast to draw.
    func downsampled(to buckets: Int) -> [Sample] {
        guard count > buckets, let first, let last else { return self }
        let span = last.t.timeIntervalSince(first.t) / Double(buckets)
        guard span > 0 else { return self }
        var out: [Sample] = []
        var group: [Sample] = []
        var edge = first.t.addingTimeInterval(span)
        func flush() {
            guard let g0 = group.first else { return }
            func avg(_ k: KeyPath<Sample, Double?>) -> Double? {
                let v = group.compactMap { $0[keyPath: k] }
                return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
            }
            func peak(_ k: KeyPath<Sample, Double?>) -> Double? { group.compactMap { $0[keyPath: k] }.max() }
            var s = Sample(t: g0.t)
            s.speedLimit = group.compactMap(\.speedLimit).min()      // keep the worst throttling visible
            s.fanLeft = avg(\.fanLeft); s.fanRight = avg(\.fanRight); s.fanRightTarget = avg(\.fanRightTarget)
            s.cpu = peak(\.cpu); s.cpuNear = avg(\.cpuNear); s.gpu = avg(\.gpu); s.battery = avg(\.battery)
            s.chargerW = avg(\.chargerW); s.systemW = avg(\.systemW); s.batteryPct = avg(\.batteryPct); s.load = avg(\.load)
            s.onCharger = group.last?.onCharger
            out.append(s)
            group.removeAll(keepingCapacity: true)
        }
        for s in self {
            while s.t >= edge { flush(); edge = edge.addingTimeInterval(span) }
            group.append(s)
        }
        flush()
        return out
    }
}
