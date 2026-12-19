import SwiftUI

struct CleanupConfetti: View, Animatable {

    /*
     MARK: - Properties
     */

    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        Canvas { context, size in
            guard
                progress > 0,
                progress < 1
            else { return }

            let colors = [PhotoCleanerStyle.pink, PhotoCleanerStyle.lavender, .orange, .mint, .cyan]
            let origin = CGPoint(x: size.width / 2, y: 54)
            for index in 0..<32 {
                let direction: CGFloat = index.isMultiple(of: 2) ? -1 : 1
                let speed = CGFloat((index * 23) % 61) / 100 + 0.56
                let rise = CGFloat(90 + (index * 37) % 156)
                var piece = context
                piece.opacity = min(1, (1 - progress) * 3)
                piece.translateBy(
                    x: origin.x + size.width * 0.5 * progress * speed * direction,
                    y: origin.y - rise * progress + 295 * progress * progress
                )
                piece.rotate(by: .radians(progress * CGFloat(index + 7)))
                piece.fill(Path(roundedRect: CGRect(x: -2, y: -4, width: 4, height: 8), cornerRadius: 1),
                           with: .color(colors[index % colors.count]))
            }
        }
    }
}
