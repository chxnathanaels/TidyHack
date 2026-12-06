import SwiftUI
import AppKit

// MARK: - CPU

struct CPUView: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "CPU", symbol: "cpu.fill")
            HStack(spacing: 16) {
                Card {
                    HStack(spacing: 24) {
                        StatRing(value: hub.cpu.total, label: "Total", size: 150)
                        VStack(alignment: .leading, spacing: 12) {
                            legend("User", hub.cpu.user, Tidy.orange)
                            legend("System", hub.cpu.system, Tidy.pink)
                            legend("Idle", 1 - hub.cpu.total, .white.opacity(0.5))
                        }
                    }
                }
                .frame(height: 200)
                Card {
                    VStack(alignment: .leading) {
                        Text("Last 2 min").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                        Sparkline(values: hub.cpuHistory, color: Tidy.orange, maxValue: 1)
                    }
                }
                .frame(height: 200)
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Cores").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    CoreBars(values: hub.cpu.perCore)
                }
            }
            .frame(height: 170)
            HStack(spacing: 16) {
                Card { BigStat(symbol: "thermometer.medium", value: Fmt.temp(hub.hottestCPU), caption: "Hottest sensor") }.frame(height: 130)
                Card { BigStat(symbol: "cube.transparent.fill", value: hub.mainGPU?.utilization.map(Fmt.percent) ?? "–",
                               caption: hub.mainGPU?.name ?? "GPU", gradient: Tidy.candy) }.frame(height: 130)
                Card { BigStat(symbol: "number", value: "\(hub.info.coreCount)", caption: "Threads", gradient: Tidy.cool) }.frame(height: 130)
            }
            ProcessList(processes: hub.processes)
        }
    }

    private func legend(_ t: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(c).frame(width: 10, height: 10)
            Text(t).opacity(0.7)
            Spacer(minLength: 12)
            Text(Fmt.percent(v)).bold()
        }
        .font(.system(size: 15, design: .rounded))
        .foregroundStyle(.white)
        .frame(width: 160)
    }
}

struct CoreBars: View {
    var values: [Double]
    var kinds: [String]? = nil

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    VStack(spacing: 4) {
                        ZStack(alignment: .bottom) {
                            Capsule().fill(.white.opacity(0.10))
                            Capsule().fill(LinearGradient(colors: [Tidy.heat(v), Tidy.pink], startPoint: .bottom, endPoint: .top))
                                .frame(height: max(6, (geo.size.height - 20) * v.clamped01))
                        }
                        Text(kinds?[safe: i] ?? "\(i)").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: values)
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

struct ProcessList: View {
    var processes: [ProcessUsage]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Busy apps").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                if processes.isEmpty {
                    Text("All calm 😌").foregroundStyle(.white.opacity(0.6))
                }
                ForEach(processes) { p in
                    HStack {
                        Text(p.name).lineLimit(1)
                        Spacer()
                        PillBar(value: min(1, p.cpu / 100), height: 8).frame(width: 120)
                        Text("\(Int(p.cpu))%").frame(width: 46, alignment: .trailing).monospacedDigit()
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                }
            }
        }
    }
}

// MARK: - Memory

struct MemoryView: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        let m = hub.memory
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Memory", symbol: "memorychip.fill", gradient: Tidy.cool)
            HStack(spacing: 16) {
                Card {
                    HStack(spacing: 24) {
                        StatRing(value: m.usage, label: Fmt.bytes(m.used), gradient: [Tidy.cyan, Tidy.lilac, Tidy.pink], size: 150)
                        VStack(alignment: .leading, spacing: 10) {
                            row("App", m.app, Tidy.cyan)
                            row("Wired", m.wired, Tidy.orange)
                            row("Compressed", m.compressed, Tidy.pink)
                            row("Cached", m.cached, Tidy.lilac)
                        }
                    }
                }
                .frame(height: 210)
                VStack(spacing: 16) {
                    Card { BigStat(symbol: pressureSymbol(m.pressureLevel), value: pressureText(m.pressureLevel), caption: "Pressure",
                                   gradient: m.pressureLevel > 1 ? Tidy.warm : Tidy.fresh) }
                    Card { BigStat(symbol: "arrow.left.arrow.right", value: Fmt.bytes(m.swapUsed), caption: "Swap", gradient: Tidy.candy) }
                }
                .frame(width: 220, height: 210)
            }
            Card { Sparkline(values: hub.memHistory, color: Tidy.cyan, maxValue: 1) }.frame(height: 150)
        }
    }

    private func row(_ t: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(c).frame(width: 10, height: 10)
            Text(t).opacity(0.7)
            Spacer(minLength: 12)
            Text(Fmt.bytes(v)).bold()
        }
        .font(.system(size: 14, design: .rounded)).foregroundStyle(.white).frame(width: 200)
    }

    private func pressureText(_ l: Int) -> String { l >= 4 ? "High" : (l >= 2 ? "Medium" : "Low") }
    private func pressureSymbol(_ l: Int) -> String { l >= 4 ? "exclamationmark.triangle.fill" : (l >= 2 ? "gauge.medium" : "leaf.fill") }
}

// MARK: - Storage (bubbles + SSD health)

struct StorageView: View {
    @EnvironmentObject var hub: Hub
    @State private var items: [StorageItem] = []
    @State private var scanning = false

    private let palette: [Color] = [Tidy.pink, Tidy.orange, Tidy.lilac, Tidy.cyan, Tidy.mint, Tidy.violet]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Storage", symbol: "internaldrive.fill")
            HStack(spacing: 16) {
                ForEach(hub.volumes) { v in
                    Card {
                        HStack(spacing: 16) {
                            StatRing(value: v.usage, label: v.name, gradient: [Tidy.mint, Tidy.cyan, Tidy.lilac], size: 100)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(Fmt.bytes(v.free)).font(.system(size: 22, weight: .heavy, design: .rounded))
                                Text("free of \(Fmt.bytes(v.total))").font(.system(size: 12, design: .rounded)).opacity(0.6)
                            }
                            .foregroundStyle(.white)
                        }
                    }
                    .frame(height: 140)
                }
            }
            ForEach(hub.drives) { d in DriveCard(d: d) }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Space Lens").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        Spacer()
                        ChipButton(title: scanning ? "Scanning…" : "Scan home", symbol: "sparkle.magnifyingglass", gradient: Tidy.warm) { scan() }
                            .disabled(scanning)
                    }
                    if items.isEmpty && !scanning {
                        Text("Tap scan to see what's using space").foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        BubblePack(items: items.enumerated().map { i, it in
                            BubbleItem(id: it.id, label: it.name, detail: Fmt.bytes(it.size), value: it.size, color: palette[i % palette.count])
                        }) { b in
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: b.id)])
                        }
                    }
                }
            }
            .frame(height: 420)
        }
    }

    private func scan() {
        scanning = true
        items = []
        DispatchQueue.global(qos: .userInitiated).async {
            StorageScanner.scanHome { item in
                DispatchQueue.main.async { withAnimation(.spring()) { items.append(item) } }
            }
            DispatchQueue.main.async { scanning = false }
        }
    }
}

struct DriveCard: View {
    var d: DriveHealth

    var body: some View {
        Card {
            HStack(spacing: 20) {
                StatRing(value: d.life, label: "Life", gradient: [Tidy.mint, Tidy.cyan, Tidy.pink], size: 110)
                VStack(alignment: .leading, spacing: 10) {
                    Text(d.model).font(.system(size: 16, weight: .heavy, design: .rounded))
                    HStack(spacing: 18) {
                        mini("thermometer.medium", "\(d.temperature)°")
                        mini("square.and.pencil", Fmt.bytes(d.written, decimals: 1))
                        mini("clock.fill", "\(d.powerOnHours) h")
                        mini("power", "\(d.powerCycles)")
                        mini(d.warning == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill", d.warning == 0 ? "OK" : "Warn")
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .frame(height: 150)
    }

    private func mini(_ s: String, _ v: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: s).foregroundStyle(Tidy.warm)
            Text(v).font(.system(size: 13, weight: .bold, design: .rounded))
        }
    }
}

// MARK: - Network

struct NetworkView: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Network", symbol: "wifi", gradient: Tidy.cool)
            HStack(spacing: 16) {
                Card { BigStat(symbol: "arrow.down.circle.fill", value: Fmt.rate(hub.network.down), caption: "Download", gradient: Tidy.cool) }
                Card { BigStat(symbol: "arrow.up.circle.fill", value: Fmt.rate(hub.network.up), caption: "Upload", gradient: Tidy.candy) }
                Card { BigStat(symbol: "network", value: hub.network.ip, caption: hub.network.interface, gradient: Tidy.fresh) }
            }
            .frame(height: 140)
            Card {
                ZStack {
                    Sparkline(values: hub.downHistory, color: Tidy.cyan)
                    Sparkline(values: hub.upHistory, color: Tidy.pink)
                }
            }
            .frame(height: 220)
            HStack(spacing: 16) {
                Card { BigStat(symbol: "tray.and.arrow.down.fill", value: Fmt.bytes(hub.network.totalDown), caption: "Received since boot", gradient: Tidy.cool) }
                Card { BigStat(symbol: "tray.and.arrow.up.fill", value: Fmt.bytes(hub.network.totalUp), caption: "Sent since boot", gradient: Tidy.candy) }
            }
            .frame(height: 130)
        }
    }
}

// MARK: - Battery

struct BatteryView: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        let b = hub.battery
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Battery", symbol: "battery.75percent", gradient: Tidy.fresh)
            if !b.present {
                Card { BigStat(symbol: "powerplug.fill", value: "On AC power", caption: "No battery found") }.frame(height: 140)
            } else {
                HStack(spacing: 16) {
                    Card {
                        HStack(spacing: 24) {
                            ZStack {
                                StatRing(value: b.level, label: b.charging ? "Charging" : (b.pluggedIn ? "Plugged" : "Battery"),
                                         gradient: [Tidy.mint, Tidy.cyan, Tidy.lilac], size: 150)
                                if b.charging {
                                    Image(systemName: "bolt.fill").font(.system(size: 18, weight: .black)).foregroundStyle(Tidy.orange)
                                        .offset(y: -58)
                                }
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Text(Fmt.duration(minutes: b.minutesLeft)).font(.system(size: 26, weight: .heavy, design: .rounded))
                                Text(b.pluggedIn ? "until full" : "left").opacity(0.6)
                            }
                            .foregroundStyle(.white)
                        }
                    }
                    .frame(height: 210)
                    Card { StatRing(value: b.health ?? 0, label: "Health", gradient: [Tidy.orange, Tidy.pink, Tidy.lilac], size: 150) }
                        .frame(width: 220, height: 210)
                }
                HStack(spacing: 16) {
                    Card { BigStat(symbol: "arrow.triangle.2.circlepath", value: "\(b.cycles)", caption: "Cycles") }
                    Card { BigStat(symbol: "thermometer.medium", value: Fmt.temp(b.temperature), caption: "Temperature", gradient: Tidy.candy) }
                    Card { BigStat(symbol: "bolt.horizontal.fill", value: b.watts.map { String(format: "%.1f W", abs($0)) } ?? "–",
                                   caption: (b.watts ?? 0) < 0 ? "Using" : "Charging power", gradient: Tidy.cool) }
                    Card { BigStat(symbol: "battery.100", value: b.maxCapacity > 0 ? "\(b.maxCapacity)" : "–",
                                   caption: "mAh of \(b.designCapacity)", gradient: Tidy.fresh) }
                }
                .frame(height: 130)
            }
        }
    }
}

// MARK: - Sensors

struct SensorsView: View {
    @EnvironmentObject var hub: Hub
    private let cols = [GridItem(.adaptive(minimum: 150), spacing: 14)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Sensors", symbol: "thermometer.medium")
            Card {
                VStack(alignment: .leading) {
                    Text("Hottest CPU").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                    Sparkline(values: hub.tempHistory, color: Tidy.orange)
                }
            }
            .frame(height: 150)
            if !hub.fans.isEmpty {
                HStack(spacing: 16) {
                    ForEach(hub.fans) { f in
                        Card {
                            HStack(spacing: 16) {
                                SpinningFan(rpm: f.rpm)
                                VStack(alignment: .leading) {
                                    Text("\(Int(f.rpm))").font(.system(size: 26, weight: .heavy, design: .rounded))
                                    Text("RPM · fan \(f.id + 1)").opacity(0.6)
                                }
                                .foregroundStyle(.white)
                            }
                        }
                        .frame(height: 120)
                    }
                }
            }
            if hub.sensors.isEmpty {
                Card { BigStat(symbol: "questionmark.circle", value: "No sensors", caption: "This Mac didn't report temperatures") }.frame(height: 130)
            }
            ForEach(Sensor.Group.allCases, id: \.self) { g in
                let list = hub.sensors.filter { $0.group == g }
                if !list.isEmpty {
                    Text(g.rawValue).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(list) { s in
                            Card(padding: 12) {
                                HStack {
                                    Circle().fill(Tidy.tempColor(s.value)).frame(width: 12, height: 12)
                                        .shadow(color: Tidy.tempColor(s.value), radius: 4)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Fmt.temp(s.value)).font(.system(size: 20, weight: .heavy, design: .rounded))
                                        Text(s.name).font(.system(size: 11, weight: .semibold, design: .rounded)).opacity(0.6).lineLimit(1)
                                    }
                                    .foregroundStyle(.white)
                                }
                            }
                            .frame(height: 70)
                        }
                    }
                }
            }
        }
    }
}

struct SpinningFan: View {
    var rpm: Double
    @State private var spin = false

    var body: some View {
        // One turn per (60 / visual rpm) s; capped so it reads as "fast" without strobing.
        let turn = rpm > 50 ? max(0.25, 60 / min(rpm / 10, 240)) : 0
        Image(systemName: "fanblades.fill")
            .font(.system(size: 40, weight: .bold))
            .foregroundStyle(Tidy.cool)
            .rotationEffect(.degrees(spin ? 360 : 0))
            .animation(turn > 0 ? .linear(duration: turn).repeatForever(autoreverses: false) : .default, value: spin)
            .frame(width: 56, height: 56)
            .onAppear { spin = turn > 0 }
    }
}
