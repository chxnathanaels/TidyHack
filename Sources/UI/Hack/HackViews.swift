#if TIDYHACK
import SwiftUI

/// Dashboard strip: P/E summary + sleep state.
struct HackStrip: View {
    @EnvironmentObject var hub: Hub
    @Binding var page: Page

    var body: some View {
        HStack(spacing: 16) {
            Card {
                HStack(spacing: 14) {
                    IconBadge(symbol: "square.grid.3x3.topleft.filled")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hub.hackReady ? "P \(avg(.p)) · E \(avg(.e))" : "Locked")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                        Text("P & E cores").font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.65)
                    }
                    .foregroundStyle(.white)
                }
            }
            .onTapGesture { page = .cores }
            Card {
                HStack(spacing: 14) {
                    IconBadge(symbol: "moon.stars.fill", gradient: Tidy.candy)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hub.sleep.pc10.map { "PC10 \(Fmt.percent($0))" } ?? (hub.sleep.loaded ? "Sleep once" : "No S0ix"))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                        Text("Last sleep").font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.65)
                    }
                    .foregroundStyle(.white)
                }
            }
            .onTapGesture { page = .power }
            Card {
                HStack(spacing: 14) {
                    IconBadge(symbol: "bolt.fill", gradient: Tidy.fresh)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hub.package.watts.map { String(format: "%.1f W", $0) } ?? "–")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                        Text("Package power").font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.65)
                    }
                    .foregroundStyle(.white)
                }
            }
            .onTapGesture { page = .cores }
        }
        .frame(height: 96)
    }

    private func avg(_ k: CoreStat.Kind) -> String {
        let l = hub.cores.filter { $0.kind == k }
        guard !l.isEmpty else { return "–" }
        return Fmt.percent(l.map(\.busy).reduce(0, +) / Double(l.count))
    }
}

struct HybridCoresView: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "P & E Cores", symbol: "square.grid.3x3.topleft.filled")
            if !hub.hackReady {
                LockedCard(checks: hub.powerChecks)
            } else {
                HStack(spacing: 16) {
                    group(.p, title: "Performance", gradient: [Tidy.orange, Tidy.pink, Tidy.lilac])
                    group(.e, title: "Efficiency", gradient: [Tidy.mint, Tidy.cyan, Tidy.lilac])
                }
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Every core").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        CoreBars(values: hub.cores.map(\.busy), kinds: hub.cores.map { $0.kind.rawValue })
                    }
                }
                .frame(height: 180)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 12)], spacing: 12) {
                    ForEach(hub.cores) { c in CoreTile(core: c) }
                }
                PackageCard(pkg: hub.package)
            }
        }
    }

    private func group(_ k: CoreStat.Kind, title: String, gradient: [Color]) -> some View {
        let l = hub.cores.filter { $0.kind == k }
        let busy = l.isEmpty ? 0 : l.map(\.busy).reduce(0, +) / Double(l.count)
        let deep = l.compactMap(\.deepIdle)
        let freq = l.compactMap(\.mhz).filter { $0 > 100 }
        return Card {
            HStack(spacing: 20) {
                StatRing(value: busy, label: title, gradient: gradient, size: 120)
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(l.count) threads").font(.system(size: 16, weight: .heavy, design: .rounded))
                    Label(freq.isEmpty ? "–" : Fmt.mhz(freq.reduce(0, +) / Double(freq.count)), systemImage: "speedometer")
                    Label(deep.isEmpty ? "–" : "\(Fmt.percent(deep.reduce(0, +) / Double(deep.count))) deep idle", systemImage: "moon.zzz.fill")
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            }
        }
        .frame(height: 170)
    }
}

private struct CoreTile: View {
    var core: CoreStat

    var body: some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(core.kind.rawValue)\(core.id)")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(core.kind == .p ? Tidy.warm : Tidy.fresh))
                    Spacer()
                    Text(Fmt.percent(core.busy)).font(.system(size: 14, weight: .heavy, design: .rounded))
                }
                PillBar(value: core.busy, gradient: core.kind == .p ? Tidy.warm : Tidy.fresh, height: 8)
                HStack {
                    Image(systemName: "speedometer")
                    Text(core.mhz.map(Fmt.mhz) ?? "–")
                    Spacer()
                    Image(systemName: "moon.zzz.fill")
                    Text(core.deepIdle.map(Fmt.percent) ?? "–")
                }
                .font(.system(size: 10, weight: .semibold, design: .rounded)).opacity(0.75)
            }
            .foregroundStyle(.white)
        }
        .frame(height: 96)
    }
}

private struct PackageCard: View {
    var pkg: PackageStat

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Package C-states").font(.system(size: 14, weight: .heavy, design: .rounded))
                    Spacer()
                    if let w = pkg.watts { Label(String(format: "%.2f W", w), systemImage: "bolt.fill").font(.system(size: 14, weight: .heavy, design: .rounded)) }
                }
                HStack(alignment: .bottom, spacing: 14) {
                    ForEach(pkg.cstates, id: \.0) { name, v in
                        VStack(spacing: 6) {
                            Text(Fmt.percent(v)).font(.system(size: 12, weight: .bold, design: .rounded))
                            ZStack(alignment: .bottom) {
                                Capsule().fill(.white.opacity(0.1)).frame(width: 28, height: 90)
                                Capsule().fill(name == "PC10" ? Tidy.fresh : Tidy.candy).frame(width: 28, height: max(6, 90 * v))
                            }
                            Text(name).font(.system(size: 11, weight: .heavy, design: .rounded)).opacity(0.7)
                        }
                    }
                }
                .animation(.spring(), value: pkg.cstates.map(\.1))
            }
            .foregroundStyle(.white)
        }
        .frame(height: 200)
    }
}

/// Shown instead of live P/E data when the power stack isn't in place.
struct LockedCard: View {
    var checks: [PowerCheck]
    @State private var wobble = false

    var body: some View {
        Card {
            HStack(spacing: 24) {
                Image(systemName: "lock.fill").font(.system(size: 54, weight: .bold)).foregroundStyle(Tidy.warm)
                    .rotationEffect(.degrees(wobble ? 6 : -6))
                    .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { wobble = true } }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Power setup needed").font(.system(size: 22, weight: .heavy, design: .rounded))
                    ForEach(checks.prefix(4)) { c in
                        HStack(spacing: 8) {
                            Image(systemName: c.ok == true ? "checkmark.circle.fill" : (c.ok == false ? "xmark.circle.fill" : "questionmark.circle"))
                                .foregroundStyle(c.ok == true ? Tidy.mint : Tidy.pink)
                            Text(c.detail).font(.system(size: 13, weight: .semibold, design: .rounded))
                        }
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .frame(height: 200)
    }
}

struct PowerSetupView: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Power Setup", symbol: "moon.stars.fill", gradient: Tidy.candy)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                ForEach(hub.powerChecks) { c in
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                IconBadge(symbol: c.icon, gradient: c.ok == true ? Tidy.fresh : (c.ok == false ? Tidy.warm : Tidy.cool))
                                Spacer()
                                Image(systemName: c.ok == true ? "checkmark.seal.fill" : (c.ok == false ? "xmark.octagon.fill" : "questionmark.circle.fill"))
                                    .font(.system(size: 22)).foregroundStyle(c.ok == true ? Tidy.mint : (c.ok == false ? Tidy.pink : .white.opacity(0.6)))
                            }
                            Text(c.title).font(.system(size: 17, weight: .heavy, design: .rounded))
                            Text(c.detail).font(.system(size: 12, design: .rounded)).opacity(0.7).lineLimit(2)
                        }
                        .foregroundStyle(.white)
                    }
                    .frame(height: 140)
                }
            }
            if hub.sleep.loaded {
                HStack(spacing: 16) {
                    Card { StatRing(value: hub.sleep.pc10 ?? 0, label: "PC10", gradient: [Tidy.mint, Tidy.cyan, Tidy.lilac], size: 130) }
                        .frame(width: 200, height: 190)
                    Card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Still powered at last sleep").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                            if hub.sleep.blockers.isEmpty {
                                Text("Nothing 🎉").foregroundStyle(.white.opacity(0.7)).frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                BubblePack(items: hub.sleep.blockers.enumerated().map { i, b in
                                    BubbleItem(id: b, label: b, detail: "", value: 1, color: [Tidy.pink, Tidy.orange, Tidy.lilac, Tidy.cyan][i % 4])
                                })
                            }
                        }
                    }
                    .frame(height: 190)
                }
            }
        }
    }
}

struct ThinkPadView: View {
    @EnvironmentObject var hub: Hub

    var body: some View {
        let b = hub.battery
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: hub.thinkpad.product, symbol: "laptopcomputer")
            Card {
                HStack(spacing: 20) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.75)).frame(width: 120, height: 80)
                        Circle().fill(Color.red).frame(width: 10, height: 10).offset(x: 46, y: 28)
                            .shadow(color: .red, radius: 6)
                        Text("ThinkPad").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.8))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(hub.thinkpad.vendor) \(hub.thinkpad.product)").font(.system(size: 20, weight: .heavy, design: .rounded))
                        Text(hub.info.cpuBrand).opacity(0.7)
                        Text("Board \(hub.thinkpad.board.isEmpty ? "–" : hub.thinkpad.board) · \(hub.info.modelID)").font(.system(size: 12)).opacity(0.55)
                    }
                    .foregroundStyle(.white)
                }
            }
            .frame(height: 130)
            HStack(spacing: 16) {
                Card { StatRing(value: b.health ?? 0, label: "Health", gradient: [Tidy.mint, Tidy.cyan, Tidy.pink], size: 120) }
                    .frame(width: 190, height: 170)
                VStack(spacing: 16) {
                    HStack(spacing: 16) {
                        Card { BigStat(symbol: "arrow.triangle.2.circlepath", value: "\(b.cycles)", caption: "Cycles") }
                        Card { BigStat(symbol: "battery.100", value: b.maxCapacity > 0 ? "\(b.maxCapacity) mAh" : "–",
                                       caption: "of \(b.designCapacity) design", gradient: Tidy.fresh) }
                    }
                    HStack(spacing: 16) {
                        Card { BigStat(symbol: "thermometer.medium", value: Fmt.temp(b.temperature), caption: "Battery temp", gradient: Tidy.candy) }
                        Card { BigStat(symbol: "building.2.fill", value: b.manufacturer.isEmpty ? "–" : b.manufacturer,
                                       caption: b.deviceName.isEmpty ? "Cell" : b.deviceName, gradient: Tidy.cool) }
                    }
                }
                .frame(height: 170)
            }
            HStack(spacing: 16) {
                Card { BigStat(symbol: "fanblades.fill", value: hub.fans.first.map { "\(Int($0.rpm)) RPM" } ?? "–", caption: "Fan", gradient: Tidy.cool) }
                Card { BigStat(symbol: "bolt.fill", value: hub.package.watts.map { String(format: "%.1f W", $0) } ?? "–", caption: "CPU package") }
                Card { BigStat(symbol: "moon.zzz.fill", value: hub.sleep.pc10.map(Fmt.percent) ?? "–", caption: "PC10 last sleep", gradient: Tidy.candy) }
            }
            .frame(height: 130)
            Text("Read-only. Charge limits and fan control need an EC kext.")
                .font(.system(size: 11, design: .rounded)).foregroundStyle(.white.opacity(0.5))
        }
    }
}
#endif
