<p align="center"><img src="docs/icon.png" width="128" alt="Heatcheck icon"></p>

<h1 align="center">Heatcheck</h1>

<p align="center">Find out why your Mac is hot, slow, or switching itself off, in plain language.</p>

<p align="center"><img src="docs/screenshots/overview.png" width="860" alt="Heatcheck overview: the right fan isn't spinning and the charger is limited to 60 W of its 87 W"></p>

Most system monitors show you numbers. Heatcheck tells you what they mean. It reads your Mac's fans, temperatures, charger, battery and power log, then explains what's wrong and what to do about it, cheapest fix first.

It started as a diagnosis of one overheating 2019 MacBook Pro that kept shutting off. The causes turned out to be a dead fan, a USB-C cable that capped the charger at 60 W, a worn battery, and Power Nap waking the Mac in a bag. Heatcheck checks for all of these.

## What it shows

| Page | What you get |
|---|---|
| **Overview** | A one-line verdict ("Running hot and slowed down: the right fan isn't spinning…") and cards for fans, CPU speed, temperature, charger, battery, memory, disk and forced sleeps. |
| **Cooling** | Each fan against its target speed, flagged when it's dead or reporting impossible values. How far macOS has throttled the CPU. Every temperature sensor with a plain name. |
| **Battery & Charger** | What the charger is rated for and what the Mac actually negotiated (spots cables stuck at 60 W), live power flow, battery health and cycle count. |
| **Activity** | Apps ranked by CPU, with helper processes folded into their app, so Chrome's 40 processes count as one. Terminal AI sessions shown as idle or working. |
| **Sleep & Wake** | Whether Power Nap and Wake for network access are on, and every thermal-emergency and low-power sleep from the power log. |
| **Storage & Memory** | Free space, swap, the biggest cache folders with how to clear each one, and whether Spotlight is rebuilding its index. |
| **Fix List** | The fixes, cheapest first. Each one checks itself on your Mac where macOS allows it. |
| **Guide** | Plain-language explanations: why Macs throttle, why CPU can read over 100%, cable vs charger, Power Nap, Spotlight and more. |
| **History** | Fans, CPU speed, temperature, charger power and battery over 1 hour to 30 days. |

It also lives in the **menu bar**, showing the CPU speed macOS allows (or the hottest temperature on Apple Silicon). Closing the window keeps it recording.

<p align="center">
  <img src="docs/screenshots/cooling.png" width="420" alt="Cooling page">
  <img src="docs/screenshots/power.png" width="420" alt="Battery and charger page">
  <img src="docs/screenshots/sleep.png" width="420" alt="Sleep and wake page">
  <img src="docs/screenshots/fixes.png" width="420" alt="Fix list">
</p>

## Which Macs it supports

| Mac | Status |
|---|---|
| **Intel Macs** | Tested on a MacBook Pro 16-inch (2019). Fans, all temperature sensors, the CPU speed limit, charger and battery. |
| **Apple Silicon (M1 and later)** | **Experimental, untested.** Fans and temperatures are read through the sensor APIs Apple Silicon uses, but the code hasn't been run on an M-series Mac yet. Apple Silicon doesn't report a CPU speed limit, so Heatcheck shows macOS's heat level (Normal, Warm, Hot, Critical) instead. If you try it, please [open an issue](../../issues) with your model and what you see. |
| **Desktop Macs** | Battery and charger pages show that there's no battery. Everything else works. |

Requires macOS 14 Sonoma or later.

## Install

1. Download `Heatcheck-0.1.0.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move **Heatcheck.app** to Applications.
3. The app isn't notarized (that needs a paid Apple developer account), so the first time, **right-click it → Open → Open**. Or run:
   ```sh
   xattr -dr com.apple.quarantine /Applications/Heatcheck.app
   ```

## Build from source

Needs Xcode 16 or later.

```sh
git clone https://github.com/princenedjoh/heatcheck.git
cd heatcheck
./scripts/bundle.sh                 # builds and installs ~/Applications/Heatcheck.app
UNIVERSAL=1 ./scripts/bundle.sh     # Intel + Apple Silicon binary, as in releases
```

The build runs at low priority so it doesn't heat up a Mac that's already struggling.

## Privacy and safety

- **Read-only.** Heatcheck never changes a setting, never controls the fans and never writes outside its own folder. Buttons like "Open Battery Settings" just open System Settings.
- **Local.** No network access, no analytics. History is a CSV file in `~/Library/Application Support/Heatcheck/`.
- **Light.** About 1% CPU in the background, a few percent while the Activity page is open. Live pages update every 5 seconds, and history is saved every 30 seconds. The power log is read only at launch, because reading it is expensive.

## How it reads your Mac

| Data | Source |
|---|---|
| Fans; temperatures on Intel | The System Management Controller (SMC), read-only |
| Temperatures on Apple Silicon | The HID event system (a private but long-stable API used by most Mac sensor tools) |
| CPU speed limit (Intel) | `IOPMCopyCPUPowerStatus`, the same number as `pmset -g therm` |
| Heat level | `ProcessInfo.thermalState` |
| Charger and battery | The `AppleSmartBattery` IORegistry entry |
| Forced sleeps, Power Nap | `pmset -g log` and `pmset -g custom` |
| Apps | `ps`, grouped by app bundle |
| Spotlight status | `mdfind` |

Some things can't be read by any app: macOS keeps Spotlight's privacy list private, so that Fix List item is a checkbox you tick yourself.

## Contributing

Apple Silicon testing is the most useful thing right now: run it and report your model, whether fans and temperatures appear, and what the sensor names look like. Bug reports and pull requests are welcome.

## License

[MIT](LICENSE) © Prince Nedjoh
