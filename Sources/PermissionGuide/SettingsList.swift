import Foundation

/// A list of applications in System Settings that an application has to be in, and switched
/// on in, to hold a permission: one of the lists under Privacy & Security, or the background
/// switches under Login Items.
public struct SettingsList: Equatable, Sendable {
    /// What the user does in System Settings to let the application in.
    public enum Admission: Equatable, Sendable {
        /// Drags the application into the list, from the guide's tile.
        case dragging
        /// Adds the application with the list's own controls, or from the notification
        /// macOS posts when the application asks.
        case adding
        /// Switches the application on: the list holds it already, once it has asked, with
        /// its switch off.
        case switchingOn
    }

    /// The URL scheme required for System Settings panes.
    public static let settingsURLScheme = "x-apple.systempreferences"

    /// The name System Settings shows for the list.
    public let name: String
    /// Opens System Settings at the list. Non-`x-apple.systempreferences` URLs are rejected
    /// when opening System Settings.
    public let settingsURL: URL
    public let admission: Admission

    public init(name: String, settingsURL: URL, admission: Admission) {
        self.name = name
        self.settingsURL = settingsURL
        self.admission = admission
    }

    /// Whether `url` uses a valid System Settings pane URL (`x-apple.systempreferences:<pane>[?<anchor>]`).
    public static func isValidSettingsURL(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == settingsURLScheme,
              components.host == nil,
              components.user == nil,
              components.password == nil,
              components.port == nil
        else { return false }
        let path = components.path
        let allowedPath = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !path.isEmpty,
              !path.contains(".."),
              path.unicodeScalars.allSatisfy({ allowedPath.contains($0) })
        else { return false }
        for field in [components.query, components.fragment] {
            if let value = field,
               value.rangeOfCharacter(from: .whitespacesAndNewlines) != nil
                   || value.rangeOfCharacter(from: .controlCharacters) != nil {
                return false
            }
        }
        return true
    }

    /// Whether `settingsURL` uses the `x-apple.systempreferences` scheme.
    public var hasValidSettingsURL: Bool {
        Self.isValidSettingsURL(settingsURL)
    }

    /// Accessibility. macOS 27.0 renamed the list to Device Control and Data Access; macOS
    /// 27.3 renamed it again to System & App Protection Override and stopped taking
    /// dragged applications, asking instead for a click on the Privacy & Security
    /// notification or the pane's own controls. (As spaceman records it; not measured here.)
    public static func accessibility(
        on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> SettingsList {
        let name: String
        if version.isAtLeast(27, 3) {
            name = "System & App Protection Override"
        } else if version.isAtLeast(27, 0) {
            name = "Device Control and Data Access"
        } else {
            name = "Accessibility"
        }
        return SettingsList(
            name: name,
            settingsURL: privacyPane("Privacy_Accessibility"),
            admission: version.isAtLeast(27, 3) ? .adding : .dragging
        )
    }

    /// Screen recording: Screen & System Audio Recording from macOS 15, Screen Recording
    /// before it.
    public static func screenRecording(
        on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> SettingsList {
        SettingsList(
            name: version.isAtLeast(15, 0) ? "Screen & System Audio Recording" : "Screen Recording",
            settingsURL: privacyPane("Privacy_ScreenCapture"),
            admission: .dragging
        )
    }

    /// System Audio Recording Only, the second list of the Screen & System Audio Recording
    /// pane.
    public static let systemAudioRecording = SettingsList(
        name: "System Audio Recording Only",
        settingsURL: privacyPane("Privacy_AudioCapture"),
        admission: .dragging
    )

    /// Speech Recognition. An application is listed once it has asked
    /// (`SFSpeechRecognizer.requestAuthorization`), and switched on there after it was refused.
    public static let speechRecognition = SettingsList(
        name: "Speech Recognition",
        settingsURL: privacyPane("Privacy_SpeechRecognition"),
        admission: .switchingOn
    )

    /// The switches under Login Items (Login Items & Extensions from macOS 15) for what an
    /// application runs in the background: App Background Activity on macOS 26 (measured on
    /// 26.6), Allow in the Background before it. An application registered to open at login
    /// (`SMAppService.mainApp`) whose switch here is off stands as `requiresApproval`.
    public static func appBackgroundActivity(
        on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> SettingsList {
        SettingsList(
            name: version.isAtLeast(26, 0) ? "App Background Activity" : "Allow in the Background",
            settingsURL: URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!,
            admission: .switchingOn
        )
    }

    /// What to do in System Settings while the permission is missing, for an application's
    /// own windows and menus. It never says to drag into a list that refuses it.
    public func instruction(forApplicationNamed application: String) -> String {
        switch admission {
        case .dragging:
            "Drag \(application) into the \(name) list, or switch it on in System Settings."
        case .adding:
            "Click the Privacy & Security notification, or add \(application) in \(name)."
        case .switchingOn:
            "Switch on \(application) under \(name) in System Settings."
        }
    }

    /// The line the guide itself shows beside System Settings.
    func guideInstruction(forApplicationNamed application: String) -> String {
        switch admission {
        case .dragging:
            "↑  Drag \(application) into the \(name) list above"
        case .adding:
            "Click the Privacy & Security notification, or add \(application) in \(name)"
        case .switchingOn:
            "Switch on \(application) under \(name)"
        }
    }

    private static func privacyPane(_ anchor: String) -> URL {
        URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")!
    }
}

extension OperatingSystemVersion {
    func isAtLeast(_ major: Int, _ minor: Int) -> Bool {
        (majorVersion, minorVersion) >= (major, minor)
    }
}
