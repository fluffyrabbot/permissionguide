import AppKit

/// Opens a pane of System Settings and sees that it is the pane shown.
@MainActor
final class SettingsPane {
    /// Raised by every request and every cancellation, so that an older request's retries
    /// stand down.
    private var request = 0

    func cancel() {
        request += 1
    }

    /// Opens System Settings at `url`.
    ///
    /// A System Settings that is not running drops the pane in the URL while it restores
    /// the pane it showed last, so after a cold start the URL goes again once its window is
    /// up and settled. A System Settings whose window was left on another Space would pull
    /// the whole screen there, away from the application asking, so it is quit and opened
    /// afresh on this Space.
    func open(_ url: URL) {
        open(url, mayQuit: true)
    }

    private func open(_ url: URL, mayQuit: Bool) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: SystemSettings.bundleIdentifier)
        let isCold = running.isEmpty
        request += 1
        let request = request

        if mayQuit, let settings = running.first,
           !SystemSettings.hasWindowOnScreen, SystemSettings.hasWindowAnywhere {
            settings.terminate()
            Task { [weak self] in
                for _ in 0..<40 where !settings.isTerminated {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                guard let self, request == self.request else { return }
                self.open(url, mayQuit: false)
            }
            return
        }

        NSWorkspace.shared.open(url)
        guard isCold else { return }
        Task { [weak self] in
            for _ in 0..<100 where !SystemSettings.hasWindowOnScreen {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard SystemSettings.hasWindowOnScreen else { return }
            for delay in [350, 850] {
                try? await Task.sleep(for: .milliseconds(delay))
                guard let self, request == self.request else { return }
                NSWorkspace.shared.open(url)
            }
        }
    }
}
