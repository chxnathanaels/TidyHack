import SwiftUI

/// Animated progress ring with a gradient stroke.
struct Ring: View {
    var value: Double
    var gradient: [Color] = [Tidy.orange, Tidy.pink, Tidy.lilac]
    var lineWidth: CGFloat = 12
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.10), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(AngularGradient(colors: gradient + [gradient.first ?? .white], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: (gradient.last ?? .white).opacity(0.6), radius: 6)
        }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) { shown = value.clamped01 } }
        .onChange(of: value) { v in withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { shown = v.clamped01 } }
    }
}

/// Ring with a big centered number.
struct StatRing: View {
    var value: Double
    var label: String
    var gradient: [Color] = [Tidy.orange, Tidy.pink, Tidy.lilac]
    var size: CGFloat = 110
    var text: String? = nil

    var body: some View {
        ZStack {
            Ring(value: value, gradient: gradient, lineWidth: size * 0.1)
            VStack(spacing: 0) {
                Text(text ?? "\(Int((value * 100).rounded()))")
                    .font(.system(size: size * 0.28, weight: .heavy, design: .rounded))
                    .rollingNumber(value)
                Text(label).font(.system(size: size * 0.10, weight: .semibold, design: .rounded)).opacity(0.7)
            }
            .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// Smooth sparkline with a soft gradient fill.
struct Sparkline: View {
    var values: [Double]
    var color: Color = Tidy.pink
    var maxValue: Double? = nil

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            ZStack {
                if pts.count > 1 {
                    path(pts, closed: true, height: geo.size.height)
                        .fill(LinearGradient(colors: [color.opacity(0.45), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    path(pts, closed: false, height: geo.size.height)
                        .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .shadow(color: color.opacity(0.7), radius: 4)
                }
            }
        }
        .animation(.easeInOut(duration: 0.5), value: values)
    }

    private func points(in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let mx = max(maxValue ?? (values.max() ?? 1), 0.0001)
        let step = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { i, v in
            CGPoint(x: CGFloat(i) * step, y: size.height - CGFloat(v / mx) * size.height * 0.9 - 2)
        }
    }

    private func path(_ pts: [CGPoint], closed: Bool, height: CGFloat) -> Path {
        var p = Path()
        p.move(to: pts[0])
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i]
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            p.addQuadCurve(to: mid, control: a)
            if i == pts.count - 1 { p.addQuadCurve(to: b, control: b) }
        }
        if closed {
            p.addLine(to: CGPoint(x: pts.last!.x, y: height))
            p.addLine(to: CGPoint(x: pts[0].x, y: height))
            p.closeSubpath()
        }
        return p
    }
}

/// Rounded horizontal bar.
struct PillBar: View {
    var value: Double
    var gradient: LinearGradient = Tidy.warm
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(gradient).frame(width: max(height, geo.size.width * value.clamped01))
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: value)
    }
}

/// Gradient circle icon.
struct IconBadge: View {
    var symbol: String
    var gradient: LinearGradient = Tidy.warm
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            Circle().fill(gradient)
            Image(systemName: symbol).font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
    }
}

/// Icon + big value + tiny caption: the basic bento tile content.
struct BigStat: View {
    var symbol: String
    var value: String
    var caption: String
    var gradient: LinearGradient = Tidy.warm

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IconBadge(symbol: symbol, gradient: gradient)
            Spacer(minLength: 0)
            Text(value).font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(caption).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65))
                .lineLimit(1)
        }
    }
}

/// Floating bubbles sized by value (storage, blockers, findings).
struct BubbleItem: Identifiable {
    var id: String
    var label: String
    var detail: String
    var value: Double
    var color: Color
}

struct BubblePack: View {
    var items: [BubbleItem]
    var onTap: (BubbleItem) -> Void = { _ in }

    var body: some View {
        GeometryReader { geo in
            let laid = layout(in: geo.size)
            ZStack {
                ForEach(Array(laid.enumerated()), id: \.element.0.id) { i, pair in
                    let (item, rect) = pair
                    Bubble(item: item, diameter: rect.width, phase: Double(i))
                        .position(x: rect.midX, y: rect.midY)
                        .onTapGesture { onTap(item) }
                }
            }
        }
    }

    /// Greedy circle packing on a spiral around the center (largest first).
    private func layout(in size: CGSize) -> [(BubbleItem, CGRect)] {
        let sorted = items.sorted { $0.value > $1.value }.prefix(12)
        guard let maxV = sorted.first?.value, maxV > 0 else { return [] }
        let maxD = min(size.width, size.height) * 0.46
        var placed: [(BubbleItem, CGRect)] = []
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        for item in sorted {
            let d = max(44, maxD * CGFloat(sqrt(item.value / maxV)))
            var angle = 0.0, radius = 0.0
            var rect = CGRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d)
            var tries = 0
            while tries < 2000 {
                let overlaps = placed.contains { p in
                    let dx = p.1.midX - rect.midX, dy = p.1.midY - rect.midY
                    return sqrt(dx * dx + dy * dy) < (p.1.width + d) / 2 + 6
                }
                let inside = rect.minX >= 0 && rect.minY >= 0 && rect.maxX <= size.width && rect.maxY <= size.height
                if !overlaps && (inside || tries > 1500) { break }
                angle += 0.35
                radius += 1.2
                rect.origin = CGPoint(x: center.x + CGFloat(cos(angle) * radius) - d / 2, y: center.y + CGFloat(sin(angle) * radius) - d / 2)
                tries += 1
            }
            placed.append((item, rect))
        }
        return placed
    }
}

private struct Bubble: View {
    var item: BubbleItem
    var diameter: CGFloat
    var phase: Double = 0
    @State private var hover = false
    @State private var appeared = false
    @State private var bob = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [item.color.opacity(0.95), item.color.opacity(0.55)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 2, endRadius: diameter / 1.6))
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1.5))
                .shadow(color: item.color.opacity(0.6), radius: hover ? 16 : 8)
            VStack(spacing: 2) {
                Text(item.label).font(.system(size: max(10, diameter * 0.13), weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.6)
                if diameter > 70 {
                    Text(item.detail).font(.system(size: max(9, diameter * 0.10), weight: .semibold, design: .rounded)).opacity(0.85)
                }
            }
            .foregroundStyle(.white)
            .padding(8)
        }
        .frame(width: diameter, height: diameter)
        .offset(y: bob ? -4 : 4)
        .animation(.easeInOut(duration: 2.2 + phase.truncatingRemainder(dividingBy: 3) * 0.4).repeatForever(autoreverses: true), value: bob)
        .scaleEffect(appeared ? (hover ? 1.08 : 1) : 0.2)
        .opacity(appeared ? 1 : 0)
        .animation(.spring(response: 0.5, dampingFraction: 0.6), value: hover)
        .onHover { hover = $0 }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.55).delay(Double.random(in: 0...0.3))) { appeared = true }
            bob = true
        }
    }
}

/// Big round gradient action button with a breathing glow.
struct BlobButton: View {
    var title: String
    var symbol: String
    var busy: Bool = false
    var action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Tidy.warm).frame(width: 120, height: 120)
                    .shadow(color: Tidy.pink.opacity(pulse ? 0.8 : 0.35), radius: pulse ? 28 : 12)
                    .scaleEffect(pulse ? 1.04 : 0.98)
                VStack(spacing: 4) {
                    if busy { ProgressView().controlSize(.small).tint(.white) }
                    else { Image(systemName: symbol).font(.system(size: 30, weight: .bold)) }
                    Text(title).font(.system(size: 14, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .onAppear { withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

/// Small rounded action button.
struct ChipButton: View {
    var title: String
    var symbol: String? = nil
    var gradient: LinearGradient = Tidy.candy
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let s = symbol { Image(systemName: s) }
                Text(title)
            }
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(gradient))
            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }
}

struct PageHeader: View {
    var title: String
    var symbol: String
    var gradient: LinearGradient = Tidy.warm

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(symbol: symbol, gradient: gradient, size: 40)
            Text(title).tidyTitle()
            Spacer()
        }
    }
}
