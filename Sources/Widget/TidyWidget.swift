import WidgetKit
import SwiftUI

struct TidyEntry: TimelineEntry {
    let date: Date
    let snap: TidySnapshot
    let live: Bool
}

struct TidyProvider: TimelineProvider {
    func placeholder(in context: Context) -> TidyEntry { TidyEntry(date: Date(), snap: .placeholder, live: false) }

    func getSnapshot(in context: Context, completion: @escaping (TidyEntry) -> Void) {
        let s = SnapshotStore.read()
        completion(TidyEntry(date: Date(), snap: s ?? .placeholder, live: s != nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TidyEntry>) -> Void) {
        let s = SnapshotStore.read()
        let e = TidyEntry(date: Date(), snap: s ?? .placeholder, live: s != nil)
        completion(Timeline(entries: [e], policy: .after(Date().addingTimeInterval(5 * 60))))
    }
}

private let wDeep = Color(red: 0.13, green: 0.05, blue: 0.33)
private let wViolet = Color(red: 0.36, green: 0.16, blue: 0.75)
private let wBlue = Color(red: 0.13, green: 0.30, blue: 0.86)
private let wOrange = Color(red: 1.00, green: 0.62, blue: 0.26)
private let wPink = Color(red: 1.00, green: 0.37, blue: 0.64)
private let wCyan = Color(red: 0.30, green: 0.80, blue: 0.95)

private struct WRing: View {
    var value: Double
    var label: String
    var colors: [Color]
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.15), lineWidth: 7)
            Circle().trim(from: 0, to: min(1, max(0, value)))
                .stroke(AngularGradient(colors: colors, center: .center), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(Int(value * 100))").font(.system(size: 16, weight: .heavy, design: .rounded))
                Text(label).font(.system(size: 8, weight: .bold, design: .rounded)).opacity(0.7)
            }
        }
        .foregroundStyle(.white)
    }
}

#if TIDYHACK
/// Plain system-styled widget for TidyHack.
struct TidyWidgetView: View {
    var entry: TidyEntry
    @Environment(\.widgetFamily) var family

    private func gauge(_ v: Double, _ symbol: String) -> some View {
        Gauge(value: min(1, max(0, v))) { Image(systemName: symbol) } currentValueLabel: { Text("\(Int(v * 100))") }
            .gaugeStyle(.accessoryCircularCapacity)
    }

    var body: some View {
        let s = entry.snap
        let content = Group {
            if family == .systemSmall {
                VStack(spacing: 8) {
                    HStack(spacing: 8) { gauge(s.cpu, "cpu"); gauge(s.memory, "memorychip") }
                    Text(s.temperature.map { "\(Int($0)) °C" } ?? "–").font(.headline).monospacedDigit()
                }
            } else {
                HStack(spacing: 14) {
                    gauge(s.cpu, "cpu")
                    gauge(s.memory, "memorychip")
                    VStack(alignment: .leading, spacing: 4) {
                        Label(s.temperature.map { "\(Int($0)) °C" } ?? "–", systemImage: "thermometer.medium")
                        Label(s.battery.map { "\(Int($0 * 100))%" } ?? "AC", systemImage: s.charging ? "bolt.fill" : "battery.75percent")
                        Label(String(format: "%.0f GB free", s.diskFree / 1e9), systemImage: "internaldrive")
                    }
                    .font(.callout).monospacedDigit()
                }
            }
        }
        if #available(macOS 14.0, *) {
            content.containerBackground(.background, for: .widget)
        } else {
            content.padding()
        }
    }
}
#else
struct TidyWidgetView: View {
    var entry: TidyEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        let s = entry.snap
        let content = Group {
            if family == .systemSmall {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        WRing(value: s.cpu, label: "CPU", colors: [wOrange, wPink, wOrange])
                        WRing(value: s.memory, label: "RAM", colors: [wCyan, wPink, wCyan])
                    }
                    Text(s.temperature.map { "\(Int($0))°" } ?? "–").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                }
                .padding(4)
            } else {
                HStack(spacing: 14) {
                    WRing(value: s.cpu, label: "CPU", colors: [wOrange, wPink, wOrange])
                    WRing(value: s.memory, label: "RAM", colors: [wCyan, wPink, wCyan])
                    VStack(alignment: .leading, spacing: 6) {
                        Label(s.temperature.map { "\(Int($0))°" } ?? "–", systemImage: "thermometer.medium")
                        Label(s.battery.map { "\(Int($0 * 100))%" } ?? "AC", systemImage: s.charging ? "bolt.fill" : "battery.75percent")
                        Label(String(format: "%.0f GB free", s.diskFree / 1e9), systemImage: "internaldrive.fill")
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                }
                .padding(6)
            }
        }
        let bg = LinearGradient(colors: [wDeep, wViolet, wBlue], startPoint: .topLeading, endPoint: .bottomTrailing)
        if #available(macOS 14.0, *) {
            content.containerBackground(for: .widget) { bg }
        } else {
            content.frame(maxWidth: .infinity, maxHeight: .infinity).background(bg)
        }
    }
}

#endif

@main
struct TidyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TidyWidget", provider: TidyProvider()) { entry in
            TidyWidgetView(entry: entry)
        }
        .configurationDisplayName("Tidy stats")
        .description("CPU, memory, temperature and battery.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
