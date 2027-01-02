import AppKit
import CoreImage
import QuartzCore

/// The tile flying by itself from where the user clicked in the application's window to
/// its place in the guide, so that the eye follows it to System Settings.
@MainActor
final class TileFlight {
    private static let frameInterval: TimeInterval = 1.0 / 120
    private static let padding: CGFloat = 40
    private static let liftDuration: CFTimeInterval = 0.18
    private static let flightDuration: CFTimeInterval = 0.62
    /// A System Settings that has not opened by then gets no flight.
    private static let patience: CFTimeInterval = 4

    private let panel: NSPanel
    private let layer = CALayer()
    private let origin: NSPoint
    private let shownTime = CACurrentMediaTime()
    private var departureTime: CFTimeInterval?
    private(set) var isLiftSettled = false
    private(set) var timer: Timer?

    /// Where the tile lands, in screen coordinates.
    var destination: () -> NSPoint = { .zero }
    /// Called with how far the guide's panel has faded in, from 0 to 1.
    var onProgress: (CGFloat) -> Void = { _ in }
    var onEnd: () -> Void = {}

    /// Lifts a copy of the tile out of the application's window at `origin`.
    init(tile: ApplicationTile, size: NSSize, from origin: NSPoint) {
        self.origin = origin
        let panelSize = NSSize(width: size.width + 2 * Self.padding, height: size.height + 2 * Self.padding)
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        let host = NSView(frame: NSRect(origin: .zero, size: panelSize))
        host.layer = CALayer()
        host.wantsLayer = true
        host.layerUsesCoreImageFilters = true
        layer.bounds = CGRect(origin: .zero, size: size)
        layer.position = CGPoint(x: panelSize.width / 2, y: panelSize.height / 2)
        layer.contents = tile.image(size: size, isDark: NSApp.effectiveAppearance.isDark)
        layer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: -6)
        if let blur = CIFilter(name: "CIGaussianBlur") {
            blur.name = "blur"
            blur.setValue(0, forKey: kCIInputRadiusKey)
            layer.filters = [blur]
        }
        host.layer?.addSublayer(layer)
        panel.contentView = host

        place(centre: origin, scale: 0.7, blur: 4, opacity: 0)
        panel.orderFrontRegardless()
        let timer = Timer(timeInterval: Self.frameInterval, repeats: true) { [weak self] timer in
            let shouldInvalidate = MainActor.assumeIsolated {
                guard let self else { return true }
                self.step()
                return false
            }
            if shouldInvalidate {
                timer.invalidate()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The guide is in place: the tile leaves for it, if it has not already.
    func depart() {
        guard timer != nil else { return }
        if departureTime == nil {
            departureTime = CACurrentMediaTime()
            if isLiftSettled {
                isLiftSettled = false
                timer?.fireDate = Date()
            }
        }
        panel.orderFrontRegardless()
    }

    func end() {
        guard timer != nil else { return }
        timer?.invalidate()
        timer = nil
        panel.orderOut(nil)
        onEnd()
    }

    private func step() {
        step(at: CACurrentMediaTime())
    }

    func step(at now: CFTimeInterval) {
        guard let departureTime else {
            // Lifted out of the window, waiting for System Settings to open.
            let elapsed = now - shownTime
            if elapsed >= Self.patience {
                end()
                return
            }
            let rawProgress = elapsed / Self.liftDuration
            if rawProgress >= 1 {
                if !isLiftSettled {
                    isLiftSettled = true
                    place(centre: NSPoint(x: origin.x, y: origin.y + 12), scale: 0.8, blur: 0, opacity: 1)
                }
                timer?.fireDate = Date(timeIntervalSinceNow: Self.patience - elapsed)
                return
            }
            let t = Self.easeOutCubic(Self.unit(rawProgress))
            place(centre: NSPoint(x: origin.x, y: origin.y + 12 * t), scale: 0.7 + 0.1 * t, blur: 4 * (1 - t), opacity: t)
            return
        }
        let t = Self.unit((now - departureTime) / Self.flightDuration)
        let e = Self.easeInOutCubic(t)
        let start = NSPoint(x: origin.x, y: origin.y + 12)
        let end = destination()
        let distance = hypot(end.x - start.x, end.y - start.y)
        let control = NSPoint(x: (start.x + end.x) / 2, y: max(start.y, end.y) + min(160, distance * 0.25))
        let u = 1 - e
        let point = NSPoint(
            x: u * u * start.x + 2 * u * e * control.x + e * e * end.x,
            y: u * u * start.y + 2 * u * e * control.y + e * e * end.y
        )
        place(centre: point, scale: 0.8 + 0.2 * e, blur: 6 * sin(.pi * e), opacity: 1)
        onProgress(Self.easeOutCubic(Self.unit((t - 0.45) / 0.55)))
        if t >= 1 { self.end() }
    }

    private func place(centre: NSPoint, scale: CGFloat, blur: CGFloat, opacity: CGFloat) {
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: centre.x - size.width / 2, y: centre.y - size.height / 2))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = CATransform3DMakeScale(scale, scale, 1)
        layer.opacity = Float(opacity)
        layer.setValue(blur, forKeyPath: "filters.blur.inputRadius")
        CATransaction.commit()
    }

    private static func unit(_ value: CGFloat) -> CGFloat { min(max(value, 0), 1) }
    private static func easeOutCubic(_ t: CGFloat) -> CGFloat { 1 - pow(1 - t, 3) }
    private static func easeInOutCubic(_ t: CGFloat) -> CGFloat {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
}
