<p align="center"><img src="icon.png" width="128"></p>

# TidyHack

TidyMac for OpenCore hackintoshes on Intel **Alder / Raptor Lake** laptops (built and tested around a ThinkPad T14 Gen 4,
i5-1345U). Same monitoring and maintenance features as TidyMac, in a plain native macOS interface (standard controls, Swift Charts, system colors, follows light/dark mode), plus three pages for the hackintosh power stack. **Intel (x86_64) only**, macOS 13+.

## Hackintosh pages

| Page | What it shows | Needs |
|---|---|---|
| **P & E Cores** | Load, effective frequency (APERF/MPERF) and deep-idle (core C6+C7) per P-core and E-core thread; package C-states PC2…PC10 and package watts | IntelHybridCores (P/E masks from `debug.hc_stat`), macOS `pmtelemetry_cpu` IOReport group, XCPM, an **Ice Lake** CPUID spoof |
| **Power Setup** | Checklist: XCPM, CPU spoof (Comet/Coffee Lake caps cores at C6), IntelHybridCores, telemetry, S0ixStandby, PC10 in last sleep, real S0ix (SLP_S0), and bubbles of what stayed powered at the last sleep | [S0ixStandby](https://github.com/labrouss/S0ixStandby) for the sleep results |
| **ThinkPad** | Read-only Vantage-style view: model (from OpenCore's `oem-product` if exposed), battery health, cycles, design vs actual capacity, cell maker, temperatures, fan, package power, last-sleep PC10 | — |

The P & E page stays **locked** (and lists what's missing) until the power stack is in place, because without it the
numbers are meaningless. No kext of its own: everything is read from sysctls, IORegistry and IOReport. Charge limits
and fan control are not included (they need an embedded-controller kext).

## Install

1. Download `release/TidyHack.zip`, unzip, and move **TidyHack.app** to Applications.
2. The app is ad-hoc signed (no paid Apple Developer account), so the first time: right-click → **Open** → **Open**.
   If macOS still blocks it: `xattr -dr com.apple.quarantine /Applications/TidyHack.app`
3. Optional: System Settings → Privacy & Security → **Full Disk Access** → add TidyHack. Without it, some
   cleanup/uninstall items (Trash, app containers) and the privacy checks are skipped.

## What's inside

| | |
|---|---|
| Overview | Bento dashboard: CPU, RAM, GPU, temperature, network, disk, SSD health, battery, fans |
| Menu bar | CPU % + temperature in the menu bar, a mini dashboard on click |
| CPU / Memory | Per-core load, user/system split, top apps, memory breakdown, pressure, swap |
| Storage | Volume usage, **NVMe SMART** (life left, temperature, data written, power-on hours), Space Lens bubbles |
| Network | Live up/down, totals, local IP |
| Battery | Charge, health (max vs design capacity), cycles, temperature, live watts |
| Sensors | Every temperature sensor the Mac exposes (SMC on Intel, HID sensors on Apple silicon), fan RPM |
| Cleanup | Caches, logs, Xcode junk, old installers, Trash (moved to Trash, never deleted outright, except emptying Trash) |
| Apps | Uninstaller that also finds leftovers in ~/Library by bundle ID |
| Protection | Basic heuristic scan: login items running unsigned code, fake `com.apple.*` agents, known adware names, apps with broken signatures. **Not a full antivirus.** |
| Widget | Small/medium WidgetKit widget (CPU, RAM, temp, battery, disk) |

**Widget note:** WidgetKit extensions normally need a real Apple Developer signature and App Group. With ad-hoc
signing the widget may not appear in the widget gallery, or may show placeholder data. Everything else works without it.

## Build

```
brew install xcodegen
xcodegen generate
xcodebuild -project TidyHack.xcodeproj -scheme TidyHack -configuration Release -destination 'generic/platform=macOS' build
```
CI (`.github/workflows/build.yml`) builds every push to `main` and commits `release/TidyHack.zip`.

## Credits

Data-source techniques (SMC user client, Apple silicon HID sensors, `IONVMeSMARTInterface`, `IOAccelerator`
statistics) follow the approach of [Stats](https://github.com/exelban/stats) (MIT). No code from CleanMyMac,
iStat or Lenovo Vantage is used; the look is inspired by them.
