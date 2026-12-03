import AppKit
import ApplicationServices

/// Whether a permission is held at this moment, read from the system's current state, for
/// `PermissionGuide`'s `isGranted`.
public enum PermissionState {
    public static var allowsAccessibility: Bool {
        AXIsProcessTrusted()
    }

    /// Whether this process may read the screen: whether the window server tells it the
    /// title of an ordinary window of some other application, which it withholds without
    /// the permission. `CGPreflightScreenCaptureAccess` answers from the process's memory
    /// and so misses a grant made while the process runs. With no titled window of another
    /// application on screen the answer is `false`; System Settings, open at the guide, is
    /// one.
    public static var allowsScreenRecording: Bool {
        let own = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        guard let windows = list as? [[String: Any]] else { return false }
        return windows.contains { window in
            guard window[kCGWindowLayer as String] as? Int == 0,
                  let owner = window[kCGWindowOwnerPID as String] as? Int32, owner != own,
                  let title = window[kCGWindowName as String] as? String
            else { return false }
            return !title.isEmpty
        }
    }
}
