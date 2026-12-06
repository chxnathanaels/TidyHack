import SwiftUI

enum Tidy {
    static let deep = Color(red: 0.13, green: 0.05, blue: 0.33)
    static let violet = Color(red: 0.36, green: 0.16, blue: 0.75)
    static let blue = Color(red: 0.13, green: 0.30, blue: 0.86)
    static let orange = Color(red: 1.00, green: 0.62, blue: 0.26)
    static let pink = Color(red: 1.00, green: 0.37, blue: 0.64)
    static let lilac = Color(red: 0.70, green: 0.50, blue: 1.00)
    static let cyan = Color(red: 0.30, green: 0.80, blue: 0.95)
    static let mint = Color(red: 0.35, green: 0.90, blue: 0.70)

    static let warm = LinearGradient(colors: [orange, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let cool = LinearGradient(colors: [cyan, lilac], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let candy = LinearGradient(colors: [pink, lilac], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let fresh = LinearGradient(colors: [mint, cyan], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Green → orange → pink as a value climbs.
    static func heat(_ v: Double) -> Color {
        switch v {
        case ..<0.5: return mint
        case ..<0.8: return orange
        default: return pink
        }
    }

    static func tempColor(_ c: Double?) -> Color {
        guard let c = c else { return .white.opacity(0.5) }
        return heat((c - 30) / 60)
    }
}

/// Purple → blue gradient with slow-drifting orange and pink glows.
/// Driven by repeat-forever animations (render server), not per-frame SwiftUI redraws, to stay cheap on battery.
struct TidyBackground: View {
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                LinearGradient(colors: [Tidy.deep, Tidy.violet, Tidy.blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                blob(Tidy.orange, size: w * 0.55)
                    .position(x: w * (drift ? 0.86 : 0.74), y: h * (drift ? 0.13 : 0.23))
                    .animation(.easeInOut(duration: 14).repeatForever(autoreverses: true), value: drift)
                blob(Tidy.pink, size: w * 0.60)
                    .position(x: w * (drift ? 0.08 : 0.22), y: h * (drift ? 0.90 : 0.80))
                    .animation(.easeInOut(duration: 17).repeatForever(autoreverses: true), value: drift)
                blob(Tidy.lilac, size: w * 0.45)
                    .position(x: w * (drift ? 0.58 : 0.42), y: h * (drift ? 0.44 : 0.56))
                    .animation(.easeInOut(duration: 21).repeatForever(autoreverses: true), value: drift)
            }
        }
        .ignoresSafeArea()
        .onAppear { drift = true }
    }

    private func blob(_ c: Color, size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [c.opacity(0.55), c.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
            .blendMode(.screen)
            .drawingGroup()
    }
}

/// Glassy bento card with a playful hover lift.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    @State private var hover = false

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.white.opacity(hover ? 0.13 : 0.09))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
            )
            .shadow(color: .black.opacity(hover ? 0.30 : 0.18), radius: hover ? 18 : 10, y: hover ? 10 : 5)
            .scaleEffect(hover ? 1.015 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: hover)
            .onHover { hover = $0 }
    }
}

extension View {
    /// Rolling-number effect on macOS 14+, plain animation before.
    @ViewBuilder func rollingNumber(_ value: Double) -> some View {
        if #available(macOS 14.0, *) {
            self.contentTransition(.numericText(value: value)).animation(.snappy, value: value)
        } else {
            self.animation(.easeOut(duration: 0.3), value: value)
        }
    }

    func tidyTitle() -> some View {
        self.font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(.white)
    }
}
