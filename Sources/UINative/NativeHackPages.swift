#if TIDYHACK
import SwiftUI
import Charts

// MARK: - P & E cores

struct NCores: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !hub.hackReady {
                NSection(title: "Not available yet") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Per-core data needs the full power setup. Missing items:").foregroundStyle(.secondary)
                        ForEach(hub.powerChecks.filter { $0.ok != true }) { c in NCheckRow(check: c) }
                    }
                }
            } else {
                HStack(spacing: 12) {
                    summary(.p, "Performance cores")
                    summary(.e, "Efficiency cores")
                    NValue(title: "Package power", text: hub.package.watts.map { String(format: "%.2f W", $0) } ?? "–", symbol: "bolt")
                }
                NSection(title: "Load per thread") {
                    Chart(hub.cores) { c in
                        BarMark(x: .value("Thread", "\(c.kind.rawValue)\(c.id)"), y: .value("Load", c.busy))
                            .foregroundStyle(by: .value("Type", c.kind == .p ? "P-core" : "E-core"))
                    }
                    .chartYScale(domain: 0...1)
                    .frame(height: 160)
                }
                NSection(title: "Threads") {
                    Table(hub.cores) {
                        TableColumn("Thread") { c in Text("\(c.kind.rawValue)\(c.id)").font(.system(.body, design: .monospaced)) }.width(70)
                        TableColumn("Type") { c in Text(c.kind == .p ? "Performance" : "Efficiency") }.width(110)
                        TableColumn("Load") { c in Text(Fmt.percent(c.busy)).monospacedDigit() }.width(60)
                        TableColumn("Frequency") { c in Text(c.mhz.map(Fmt.mhz) ?? "–").monospacedDigit() }.width(90)
                        TableColumn("Deep idle (C6+C7)") { c in Text(c.deepIdle.map(Fmt.percent) ?? "–").monospacedDigit() }
                    }
                    .frame(height: 320)
                }
                NSection(title: "Package C-states") {
                    Chart(hub.package.cstates, id: \.0) { name, v in
                        BarMark(x: .value("State", name), y: .value("Residency", v))
                    }
                    .chartYScale(domain: 0...1)
                    .frame(height: 150)
                }
            }
        }
        .nPage()
    }

    private func summary(_ k: CoreStat.Kind, _ title: String) -> some View {
        let l = hub.cores.filter { $0.kind == k }
        let busy = l.isEmpty ? 0 : l.map(\.busy).reduce(0, +) / Double(l.count)
        let f = l.compactMap(\.mhz).filter { $0 > 100 }
        let freq = f.isEmpty ? "–" : Fmt.mhz(f.reduce(0, +) / Double(f.count))
        return NMetric(title: "\(title) · \(l.count) threads · \(freq)", value: busy, text: Fmt.percent(busy), symbol: "cpu")
    }
}

struct NCheckRow: View {
    var check: PowerCheck

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: check.ok == true ? "checkmark.circle.fill" : (check.ok == false ? "xmark.circle.fill" : "questionmark.circle"))
                .foregroundStyle(check.ok == true ? .green : (check.ok == false ? .red : .secondary))
            Text(check.title).frame(width: 120, alignment: .leading)
            Text(check.detail).foregroundStyle(.secondary)
            Spacer()
        }
    }
}

// MARK: - Power setup

struct NPower: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            NSection(title: "Checklist") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(hub.powerChecks) { c in NCheckRow(check: c) }
                }
            }
            if hub.sleep.loaded {
                NSection(title: "Last sleep (S0ixStandby)") {
                    Form {
                        LabeledContent("Sleep type", value: hub.sleep.lastSleepType.map { $0 == 7 ? "Deep Idle (7)" : "\($0)" } ?? "–")
                        LabeledContent("PC10 residency", value: hub.sleep.pc10.map(Fmt.percent) ?? "–")
                        LabeledContent("PC2 residency", value: hub.sleep.pc2.map(Fmt.percent) ?? "–")
                        LabeledContent("SLP_S0 residency", value: hub.sleep.residencyUs.map { "\(Int($0)) µs" } ?? "–")
                    }
                }
                NSection(title: "Still powered at the last sleep") {
                    if hub.sleep.blockers.isEmpty {
                        Text("None").foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(hub.sleep.blockers, id: \.self) { b in
                                Label(b, systemImage: "bolt.horizontal").font(.system(.body, design: .monospaced))
                            }
                        }
                    }
                }
            }
        }
        .nPage()
    }
}

// MARK: - ThinkPad

struct NThinkPad: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        let b = hub.battery
        VStack(alignment: .leading, spacing: 16) {
            NSection(title: "System") {
                Form {
                    LabeledContent("Model", value: "\(hub.thinkpad.vendor) \(hub.thinkpad.product)")
                    LabeledContent("Board", value: hub.thinkpad.board.isEmpty ? "–" : hub.thinkpad.board)
                    LabeledContent("Processor", value: hub.info.cpuBrand)
                    LabeledContent("Memory", value: Fmt.bytes(hub.info.memory, decimals: 0))
                    LabeledContent("SMBIOS", value: hub.info.modelID)
                    LabeledContent("macOS", value: hub.info.osVersion)
                }
            }
            NSection(title: "Battery") {
                Form {
                    LabeledContent("Health", value: b.health.map(Fmt.percent) ?? "–")
                    LabeledContent("Cycle count", value: "\(b.cycles)")
                    LabeledContent("Capacity", value: b.maxCapacity > 0 ? "\(b.maxCapacity) of \(b.designCapacity) mAh" : "–")
                    LabeledContent("Temperature", value: b.temperature.map { String(format: "%.1f °C", $0) } ?? "–")
                    LabeledContent("Manufacturer", value: b.manufacturer.isEmpty ? "–" : b.manufacturer)
                }
            }
            NSection(title: "Thermals & power") {
                Form {
                    LabeledContent("CPU temperature", value: hub.hottestCPU.map { String(format: "%.0f °C", $0) } ?? "–")
                    LabeledContent("Fan", value: hub.fans.first.map { "\(Int($0.rpm)) RPM" } ?? "–")
                    LabeledContent("Package power", value: hub.package.watts.map { String(format: "%.2f W", $0) } ?? "–")
                    LabeledContent("Last sleep PC10", value: hub.sleep.pc10.map(Fmt.percent) ?? "–")
                }
            }
            Text("Read-only. Charge thresholds and fan control need an embedded-controller kext.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .nPage()
    }
}
#endif
