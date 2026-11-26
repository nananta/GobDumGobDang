import SwiftUI

/// Lily pads and lotus flowers, drawn into a `GraphicsContext`.
enum PondArt {
    /// A round leaf with the usual notch, seen from above.
    static func drawPad(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        rotation: Angle,
        opacity: Double = 1
    ) {
        let notch = 15.0
        var pad = Path()
        pad.move(to: center)
        pad.addArc(
            center: center,
            radius: radius,
            startAngle: rotation + .degrees(notch),
            endAngle: rotation + .degrees(360 - notch),
            clockwise: false
        )
        pad.closeSubpath()

        var veins = Path()
        let veinCount = 9
        for index in 1...veinCount {
            let angle = rotation.radians + (notch + Double(index) * (360 - 2 * notch) / Double(veinCount + 1)) * .pi / 180
            veins.move(to: center)
            veins.addLine(to: CGPoint(
                x: center.x + cos(angle) * radius * 0.9,
                y: center.y + sin(angle) * radius * 0.9
            ))
        }

        var layer = context
        layer.opacity = opacity
        layer.fill(pad, with: .radialGradient(
            Gradient(colors: [Theme.lily, Theme.lilyDark]),
            center: center,
            startRadius: 0,
            endRadius: radius
        ))
        layer.stroke(veins, with: .color(.white.opacity(0.12)), lineWidth: max(0.5, radius * 0.014))
        layer.stroke(pad, with: .color(Color(hex: 0x9BE0B0, opacity: 0.25)), lineWidth: max(0.5, radius * 0.02))
    }

    /// A lotus seen from above: two rings of petals around a gold heart.
    static func drawLotus(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, opacity: Double = 1) {
        var base = context
        base.opacity = opacity

        func ring(count: Int, length: CGFloat, halfWidth: CGFloat, phase: Double, colors: [Color]) {
            for index in 0..<count {
                var layer = base
                layer.translateBy(x: center.x, y: center.y)
                layer.rotate(by: .degrees(phase + Double(index) * 360 / Double(count)))
                var petal = Path()
                petal.move(to: .zero)
                petal.addQuadCurve(to: CGPoint(x: 0, y: -length), control: CGPoint(x: -halfWidth, y: -length * 0.5))
                petal.addQuadCurve(to: .zero, control: CGPoint(x: halfWidth, y: -length * 0.5))
                layer.fill(petal, with: .linearGradient(
                    Gradient(colors: colors),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: -length)
                ))
                layer.stroke(petal, with: .color(.white.opacity(0.3)), lineWidth: max(0.4, radius * 0.02))
            }
        }

        ring(count: 10, length: radius, halfWidth: radius * 0.42, phase: 0, colors: [Theme.lotusDeep, Theme.lotus])
        ring(
            count: 8,
            length: radius * 0.66,
            halfWidth: radius * 0.34,
            phase: 22.5,
            colors: [Theme.lotus, Color(hex: 0xFFE3EC)]
        )
        let heart = CGRect(x: center.x - radius * 0.17, y: center.y - radius * 0.17, width: radius * 0.34, height: radius * 0.34)
        base.fill(Path(ellipseIn: heart), with: .color(Theme.gold))
    }
}

/// Night water that drifts slowly, with lily pads around the edges.
struct PondBackground: View {
    enum Scene {
        /// Pads tucked into the corners, leaving the middle clear for cards.
        case table
        /// A fuller pond for the title screen.
        case menu
    }

    var scene = Scene.table
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// The drift is a slow sine, so a couple of frames a second still reads as moving water.
    /// A display-linked timeline rebuilt this full-screen mesh on every refresh and held the
    /// GPU awake for the whole match.
    private static let driftInterval: TimeInterval = 0.5

    var body: some View {
        water
        .overlay {
            Canvas { context, size in
                for item in Self.decor(for: scene) {
                    let center = CGPoint(x: item.x * size.width, y: item.y * size.height)
                    let radius = item.radius * size.width
                    PondArt.drawPad(
                        in: &context,
                        center: center,
                        radius: radius,
                        rotation: .degrees(item.rotation),
                        opacity: item.opacity
                    )
                    if item.hasLotus {
                        PondArt.drawLotus(in: &context, center: center, radius: radius * 0.52, opacity: item.opacity)
                    }
                }
            }
        }
        .overlay {
            RadialGradient(
                colors: [.clear, Theme.abyss.opacity(0.55)],
                center: .center,
                startRadius: 180,
                endRadius: 620
            )
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private var water: some View {
        if reduceMotion || scenePhase != .active {
            mesh(at: 0)
        } else {
            TimelineView(.periodic(from: .now, by: Self.driftInterval)) { timeline in
                mesh(at: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func mesh(at time: TimeInterval) -> some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: Self.points(at: time),
            colors: [
                Theme.abyss, Theme.pondDeep, Theme.abyss,
                Theme.pondDeep, Theme.pondBright, Theme.pond,
                Theme.abyss, Theme.pond, Theme.abyss,
            ]
        )
    }

    /// Interior control points wander a little; corners and edges stay pinned to the frame.
    private static func points(at time: TimeInterval) -> [SIMD2<Float>] {
        func wave(_ speed: Double, _ phase: Double, _ amount: Float) -> Float {
            Float(sin(time * speed + phase)) * amount
        }
        return [
            [0, 0], [0.5 + wave(0.21, 0, 0.1), 0], [1, 0],
            [0, 0.5 + wave(0.17, 1, 0.08)], [0.5 + wave(0.13, 2, 0.12), 0.5 + wave(0.19, 3, 0.1)], [1, 0.5 + wave(0.15, 4, 0.08)],
            [0, 1], [0.5 + wave(0.23, 5, 0.1), 1], [1, 1],
        ]
    }

    private struct Decor {
        var x: CGFloat
        var y: CGFloat
        /// Fraction of the view's width.
        var radius: CGFloat
        var rotation: Double
        var opacity = 0.9
        var hasLotus = false
    }

    private static func decor(for scene: Scene) -> [Decor] {
        switch scene {
        case .table:
            [
                Decor(x: 0.04, y: 0.05, radius: 0.17, rotation: 40, opacity: 0.55, hasLotus: true),
                Decor(x: 0.99, y: 0.16, radius: 0.12, rotation: 200, opacity: 0.5),
                Decor(x: 0.0, y: 0.72, radius: 0.13, rotation: 300, opacity: 0.5),
                Decor(x: 1.0, y: 0.9, radius: 0.2, rotation: 150, opacity: 0.5, hasLotus: true),
            ]
        case .menu:
            [
                Decor(x: 0.02, y: 0.07, radius: 0.2, rotation: 35, opacity: 0.8, hasLotus: true),
                Decor(x: 0.93, y: 0.02, radius: 0.14, rotation: 210, opacity: 0.7),
                Decor(x: 1.02, y: 0.3, radius: 0.1, rotation: 120, opacity: 0.6),
                Decor(x: -0.02, y: 0.56, radius: 0.12, rotation: 310, opacity: 0.6),
                Decor(x: 1.0, y: 0.72, radius: 0.16, rotation: 170, opacity: 0.7, hasLotus: true),
                Decor(x: 0.06, y: 0.97, radius: 0.19, rotation: 260, opacity: 0.75),
                Decor(x: 0.82, y: 1.0, radius: 0.11, rotation: 20, opacity: 0.6),
            ]
        }
    }
}

/// Lotus petals drifting down the screen, shown when the player wins a match.
struct PetalRain: View {
    private struct Petal {
        var x: Double
        var delay: Double
        var speed: Double
        var sway: Double
        var size: Double
        var spin: Double
    }

    // Held in state so the petals keep their paths when the parent view re-renders.
    @State private var petals: [Petal] = (0..<46).map { _ in
        Petal(
            x: .random(in: 0...1),
            delay: .random(in: 0...4),
            speed: .random(in: 0.12...0.24),
            sway: .random(in: 0.02...0.07),
            size: .random(in: 9...18),
            spin: .random(in: 0.6...2.2)
        )
    }
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                field(at: 1)
            } else {
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { timeline in
                    field(at: timeline.date.timeIntervalSince(start))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func field(at elapsed: TimeInterval) -> some View {
        Canvas { context, size in
            for petal in petals {
                // Each petal loops from just above the top edge to just below the bottom.
                let progress = ((elapsed - petal.delay) * petal.speed).truncatingRemainder(dividingBy: 1.2)
                guard progress > 0 else { continue }
                let x = (petal.x + sin(elapsed * petal.spin + petal.delay) * petal.sway) * size.width
                let y = (progress - 0.1) * size.height
                var layer = context
                layer.translateBy(x: x, y: y)
                layer.rotate(by: .radians(elapsed * petal.spin + petal.delay))
                var shape = Path()
                shape.move(to: CGPoint(x: 0, y: -petal.size))
                shape.addQuadCurve(to: CGPoint(x: 0, y: petal.size), control: CGPoint(x: petal.size * 0.9, y: 0))
                shape.addQuadCurve(to: CGPoint(x: 0, y: -petal.size), control: CGPoint(x: -petal.size * 0.9, y: 0))
                layer.fill(shape, with: .linearGradient(
                    Gradient(colors: [Color(hex: 0xFFE3EC), Theme.lotus, Theme.lotusDeep]),
                    startPoint: CGPoint(x: 0, y: -petal.size),
                    endPoint: CGPoint(x: 0, y: petal.size)
                ))
            }
        }
    }
}
