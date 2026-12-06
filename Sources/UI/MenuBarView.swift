import SwiftUI
import AppKit

struct MenuBarLabel: View {
    @ObservedObject var hub: Hub

    var body: some View {
        let temp = hub.hottestCPU.map { " \(Int($0.rounded()))°" } ?? ""
        HStack(spacing: 3) {
            Image(systemName: Brand.logoSymbol)
            Text("\(Int((hub.cpu.total * 100).rounded()))%\(temp)").monospacedDigit()
        }
    }
}

struct MenuBarView: View {
    @ObservedObject var hub: Hub
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ZStack {
            LinearGradient(colors: [Tidy.deep, Tidy.violet, Tidy.blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 12) {
                HStack {
                    Text(Brand.name).font(.system(size: 18, weight: .heavy, design: .rounded))
                    Spacer()
                    MoodFace(load: hub.cpu.total, temp: hub.hottestCPU).scaleEffect(0.55).frame(width: 40, height: 40)
                }
                .foregroundStyle(.white)
                HStack(spacing: 12) {
                    mini(StatRing(value: hub.cpu.total, label: "CPU", size: 72))
                    mini(StatRing(value: hub.memory.usage, label: "RAM", gradient: [Tidy.cyan, Tidy.lilac, Tidy.pink], size: 72))
                    mini(StatRing(value: hub.mainGPU?.utilization ?? 0, label: "GPU", gradient: [Tidy.pink, Tidy.lilac, Tidy.cyan], size: 72))
                }
                HStack(spacing: 10) {
                    chip("thermometer.medium", Fmt.temp(hub.hottestCPU), Tidy.warm)
                    chip("arrow.down", Fmt.rate(hub.network.down), Tidy.cool)
                    chip("arrow.up", Fmt.rate(hub.network.up), Tidy.candy)
                }
                HStack(spacing: 10) {
                    chip(hub.battery.charging ? "bolt.fill" : "battery.75percent",
                         hub.battery.present ? Fmt.percent(hub.battery.level) : "AC", Tidy.fresh)
                    chip("internaldrive.fill", Fmt.bytes(hub.rootVolume?.free ?? 0), Tidy.cool)
                    chip("fanblades.fill", hub.fans.first.map { "\(Int($0.rpm))" } ?? "–", Tidy.warm)
                }
                #if TIDYHACK
                HStack(spacing: 10) {
                    chip("moon.stars.fill", hub.sleep.pc10.map { "PC10 \(Fmt.percent($0))" } ?? "–", Tidy.candy)
                    chip("bolt.fill", hub.package.watts.map { String(format: "%.1f W", $0) } ?? "–", Tidy.warm)
                }
                #endif
                VStack(spacing: 4) {
                    ForEach(hub.processes.prefix(3)) { p in
                        HStack {
                            Text(p.name).lineLimit(1)
                            Spacer()
                            Text("\(Int(p.cpu))%").monospacedDigit()
                        }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                    }
                }
                HStack {
                    ChipButton(title: "Open", symbol: "macwindow", gradient: Tidy.warm) {
                        openWindow(id: "main")
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    Spacer()
                    ChipButton(title: "Quit", symbol: "power", gradient: Tidy.candy) { NSApp.terminate(nil) }
                }
            }
            .padding(16)
        }
        .frame(width: 320)
    }

    private func mini<V: View>(_ v: V) -> some View {
        v.frame(maxWidth: .infinity)
    }

    private func chip(_ s: String, _ t: String, _ g: LinearGradient) -> some View {
        HStack(spacing: 5) {
            Image(systemName: s).foregroundStyle(g)
            Text(t).lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.system(size: 12, weight: .bold, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(Capsule().fill(.white.opacity(0.12)))
    }
}
