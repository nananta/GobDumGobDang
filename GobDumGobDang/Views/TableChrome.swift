import SwiftUI
import GobEngine

/// The felt of this game: a lit patch of water with gold edging, plus the wells where the
/// draw pile and the flipped card sit.
struct TableMat: View {
    let metrics: TableMetrics
    let stockCount: Int
    var felt: TableColor = .pond

    var body: some View {
        let mat = metrics.mat
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        ZStack {
            shape
                .fill(RadialGradient(
                    colors: felt.shades,
                    center: .center,
                    startRadius: 10,
                    endRadius: max(mat.width, mat.height) * 0.62
                ))
                .animation(.easeInOut(duration: 0.35), value: felt)
                .overlay { shape.strokeBorder(Theme.gold.opacity(0.4), lineWidth: 1.2) }
                .overlay { shape.inset(by: 5).strokeBorder(Theme.gold.opacity(0.14), lineWidth: 1) }
                .frame(width: mat.width, height: mat.height)
                .position(x: mat.midX, y: mat.midY)

            well.position(metrics.deck)
            well.opacity(0.6).position(metrics.reveal)

            Text(stockCount == 0 ? "Empty" : "\(stockCount) left")
                .font(.ui(11, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
                .contentTransition(.numericText())
                .animation(.snappy, value: stockCount)
                .position(metrics.stockLabelCenter)
                .accessibilityLabel("\(stockCount) cards left in the stock")
        }
    }

    private var well: some View {
        RoundedRectangle(cornerRadius: metrics.standardCard.width * 0.1, style: .continuous)
            .strokeBorder(.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(width: metrics.standardCard.width, height: metrics.standardCard.height)
    }
}

/// Points for the current round, with the running match total underneath once it differs.
struct ScoreReadout: View {
    let points: Int
    let total: Int
    let showsTotal: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Circle()
                    .fill(Theme.goldGradient)
                    .frame(width: 9, height: 9)
                Text("\(points)")
                    .font(.ui(16, weight: .heavy))
                    .foregroundStyle(Theme.gold)
                    .contentTransition(.numericText(value: Double(points)))
            }
            if showsTotal {
                Text("\(total) total")
                    .font(.ui(10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .contentTransition(.numericText(value: Double(total)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showsTotal ? "\(points) points this round, \(total) in the match" : "\(points) points")
    }
}

struct PlayerBadge: View {
    let seat: Seat
    let avatarSize: CGFloat
    let points: Int
    let total: Int
    let showsTotal: Bool
    let isActive: Bool
    let isThinking: Bool

    var body: some View {
        HStack(spacing: 7) {
            FrogAvatar(style: seat.frog, size: avatarSize, isActive: isActive)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(seat.name)
                        .font(.ui(13, weight: .bold))
                        .foregroundStyle(.white)
                    if isThinking { ThinkingDots() }
                }
                ScoreReadout(points: points, total: total, showsTotal: showsTotal)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(isActive ? "Current turn" : "")
    }
}

/// Three dots that take turns rising while an opponent decides.
struct ThinkingDots: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.5) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Theme.gold)
                        .frame(width: 4, height: 4)
                        .offset(y: -2.5 * max(0, sin(time * 6 - Double(index) * 0.9)))
                }
            }
        }
        .accessibilityLabel("thinking")
    }
}

/// The line of guidance above the player's hand. Becomes a gold button when one tap would
/// finish the move, and pops into a green pill while it is this player's turn.
struct StatusPill: View {
    let status: GameViewModel.Status
    var isYourTurn = false
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch status {
            case .message(let text):
                Text(text)
                    .font(.ui(13, weight: isYourTurn ? .bold : .semibold))
                    .foregroundStyle(.white.opacity(isYourTurn ? 1 : 0.92))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(isYourTurn ? Theme.turnDeep.opacity(0.92) : Theme.panelFill, in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(isYourTurn ? Theme.turn : Theme.panelStroke, lineWidth: isYourTurn ? 1.75 : 1)
                    }
                    .shadow(color: isYourTurn ? Theme.turn.opacity(0.55) : .clear, radius: isYourTurn ? 10 : 0)
            case .action(let text):
                Button(text, action: action)
                    .buttonStyle(GoldButtonStyle(compact: true))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityIdentifier("status")
        .id(status)
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: isYourTurn ? 0.72 : 0.92)))
        .animation(pillAnimation, value: status)
    }

    private var pillAnimation: Animation {
        guard !reduceMotion else { return .linear(duration: 0) }
        return isYourTurn ? .spring(duration: 0.4, bounce: 0.48) : .snappy(duration: 0.25)
    }
}

struct CircleIconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.gold)
                .frame(width: 36, height: 36)
                .background(Theme.panelFill, in: Circle())
                .overlay { Circle().strokeBorder(Theme.panelStroke, lineWidth: 1) }
        }
        .accessibilityLabel(label)
    }
}

/// "+10" rising from a capture. A multiplied capture uses this same pop at a much larger size.
struct ScorePopView: View {
    let points: Int
    var multiplier: Int = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasPopped = false
    @State private var hasRisen = false
    @State private var hasFaded = false

    private var isMultiplied: Bool { multiplier > 1 }

    var body: some View {
        Text("+\(points)")
            .font(.ui(isMultiplied ? 80 : (points >= 50 ? 38 : 26), weight: .black))
            .foregroundStyle(Theme.goldGradient)
            .shadow(color: .black.opacity(isMultiplied ? 0.9 : 0.6), radius: isMultiplied ? 8 : 3, y: 2)
            .scaleEffect(hasPopped ? 1 : 0.4)
            .offset(y: hasRisen ? -54 : 0)
            .opacity(hasFaded ? 0 : 1)
            .onAppear(perform: animate)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func animate() {
        withAnimation(reduceMotion ? .linear(duration: 0) : .spring(duration: 0.35, bounce: 0.45)) {
            hasPopped = true
        }
        withAnimation(reduceMotion ? .linear(duration: 0) : .easeOut(duration: 1.15)) { hasRisen = true }
        withAnimation(.easeIn(duration: 0.4).delay(isMultiplied ? 0.9 : 0.75)) { hasFaded = true }
    }
}

/// The × burst on a multiplied capture. It leaves before the points pop, so the total stays readable.
struct MultiplierStampView: View {
    let multiplier: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stampIn = false
    @State private var stampOut = false

    private var isHot: Bool { multiplier >= 3 }

    var body: some View {
        ZStack {
            Circle()
                .fill((isHot ? Theme.lotus : Theme.gold).opacity(0.28))
                .frame(width: 120, height: 120)
                .scaleEffect(stampIn ? 2.6 : 0.2)
                .opacity(stampIn ? 0 : 1)
            Circle()
                .stroke(isHot ? Theme.lotus : Theme.gold, lineWidth: stampIn ? 3 : 14)
                .frame(width: 88, height: 88)
                .scaleEffect(stampIn ? 3.6 : 0.25)
                .opacity(stampIn ? 0 : 1)
            ForEach(0..<12, id: \.self) { index in
                Circle()
                    .fill(index.isMultiple(of: 2) ? (isHot ? Theme.lotus : Theme.gold) : Theme.cream)
                    .frame(width: index.isMultiple(of: 2) ? 16 : 10, height: index.isMultiple(of: 2) ? 16 : 10)
                    .offset(sparkOffset(index))
                    .opacity(stampOut ? 0 : 1)
            }
            Text("×\(multiplier)")
                .font(.ui(multiplier >= 6 ? 108 : 96, weight: .black))
                .foregroundStyle(isHot ? Color(hex: 0x4A1230) : Color(hex: 0x4A3204))
                .padding(.horizontal, 26)
                .padding(.vertical, 8)
                .background(isHot ? AnyShapeStyle(hotPlate) : AnyShapeStyle(Theme.goldGradient), in: Capsule())
                .overlay { Capsule().strokeBorder(Theme.cream, lineWidth: 5) }
                .shadow(color: .black.opacity(0.55), radius: 12, y: 6)
                .scaleEffect(stampOut ? 1.35 : (stampIn ? 1 : 0.05))
                .rotationEffect(.degrees(stampIn ? 0 : -18))
                .opacity(stampOut ? 0 : 1)
        }
        .onAppear(perform: animate)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var hotPlate: LinearGradient {
        LinearGradient(colors: [Theme.lotus, Color(hex: 0xFFE0EE), Theme.gold], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func sparkOffset(_ index: Int) -> CGSize {
        let angle = (Double(index) / 12) * 2 * Double.pi - Double.pi / 2
        let distance = stampIn ? 128.0 : 8.0
        return CGSize(width: cos(angle) * distance, height: sin(angle) * distance)
    }

    private func animate() {
        guard !reduceMotion else {
            stampIn = true
            stampOut = true
            return
        }
        withAnimation(.spring(duration: 0.38, bounce: 0.62)) { stampIn = true }
        withAnimation(.easeIn(duration: 0.22).delay(0.28)) { stampOut = true }
    }
}
