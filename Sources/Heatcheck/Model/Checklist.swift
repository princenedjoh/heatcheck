import Foundation

enum CheckState: Equatable {
    case done, todo, needsRepair, unknown

    var symbol: String {
        switch self {
        case .done: "checkmark.circle.fill"
        case .todo: "circle"
        case .needsRepair: "wrench.and.screwdriver.fill"
        case .unknown: "questionmark.circle"
        }
    }
    var label: String {
        switch self {
        case .done: "Done"
        case .todo: "To do"
        case .needsRepair: "Needs a repair shop"
        case .unknown: "Not measured yet"
        }
    }
}

enum CheckAction: Equatable {
    case settings(String, String)    // pane, button title
    case measure(String)             // folder path
    case confirm                     // user ticks it themselves
    case none
}

struct CheckItem: Identifiable {
    let id: String
    let title: String
    let detail: String
    let state: CheckState
    let how: String
    let cost: String
    let action: CheckAction
    let topic: String?
    /// How it was verified, shown under the row.
    let evidence: String?
}

enum Folders {
    static let home = NSHomeDirectory()
    static let telegram = home + "/Library/Group Containers/6N38VWS5BX.ru.keepcoder.Telegram"

    /// The user's code folder: chosen in Settings, otherwise the first common one that exists.
    static var code: String? {
        if let s = UserDefaults.standard.string(forKey: "codeFolder"), !s.isEmpty { return s }
        return ["Developer", "Projects", "projects", "code", "Code", "dev", "src", "repos", "GitHub"]
            .map { home + "/" + $0 }
            .first { FileManager.default.fileExists(atPath: $0) }
    }

    static let big: [(name: String, path: String, note: String)] = [
        ("Telegram media", telegram, "Clear in Telegram → Settings → Data and Storage → Storage Usage. Messages stay."),
        ("Xcode build files", home + "/Library/Developer/Xcode/DerivedData", "Safe to delete. Xcode rebuilds what it needs."),
        ("iOS simulators", home + "/Library/Developer/CoreSimulator", "Delete unused ones: xcrun simctl delete unavailable."),
        ("Android emulators", home + "/.android/avd", "Delete unused ones in Android Studio's Device Manager."),
        ("npm cache", home + "/.npm", "Safe to clear: npm cache clean --force."),
        ("Gradle cache", home + "/.gradle/caches", "Safe to delete. Gradle downloads again when needed."),
        ("CocoaPods cache", home + "/Library/Caches/CocoaPods", "Safe to clear: pod cache clean --all."),
        ("Chrome cache", home + "/Library/Caches/Google", "Chrome → Settings → Privacy → Delete browsing data → Cached images."),
    ]
}

extension Monitor {
    var checklist: [CheckItem] {
        var items: [CheckItem] = []
        let model = MacModel.current

        // Charger
        if let c = charger {
            let full = c.ratedWatts ?? model.shippedChargerWatts
            items.append(CheckItem(
                id: "cable", title: "Get the charger's full power",
                detail: "Charger is delivering \(c.negotiatedWatts) W" + (full.map { " of \($0) W" } ?? "") + ".",
                state: c.isLimited ? .todo : .done,
                how: c.looksCableLimited
                    ? "Use a USB-C cable labelled 5 A, 100 W or 240 W. Cables without a 5 A chip stop at 60 W."
                    : "Try another cable, another port, or the charger that came with this Mac.",
                cost: "Cheap", action: .none, topic: "cable",
                evidence: "Read live from what the charger reports to the Mac."))
        }

        // Sleep settings
        if model.isLaptop {
            items.append(CheckItem(
                id: "powernap", title: "Turn off Power Nap",
                detail: "Stops the Mac waking itself while asleep, which can overheat it in a bag.",
                state: settings.powerNapOff.map { $0 ? .done : .todo } ?? .unknown,
                how: "System Settings → Battery → Options → Power Nap.", cost: "Free",
                action: .settings(Open.battery, "Open Battery Settings"), topic: "power-nap",
                evidence: "Read live from macOS power settings."))
        }
        items.append(CheckItem(
            id: "womp", title: "Turn off Wake for network access",
            detail: "Stops other devices waking the Mac while it's asleep.",
            state: settings.wakeNetworkOff.map { $0 ? .done : .todo } ?? .unknown,
            how: "System Settings → Battery → Options → Wake for network access → Never.", cost: "Free",
            action: .settings(Open.battery, "Open Battery Settings"), topic: "power-nap",
            evidence: "Read live from macOS power settings."))

        // Spotlight (macOS doesn't let apps read the privacy list, so the user confirms it)
        if let code = Folders.code {
            let codeName = (code as NSString).lastPathComponent
            items.append(CheckItem(
                id: "spotlight", title: "Exclude your code from Spotlight",
                detail: "Stops Spotlight re-reading every node_modules and build file in \(codeName).",
                state: confirmed.contains("spotlight") ? .done : .todo,
                how: "System Settings → Spotlight → Search Privacy → + → \(codeName).", cost: "Free",
                action: .confirm, topic: "spotlight",
                evidence: "macOS keeps this list private, so tick it yourself once it's done."))
        }

        // Telegram cache
        if FileManager.default.fileExists(atPath: Folders.telegram) {
            let tg = folderSizes[Folders.telegram]
            items.append(CheckItem(
                id: "telegram", title: "Clear Telegram's media cache",
                detail: tg.map { String(format: "Telegram is using %.0f GB.", $0) } ?? "Measure it to see how much space it uses.",
                state: tg.map { $0 < 10 ? .done : .todo } ?? .unknown,
                how: "Telegram → Settings → Data and Storage → Storage Usage → Clear, and set a maximum cache size.",
                cost: "Free", action: .measure(Folders.telegram), topic: "swap",
                evidence: tg == nil ? nil : "Measured on this Mac."))
        }

        // Disk space
        let free = disk?.free
        items.append(CheckItem(
            id: "disk", title: "Keep at least 30 GB free",
            detail: free.map { String(format: "%.0f GB free right now.", $0) } ?? "",
            state: free.map { $0 >= 30 ? .done : .todo } ?? .unknown,
            how: "See Storage & Memory for the biggest folders and how to clear each one.", cost: "Free",
            action: .none, topic: "swap", evidence: "Read live from the disk."))

        // Hardware
        for f in fans where f.isFaulty {
            items.append(CheckItem(
                id: "fan\(f.id)", title: "Repair the \(f.name.lowercased())",
                detail: f.rpm > f.max * 1.3 ? "Reporting an impossible \(f.rpm.rpm) RPM." : "Asked for \(f.target.rpm) RPM, reading \(f.rpm.rpm).",
                state: .needsRepair,
                how: "A technician checks the fan's connector, cleans out the dust and replaces the fan if needed. Ask them to redo the thermal paste too.",
                cost: "Repair shop", action: .none, topic: "throttling", evidence: "Read live from the fan sensor."))
        }
        if let b = battery, b.designMAh > 0 {
            let worn = b.cycles > b.designCycles || b.health < 80
            items.append(CheckItem(
                id: "battery", title: worn ? "Replace the battery" : "Battery is healthy",
                detail: String(format: "%d charge cycles (rated for %d), holds %.0f%% of its original charge.", b.cycles, b.designCycles, b.health),
                state: worn ? .needsRepair : .done,
                how: "Apple and most repair shops replace it in one visit.", cost: "Repair shop",
                action: .none, topic: "battery", evidence: "Read live from the battery."))
        }
        return items
    }

    var openItems: [CheckItem] { checklist.filter { $0.state != .done } }
}
