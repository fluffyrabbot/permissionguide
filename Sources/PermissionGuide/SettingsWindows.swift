import AppKit

/// A window on screen, as far as the guide needs to know it.
struct ObservedWindow: Equatable, Sendable {
    enum Owner: Equatable, Sendable {
        case systemSettings
        /// A process that shows the system's own password, Touch ID and consent prompts.
        case systemPrompt
        /// The menu bar, the Dock and the like, which lie over everything.
        case screenFurniture
        case other
    }

    var processIdentifier: Int32
    var layer: Int
    var alpha: Double
    var frame: CGRect
    var owner: Owner
}

/// Where System Settings is and whether something the guide must not cover is up.
struct SettingsWindows: Equatable, Sendable {
    /// The frame of System Settings' main window, if it is on screen.
    var settingsFrame: CGRect?
    /// A sheet of System Settings, or a system prompt, is on screen. The guide stays out of
    /// sight then, so that it never lies over a confirmation button.
    var hasSheetOrPrompt = false

    /// Reads `windows`, which are in front-to-back order.
    init(windows: [ObservedWindow], ownProcessIdentifier: Int32, modalPanelLayer: Int) {
        var settingsIndex: Int?
        var largestArea: CGFloat = 0
        for (index, window) in windows.enumerated() {
            guard window.owner == .systemSettings, window.layer == 0, window.alpha > 0.01,
                  window.frame.width >= 300, window.frame.height >= 200
            else { continue }
            let area = window.frame.width * window.frame.height
            if settingsFrame == nil || area > largestArea {
                settingsFrame = window.frame
                settingsIndex = index
                largestArea = area
            }
        }

        var settingsWindowCount = 0
        for (index, window) in windows.enumerated() {
            guard window.alpha > 0.01, window.frame.width >= 100, window.frame.height >= 60 else { continue }
            switch window.owner {
            case .systemSettings:
                guard (0..<24).contains(window.layer) else { continue }
                settingsWindowCount += 1
                if window.layer > 0 { hasSheetOrPrompt = true }
            case .systemPrompt:
                if window.layer >= 0 { hasSheetOrPrompt = true }
            case .screenFurniture:
                continue
            case .other:
                // A sheet System Settings shows through another process lies over it, at
                // the modal level or in front of it at the ordinary one.
                guard let settingsFrame, let settingsIndex,
                      window.processIdentifier != ownProcessIdentifier,
                      window.frame.intersects(settingsFrame)
                else { continue }
                if window.layer == modalPanelLayer || (window.layer == 0 && index < settingsIndex) {
                    hasSheetOrPrompt = true
                }
            }
        }
        if settingsWindowCount > 1 { hasSheetOrPrompt = true }
    }
}

/// System Settings as it stands on screen now.
@MainActor
enum SystemSettings {
    static let bundleIdentifier = "com.apple.systempreferences"

    private static let promptOwners: Set<String> = [
        "SecurityAgent", "CoreServicesUIAgent", "LocalAuthenticationUIAgent",
        "UniversalAccessAuthWarn", "Open and Save Panel Service", "UserNotificationCenter",
    ]
    private static let furnitureOwners: Set<String> = [
        "Window Server", "Dock", "Control Center", "SystemUIServer", "Notification Center",
    ]

    static var processIdentifier: pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first?.processIdentifier
    }

    static var isFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleIdentifier
    }

    /// Whether System Settings has a window on screen, on this Space.
    static var hasWindowOnScreen: Bool {
        guard let processIdentifier else { return false }
        return windowList(.optionOnScreenOnly).contains {
            $0.processIdentifier == processIdentifier && $0.layer == 0
        }
    }

    /// Whether System Settings has a real window anywhere, on another Space or minimised
    /// included, as against having been closed.
    static var hasWindowAnywhere: Bool {
        guard let processIdentifier else { return false }
        return windowList(.optionAll).contains {
            $0.processIdentifier == processIdentifier && $0.layer == 0
                && $0.frame.width >= 300 && $0.frame.height >= 200
        }
    }

    /// The windows on screen read for the guide. Frames are in Quartz coordinates.
    static func windows() -> SettingsWindows {
        SettingsWindows(
            windows: windowList(.optionOnScreenOnly),
            ownProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
            modalPanelLayer: Int(CGWindowLevelForKey(.modalPanelWindow))
        )
    }

    private static func windowList(_ option: CGWindowListOption) -> [ObservedWindow] {
        let settings = processIdentifier
        let list = CGWindowListCopyWindowInfo([option, .excludeDesktopElements], kCGNullWindowID)
        guard let entries = list as? [[String: Any]] else { return [] }
        return entries.compactMap { entry in
            guard let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  let owner = entry[kCGWindowOwnerPID as String] as? Int32
            else { return nil }
            let name = entry[kCGWindowOwnerName as String] as? String ?? ""
            let kind: ObservedWindow.Owner
            if owner == settings || name == "System Settings" {
                kind = .systemSettings
            } else if promptOwners.contains(name) {
                kind = .systemPrompt
            } else if furnitureOwners.contains(name) {
                kind = .screenFurniture
            } else {
                kind = .other
            }
            return ObservedWindow(
                processIdentifier: owner,
                layer: entry[kCGWindowLayer as String] as? Int ?? 0,
                alpha: entry[kCGWindowAlpha as String] as? Double ?? 1,
                frame: frame,
                owner: kind
            )
        }
    }
}
