import AppKit

/// An application as System Settings will list it: its icon and its name.
struct ApplicationTile {
    static let height: CGFloat = 44

    let bundleURL: URL
    let name: String
    let icon: NSImage

    init(bundleURL: URL) {
        self.bundleURL = bundleURL
        let displayName = FileManager.default.displayName(atPath: bundleURL.path)
        name = displayName.hasSuffix(".app") ? String(displayName.dropLast(4)) : displayName
        icon = NSWorkspace.shared.icon(forFile: bundleURL.path)
        icon.size = NSSize(width: 32, height: 32)
    }

    func draw(in bounds: NSRect, isDark: Bool) {
        let background = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
        NSColor(white: isDark ? 0.18 : 0.89, alpha: 1).setFill()
        background.fill()
        NSColor(white: isDark ? 1 : 0, alpha: 0.10).setStroke()
        background.lineWidth = 1
        background.stroke()

        icon.draw(in: NSRect(x: 10, y: 6, width: 32, height: 32))
        name.draw(at: NSPoint(x: 52, y: 14), withAttributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor(white: isDark ? 0.94 : 0.12, alpha: 1),
        ])
    }

    func image(size: NSSize, isDark: Bool) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            draw(in: rect, isDark: isDark)
            return true
        }
    }
}

extension NSAppearance {
    var isDark: Bool {
        bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}

/// The tile in the guide, which drags the application's bundle to wherever it is dropped.
final class ApplicationTileView: NSView, NSDraggingSource {
    private let tile: ApplicationTile
    private var mouseDownEvent: NSEvent?

    init(frame: NSRect, tile: ApplicationTile) {
        self.tile = tile
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ApplicationTileView is made in code")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        tile.draw(in: bounds, isDark: effectiveAppearance.isDark)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
    }

    override func mouseDragged(with event: NSEvent) {
        guard let mouseDownEvent else { return }
        let start = mouseDownEvent.locationInWindow
        guard hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 3 else { return }

        let item = NSDraggingItem(pasteboardWriter: tile.bundleURL as NSURL)
        item.setDraggingFrame(bounds, contents: tile.image(size: bounds.size, isDark: effectiveAppearance.isDark))
        let session = beginDraggingSession(with: [item], event: mouseDownEvent, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = .none
        self.mouseDownEvent = nil
    }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }
}
