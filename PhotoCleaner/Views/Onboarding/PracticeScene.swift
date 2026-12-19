import SwiftUI

// Vector samples keep the practice deck independent of Photos and network access.
enum PracticeScene: Int, CaseIterable {

    /*
     MARK: - Properties
     */

    case alpine, desert, coast

    var title: LocalizedStringKey {
        switch self {
        case .alpine: "Mountain lake"
        case .desert: "Desert sunset"
        case .coast: "Blue lagoon"
        }
    }

    private var sky: [Color] {
        switch self {
        case .alpine: [.indigo, .purple, PhotoCleanerStyle.pink, .orange]
        case .desert: [.purple, .pink, .orange, .yellow]
        case .coast: [.blue, .cyan, .mint, .yellow]
        }
    }

    private var shadow: Color {
        switch self {
        case .alpine: .indigo
        case .desert: .red
        case .coast: .teal
        }
    }

    /*
     MARK: - Artwork
     */

    @ViewBuilder
    var Artwork: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 200, y: size.height / 200)
            let frame = Path(CGRect(x: 0, y: 0, width: 200, height: 200))
            let sun = CGPoint(x: self == .desert ? 54 : 132, y: self == .coast ? 54 : 64)
            context.fill(frame, with: .linearGradient(
                Gradient(colors: sky), startPoint: .zero, endPoint: CGPoint(x: 8, y: 125)
            ))
            context.fill(frame, with: .radialGradient(
                Gradient(colors: [.yellow.opacity(0.8), .clear]), center: sun, startRadius: 8, endRadius: 64
            ))
            context.fill(Path(ellipseIn: CGRect(x: sun.x - 19, y: sun.y - 19, width: 38, height: 38)), with: .color(.white))
            for index in 0..<9 {
                let point = CGPoint(x: (index * 47 + 12) % 200, y: (index * 27 + 8) % 45)
                context.fill(Path(ellipseIn: CGRect(origin: point, size: CGSize(width: 1.6, height: 1.6))), with: .color(.white.opacity(0.8)))
            }

            /*
             */

            if self == .desert {
                for layer in 0..<5 {
                    var dune = Path()
                    let height = CGFloat(92 + layer * 21)
                    let wave: CGFloat = layer.isMultiple(of: 2) ? 65 : -65
                    dune.move(to: CGPoint(x: 0, y: height))
                    dune.addCurve(to: CGPoint(x: 200, y: height - 5),
                                  control1: CGPoint(x: 75, y: height - wave),
                                  control2: CGPoint(x: 150, y: height + wave))
                    dune.addLines([CGPoint(x: 200, y: 200), CGPoint(x: 0, y: 200)])
                    context.fill(dune, with: .linearGradient(
                        Gradient(colors: [.orange, shadow, .purple]),
                        startPoint: CGPoint(x: 0, y: height), endPoint: CGPoint(x: 190, y: height + wave)
                    ))
                    context.fill(dune, with: .color(.indigo.opacity(Double(layer) * 0.16)))
                }
            } else {
                drawLake(in: &context, sun: sun)
            }
        }
    }

    /*
     MARK: - Helpers
     */

    private func drawLake(in context: inout GraphicsContext, sun: CGPoint) {
        for layer in 0..<3 {
            let edge = CGFloat(46 + layer * 28)
            var ridge = Path()
            ridge.move(to: CGPoint(x: 0, y: 125))
            for step in 0...10 {
                let wave = sin(Double(step * 11 + layer * 4)) * 22
                let height = edge + (self == .alpine ? wave : wave / 2 + 18)
                ridge.addLine(to: CGPoint(x: CGFloat(step * 20), y: min(124, height + CGFloat(step % 3) * 10)))
            }
            ridge.addLine(to: CGPoint(x: 200, y: 125))
            context.fill(ridge, with: .linearGradient(
                Gradient(colors: [shadow, shadow.opacity(0.5)]),
                startPoint: CGPoint(x: 50, y: edge), endPoint: CGPoint(x: 50, y: 125)
            ))
            context.fill(ridge, with: .color(.black.opacity(Double(layer) * 0.14)))
        }

        let lake = Path(CGRect(x: 0, y: 125, width: 200, height: 75))
        context.fill(lake, with: .linearGradient(
            Gradient(colors: [sky[2], shadow, .indigo]),
            startPoint: CGPoint(x: 0, y: 125), endPoint: CGPoint(x: 0, y: 201)
        ))
        for step in 0..<22 {
            let length = CGFloat((step * 7) % 27 + 4)
            let position = sun.x + CGFloat((step * 5) % 17) - 8
            let reflection = CGRect(x: position - length / 2, y: CGFloat(126 + step * 3), width: length, height: 1.3)
            context.fill(Path(roundedRect: reflection, cornerRadius: 1), with: .color(.white.opacity(0.55)))
        }

        if self == .alpine {
            for step in 0...5 {
                let height = CGFloat((step * 37) % 85 + 38)
                let center = CGFloat(step * 14)
                var pine = Path()
                pine.addLines([CGPoint(x: center, y: 200 - height),
                               CGPoint(x: center - 16, y: 200), CGPoint(x: center + 16, y: 200)])
                context.fill(pine, with: .color(PhotoCleanerStyle.background.opacity(0.85)))
            }
        } else {
            var sail = Path()
            sail.addLines([CGPoint(x: 52, y: 96), CGPoint(x: 79, y: 144), CGPoint(x: 52, y: 144)])
            sail.move(to: CGPoint(x: 49, y: 109))
            sail.addLines([CGPoint(x: 30, y: 144), CGPoint(x: 49, y: 144)])
            context.fill(sail, with: .color(.white))
            context.fill(Path(roundedRect: CGRect(x: 28, y: 147, width: 54, height: 6), cornerRadius: 3), with: .color(.indigo))
        }
    }
}
