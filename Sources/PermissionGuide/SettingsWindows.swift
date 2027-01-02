import AppKit
import Security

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
    static let applicationPath = "/System/Applications/System Settings.app"
    static let applicationURL = URL(fileURLWithPath: applicationPath)

    private static let signingRequirementString =
        "identifier \"\(bundleIdentifier)\" and anchor apple" as CFString
    private static let promptOwners: Set<String> = [
        "SecurityAgent", "CoreServicesUIAgent", "LocalAuthenticationUIAgent",
        "UniversalAccessAuthWarn", "Open and Save Panel Service", "UserNotificationCenter",
    ]
    private static let furnitureOwners: Set<String> = [
        "Window Server", "Dock", "Control Center", "SystemUIServer", "Notification Center",
    ]
    private static var verifiedApplication: NSRunningApplication?

    static var runningApplication: NSRunningApplication? {
        if let app = verifiedApplication {
            if !app.isTerminated, isGenuineBundleURL(app.bundleURL) {
                return app
            }
            verifiedApplication = nil
        }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier) {
            if recordVerifiedApplication(app) {
                return app
            }
        }
        return nil
    }

    static var processIdentifier: pid_t? {
        runningApplication?.processIdentifier
    }

    static var isFrontmost: Bool {
        guard let processIdentifier,
              let frontmost = NSWorkspace.shared.frontmostApplication
        else { return false }
        return frontmost.processIdentifier == processIdentifier
    }

    /// Whether `url` points to the genuine System Settings bundle path.
    static func isGenuineBundleURL(_ url: URL?, expected: URL = applicationURL) -> Bool {
        guard let url, url.isFileURL else { return false }
        let expectedPath = expected.standardizedFileURL.path
        if url.path == expectedPath { return true }
        return url.resolvingSymlinksInPath().standardizedFileURL.path
            == expected.resolvingSymlinksInPath().standardizedFileURL.path
    }

    static func hasValidAppleSignature(processIdentifier pid: pid_t) -> Bool {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(signingRequirementString, [], &requirement) == errSecSuccess,
              let requirement
        else { return false }
        var code: SecCode?
        let attributes = [kSecGuestAttributePid: pid] as CFDictionary
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess,
              let code
        else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }

    static func hasValidAppleSignature(bundleURL url: URL) -> Bool {
        guard url.isFileURL else { return false }
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(signingRequirementString, [], &requirement) == errSecSuccess,
              let requirement
        else { return false }
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode
        else { return false }
        return SecStaticCodeCheckValidity(staticCode, [], requirement) == errSecSuccess
    }

    @discardableResult
    static func recordVerifiedApplication(_ app: NSRunningApplication) -> Bool {
        guard !app.isTerminated,
              app.bundleIdentifier == bundleIdentifier,
              isGenuineBundleURL(app.bundleURL),
              hasValidAppleSignature(processIdentifier: app.processIdentifier)
        else { return false }
        verifiedApplication = app
        return true
    }

    static func classifyOwner(
        processIdentifier owner: Int32,
        ownerName name: String,
        settingsProcessIdentifier settings: pid_t?
    ) -> ObservedWindow.Owner {
        if let settings, owner == settings {
            return .systemSettings
        }
        if promptOwners.contains(name) {
            return .systemPrompt
        }
        if furnitureOwners.contains(name) {
            return .screenFurniture
        }
        return .other
    }

    /// Whether System Settings has a real window on screen, on this Space.
    static var hasWindowOnScreen: Bool {
        guard let processIdentifier else { return false }
        return rawWindowList(.optionOnScreenOnly).contains { entry in
            guard entry[kCGWindowOwnerPID as String] as? Int32 == processIdentifier,
                  (entry[kCGWindowLayer as String] as? Int ?? 0) == 0,
                  let frame = windowFrame(in: entry)
            else { return false }
            return frame.width >= 300 && frame.height >= 200
        }
    }

    /// Whether System Settings has a real window anywhere, on another Space or minimised
    /// included, as against having been closed.
    static var hasWindowAnywhere: Bool {
        guard let processIdentifier else { return false }
        return rawWindowList(.optionAll).contains { entry in
            guard entry[kCGWindowOwnerPID as String] as? Int32 == processIdentifier,
                  (entry[kCGWindowLayer as String] as? Int ?? 0) == 0,
                  let frame = windowFrame(in: entry)
            else { return false }
            return frame.width >= 300 && frame.height >= 200
        }
    }

    /// The windows on screen read for the guide. Frames are in Quartz coordinates.
    static func windows() -> SettingsWindows {
        let settings = processIdentifier
        let observed: [ObservedWindow] = rawWindowList(.optionOnScreenOnly).compactMap { entry in
            let alpha = entry[kCGWindowAlpha as String] as? Double ?? 1
            guard alpha > 0.01,
                  let frame = windowFrame(in: entry),
                  frame.width >= 100, frame.height >= 60,
                  let owner = entry[kCGWindowOwnerPID as String] as? Int32
            else { return nil }
            let name = entry[kCGWindowOwnerName as String] as? String ?? ""
            let kind = classifyOwner(
                processIdentifier: owner,
                ownerName: name,
                settingsProcessIdentifier: settings
            )
            return ObservedWindow(
                processIdentifier: owner,
                layer: entry[kCGWindowLayer as String] as? Int ?? 0,
                alpha: alpha,
                frame: frame,
                owner: kind
            )
        }
        return SettingsWindows(
            windows: observed,
            ownProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
            modalPanelLayer: Int(CGWindowLevelForKey(.modalPanelWindow))
        )
    }

    private static func rawWindowList(_ option: CGWindowListOption) -> [[String: Any]] {
        let list = CGWindowListCopyWindowInfo([option, .excludeDesktopElements], kCGNullWindowID)
        return list as? [[String: Any]] ?? []
    }

    private static func windowFrame(in entry: [String: Any]) -> CGRect? {
        guard let bounds = entry[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: bounds)
    }
}
