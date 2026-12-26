import CoreGraphics

// Both panes track the same point in the photo, even when their aspect ratios differ.
nonisolated struct ComparisonZoom {

    /*
     MARK: - Properties
     */

    private(set) var scale: CGFloat = 1
    private var center = CGPoint(x: 0.5, y: 0.5)

    /*
     MARK: - Actions
     */

    static func focused(on area: CGRect) -> Self {
        var result = Self()
        result.scale = min(5, max(2, 0.55 / max(0.01, max(area.width, area.height))))
        result.center = CGPoint(x: area.midX, y: area.midY)
        return result
    }

    func zoomed(by factor: CGFloat, around anchor: CGPoint, image: CGSize, in pane: CGSize) -> Self {
        var result = self
        result.scale = min(5, max(1, scale * factor))
        let offset = getOffset(image: image, in: pane)
        let ratio = result.scale / scale
        let proposed = CGSize(
            width: offset.width * ratio + (anchor.x - pane.width / 2) * (1 - ratio),
            height: offset.height * ratio + (anchor.y - pane.height / 2) * (1 - ratio)
        )
        result.setOffset(proposed, image: image, in: pane)
        return result
    }

    func panned(by translation: CGSize, image: CGSize, in pane: CGSize) -> Self {
        var result = self
        let offset = getOffset(image: image, in: pane)
        let proposed = CGSize(width: offset.width + translation.width, height: offset.height + translation.height)
        result.setOffset(proposed, image: image, in: pane)
        return result
    }

    /*
     MARK: - Helpers
     */

    func getOffset(image: CGSize, in pane: CGSize, correction: CGSize = .zero) -> CGSize {
        let size = getSize(image: image, in: pane)
        return getClampedOffset(
            CGSize(width: (0.5 - center.x - correction.width) * size.width,
                   height: (0.5 - center.y - correction.height) * size.height),
            size: size, in: pane
        )
    }

    private mutating func setOffset(_ proposed: CGSize, image: CGSize, in pane: CGSize) {
        let size = getSize(image: image, in: pane)
        let offset = getClampedOffset(proposed, size: size, in: pane)
        center = CGPoint(x: 0.5 - offset.width / max(1, size.width), y: 0.5 - offset.height / max(1, size.height))
    }

    private func getSize(image: CGSize, in pane: CGSize) -> CGSize {
        let fit = min(pane.width / max(1, image.width), pane.height / max(1, image.height))
        return CGSize(width: image.width * fit * scale, height: image.height * fit * scale)
    }

    private func getClampedOffset(_ offset: CGSize, size: CGSize, in pane: CGSize) -> CGSize {
        let horizontal = max(0, (size.width - pane.width) / 2)
        let vertical = max(0, (size.height - pane.height) / 2)
        return CGSize(width: min(horizontal, max(-horizontal, offset.width)),
                      height: min(vertical, max(-vertical, offset.height)))
    }
}
