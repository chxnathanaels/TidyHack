#if TIDYHACK
import SwiftUI
import Charts
import AppKit

private struct Point: Identifiable {
    var id: Int
    var value: Double
    var series: String
}

private func points(_ a: [Double], _ series: String) -> [Point] {
    a.enumerated().map { Point(id: $0.offset, value: $0.element, series: series) }
}

/// Line chart of recent samples (2 s apart).
private struct HistoryChart: View {
    var series: [(String, [Double])]
    var yMax: Double? = nil
    var format: (Double) -> String

    var body: some View {
        let all = series.flatMap { points($0.1, $0.0) }
        Chart(all) { p in
            LineMark(x: .value("Sample", p.id), y: .value("Value", p.value))
                .foregroundStyle(by: .value("Series", p.series))
                .interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden)
        .chartYScale(domain: 0...(yMax ?? max(all.map(\.value).max() ?? 1, 0.0001)))
        .chartYAxis {
            AxisMarks(position: .leading) { v in
                AxisGridLine()
                AxisValueLabel { if let d = v.as(Double.self) { Text(format(d)) } }
            }
        }
        .chartLegend(series.count > 1 ? .visible : .hidden)
        .frame(height: 160)
    }
}

// MARK: - Overview

struct NOverview: View {
    @EnvironmentObject var hub: Hub
    private let cols = [GridItem(.adaptive(minimum: 210), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hub.info.cpuBrand).font(.headline)
                Text("\(hub.info.modelID) · macOS \(hub.info.osVersion) · \(Fmt.bytes(hub.info.memory, decimals: 0)) RAM")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: cols, spacing: 12) {
                NMetric(title: "CPU", value: hub.cpu.total, text: Fmt.percent(hub.cpu.total), symbol: "cpu")
                NMetric(title: "Memory", value: hub.memory.usage, text: Fmt.percent(hub.memory.usage), symbol: "memorychip")
                NMetric(title: hub.mainGPU?.name ?? "GPU", value: hub.mainGPU?.utilization,
                        text: hub.mainGPU?.utilization.map(Fmt.percent) ?? "–", symbol: "display")
                NMetric(title: "CPU temperature", value: hub.hottestCPU.map { ($0 / 100).clamped01 },
                        text: hub.hottestCPU.map { "\(Int($0.rounded())) °C" } ?? "–", symbol: "thermometer.medium")
                NMetric(title: "Startup disk", value: hub.rootVolume?.usage,
                        text: "\(Fmt.bytes(hub.rootVolume?.free ?? 0)) free", symbol: "internaldrive")
                NMetric(title: "Battery", value: hub.battery.present ? hub.battery.level : nil,
                        text: hub.battery.present ? Fmt.percent(hub.battery.level) : "AC", symbol: hub.battery.charging ? "bolt.fill" : "battery.75percent")
                NValue(title: "Network ↓ / ↑", text: "\(Fmt.rate(hub.network.down)) / \(Fmt.rate(hub.network.up))", symbol: "network")
                NValue(title: "Package power", text: hub.package.watts.map { String(format: "%.2f W", $0) } ?? "–", symbol: "bolt")
                NValue(title: "Last sleep", text: hub.sleep.pc10.map { "PC10 \(Fmt.percent($0))" } ?? (hub.sleep.loaded ? "Not measured" : "S0ixStandby missing"), symbol: "moon.zzz")
                NValue(title: "SSD life", text: hub.drives.first.map { Fmt.percent($0.life) } ?? "–", symbol: "heart.text.square")
                NValue(title: "Fan", text: hub.fans.first.map { "\(Int($0.rpm)) RPM" } ?? "–", symbol: "fanblades")
            }
            NSection(title: "CPU load") {
                HistoryChart(series: [("CPU", hub.cpuHistory)], yMax: 1, format: { Fmt.percent($0) })
            }
        }
        .nPage()
    }
}

// MARK: - CPU

struct NCPU: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                NMetric(title: "Total", value: hub.cpu.total, text: Fmt.percent(hub.cpu.total), symbol: "cpu")
                NValue(title: "User", text: Fmt.percent(hub.cpu.user), symbol: "person")
                NValue(title: "System", text: Fmt.percent(hub.cpu.system), symbol: "gearshape")
                NValue(title: "Threads", text: "\(hub.info.coreCount)", symbol: "number")
            }
            NSection(title: "History") {
                HistoryChart(series: [("CPU", hub.cpuHistory)], yMax: 1, format: { Fmt.percent($0) })
            }
            NSection(title: "Per thread") {
                Chart(Array(hub.cpu.perCore.enumerated()), id: \.offset) { i, v in
                    BarMark(x: .value("Thread", "\(i)"), y: .value("Load", v))
                }
                .chartYScale(domain: 0...1)
                .frame(height: 140)
            }
            NSection(title: "Top processes") {
                NProcessTable(processes: hub.processes)
            }
        }
        .nPage()
    }
}

struct NProcessTable: View {
    var processes: [ProcessUsage]

    var body: some View {
        Table(processes) {
            TableColumn("Process", value: \.name)
            TableColumn("PID") { p in Text("\(p.pid)").monospacedDigit() }.width(60)
            TableColumn("CPU") { p in Text(String(format: "%.1f%%", p.cpu)).monospacedDigit() }.width(70)
        }
        .frame(height: 190)
    }
}

// MARK: - Memory

struct NMemory: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        let m = hub.memory
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                NMetric(title: "Used of \(Fmt.bytes(m.total, decimals: 0))", value: m.usage, text: Fmt.bytes(m.used), symbol: "memorychip")
                NValue(title: "Pressure", text: m.pressureLevel >= 4 ? "Critical" : (m.pressureLevel >= 2 ? "Warning" : "Normal"), symbol: "gauge.medium")
                NValue(title: "Swap used", text: Fmt.bytes(m.swapUsed), symbol: "arrow.left.arrow.right")
            }
            NSection(title: "Breakdown") {
                Form {
                    LabeledContent("App memory", value: Fmt.bytes(m.app))
                    LabeledContent("Wired", value: Fmt.bytes(m.wired))
                    LabeledContent("Compressed", value: Fmt.bytes(m.compressed))
                    LabeledContent("Cached files", value: Fmt.bytes(m.cached))
                    LabeledContent("Free", value: Fmt.bytes(m.free))
                }
            }
            NSection(title: "History") {
                HistoryChart(series: [("Memory", hub.memHistory)], yMax: 1, format: { Fmt.percent($0) })
            }
        }
        .nPage()
    }
}

// MARK: - Storage

struct NStorage: View {
    @EnvironmentObject var hub: Hub
    @State private var items: [StorageItem] = []
    @State private var scanning = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            NSection(title: "Volumes") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(hub.volumes) { v in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(v.name).font(.body.weight(.medium))
                                Spacer()
                                Text("\(Fmt.bytes(v.free)) free of \(Fmt.bytes(v.total))").foregroundStyle(.secondary).monospacedDigit()
                            }
                            ProgressView(value: v.usage)
                        }
                    }
                }
            }
            ForEach(hub.drives) { d in
                NSection(title: d.model) {
                    Form {
                        LabeledContent("Life remaining", value: Fmt.percent(d.life))
                        LabeledContent("Temperature", value: "\(d.temperature) °C")
                        LabeledContent("Data written", value: Fmt.bytes(d.written))
                        LabeledContent("Data read", value: Fmt.bytes(d.read))
                        LabeledContent("Power-on hours", value: "\(d.powerOnHours)")
                        LabeledContent("Power cycles", value: "\(d.powerCycles)")
                        LabeledContent("Unsafe shutdowns", value: "\(d.unsafeShutdowns)")
                        LabeledContent("Media errors", value: "\(d.mediaErrors)")
                        LabeledContent("Critical warning", value: d.warning == 0 ? "None" : "0x\(String(d.warning, radix: 16))")
                    }
                }
            }
            NSection(title: "Home folder") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button(scanning ? "Scanning…" : "Calculate sizes") { scan() }.disabled(scanning)
                        if scanning { ProgressView().controlSize(.small) }
                    }
                    let maxSize = items.map(\.size).max() ?? 1
                    ForEach(items.sorted { $0.size > $1.size }) { it in
                        HStack {
                            Text(it.name).frame(width: 160, alignment: .leading).lineLimit(1)
                            ProgressView(value: it.size / maxSize)
                            Text(Fmt.bytes(it.size)).monospacedDigit().frame(width: 90, alignment: .trailing)
                            Button { NSWorkspace.shared.activateFileViewerSelecting([it.url]) } label: { Image(systemName: "magnifyingglass") }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .nPage()
    }

    private func scan() {
        scanning = true
        items = []
        DispatchQueue.global(qos: .userInitiated).async {
            StorageScanner.scanHome { item in DispatchQueue.main.async { items.append(item) } }
            DispatchQueue.main.async { scanning = false }
        }
    }
}

// MARK: - Network

struct NNetwork: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                NValue(title: "Download", text: Fmt.rate(hub.network.down), symbol: "arrow.down")
                NValue(title: "Upload", text: Fmt.rate(hub.network.up), symbol: "arrow.up")
                NValue(title: hub.network.interface, text: hub.network.ip, symbol: "network")
            }
            NSection(title: "Throughput") {
                HistoryChart(series: [("Download", hub.downHistory), ("Upload", hub.upHistory)], format: { Fmt.rate($0) })
            }
            NSection(title: "Since boot") {
                Form {
                    LabeledContent("Received", value: Fmt.bytes(hub.network.totalDown))
                    LabeledContent("Sent", value: Fmt.bytes(hub.network.totalUp))
                }
            }
        }
        .nPage()
    }
}

// MARK: - Battery

struct NBattery: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        let b = hub.battery
        VStack(alignment: .leading, spacing: 16) {
            if !b.present {
                NValue(title: "Power", text: "No battery found", symbol: "powerplug")
            } else {
                HStack(spacing: 12) {
                    NMetric(title: b.charging ? "Charging" : (b.pluggedIn ? "On AC" : "On battery"), value: b.level, text: Fmt.percent(b.level), symbol: "battery.75percent")
                    NMetric(title: "Health", value: b.health, text: b.health.map(Fmt.percent) ?? "–", symbol: "heart")
                    NValue(title: b.pluggedIn ? "Until full" : "Remaining", text: Fmt.duration(minutes: b.minutesLeft), symbol: "clock")
                }
                NSection(title: "Details") {
                    Form {
                        LabeledContent("Cycle count", value: "\(b.cycles)")
                        LabeledContent("Full charge capacity", value: b.maxCapacity > 0 ? "\(b.maxCapacity) mAh" : "–")
                        LabeledContent("Design capacity", value: b.designCapacity > 0 ? "\(b.designCapacity) mAh" : "–")
                        LabeledContent("Temperature", value: b.temperature.map { String(format: "%.1f °C", $0) } ?? "–")
                        LabeledContent("Voltage", value: b.voltage.map { String(format: "%.2f V", $0) } ?? "–")
                        LabeledContent("Current", value: b.amperage.map { String(format: "%.2f A", $0) } ?? "–")
                        LabeledContent("Power", value: b.watts.map { String(format: "%.1f W", $0) } ?? "–")
                        LabeledContent("Manufacturer", value: b.manufacturer.isEmpty ? "–" : b.manufacturer)
                        LabeledContent("Cell", value: b.deviceName.isEmpty ? "–" : b.deviceName)
                    }
                }
            }
        }
        .nPage()
    }
}

// MARK: - Sensors

struct NSensors: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            NSection(title: "Hottest CPU sensor") {
                HistoryChart(series: [("°C", hub.tempHistory)], format: { "\(Int($0))°" })
            }
            if !hub.fans.isEmpty {
                NSection(title: "Fans") {
                    Form {
                        ForEach(hub.fans) { f in
                            LabeledContent("Fan \(f.id + 1)", value: "\(Int(f.rpm)) RPM (\(Int(f.min))–\(Int(f.max)))")
                        }
                    }
                }
            }
            NSection(title: "Temperatures") {
                if hub.sensors.isEmpty {
                    Text("No temperature sensors reported.").foregroundStyle(.secondary)
                } else {
                    Table(hub.sensors) {
                        TableColumn("Sensor", value: \.name)
                        TableColumn("Group") { s in Text(s.group.rawValue) }.width(80)
                        TableColumn("Key") { s in Text(s.key).font(.system(.body, design: .monospaced)) }.width(70)
                        TableColumn("Value") { s in
                            Text(String(format: "%.1f °C", s.value)).monospacedDigit()
                                .foregroundStyle(s.value > 90 ? .red : (s.value > 75 ? .orange : .primary))
                        }
                        .width(80)
                    }
                    .frame(minHeight: 300)
                }
            }
        }
        .nPage()
    }
}
#endif
