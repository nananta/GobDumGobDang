import SwiftUI

extension FrogStyle {
    var skin: Color {
        switch self {
        case .jade: Color(hex: 0x62D083)
        case .black: Color(hex: 0x505969)
        case .red: Color(hex: 0xF4686D)
        case .gold: Color(hex: 0xF9DB85)
        }
    }

    var skinShade: Color {
        switch self {
        case .jade: Color(hex: 0x278A50)
        case .black: Color(hex: 0x1A1E26)
        case .red: Color(hex: 0xB92535)
        case .gold: Color(hex: 0xC68F27)
        }
    }

    var belly: Color {
        switch self {
        case .jade: Color(hex: 0xDDF7CC)
        case .black: Color(hex: 0x7A8496)
        case .red: Color(hex: 0xFFDCCF)
        case .gold: Color(hex: 0xFFF5D6)
        }
    }

    /// Mouth and eyelid colour, chosen to read against the skin.
    var line: Color {
        switch self {
        case .jade: Color(hex: 0x10381F)
        case .black: Color(hex: 0xDCE2EC)
        case .red: Color(hex: 0x560C15)
        case .gold: Color(hex: 0x553808)
        }
    }
}

enum FrogHat {
    case crown, tiara, leaf
}

/// The game's mascot, drawn from simple shapes so it stays sharp at any size.
struct FrogView: View {
    var style: FrogStyle
    var hat: FrogHat?
    var eyesClosed = false

    var body: some View {
        Canvas { context, size in
            FrogArt.draw(
                in: &context,
                rect: CGRect(origin: .zero, size: size),
                style: style,
                hat: hat,
                eyesClosed: eyesClosed
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A frog sitting on a lily-pad disc, used as a player's portrait.
/// On that player's turn the disc pops and rings in green, so the active seat reads at a glance.
struct FrogAvatar: View {
    var style: FrogStyle
    var size: CGFloat
    var isActive = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var emphasis: CGFloat = 1

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [Theme.lily, Theme.lilyDark],
                    center: .center,
                    startRadius: 0,
                    endRadius: size * 0.6
                ))
            FrogView(style: style)
                .frame(width: size * 0.8, height: size * 0.8)
                .offset(y: size * 0.03)
        }
        .frame(width: size, height: size)
        .overlay {
            Circle().strokeBorder(isActive ? Theme.turn : .white.opacity(0.28), lineWidth: isActive ? 3.5 : 1)
        }
        .overlay {
            if isActive {
                Circle().strokeBorder(.white.opacity(0.9), lineWidth: 1.25).padding(2.5)
            }
        }
        .shadow(color: isActive ? Theme.turn.opacity(0.9) : .black.opacity(0.3), radius: isActive ? 12 : 3)
        .animation(.easeOut(duration: 0.25), value: isActive)
        .scaleEffect(emphasis)
        .background {
            if isActive, !reduceMotion {
                TurnRipple()
            }
        }
        .onAppear {
            guard isActive else { return }
            playTurnCue(true)
        }
        .onChange(of: isActive) { _, active in
            playTurnCue(active)
        }
    }

    /// Springs the portrait up. It settles a little larger, so the green ring stays easy to spot.
    private func playTurnCue(_ active: Bool) {
        let settle: CGFloat = active ? 1.08 : 1
        guard active, !reduceMotion else {
            withAnimation(.easeOut(duration: reduceMotion ? 0 : 0.2)) { emphasis = settle }
            return
        }
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { emphasis = 0.78 }
        withAnimation(.spring(duration: 0.42, bounce: 0.62)) { emphasis = settle }
    }
}

/// A green ring that washes outward once, when a portrait becomes the active seat.
private struct TurnRipple: View {
    @State private var expanded = false

    var body: some View {
        Circle()
            .stroke(Theme.turn, lineWidth: expanded ? 1.5 : 6)
            .scaleEffect(expanded ? 1.7 : 0.86)
            .opacity(expanded ? 0 : 0.9)
            .onAppear {
                withAnimation(.easeOut(duration: 0.55)) { expanded = true }
            }
            .allowsHitTesting(false)
    }
}

/// Drawing code shared by the frog views, the picture cards and the card backs.
/// Coordinates are in a 100 x 100 design space centred in `rect`.
enum FrogArt {
    static func draw(
        in context: inout GraphicsContext,
        rect: CGRect,
        style: FrogStyle,
        hat: FrogHat? = nil,
        eyesClosed: Bool = false,
        gaze: CGVector? = nil
    ) {
        let unit = min(rect.width, rect.height) / 100
        let origin = CGPoint(x: rect.midX - 50 * unit, y: rect.midY - 50 * unit)

        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * unit, y: origin.y + y * unit)
        }
        func oval(_ centerX: CGFloat, _ centerY: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
            Path(ellipseIn: CGRect(
                x: origin.x + (centerX - width / 2) * unit,
                y: origin.y + (centerY - height / 2) * unit,
                width: width * unit,
                height: height * unit
            ))
        }

        let skin = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [style.skin, style.skinShade]),
            startPoint: point(50, 14),
            endPoint: point(50, 96)
        )
        let line = GraphicsContext.Shading.color(style.line)
        let stroke = StrokeStyle(lineWidth: 2.8 * unit, lineCap: .round)

        // Feet, then the body with its two eye bumps as one silhouette.
        context.fill(oval(21, 87, 32, 14), with: .color(style.skinShade))
        context.fill(oval(79, 87, 32, 14), with: .color(style.skinShade))
        var silhouette = oval(50, 63, 86, 58)
        silhouette.addPath(oval(30, 33, 35, 35))
        silhouette.addPath(oval(70, 33, 35, 35))
        context.fill(silhouette, with: skin)
        context.fill(oval(50, 78, 50, 27), with: .color(style.belly.opacity(0.92)))

        for centerX: CGFloat in [30, 70] {
            if eyesClosed {
                var lid = Path()
                lid.move(to: point(centerX - 9, 32))
                lid.addQuadCurve(to: point(centerX + 9, 32), control: point(centerX, 40))
                context.stroke(lid, with: line, style: stroke)
            } else {
                // Pupils sit slightly inward so the frog looks at whatever is in front of it,
                // unless a gaze (in design units) points both eyes somewhere else.
                let look = gaze ?? CGVector(dx: centerX < 50 ? 2 : -2, dy: 1)
                context.fill(oval(centerX, 32, 25, 25), with: .color(.white))
                context.fill(oval(centerX + look.dx, 32 + look.dy, 13.5, 13.5), with: .color(Color(hex: 0x14161A)))
                context.fill(oval(centerX + look.dx + 2.6, 29 + look.dy, 4.2, 4.2), with: .color(.white))
            }
        }

        context.fill(oval(19, 61, 12, 7), with: .color(Color(hex: 0xFF9BAA, opacity: 0.55)))
        context.fill(oval(81, 61, 12, 7), with: .color(Color(hex: 0xFF9BAA, opacity: 0.55)))
        context.fill(oval(46, 52, 2.6, 2.6), with: .color(style.line.opacity(0.75)))
        context.fill(oval(54, 52, 2.6, 2.6), with: .color(style.line.opacity(0.75)))

        var smile = Path()
        smile.move(to: point(34, 61))
        smile.addQuadCurve(to: point(66, 61), control: point(50, 74))
        context.stroke(smile, with: line, style: stroke)

        guard let hat else { return }
        let gold = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Theme.goldLight, Theme.goldDeep]),
            startPoint: point(50, 0),
            endPoint: point(50, 24)
        )
        switch hat {
        case .crown:
            var crown = Path()
            crown.addLines([
                point(35, 23), point(32, 4), point(42, 13), point(50, 0),
                point(58, 13), point(68, 4), point(65, 23),
            ])
            crown.closeSubpath()
            context.fill(crown, with: gold)
            context.fill(oval(50, 16, 5, 5), with: .color(Theme.cardRed))
        case .tiara:
            var tiara = Path()
            tiara.addLines([
                point(37, 23), point(39, 13), point(45, 17), point(50, 6),
                point(55, 17), point(61, 13), point(63, 23),
            ])
            tiara.closeSubpath()
            context.fill(tiara, with: gold)
            context.fill(oval(50, 6, 6, 6), with: .color(Theme.lotusDeep))
        case .leaf:
            var leaf = Path()
            leaf.move(to: point(33, 20))
            leaf.addQuadCurve(to: point(69, 13), control: point(48, -2))
            leaf.addQuadCurve(to: point(33, 20), control: point(54, 24))
            context.fill(leaf, with: .linearGradient(
                Gradient(colors: [Theme.lily, Theme.lilyDark]),
                startPoint: point(33, 8),
                endPoint: point(69, 22)
            ))
            var vein = Path()
            vein.move(to: point(36, 19))
            vein.addQuadCurve(to: point(66, 14), control: point(50, 11))
            context.stroke(vein, with: .color(.white.opacity(0.4)), lineWidth: 1 * unit)
        }
    }
}
