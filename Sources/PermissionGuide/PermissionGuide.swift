import AppKit

/// Leads the user to grant one permission held in System Settings: opens System Settings at
/// the list, and docks beside it a small panel holding the application's tile, which is
/// dragged into the list. For a list that takes no dragged application the panel is a bar
/// that says what to do instead.
///
/// The panel follows System Settings, keeps out of sight while another application is in
/// front or a sheet or system prompt is up, reopens the pane if System Settings is closed
/// with the permission still missing, and closes itself the moment the permission is
/// granted. An application with a window of its own is then brought back to the front.
///
/// The code is spaceman's Accessibility guide (`native/permission_guide.m`, Kit Langton)
/// written again in Swift; the flow is that of the Codex app's Computer Use onboarding. See
/// "Credits" in the readme.
@MainActor
public final class PermissionGuide: NSObject, NSWindowDelegate {
    /// How many times the pane is reopened after System Settings is closed under the guide.
    private static let reopenLimit = 2

    public let list: SettingsList
    /// Called once when the permission is found granted while the guide is showing.
    public var onGrant: (() -> Void)?

    private let tile: ApplicationTile
    private let isGranted: () -> Bool
    private let pane: SettingsPane
    private var panel: NSPanel?
    private var tileView: ApplicationTileView?
    private var flight: TileFlight?
    private(set) var timer: Timer?
    private(set) var returnTask: Task<Void, Never>?
    private(set) var returning = ReturnFromSettings()
    private var hasSeenSettings = false
    private var wasMovedByUser = false
    private var isPlacing = false
    private var reopenCount = 0

    /// - Parameters:
    ///   - list: The list the application has to be in.
    ///   - application: The bundle to list.
    ///   - isGranted: Whether the permission is held now. It is asked eight times a second
    ///     while the guide is showing, so it has to answer from the system's current state
    ///     and cheaply.
    public convenience init(
        list: SettingsList,
        application: URL = Bundle.main.bundleURL,
        isGranted: @escaping @MainActor () -> Bool
    ) {
        self.init(list: list, application: application, pane: SettingsPane(), isGranted: isGranted)
    }

    init(
        list: SettingsList,
        application: URL,
        pane: SettingsPane,
        isGranted: @escaping @MainActor () -> Bool
    ) {
        self.list = list
        tile = ApplicationTile(bundleURL: application.standardizedFileURL)
        self.pane = pane
        self.isGranted = isGranted
    }

    /// The application's name as System Settings lists it.
    public var applicationName: String { tile.name }

    /// What to do in System Settings, for the application's own windows and menus.
    public var instruction: String { list.instruction(forApplicationNamed: tile.name) }

    /// Whether the guide is open, on screen or waiting for System Settings to come back.
    public var isActive: Bool { panel != nil }

    /// Opens System Settings at the list and, while the permission is missing, docks the
    /// guide beside it. Called from a
    /// click in one of the application's windows, the tile flies from the click to the
    /// guide, unless the user has asked for reduced motion.
    public func show() {
        let click = NSEvent.mouseLocation
        let form: GuideForm = list.admission == .dragging ? .tile : .bar
        let flies = form == .tile && isInApplicationWindow(click)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        close()
        reopenCount = 0
        guard pane.open(list.settingsURL) else { return }
        // With the permission held there is nothing to lead to: the pane alone, as for an
        // executable outside any bundle, which has nothing to drag.
        guard !isGranted(), tile.bundleURL.pathExtension.lowercased() == "app" else { return }

        let panel = makePanel(form: form)
        self.panel = panel
        if flies, let tileView {
            tileView.isHidden = true
            panel.alphaValue = 0
            let flight = TileFlight(tile: tile, size: tileView.frame.size, from: click)
            flight.destination = { [weak self] in self?.tileCentre ?? click }
            flight.onProgress = { [weak self] in self?.panel?.alphaValue = $0 }
            flight.onEnd = { [weak self] in
                self?.flight = nil
                self?.tileView?.isHidden = false
                self?.panel?.alphaValue = 1
            }
            self.flight = flight
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] timer in
            let shouldInvalidate = MainActor.assumeIsolated {
                guard let self else { return true }
                self.update()
                return false
            }
            if shouldInvalidate {
                timer.invalidate()
            }
        }
        update()
    }

    /// Dismisses the guide and stands down anything still waiting on System Settings.
    public func close() {
        pane.cancel()
        flight?.end()
        timer?.invalidate()
        timer = nil
        returnTask?.cancel()
        returnTask = nil
        returning = ReturnFromSettings()
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel = nil
        tileView = nil
        hasSeenSettings = false
        wasMovedByUser = false
        isPlacing = false
    }

    // MARK: Following System Settings

    private func update() {
        guard let panel else { return }
        if isGranted() {
            close()
            returnFromSettings()
            onGrant?()
            return
        }
        let windows = SystemSettings.windows()
        guard let quartzFrame = windows.settingsFrame else {
            guard hasSeenSettings else { return }
            // On another Space or minimised: wait for it, out of sight.
            panel.orderOut(nil)
            if SystemSettings.hasWindowAnywhere { return }
            // Closed with the permission still missing: bring the pane back, a few times,
            // sooner than leave the guide pointing at nothing.
            guard reopenCount < Self.reopenLimit else {
                close()
                return
            }
            reopenCount += 1
            hasSeenSettings = false
            if !pane.open(list.settingsURL) {
                close()
            }
            return
        }
        hasSeenSettings = true
        guard SystemSettings.isFrontmost, !windows.hasSheetOrPrompt else {
            if windows.hasSheetOrPrompt { flight?.end() }
            panel.orderOut(nil)
            return
        }

        if !wasMovedByUser {
            let screens = NSScreen.screens
            let settings = Self.appKitFrame(quartzFrame, screens: screens)
            let screen = screens.first { $0.frame.intersects(settings) } ?? NSScreen.main
            let origin = GuidePlacement.origin(
                settings: settings,
                visible: screen?.visibleFrame ?? settings,
                panel: panel.frame.size,
                form: tileView == nil ? .bar : .tile
            )
            if panel.frame.origin != origin {
                isPlacing = true
                panel.setFrameOrigin(origin)
                isPlacing = false
            }
        }
        flight?.depart()
        isPlacing = true
        panel.orderFrontRegardless()
        isPlacing = false
    }

    public func windowDidMove(_ notification: Notification) {
        if !isPlacing { wasMovedByUser = true }
    }

    private var tileCentre: NSPoint? {
        guard let panel, let tileView else { return nil }
        let frame = panel.convertToScreen(tileView.convert(tileView.bounds, to: nil))
        return NSPoint(x: frame.midX, y: frame.midY)
    }

    private func isInApplicationWindow(_ point: NSPoint) -> Bool {
        NSApp.windows.contains { $0.isVisible && $0 !== panel && $0.level == .normal && $0.frame.contains(point) }
    }

    private static func appKitFrame(_ quartz: CGRect, screens: [NSScreen]) -> NSRect {
        guard let primary = screens.first else { return quartz }
        return NSRect(
            x: quartz.minX, y: primary.frame.height - quartz.maxY,
            width: quartz.width, height: quartz.height
        )
    }

    // MARK: Returning to the application

    /// An application with a window of its own comes back to the front once the grant is
    /// made, while System Settings is still in front.
    private func returnFromSettings() {
        guard NSApp.windows.contains(where: { $0.isVisible && $0.level == .normal }) else { return }
        scheduleReturn(at: ProcessInfo.processInfo.systemUptime)
    }

    func scheduleReturn(at time: TimeInterval) {
        returning.noteGrant(at: time)
        returnTask?.cancel()
        returnTask = Task { [weak self] in
            while !Task.isCancelled {
                let keepWaiting: Bool = {
                    guard let self, self.returning.isPending else { return false }
                    let focus = SettingsFocus(
                        isSettingsFrontmost: SystemSettings.isFrontmost,
                        isApplicationActive: NSApp.isActive
                    )
                    if self.returning.shouldReturn(at: ProcessInfo.processInfo.systemUptime, focus: focus) {
                        NSApp.activate()
                    }
                    return self.returning.isPending
                }()
                guard keepWaiting else { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    // MARK: The panel

    private func makePanel(form: GuideForm) -> NSPanel {
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let text = list.guideInstruction(forApplicationNamed: tile.name)
        let instruction = GuideLabel(labelWithString: text)
        instruction.font = font
        instruction.textColor = .labelColor
        instruction.lineBreakMode = .byTruncatingTail
        // The width the label needs, which is more than that of its text drawn bare.
        let textWidth = ceil(instruction.fittingSize.width) + 66
        let widest = (NSScreen.main?.visibleFrame.width ?? .greatestFiniteMagnitude) - 32
        let size: NSSize
        switch form {
        case .tile: size = NSSize(width: min(max(480, textWidth), widest), height: 116)
        case .bar: size = NSSize(width: max(min(textWidth, widest), 320), height: 52)
        }

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        panel.delegate = self
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true

        let content = GuideContentView(frame: NSRect(origin: .zero, size: size))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        content.layer?.cornerRadius = form == .tile ? 20 : 14
        content.layer?.borderWidth = 1
        content.layer?.borderColor = NSColor(white: 0, alpha: 0.10).cgColor

        let rowY = form == .tile ? 76 : (size.height - 18) / 2
        instruction.frame = NSRect(x: 18, y: rowY, width: size.width - 66, height: 18)
        content.addSubview(instruction)

        let closeButton = GuideCloseButton(frame: NSRect(x: size.width - 36, y: rowY - 3, width: 24, height: 24))
        closeButton.isBordered = false
        closeButton.setButtonType(.momentaryPushIn)
        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Dismiss")?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        closeButton.imagePosition = .imageOnly
        closeButton.contentTintColor = .secondaryLabelColor
        closeButton.toolTip = "Dismiss"
        closeButton.target = self
        closeButton.action = #selector(dismiss)
        content.addSubview(closeButton)

        if form == .tile {
            let tileView = ApplicationTileView(
                frame: NSRect(x: 18, y: 17, width: size.width - 36, height: ApplicationTile.height),
                tile: tile
            )
            content.addSubview(tileView)
            self.tileView = tileView
        }
        panel.contentView = content
        return panel
    }

    @objc private func dismiss() {
        close()
    }
}

/// The panel's background, by which it is dragged about.
private final class GuideContentView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
}

private final class GuideLabel: NSTextField {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

private final class GuideCloseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
