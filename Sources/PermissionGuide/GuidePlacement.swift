import CoreGraphics

/// The two forms of the guide's panel.
enum GuideForm: Equatable, Sendable {
    /// The application's tile to drag, with the instruction above it.
    case tile
    /// The instruction alone, for a list that refuses dragged applications.
    case bar
}

/// Where the guide's panel goes, in AppKit screen coordinates (origin at the bottom left).
enum GuidePlacement {
    static let edgeMargin: CGFloat = 8
    /// The band along the bottom of System Settings where its confirmation buttons sit.
    static let confirmationBandHeight: CGFloat = 120

    /// The panel's origin for System Settings at `settings` on a screen whose visible
    /// frame is `visible`.
    ///
    /// The tile sits in the lower right corner of System Settings, under the list. The bar
    /// goes with panes whose confirmation buttons run along the bottom of System Settings
    /// and its sheets, so it is put above System Settings, else below it, else at the top of
    /// the screen, and never over that band.
    static func origin(settings: CGRect, visible: CGRect, panel: CGSize, form: GuideForm) -> CGPoint {
        let minX = visible.minX + edgeMargin
        let maxX = visible.maxX - panel.width - edgeMargin
        let minY = visible.minY + edgeMargin
        let maxY = visible.maxY - panel.height - edgeMargin

        switch form {
        case .tile:
            return CGPoint(
                x: clamp(settings.maxX - panel.width - 16, minX, maxX),
                y: clamp(settings.minY + 16, minY, maxY)
            )
        case .bar:
            let gap: CGFloat = 12
            let x = clamp(settings.midX - panel.width / 2, minX, maxX)
            let above = settings.maxY + gap
            let below = settings.minY - panel.height - gap
            if above >= minY, above <= maxY {
                return CGPoint(x: x, y: above)
            }
            if below >= minY, below <= maxY {
                return CGPoint(x: x, y: below)
            }
            var y = clamp(visible.maxY - panel.height - gap, minY, maxY)
            let bandTop = settings.minY + min(confirmationBandHeight, settings.height)
            if y < bandTop, maxY > y {
                y = maxY
            }
            return CGPoint(x: x, y: y)
        }
    }

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        lower > upper ? lower : min(max(value, lower), upper)
    }
}
