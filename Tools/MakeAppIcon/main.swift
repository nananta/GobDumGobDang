// Renders the app icon from the same drawing code the app uses for its cards, frogs and lily pads.
// Run `Tools/MakeAppIcon/make-icon.sh` from the repository root after changing the artwork.

import GobEngine
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The game in one picture: the black frog and the red frog, both after the golden ace of spades.
struct AppIconArt: View {
    static let side: CGFloat = 1024

    private let side = AppIconArt.side
    private let cardCenter = CGPoint(x: 512, y: 268)
    private let cardWidth: CGFloat = 292
    private let cardTilt = Angle.degrees(-7)

    var body: some View {
        ZStack {
            backdrop
            CardFace(card: Card(rank: 1, suit: .spades), width: cardWidth, showsPoints: false)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 10)
                .shadow(color: Theme.goldLight.opacity(0.8), radius: 46)
                .rotationEffect(cardTilt)
                .position(cardCenter)
            foreground
        }
        .frame(width: side, height: side)
    }

    /// Water, a sunburst behind the prize, and the pad the frogs sit on.
    private var backdrop: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [Color(hex: 0x1F8A76), Theme.pond, Theme.abyss]),
                center: cardCenter,
                startRadius: 0,
                endRadius: side * 0.86
            ))

            // Sixteen rays put one squarely on each axis, so no ray edge runs dead level or upright.
            let rayCount = 16
            var rays = Path()
            for index in 0..<rayCount {
                let middle = Double(index) / Double(rayCount) * 2 * .pi
                let halfWidth = Double.pi / Double(rayCount) * 0.5
                rays.move(to: cardCenter)
                for edge in [middle - halfWidth, middle + halfWidth] {
                    rays.addLine(to: CGPoint(
                        x: cardCenter.x + cos(edge) * side * 1.2,
                        y: cardCenter.y + sin(edge) * side * 1.2
                    ))
                }
                rays.closeSubpath()
            }
            context.fill(rays, with: .radialGradient(
                Gradient(colors: [Theme.goldLight.opacity(0.36), Theme.gold.opacity(0.13), .clear]),
                center: cardCenter,
                startRadius: side * 0.12,
                endRadius: side * 0.78
            ))

            // Squashed so the pad lies flat on the water.
            var ground = context
            ground.translateBy(x: side * 0.5, y: side * 0.85)
            ground.scaleBy(x: 1, y: 0.36)
            PondArt.drawPad(in: &ground, center: .zero, radius: side * 0.47, rotation: .degrees(262))
        }
    }

    /// The two rivals side by side, both with their eyes on the card floating above them.
    private var foreground: some View {
        Canvas { context, _ in
            let frog = side * 0.52
            let rivals: [(FrogStyle, CGFloat, CGVector)] = [
                (.black, 0.288, CGVector(dx: 3.6, dy: -3.4)),
                (.red, 0.712, CGVector(dx: -3.6, dy: -3.4)),
            ]
            for (style, centerX, gaze) in rivals {
                var layer = context
                layer.addFilter(.shadow(color: .black.opacity(0.5), radius: side * 0.02, y: side * 0.012))
                layer.drawLayer { inner in
                    FrogArt.draw(
                        in: &inner,
                        rect: CGRect(x: side * centerX - frog / 2, y: side * 0.664 - frog / 2, width: frog, height: frog),
                        style: style,
                        gaze: gaze
                    )
                }
            }

            PondArt.drawLotus(in: &context, center: CGPoint(x: side * 0.5, y: side * 0.905), radius: side * 0.078)

            let sparkles: [(CGFloat, CGFloat, CGFloat)] = [
                (0.19, 0.19, 0.052), (0.81, 0.15, 0.06), (0.76, 0.36, 0.03),
                (0.25, 0.37, 0.026), (0.1, 0.43, 0.02), (0.91, 0.42, 0.022),
            ]
            for (x, y, radius) in sparkles {
                let center = CGPoint(x: side * x, y: side * y)
                var layer = context
                layer.addFilter(.shadow(color: Theme.goldLight.opacity(0.9), radius: side * radius * 0.5))
                layer.fill(Self.sparkle(at: center, radius: side * radius), with: .color(Color(hex: 0xFFF4CF)))
            }
        }
    }

    /// A four-pointed star with pinched sides.
    private static func sparkle(at center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        for index in 0..<4 {
            let angle = Double(index) * .pi / 2 - .pi / 2
            let tip = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 { path.move(to: tip) }
            let next = angle + .pi / 2
            path.addQuadCurve(
                to: CGPoint(x: center.x + cos(next) * radius, y: center.y + sin(next) * radius),
                control: center
            )
        }
        path.closeSubpath()
        return path
    }
}

guard CommandLine.arguments.count == 2 else {
    fatalError("usage: make-app-icon <output.png>")
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])

let renderer = ImageRenderer(content: AppIconArt())
renderer.scale = 1
guard let rendered = renderer.cgImage else {
    fatalError("could not render the icon")
}

// App icons must be opaque, so redraw into a bitmap without an alpha channel.
let pixels = Int(AppIconArt.side)
guard
    let bitmap = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )
else {
    fatalError("could not create the bitmap")
}
bitmap.draw(rendered, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))

guard
    let image = bitmap.makeImage(),
    let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)
else {
    fatalError("could not open \(output.path) for writing")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else {
    fatalError("could not write \(output.path)")
}
print("Wrote \(output.path)")
