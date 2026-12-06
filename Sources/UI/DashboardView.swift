import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var hub: Hub
    @Binding var page: Page

    private let cols = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16),
                        GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            hero
            LazyVGrid(columns: cols, spacing: 16) {
                tile(.cpu) {
                    HStack {
                        StatRing(value: hub.cpu.total, label: "CPU", size: 96)
                        Spacer()
                        Sparkline(values: hub.cpuHistory, color: Tidy.orange, maxValue: 1).frame(width: 70, height: 40)
                    }
                }
                tile(.memory) {
                    HStack {
                        StatRing(value: hub.memory.usage, label: "RAM", gradient: [Tidy.cyan, Tidy.lilac, Tidy.pink], size: 96)
                        Spacer()
                        Sparkline(values: hub.memHistory, color: Tidy.cyan, maxValue: 1).frame(width: 70, height: 40)
                    }
                }
                tile(.sensors) {
                    BigStat(symbol: "thermometer.medium", value: Fmt.temp(hub.hottestCPU), caption: "CPU temp",
                            gradient: LinearGradient(colors: [Tidy.tempColor(hub.hottestCPU), Tidy.pink], startPoint: .top, endPoint: .bottom))
                }
                tile(.cpu) {
                    BigStat(symbol: "cube.transparent.fill",
                            value: hub.mainGPU?.utilization.map(Fmt.percent) ?? "–", caption: "GPU", gradient: Tidy.candy)
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                tile(.network, height: 150) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 14) {
                            Label(Fmt.rate(hub.network.down), systemImage: "arrow.down.circle.fill").foregroundStyle(Tidy.cyan)
                            Label(Fmt.rate(hub.network.up), systemImage: "arrow.up.circle.fill").foregroundStyle(Tidy.pink)
                        }
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        ZStack {
                            Sparkline(values: hub.downHistory, color: Tidy.cyan)
                            Sparkline(values: hub.upHistory, color: Tidy.pink)
                        }
                    }
                }
                tile(.storage, height: 150) {
                    HStack(spacing: 18) {
                        StatRing(value: hub.rootVolume?.usage ?? 0, label: "Disk", gradient: [Tidy.mint, Tidy.cyan, Tidy.lilac], size: 100)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Fmt.bytes(hub.rootVolume?.free ?? 0)).font(.system(size: 24, weight: .heavy, design: .rounded))
                            Text("free").opacity(0.6)
                            if let d = hub.drives.first {
                                HStack(spacing: 6) {
                                    Image(systemName: "heart.fill").foregroundStyle(Tidy.pink)
                                    Text("SSD \(Fmt.percent(d.life))")
                                }
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                            }
                        }
                        .foregroundStyle(.white)
                    }
                }
            }
            LazyVGrid(columns: cols, spacing: 16) {
                tile(.battery) {
                    BigStat(symbol: hub.battery.charging ? "bolt.fill" : "battery.75percent",
                            value: hub.battery.present ? Fmt.percent(hub.battery.level) : "AC",
                            caption: hub.battery.present ? (hub.battery.health.map { "Health \(Fmt.percent($0))" } ?? "Battery") : "No battery",
                            gradient: Tidy.fresh)
                }
                tile(.sensors) {
                    BigStat(symbol: "fanblades.fill", value: hub.fans.first.map { "\(Int($0.rpm))" } ?? "–", caption: "Fan RPM", gradient: Tidy.cool)
                }
                tile(.cleanup) {
                    BigStat(symbol: "sparkles", value: "Tidy", caption: "Clean up junk", gradient: Tidy.candy)
                }
                tile(.protection) {
                    BigStat(symbol: "checkmark.shield.fill", value: "Scan", caption: "Protection", gradient: Tidy.fresh)
                }
            }
            #if TIDYHACK
            HackStrip(page: $page)
            #endif
        }
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Hi, \(hub.info.machineName)").tidyTitle()
                Text("\(hub.info.cpuBrand) · macOS \(hub.info.osVersion)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer()
            MoodFace(load: max(hub.cpu.total, hub.memory.usage * 0.8), temp: hub.hottestCPU)
        }
    }

    private func tile<C: View>(_ target: Page, height: CGFloat = 140, @ViewBuilder _ c: () -> C) -> some View {
        Card { c() }
            .frame(height: height)
            .onTapGesture { page = target }
    }
}

/// A little face that reacts to how busy and hot the Mac is (blinks every few seconds).
struct MoodFace: View {
    var load: Double
    var temp: Double?
    @State private var blink = false
    private let tick = Timer.publish(every: 3.5, on: .main, in: .common).autoconnect()

    private var mood: (String, LinearGradient) {
        let hot = (temp ?? 40) > 85
        if hot || load > 0.85 { return ("face.dashed.fill", LinearGradient(colors: [Tidy.pink, Tidy.orange], startPoint: .top, endPoint: .bottom)) }
        if load > 0.5 { return ("face.smiling", Tidy.warm) }
        return ("face.smiling.inverse", Tidy.fresh)
    }

    var body: some View {
        ZStack {
            Circle().fill(mood.1).frame(width: 64, height: 64)
                .shadow(color: Tidy.pink.opacity(0.5), radius: 12)
            Image(systemName: mood.0).font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                .scaleEffect(y: blink ? 0.1 : 1)
        }
        .onReceive(tick) { _ in
            withAnimation(.easeInOut(duration: 0.1)) { blink = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { withAnimation(.easeInOut(duration: 0.1)) { blink = false } }
        }
    }
}
