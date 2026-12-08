import Foundation

/// Plain-language explanations of everything Heatcheck shows.
struct GuideTopic: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let category: String
    let summary: String
    let body: [String]

    static let all: [GuideTopic] = [
        GuideTopic(
            id: "throttling", title: "Why a Mac slows down when it's hot", symbol: "tortoise", category: "Heat",
            summary: "When it can't get rid of heat fast enough, macOS turns the processor down to stay safe.",
            body: [
                "Working hard makes heat. Fans blow that heat out of the case. When heat builds up faster than it can be removed, because a fan has failed, the vents are blocked or the room is hot, the Mac gets too warm.",
                "To protect itself, macOS turns the processor down. This is called throttling. A slower processor makes less heat.",
                "On Intel Macs, Heatcheck shows how far it has been turned down as \"CPU speed allowed\": 100% is full speed, and 44% means less than half. Apple Silicon Macs don't report that number, so Heatcheck shows macOS's heat level instead: Normal, Warm, Hot or Critical.",
                "macOS doesn't react to a broken fan as such. It reacts to temperature. That's why a Mac with a dead fan can feel fine when idle and then slow right down as soon as you give it real work.",
            ]),
        GuideTopic(
            id: "speed-limit", title: "What \"CPU speed allowed\" means in practice", symbol: "speedometer", category: "Heat",
            summary: "A cap on how many steps per second each core may take. It doesn't take away cores or memory.",
            body: [
                "A processor works in tiny steps. How many steps it takes per second is its speed (GHz). Lowering the limit makes every core take fewer steps per second.",
                "It doesn't take away cores, and it doesn't reduce memory. What changes is how long everything takes: at about 50%, a task that took 10 seconds takes about 20.",
                "Heat drops faster than speed, because the processor also runs at a lower voltage. That's why macOS uses it.",
                "macOS adjusts the limit continuously. Heatcheck reads it every 5 seconds and saves a reading to History every 30 seconds. On long History ranges it keeps the lowest value in each period, so throttling isn't averaged away.",
            ]),
        GuideTopic(
            id: "cpu-percent", title: "Why CPU use can go over 100%", symbol: "percent", category: "Heat",
            summary: "100% means one core is fully busy, so the maximum is 100% × the number of cores.",
            body: [
                "On a Mac, 100% CPU means one processor core fully busy, not the whole machine.",
                "macOS counts every core, including the extra \"logical\" ones from hyper-threading on Intel. A 6-core Intel i7 counts as 12, so its maximum is 1,200%. Heatcheck's Activity page shows the maximum for your Mac.",
                "So an app at 64% is using about two-thirds of one core.",
            ]),
        GuideTopic(
            id: "kernel-task", title: "What kernel_task is", symbol: "snowflake", category: "Heat",
            summary: "macOS occupying the CPU on purpose so apps can't use it and make more heat.",
            body: [
                "When the Mac is too hot, macOS runs kernel_task to occupy part of the processor. While kernel_task holds it, apps can't use that part to make more heat.",
                "So kernel_task showing high CPU is a symptom of heat, not a cause. Quitting other apps lowers it.",
            ]),
        GuideTopic(
            id: "watts", title: "Charger watts", symbol: "bolt", category: "Charger",
            summary: "Watts are how much power flows in. When work needs more than the charger gives, the battery covers the rest.",
            body: [
                "Under heavy work a MacBook can use more power than a small or limited charger provides. When that happens, the battery makes up the difference, so the battery can drain even while plugged in.",
                "Heatcheck shows two numbers on Battery & Charger: what the charger is rated for (printed on it, and reported to the Mac) and what the Mac and charger actually agreed on. If the agreed number is lower, something between them is holding it back.",
            ]),
        GuideTopic(
            id: "cable", title: "Cable or charger head?", symbol: "cable.connector", category: "Charger",
            summary: "USB-C only allows more than 3 A through cables with a 5 A chip. 20 V × 3 A is exactly 60 W.",
            body: [
                "USB-C has a safety rule: a charger only sends more than 3 A if the cable has a small chip (an \"e-marker\") that says it can carry 5 A. Without that chip the cable is capped at 3 A, which at 20 V is exactly 60 W.",
                "So if Heatcheck shows 20 V × 3 A = 60 W from a charger rated higher, the cable is the most likely limit. That's strong evidence, not proof.",
                "To confirm, try a cable labelled 5 A, 100 W or 240 W. If the agreed watts go up, the old cable was the problem. If not, the charger head or the port is.",
            ]),
        GuideTopic(
            id: "big-cable", title: "Is a 100 W or 240 W cable safe?", symbol: "checkmark.shield", category: "Charger",
            summary: "Yes. A cable's rating is the most it can carry, not what it pushes.",
            body: [
                "The Mac and the charger agree on the power first, and the Mac only takes what it needs. A 240 W cable is perfectly safe, and so is a more powerful charger head.",
            ]),
        GuideTopic(
            id: "ports", title: "Which USB-C port to charge from", symbol: "arrow.left.and.right", category: "Charger",
            summary: "All ports give the same power. On 2016–2019 Intel MacBook Pros, owners report the left side runs hotter.",
            body: [
                "Every USB-C port on a MacBook delivers the same charging power. None is faster.",
                "On 2016–2019 Intel MacBook Pros, many owners found that charging from the left side makes the Mac run hotter and throttle more, likely because the left-side charging circuit sits close to the processor. Apple has never confirmed this.",
                "You can test it on your own Mac: charge on one side for an hour of work, then the other, and compare in History.",
            ]),
        GuideTopic(
            id: "battery", title: "How a worn battery causes sudden sleeps", symbol: "battery.25percent", category: "Battery",
            summary: "A worn battery's voltage dips under sudden load, and macOS forces an emergency sleep.",
            body: [
                "A battery wears out with use. Apple rates MacBook batteries for 1,000 full charge cycles. A worn battery holds less, and it can't deliver power in sudden bursts: when you start something heavy, its voltage dips sharply for a moment.",
                "When macOS sees the voltage drop too low, it puts the Mac to sleep immediately to protect your files and the hardware. This is a \"Low Power Sleep\". To you it looks like the Mac just switched off, sometimes at 50–90% and even on the charger.",
                "A limited charger makes this worse, because under load the battery has to supply the extra power.",
            ]),
        GuideTopic(
            id: "thermal-sleep", title: "Thermal emergency sleep", symbol: "thermometer.high", category: "Sleep",
            summary: "macOS forcing the Mac to sleep because a temperature sensor crossed a safety limit.",
            body: [
                "When a temperature sensor goes past a safety limit, macOS forces the Mac to sleep straight away to protect it.",
                "These often happen during Power Nap wake-ups: the Mac wakes itself with the lid closed, maybe in a bag, and has nowhere to send the heat.",
            ]),
        GuideTopic(
            id: "power-nap", title: "Power Nap vs Wake for network access", symbol: "moon.zzz", category: "Sleep",
            summary: "Both wake a sleeping Mac. Power Nap wakes itself; network access lets other devices wake it.",
            body: [
                "Power Nap: the Mac wakes itself on a schedule while asleep. It checks mail, syncs iCloud, runs Time Machine backups and downloads updates, then sleeps again.",
                "Wake for network access: other devices wake it. When something on your Wi-Fi asks for the Mac, such as shared files, screen sharing or remote access, the Mac wakes to answer.",
                "With both off, a sleeping Mac stays fully asleep. You only give up reaching it remotely while it's asleep. Mail and updates catch up when you open the lid.",
            ]),
        GuideTopic(
            id: "spotlight", title: "Spotlight and code folders", symbol: "magnifyingglass", category: "Software",
            summary: "Spotlight reads every file to make search instant. Code folders change constantly, so it never rests.",
            body: [
                "Spotlight is the Mac's search, the bar that opens with ⌘ Space. To find files instantly, it reads every file and keeps a list of them, called the index.",
                "Code projects contain folders like node_modules with tens of thousands of small files that change every time a project is installed or rebuilt. Each time, Spotlight reads them again, which keeps a processor core busy and makes heat.",
                "Excluding the folder (System Settings → Spotlight → Search Privacy) stops that. ⌘ Space won't find files inside it, but your code editor and Finder work normally.",
                "After the privacy list changes, Spotlight may rebuild its whole index. That keeps it busy for a few hours, then it settles. Heatcheck's Storage page shows when it's rebuilding.",
            ]),
        GuideTopic(
            id: "swap", title: "Memory, swap and heat", symbol: "memorychip", category: "Software",
            summary: "When memory runs out, macOS uses the disk as extra memory. That's slow and makes heat.",
            body: [
                "When apps need more memory than the Mac has, macOS moves some of it to the disk. That's called swap.",
                "The disk is far slower than memory, so heavy swapping makes everything sluggish and keeps the processor and disk busy. A nearly full disk makes it worse.",
                "Web browsers are usually the biggest users. Closing tabs and turning on Chrome's Memory Saver (Settings → Performance) or Safari's tab limits helps most.",
            ]),
        GuideTopic(
            id: "idle-sessions", title: "Idle terminal AI sessions", symbol: "terminal", category: "Software",
            summary: "A Claude Code session waiting for you uses almost no CPU, but keeps 130–300 MB of memory.",
            body: [
                "Heatcheck lists Claude Code sessions on the Activity page. A session is idle when it's waiting for you to type.",
                "Press Esc to stop a session that's working. To free its memory, type /exit or press Ctrl+C twice. Nothing is lost: run `claude --continue` in the same folder to pick it up again.",
                "If a session started something in the background, such as a dev server, closing it can stop that too.",
            ]),
    ]

    static func find(_ id: String) -> GuideTopic? { all.first { $0.id == id } }
}
