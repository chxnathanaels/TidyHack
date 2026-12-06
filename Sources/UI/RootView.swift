import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case dashboard, cpu, memory, storage, network, battery, sensors, cleanup, uninstall, protection
    #if TIDYHACK
    case cores, power, thinkpad
    #endif
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2.fill"
        case .cpu: return "cpu.fill"
        case .memory: return "memorychip.fill"
        case .storage: return "internaldrive.fill"
        case .network: return "wifi"
        case .battery: return "battery.75percent"
        case .sensors: return "thermometer.medium"
        case .cleanup: return "sparkles"
        case .uninstall: return "xmark.bin.fill"
        case .protection: return "hand.raised.fill"
        #if TIDYHACK
        case .cores: return "square.grid.3x3.topleft.filled"
        case .power: return "moon.stars.fill"
        case .thinkpad: return "laptopcomputer"
        #endif
        }
    }

    var title: String {
        switch self {
        case .dashboard: return "Overview"
        case .cpu: return "CPU"
        case .memory: return "Memory"
        case .storage: return "Storage"
        case .network: return "Network"
        case .battery: return "Battery"
        case .sensors: return "Sensors"
        case .cleanup: return "Cleanup"
        case .uninstall: return "Apps"
        case .protection: return "Protection"
        #if TIDYHACK
        case .cores: return "P & E Cores"
        case .power: return "Power Setup"
        case .thinkpad: return "ThinkPad"
        #endif
        }
    }

    var gradient: LinearGradient {
        switch self {
        case .cleanup, .uninstall: return Tidy.candy
        case .protection: return Tidy.fresh
        case .network, .memory: return Tidy.cool
        default: return Tidy.warm
        }
    }
}

struct RootView: View {
    @StateObject private var hub = Hub.shared
    @State private var page: Page = .dashboard

    var body: some View {
        ZStack {
            TidyBackground()
            HStack(spacing: 0) {
                Sidebar(page: $page)
                ScrollView {
                    content
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .id(page)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .opacity))
                }
            }
        }
        .environmentObject(hub)
        .frame(minWidth: 980, minHeight: 680)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: page)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .dashboard: DashboardView(page: $page)
        case .cpu: CPUView()
        case .memory: MemoryView()
        case .storage: StorageView()
        case .network: NetworkView()
        case .battery: BatteryView()
        case .sensors: SensorsView()
        case .cleanup: CleanupView()
        case .uninstall: UninstallerView()
        case .protection: ProtectionView()
        #if TIDYHACK
        case .cores: HybridCoresView()
        case .power: PowerSetupView()
        case .thinkpad: ThinkPadView()
        #endif
        }
    }
}

private struct Sidebar: View {
    @Binding var page: Page
    @State private var hovered: Page?

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Tidy.warm).frame(width: 46, height: 46)
                Image(systemName: Brand.logoSymbol).font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
            }
            .shadow(color: Tidy.pink.opacity(0.6), radius: 10)
            .padding(.top, 18).padding(.bottom, 10)

            ForEach(Page.allCases) { p in
                Button { page = p } label: {
                    ZStack {
                        if page == p {
                            Circle().fill(p.gradient).frame(width: 44, height: 44)
                                .shadow(color: Tidy.pink.opacity(0.5), radius: 8)
                        } else if hovered == p {
                            Circle().fill(.white.opacity(0.12)).frame(width: 44, height: 44)
                        }
                        Image(systemName: p.symbol).font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white.opacity(page == p ? 1 : 0.7))
                    }
                    .frame(width: 48, height: 48)
                    .scaleEffect(hovered == p ? 1.1 : 1)
                }
                .buttonStyle(.plain)
                .help(p.title)
                .onHover { hovered = $0 ? p : (hovered == p ? nil : hovered) }
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: hovered)
            }
            Spacer()
        }
        .frame(width: 76)
        .background(.black.opacity(0.18))
    }
}
