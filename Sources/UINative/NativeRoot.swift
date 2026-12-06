#if TIDYHACK
import SwiftUI

enum NPage: String, Hashable, CaseIterable, Identifiable {
    case overview, cpu, memory, storage, network, battery, sensors
    case cores, power, thinkpad
    case cleanup, apps, protection
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .cpu: return "CPU"
        case .memory: return "Memory"
        case .storage: return "Storage"
        case .network: return "Network"
        case .battery: return "Battery"
        case .sensors: return "Sensors"
        case .cores: return "P & E Cores"
        case .power: return "Power Setup"
        case .thinkpad: return "ThinkPad"
        case .cleanup: return "Cleanup"
        case .apps: return "Applications"
        case .protection: return "Protection"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.67percent"
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .storage: return "internaldrive"
        case .network: return "network"
        case .battery: return "battery.75percent"
        case .sensors: return "thermometer.medium"
        case .cores: return "square.grid.3x3"
        case .power: return "moon.zzz"
        case .thinkpad: return "laptopcomputer"
        case .cleanup: return "trash"
        case .apps: return "app.badge.checkmark"
        case .protection: return "checkmark.shield"
        }
    }

    static let monitor: [NPage] = [.overview, .cpu, .memory, .storage, .network, .battery, .sensors]
    static let hack: [NPage] = [.cores, .power, .thinkpad]
    static let maintenance: [NPage] = [.cleanup, .apps, .protection]
}

struct NativeRootView: View {
    @StateObject private var hub = Hub.shared
    @State private var selection: NPage? = .overview

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Monitor") { rows(NPage.monitor) }
                Section("Hackintosh") { rows(NPage.hack) }
                Section("Maintenance") { rows(NPage.maintenance) }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            detail(selection ?? .overview)
                .navigationTitle((selection ?? .overview).title)
        }
        .environmentObject(hub)
        .frame(minWidth: 900, minHeight: 600)
    }

    private func rows(_ pages: [NPage]) -> some View {
        ForEach(pages) { p in Label(p.title, systemImage: p.symbol).tag(p) }
    }

    @ViewBuilder private func detail(_ p: NPage) -> some View {
        switch p {
        case .overview: NOverview()
        case .cpu: NCPU()
        case .memory: NMemory()
        case .storage: NStorage()
        case .network: NNetwork()
        case .battery: NBattery()
        case .sensors: NSensors()
        case .cores: NCores()
        case .power: NPower()
        case .thinkpad: NThinkPad()
        case .cleanup: NCleanup()
        case .apps: NApps()
        case .protection: NProtection()
        }
    }
}

// MARK: - Small shared pieces

/// A titled box with a value gauge, used on the overview grid.
struct NMetric: View {
    var title: String
    var value: Double?          // 0...1, nil = unknown
    var text: String
    var symbol: String

    var body: some View {
        GroupBox {
            HStack(spacing: 14) {
                Gauge(value: value ?? 0, in: 0...1) { Image(systemName: symbol) }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).font(.title2.weight(.semibold)).monospacedDigit()
                    Text(title).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(4)
        }
    }

    private var tint: Color {
        guard let v = value else { return .secondary }
        return v > 0.85 ? .red : (v > 0.6 ? .orange : .accentColor)
    }
}

/// Plain value box without a gauge.
struct NValue: View {
    var title: String
    var text: String
    var symbol: String

    var body: some View {
        GroupBox {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text(title).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(4)
        }
    }
}

struct NSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        GroupBox(label: Text(title).font(.headline)) {
            content.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
        }
    }
}

extension View {
    func nPage() -> some View {
        ScrollView { self.padding(20).frame(maxWidth: .infinity, alignment: .topLeading) }
    }
}
#endif
