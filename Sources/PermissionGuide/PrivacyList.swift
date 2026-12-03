import Foundation

/// One of the lists of applications under Privacy & Security in System Settings.
public struct PrivacyList: Equatable, Sendable {
    /// The name System Settings shows for the list.
    public let name: String
    /// Opens System Settings at the list.
    public let settingsURL: URL
    /// Whether the list takes an application dragged into it.
    public let acceptsDraggedApplications: Bool

    public init(name: String, settingsURL: URL, acceptsDraggedApplications: Bool) {
        self.name = name
        self.settingsURL = settingsURL
        self.acceptsDraggedApplications = acceptsDraggedApplications
    }

    /// Accessibility. macOS 27.0 renamed the list to Device Control and Data Access; macOS
    /// 27.3 renamed it again to System & App Protection Override and stopped taking
    /// dragged applications, asking instead for a click on the Privacy & Security
    /// notification or the pane's own controls. (As spaceman records it; not measured here.)
    public static func accessibility(
        on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> PrivacyList {
        let name: String
        if version.isAtLeast(27, 3) {
            name = "System & App Protection Override"
        } else if version.isAtLeast(27, 0) {
            name = "Device Control and Data Access"
        } else {
            name = "Accessibility"
        }
        return PrivacyList(
            name: name,
            settingsURL: pane("Privacy_Accessibility"),
            acceptsDraggedApplications: !version.isAtLeast(27, 3)
        )
    }

    /// Screen recording: Screen & System Audio Recording from macOS 15, Screen Recording
    /// before it.
    public static func screenRecording(
        on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> PrivacyList {
        PrivacyList(
            name: version.isAtLeast(15, 0) ? "Screen & System Audio Recording" : "Screen Recording",
            settingsURL: pane("Privacy_ScreenCapture"),
            acceptsDraggedApplications: true
        )
    }

    /// System Audio Recording Only, the second list of the Screen & System Audio Recording
    /// pane.
    public static let systemAudioRecording = PrivacyList(
        name: "System Audio Recording Only",
        settingsURL: pane("Privacy_AudioCapture"),
        acceptsDraggedApplications: true
    )

    /// What to do in System Settings while the permission is missing, for an application's
    /// own windows and menus. It never says to drag into a list that refuses it.
    public func instruction(forApplicationNamed application: String) -> String {
        if acceptsDraggedApplications {
            "Drag \(application) into the \(name) list, or switch it on in System Settings."
        } else {
            "Click the Privacy & Security notification, or add \(application) in \(name)."
        }
    }

    /// The line the guide itself shows beside System Settings.
    func guideInstruction(forApplicationNamed application: String) -> String {
        if acceptsDraggedApplications {
            "↑  Drag \(application) into the \(name) list above"
        } else {
            "Click the Privacy & Security notification, or add \(application) in \(name)"
        }
    }

    private static func pane(_ anchor: String) -> URL {
        URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")!
    }
}

extension OperatingSystemVersion {
    func isAtLeast(_ major: Int, _ minor: Int) -> Bool {
        (majorVersion, minorVersion) >= (major, minor)
    }
}
