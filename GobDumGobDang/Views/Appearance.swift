import SwiftUI

/// The lacquer on the back of every card. Red is the original deck.
nonisolated enum DeckStyle: String, CaseIterable, Identifiable, Sendable {
    case red, black, jade, lotus, gold

    var id: Self { self }

    var title: String {
        switch self {
        case .red: "Red"
        case .black: "Black"
        case .jade: "Jade"
        case .lotus: "Lotus"
        case .gold: "Gold"
        }
    }

    /// Highlight and shadow of the lacquer.
    var light: Color { Color(hex: lightHex) }
    var dark: Color { Color(hex: darkHex) }

    private var lightHex: UInt32 {
        switch self {
        case .red: 0xA52232
        case .black: 0x3A4252
        case .jade: 0x1F9A64
        case .lotus: 0xD45B88
        case .gold: 0xE2B34A
        }
    }

    private var darkHex: UInt32 {
        switch self {
        case .red: 0x5B0D1A
        case .black: 0x14181F
        case .jade: 0x0C4632
        case .lotus: 0x7A2848
        case .gold: 0x6E4C14
        }
    }
}

/// The felt the cards are dealt onto. Pond is the original water-coloured mat.
nonisolated enum TableColor: String, CaseIterable, Identifiable, Sendable {
    case pond, emerald, navy, lotus, black

    var id: Self { self }

    var title: String {
        switch self {
        case .pond: "Pond"
        case .emerald: "Emerald"
        case .navy: "Navy"
        case .lotus: "Lotus"
        case .black: "Black"
        }
    }

    /// Centre, middle, and edge of the felt. Pond stays translucent so the night water shows through.
    var shades: [Color] {
        switch self {
        case .pond:
            [
                Color(hex: 0x157A66, opacity: 0.5),
                Color(hex: 0x0B4441, opacity: 0.55),
                Color(hex: 0x06272B, opacity: 0.7),
            ]
        case .emerald:
            [Color(hex: 0x1E8C4E), Color(hex: 0x0F5C34), Color(hex: 0x082E1C)]
        case .navy:
            [Color(hex: 0x2C5A9A), Color(hex: 0x1A3C70), Color(hex: 0x0C2044)]
        case .lotus:
            [Color(hex: 0xA84868), Color(hex: 0x6C2844), Color(hex: 0x381424)]
        case .black:
            [Color(hex: 0x3A414E), Color(hex: 0x1C212A), Color(hex: 0x0E1116)]
        }
    }
}

/// One deck, drawn as the card back it uses.
struct DeckStylePicker: View {
    @Binding var selection: DeckStyle

    private static let cardWidth: CGFloat = 36

    var body: some View {
        HStack(spacing: 6) {
            ForEach(DeckStyle.allCases) { style in
                let isSelected = style == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = style }
                } label: {
                    CardBack(width: Self.cardWidth, style: style)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                        .padding(4)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: Self.cardWidth * 0.1 + 4, style: .continuous)
                                    .strokeBorder(Theme.gold, lineWidth: 2)
                            }
                        }
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("\(style.title) deck")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// One table colour, drawn as a scrap of felt.
struct TableColorPicker: View {
    @Binding var selection: TableColor

    var body: some View {
        HStack(spacing: 6) {
            ForEach(TableColor.allCases) { color in
                let isSelected = color == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = color }
                } label: {
                    FeltSwatch(table: color, endRadius: 36)
                        .frame(width: 40, height: 28)
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(isSelected ? Theme.gold : .white.opacity(0.35), lineWidth: isSelected ? 2.5 : 1)
                        }
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("\(color.title) table")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// A patch of felt. Pond is drawn over night water so its translucency matches the table.
struct FeltSwatch: View {
    let table: TableColor
    var cornerRadius: CGFloat = 8
    var endRadius: CGFloat = 80

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(RadialGradient(
                colors: [Theme.pondBright, Theme.pond, Theme.pondDeep],
                center: .center,
                startRadius: 2,
                endRadius: endRadius
            ))
            .overlay {
                shape.fill(RadialGradient(
                    colors: table.shades,
                    center: .center,
                    startRadius: 4,
                    endRadius: endRadius
                ))
            }
    }
}
