import SwiftUI

extension Color {
    nonisolated init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// A lotus pond at night: deep teal water, gold leaf, cream cards.
enum Theme {
    static let abyss = Color(hex: 0x03161A)
    static let pondDeep = Color(hex: 0x06272B)
    static let pond = Color(hex: 0x0B4441)
    static let pondBright = Color(hex: 0x157A66)
    static let lily = Color(hex: 0x2F9E63)
    static let lilyDark = Color(hex: 0x1C6B45)

    static let gold = Color(hex: 0xF0CB74)
    static let goldLight = Color(hex: 0xFFE9A8)
    static let goldDeep = Color(hex: 0xB98A2F)

    static let cream = Color(hex: 0xFFFCF3)
    static let creamShade = Color(hex: 0xF3E9D2)
    static let ink = Color(hex: 0x1A1D23)
    static let cardRed = Color(hex: 0xC9242E)

    static let lotus = Color(hex: 0xF4A6C0)
    static let lotusDeep = Color(hex: 0xD9608C)

    /// Whose turn it is. Bright enough to read on a lily pad, and apart from the gold scores.
    static let turn = Color(hex: 0x5CFF8A)
    static let turnDeep = Color(hex: 0x0E6B3C)

    static let goldGradient = LinearGradient(
        colors: [goldLight, gold, goldDeep],
        startPoint: .top,
        endPoint: .bottom
    )

    static let panelFill = Color(hex: 0x05201F, opacity: 0.72)
    static let panelStroke = Color(hex: 0xF0CB74, opacity: 0.28)
}

extension Font {
    /// Serif face for titles and card ranks.
    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// Rounded face for labels, scores and buttons.
    static func ui(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Dark translucent panel with a thin gold edge.
struct PanelBackground: View {
    var cornerRadius: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Theme.panelFill)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.panelStroke, lineWidth: 1)
            }
    }
}

/// The main call to action: a gold capsule with dark lettering.
struct GoldButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(compact ? 15 : 19, weight: .bold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, compact ? 18 : 28)
            .padding(.vertical, compact ? 10 : 15)
            .frame(maxWidth: compact ? nil : .infinity)
            .background(Theme.goldGradient, in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.45), lineWidth: 1) }
            .shadow(color: Theme.gold.opacity(0.35), radius: configuration.isPressed ? 4 : 12, y: 4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

/// A quieter outlined capsule for secondary actions.
struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(15, weight: .semibold))
            .foregroundStyle(Theme.gold)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Theme.panelFill, in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1) }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
