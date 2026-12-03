import Foundation

/// Which of System Settings and the application is in front.
struct SettingsFocus: Equatable, Sendable {
    var isSettingsFrontmost = false
    var isApplicationActive = false
}

/// Brings the application back to the front after the permission is granted in System
/// Settings. It comes back only while System Settings is still in front: someone who went
/// on to another application keeps it.
struct ReturnFromSettings: Sendable {
    /// How long after the grant System Settings may take to come back to the front, while
    /// a Touch ID or password sheet closes, before the application stops waiting.
    static let patience: TimeInterval = 3

    private var grantTime: TimeInterval?

    var isPending: Bool { grantTime != nil }

    mutating func noteGrant(at time: TimeInterval) {
        grantTime = time
    }

    /// Whether the application is to be brought to the front now.
    mutating func shouldReturn(at time: TimeInterval, focus: SettingsFocus) -> Bool {
        guard let grantTime else { return false }
        if focus.isApplicationActive || time - grantTime > Self.patience {
            self.grantTime = nil
            return false
        }
        if focus.isSettingsFrontmost {
            self.grantTime = nil
            return true
        }
        return false
    }
}
