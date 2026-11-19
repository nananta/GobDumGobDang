import SwiftUI
import GobEngine

extension Card {
    /// Height of a card as a multiple of its width.
    nonisolated static let aspect: CGFloat = 1.4

    var tint: Color { suit.isBlack ? Theme.ink : Theme.cardRed }

    /// Rank and suit for status text, forcing the text (not emoji) form of the suit symbol.
    nonisolated var label: String { rankLabel + suit.symbol + "\u{FE0E}" }

    nonisolated var spokenName: String {
        let rankName: String
        switch rank {
        case 1: rankName = "Ace"
        case 11: rankName = "Jack"
        case 12: rankName = "Queen"
        case 13: rankName = "King"
        default: rankName = String(rank)
        }
        let suitName: String
        switch suit {
        case .spades: suitName = "spades"
        case .hearts: suitName = "hearts"
        case .clubs: suitName = "clubs"
        case .diamonds: suitName = "diamonds"
        }
        return "\(rankName) of \(suitName)"
    }
}

/// The four suit symbols as vector shapes, drawn in a unit square centred in the rect.
nonisolated struct SuitShape: Shape {
    let suit: Suit

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * side, y: origin.y + y * side)
        }

        // Spades and clubs stand on the same flared stem.
        var stem = Path()
        stem.move(to: point(0.5, 0.52))
        stem.addCurve(to: point(0.29, 0.98), control1: point(0.49, 0.80), control2: point(0.42, 0.93))
        stem.addLine(to: point(0.71, 0.98))
        stem.addCurve(to: point(0.5, 0.52), control1: point(0.58, 0.93), control2: point(0.51, 0.80))
        stem.closeSubpath()

        switch suit {
        case .hearts:
            var heart = Path()
            heart.move(to: point(0.5, 0.96))
            heart.addCurve(to: point(0.03, 0.36), control1: point(0.22, 0.76), control2: point(0.03, 0.58))
            heart.addCurve(to: point(0.5, 0.25), control1: point(0.03, 0.05), control2: point(0.42, 0.01))
            heart.addCurve(to: point(0.97, 0.36), control1: point(0.58, 0.01), control2: point(0.97, 0.05))
            heart.addCurve(to: point(0.5, 0.96), control1: point(0.97, 0.58), control2: point(0.78, 0.76))
            heart.closeSubpath()
            return heart

        case .diamonds:
            var diamond = Path()
            diamond.move(to: point(0.5, 0.02))
            diamond.addQuadCurve(to: point(0.9, 0.5), control: point(0.66, 0.31))
            diamond.addQuadCurve(to: point(0.5, 0.98), control: point(0.66, 0.69))
            diamond.addQuadCurve(to: point(0.1, 0.5), control: point(0.34, 0.69))
            diamond.addQuadCurve(to: point(0.5, 0.02), control: point(0.34, 0.31))
            diamond.closeSubpath()
            return diamond

        case .spades:
            var blade = Path()
            blade.move(to: point(0.5, 0.02))
            blade.addCurve(to: point(0.04, 0.56), control1: point(0.38, 0.20), control2: point(0.04, 0.36))
            blade.addCurve(to: point(0.5, 0.66), control1: point(0.04, 0.85), control2: point(0.41, 0.85))
            blade.addCurve(to: point(0.96, 0.56), control1: point(0.59, 0.85), control2: point(0.96, 0.85))
            blade.addCurve(to: point(0.5, 0.02), control1: point(0.96, 0.36), control2: point(0.62, 0.20))
            blade.closeSubpath()
            return blade.union(stem)

        case .clubs:
            func lobe(_ x: CGFloat, _ y: CGFloat) -> Path {
                let radius = 0.235 * side
                let center = point(x, y)
                return Path(ellipseIn: CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                ))
            }
            return lobe(0.5, 0.26)
                .union(lobe(0.25, 0.6))
                .union(lobe(0.75, 0.6))
                .union(lobe(0.5, 0.5))
                .union(stem)
        }
    }
}

/// Gold stamp showing what a scoring card is worth.
struct PointCoin: View {
    let points: Int
    let size: CGFloat

    var body: some View {
        Text("\(points)")
            .font(.ui(size * 0.56, weight: .heavy))
            .minimumScaleFactor(0.6)
            .foregroundStyle(Color(hex: 0x4A3204))
            .frame(width: size, height: size)
            .background(Theme.goldGradient, in: Circle())
            .overlay { Circle().strokeBorder(Theme.cream, lineWidth: max(0.8, size * 0.07)) }
    }
}

/// A large ×2 or ×3 stamp across the middle of the card. ×2 is gold, ×3 burns lotus.
struct MultiplierBadge: View {
    let factor: Int
    /// Width of the card the stamp sits on.
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glows = false

    private var isHot: Bool { factor >= 3 }

    var body: some View {
        Text("\(factor)×")
            .font(.ui(size * 0.46, weight: .black))
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .foregroundStyle(isHot ? Color(hex: 0x4A1230) : Color(hex: 0x4A3204))
            .padding(.horizontal, size * 0.08)
            .padding(.vertical, size * 0.02)
            .background(isHot ? AnyShapeStyle(hotFill) : AnyShapeStyle(Theme.goldGradient), in: Capsule())
            .overlay {
                Capsule().strokeBorder(Theme.cream, lineWidth: max(1.5, size * 0.035))
            }
            .frame(maxWidth: size * 0.9)
            .shadow(
                color: (isHot ? Theme.lotus : Theme.gold).opacity(glows ? 0.95 : 0.4),
                radius: glows ? size * 0.12 : size * 0.04
            )
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                    glows = true
                }
            }
            .accessibilityHidden(true)
    }

    private var hotFill: LinearGradient {
        LinearGradient(colors: [Theme.lotus, Color(hex: 0xFFD0E4), Theme.lotusDeep], startPoint: .top, endPoint: .bottom)
    }
}

/// The front of a card. Number cards carry pips, picture cards carry a frog, and every scoring
/// card can carry a gold coin with its value in the bottom-left corner, where it stays visible
/// in a fanned hand.
struct CardFace: View {
    let card: Card
    let width: CGFloat
    var showsPoints = true
    var multiplier: Int? = nil
    /// Score to stamp on the card. Defaults to classic points when a deal has not set it.
    var pointValue: Int? = nil

    private var height: CGFloat { width * Card.aspect }
    private var scoredPoints: Int { pointValue ?? card.points }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
                .fill(LinearGradient(
                    colors: [Theme.cream, Theme.creamShade],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
                .strokeBorder(.black.opacity(0.2), lineWidth: 0.6)

            center

            index
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            index
                .rotationEffect(.degrees(180))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

            if showsPoints, scoredPoints > 0 {
                PointCoin(points: scoredPoints, size: width * 0.25)
                    .padding(width * 0.045)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }

            if let multiplier {
                MultiplierBadge(factor: multiplier, size: width)
            }
        }
        .frame(width: width, height: height)
    }

    private var index: some View {
        VStack(spacing: -width * 0.02) {
            Text(card.rankLabel)
                .font(.display(width * 0.27))
                .tracking(card.rank == 10 ? -width * 0.035 : 0)
                .fixedSize()
            SuitShape(suit: card.suit)
                .frame(width: width * 0.17, height: width * 0.17)
        }
        .foregroundStyle(card.tint)
        .frame(width: width * 0.3)
        .padding(.leading, width * 0.02)
        .padding(.top, width * 0.03)
    }

    @ViewBuilder private var center: some View {
        switch card.rank {
        case 1:
            ace
        case 11...13:
            picture
        default:
            Canvas { context, size in
                let pip = size.width * 0.19
                for position in Self.pipPositions(for: card.rank) {
                    var layer = context
                    layer.translateBy(x: position.x * size.width, y: position.y * size.height)
                    // Pips in the lower half point the other way, as on a printed card.
                    if position.y > 0.5 { layer.rotate(by: .degrees(180)) }
                    let rect = CGRect(x: -pip / 2, y: -pip / 2, width: pip, height: pip)
                    layer.fill(SuitShape(suit: card.suit).path(in: rect), with: .color(card.tint))
                }
            }
        }
    }

    private var ace: some View {
        let isAceOfSpades = card.suit == .spades
        let side = width * (isAceOfSpades ? 0.56 : 0.44)
        return SuitShape(suit: card.suit)
            .fill(isAceOfSpades ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(card.tint))
            .overlay {
                if isAceOfSpades {
                    SuitShape(suit: card.suit).stroke(Theme.ink, lineWidth: max(1, width * 0.025))
                }
            }
            .frame(width: side, height: side)
            .shadow(color: isAceOfSpades ? Theme.gold.opacity(0.7) : .clear, radius: width * 0.08)
    }

    /// Black suits show the black frog and red suits the red frog: the game's namesakes.
    private var picture: some View {
        let hat: FrogHat = card.rank == 13 ? .crown : card.rank == 12 ? .tiara : .leaf
        return ZStack {
            RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
                .fill(card.tint.opacity(0.07))
            RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
                .strokeBorder(card.tint.opacity(0.45), lineWidth: max(0.6, width * 0.012))
            FrogView(style: card.suit.isBlack ? .black : .red, hat: hat)
                .frame(width: width * 0.5, height: width * 0.5)
        }
        .frame(width: width * 0.56, height: height * 0.56)
    }

    /// Pip centres as fractions of the card, kept to the middle band so they clear the corner indices.
    private static func pipPositions(for rank: Int) -> [CGPoint] {
        let left: CGFloat = 0.36
        let middle: CGFloat = 0.5
        let right: CGFloat = 0.64
        let top: CGFloat = 0.2
        let bottom: CGFloat = 0.8
        let corners = [
            CGPoint(x: left, y: top), CGPoint(x: right, y: top),
            CGPoint(x: left, y: bottom), CGPoint(x: right, y: bottom),
        ]
        let sides = [CGPoint(x: left, y: 0.5), CGPoint(x: right, y: 0.5)]
        let rows: [CGFloat] = [0.2, 0.4, 0.6, 0.8]
        let columns = rows.flatMap { y in
            [CGPoint(x: left, y: y), CGPoint(x: right, y: y)]
        }

        switch rank {
        case 2: return [CGPoint(x: middle, y: top), CGPoint(x: middle, y: bottom)]
        case 3: return [CGPoint(x: middle, y: top), CGPoint(x: middle, y: 0.5), CGPoint(x: middle, y: bottom)]
        case 4: return corners
        case 5: return corners + [CGPoint(x: middle, y: 0.5)]
        case 6: return corners + sides
        case 7: return corners + sides + [CGPoint(x: middle, y: 0.35)]
        case 8: return corners + sides + [CGPoint(x: middle, y: 0.35), CGPoint(x: middle, y: 0.65)]
        case 9: return columns + [CGPoint(x: middle, y: 0.5)]
        case 10: return columns + [CGPoint(x: middle, y: 0.3), CGPoint(x: middle, y: 0.7)]
        default: return []
        }
    }
}

/// A lacquered back with a gold lattice and a frog medallion. The lacquer colour is the deck.
struct CardBack: View {
    let width: CGFloat
    var style: DeckStyle = .red

    var body: some View {
        let corner = width * 0.1
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(
                    colors: [style.light, style.dark],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))

            Canvas { context, size in
                // Diagonal lines both ways make a diamond lattice.
                let spacing = size.width * 0.14
                var lattice = Path()
                var offset = -size.height
                while offset < size.width + size.height {
                    lattice.move(to: CGPoint(x: offset, y: 0))
                    lattice.addLine(to: CGPoint(x: offset + size.height, y: size.height))
                    lattice.move(to: CGPoint(x: offset + size.height, y: 0))
                    lattice.addLine(to: CGPoint(x: offset, y: size.height))
                    offset += spacing
                }
                context.stroke(lattice, with: .color(latticeColor.opacity(style == .gold ? 0.5 : 0.32)), lineWidth: max(0.5, size.width * 0.01))
            }
            .padding(width * 0.09)
            .clipShape(RoundedRectangle(cornerRadius: corner * 0.5, style: .continuous))

            RoundedRectangle(cornerRadius: corner * 0.65, style: .continuous)
                .strokeBorder(Theme.gold.opacity(0.85), lineWidth: max(0.8, width * 0.018))
                .padding(width * 0.07)

            Circle()
                .fill(style.dark)
                .overlay { Circle().strokeBorder(Theme.gold.opacity(0.85), lineWidth: max(0.8, width * 0.018)) }
                .frame(width: width * 0.5, height: width * 0.5)
            FrogView(style: .gold)
                .frame(width: width * 0.36, height: width * 0.36)

            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(.black.opacity(0.35), lineWidth: 0.6)
        }
        .frame(width: width, height: width * Card.aspect)
    }

    /// Gold lines vanish into a gold back, so that deck is ruled in cream instead.
    private var latticeColor: Color {
        style == .gold ? Theme.cream : Theme.gold
    }
}

/// Shows one side or the other depending on how far the card has turned, so a change of
/// `angle` inside an animation plays as a flip.
struct FlipCard<Front: View, Back: View>: View, Animatable {
    /// 0 is face up, 180 is face down.
    var angle: Double
    let front: Front
    let back: Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            if angle < 90 {
                front
            } else {
                // Turning past 90 degrees mirrors the content; mirror it back.
                back.scaleEffect(x: -1)
            }
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
    }
}

enum CardGlow {
    case none
    /// The player can capture this card now.
    case target
    /// This card in the player's hand would capture something.
    case hint
}

struct PlayingCardView: View {
    let card: Card
    let width: CGFloat
    var faceUp: Bool
    var deck: DeckStyle = .red
    var showsPoints = true
    var multiplier: Int? = nil
    var pointValue: Int? = nil
    var bursts = false
    var glow = CardGlow.none
    var dimmed = false
    var castsShadow = true
    /// How assistive technology and UI tests see this card. Nil hides it, which suits face-down
    /// piles that the surrounding labels already describe.
    var accessibility: CardAccessibility?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.1, style: .continuous)
        FlipCard(
            angle: faceUp ? 0 : 180,
            front: CardFace(
                card: card,
                width: width,
                showsPoints: showsPoints,
                multiplier: multiplier,
                pointValue: pointValue
            ),
            back: CardBack(width: width, style: deck)
        )
        .overlay {
            shape.fill(.black.opacity(dimmed ? 0.42 : 0))
        }
        .overlay {
            if bursts {
                MultiplierFlash(factor: multiplier ?? 2, cornerRadius: width * 0.1)
            }
        }
        .overlay {
            switch glow {
            case .none:
                EmptyView()
            case .target:
                PulsingRing(cornerRadius: width * 0.1, lineWidth: max(2.5, width * 0.045))
            case .hint:
                shape.strokeBorder(Theme.gold.opacity(0.9), lineWidth: max(1.5, width * 0.028))
            }
        }
        .shadow(color: .black.opacity(castsShadow ? 0.38 : 0), radius: width * 0.05, y: width * 0.035)
        .contentShape(shape)
        .accessibilityElement()
        .accessibilityLabel(accessibilityName)
        .accessibilityHint(accessibility?.hint ?? "")
        .accessibilityAddTraits(accessibility?.isButton == true ? .isButton : [])
        .accessibilityIdentifier(accessibility?.identifier ?? "")
        .accessibilityHidden(accessibility == nil)
    }

    private var accessibilityName: String {
        let points = pointValue ?? card.points
        var name = points > 0 ? "\(card.spokenName), \(points) points" : "\(card.spokenName), no points"
        if let multiplier { name += ", times \(multiplier)" }
        return name
    }
}

/// A ring that punches outward once, when a marked card's multiplier fires.
private struct MultiplierFlash: View {
    let factor: Int
    let cornerRadius: CGFloat
    @State private var expanded = false

    private var color: Color { factor >= 3 ? Theme.lotus : Theme.gold }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(color, lineWidth: expanded ? 2 : 8)
            .scaleEffect(expanded ? 1.85 : 0.86)
            .opacity(expanded ? 0 : 1)
            .shadow(color: color, radius: expanded ? 0 : 18)
            .onAppear {
                withAnimation(.easeOut(duration: 0.55)) { expanded = true }
            }
            .allowsHitTesting(false)
    }
}

struct CardAccessibility: Equatable {
    var identifier: String
    var hint = ""
    var isButton = false

    /// A card in the player's hand.
    static let hand = CardAccessibility(identifier: "hand-card", hint: "In your hand", isButton: true)
    /// A table card the player can capture right now.
    static let target = CardAccessibility(identifier: "target-card", hint: "Can be captured", isButton: true)
    /// Any other face-up card on the table.
    static let table = CardAccessibility(identifier: "table-card", hint: "On the table")
    /// The card just flipped from the stock.
    static let flipped = CardAccessibility(identifier: "flipped-card", hint: "Flipped from the stock")
}

private struct PulsingRing: View {
    let cornerRadius: CGFloat
    let lineWidth: CGFloat
    @State private var isBright = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(Theme.gold, lineWidth: lineWidth)
            .shadow(color: Theme.gold, radius: isBright ? 10 : 3)
            .opacity(isBright ? 1 : 0.55)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    isBright = true
                }
            }
    }
}
