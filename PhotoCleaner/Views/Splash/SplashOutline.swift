import SwiftUI

struct SplashOutline: View {

    /*
     MARK: - Properties
     */

    let isDrawing: Bool

    // Coordinates follow the 720 × 720 SplashLogo artwork.
    private static let card = Path(roundedRect: CGRect(x: 214, y: 92, width: 294, height: 350), cornerRadius: 52)
        .applying(CGAffineTransform(translationX: 361, y: 267).rotated(by: 0.09).translatedBy(x: -361, y: -267))

    private static let cardLeft = Path { path in
        path.move(to: CGPoint(x: 226, y: 153))
        path.addLine(to: CGPoint(x: 120, y: 192))
        path.addQuadCurve(to: CGPoint(x: 91, y: 259), control: CGPoint(x: 73, y: 209))
        path.addLine(to: CGPoint(x: 149, y: 408))
    }

    private static let cardRight = Path { path in
        path.move(to: CGPoint(x: 520, y: 155))
        path.addLine(to: CGPoint(x: 615, y: 190))
        path.addQuadCurve(to: CGPoint(x: 642, y: 258), control: CGPoint(x: 660, y: 209))
        path.addLine(to: CGPoint(x: 580, y: 406))
    }

    private static let peaks = Path { path in
        path.move(to: CGPoint(x: 236, y: 308))
        path.addLine(to: CGPoint(x: 314, y: 219))
        path.addQuadCurve(to: CGPoint(x: 347, y: 222), control: CGPoint(x: 332, y: 201))
        path.addLine(to: CGPoint(x: 388, y: 288))
        path.addLine(to: CGPoint(x: 407, y: 270))
        path.addQuadCurve(to: CGPoint(x: 436, y: 272), control: CGPoint(x: 423, y: 254))
        path.addLine(to: CGPoint(x: 476, y: 334))
    }

    private static let arrow = Path { path in
        path.move(to: CGPoint(x: 360, y: 479))
        path.addQuadCurve(to: CGPoint(x: 63, y: 413), control: CGPoint(x: 208, y: 458))
        path.move(to: CGPoint(x: 79, y: 374))
        path.addLine(to: CGPoint(x: 49, y: 414))
        path.addLine(to: CGPoint(x: 81, y: 459))
    }

    private static let trash = Path { path in
        path.move(to: CGPoint(x: 172, y: 508))
        path.addLine(to: CGPoint(x: 259, y: 508))
        path.move(to: CGPoint(x: 182, y: 524))
        path.addLine(to: CGPoint(x: 190, y: 592))
        path.addLine(to: CGPoint(x: 241, y: 592))
        path.addLine(to: CGPoint(x: 249, y: 524))
    }

    private static let check = Path { path in
        path.move(to: CGPoint(x: 477, y: 543))
        path.addLine(to: CGPoint(x: 502, y: 570))
        path.addLine(to: CGPoint(x: 555, y: 516))
    }

    private static let mirror = CGAffineTransform(translationX: 720, y: 0).scaledBy(x: -1, y: 1)

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / 720
            let transform = CGAffineTransform(scaleX: scale, y: scale)

            ZStack {
                trace(Self.card, transform, delay: 0, duration: 0.54)
                trace(Self.cardLeft, transform, delay: 0.06)
                trace(Self.cardRight, transform, delay: 0.1)
                trace(Self.peaks, transform, delay: 0.14)
                trace(Path(ellipseIn: CGRect(x: 400, y: 157, width: 56, height: 56)), transform, delay: 0.17)

                /*
                 */

                trace(Self.arrow, transform, delay: 0.23)
                trace(Self.arrow.applying(Self.mirror), transform, delay: 0.23)
                trace(Path(ellipseIn: CGRect(x: 127, y: 451, width: 178, height: 184)), transform, delay: 0.28)
                trace(Path(ellipseIn: CGRect(x: 426, y: 454, width: 180, height: 181)), transform, delay: 0.3)
                trace(Self.trash, transform, delay: 0.4, duration: 0.17)
                trace(Self.check, transform, delay: 0.42, duration: 0.15)
            }
            .shadow(color: PhotoCleanerStyle.violet, radius: 9)
        }
    }

    /*
     MARK: - Helpers
     */

    private func trace(_ path: Path, _ transform: CGAffineTransform, delay: Double, duration: Double = 0.29) -> some View {
        let outline = path.applying(transform)
        let line = outline.trim(from: 0, to: isDrawing ? 1 : 0)
        let colors = [Color.pink, PhotoCleanerStyle.pink, PhotoCleanerStyle.lavender, PhotoCleanerStyle.violet]

        return line
            .stroke(
                .linearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
            )
            .blur(radius: 3)
            .overlay {
                line.stroke(.white, style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
            }
            .overlay {
                outline
                    .trim(from: isDrawing ? 0.96 : 0, to: isDrawing ? 1 : 0)
                    .stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .shadow(color: .white, radius: 3)
            }
            .animation(.easeInOut(duration: duration).delay(delay), value: isDrawing)
    }
}
