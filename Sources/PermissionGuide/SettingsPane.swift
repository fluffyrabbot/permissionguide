import AppKit

/// Opens a pane of System Settings and sees that it is the pane shown.
@MainActor
final class SettingsPane {
    struct Dependencies {
        var runningApplication: @MainActor () -> NSRunningApplication? = { SystemSettings.runningApplication }
        var isTerminated: @MainActor (NSRunningApplication) -> Bool = { $0.isTerminated }
        var terminate: @MainActor (NSRunningApplication) -> Void = { $0.terminate() }
        var hasWindowOnScreen: @MainActor () -> Bool = { SystemSettings.hasWindowOnScreen }
        var hasWindowAnywhere: @MainActor () -> Bool = { SystemSettings.hasWindowAnywhere }
        var canOpenSystemSettings: @MainActor () -> Bool = {
            SystemSettings.hasValidAppleSignature(bundleURL: SystemSettings.applicationURL)
        }
        var openURL: @MainActor (URL) -> Void = { url in
            guard SettingsList.isValidSettingsURL(url),
                  SystemSettings.hasValidAppleSignature(bundleURL: SystemSettings.applicationURL)
            else { return }
            NSWorkspace.shared.open(
                [url],
                withApplicationAt: SystemSettings.applicationURL,
                configuration: NSWorkspace.OpenConfiguration()
            ) { application, error in
                guard error == nil, let application else { return }
                Task { @MainActor in
                    SystemSettings.recordVerifiedApplication(application)
                }
            }
        }
        var sleep: @MainActor (Duration) async -> Void = { duration in
            try? await Task.sleep(for: duration)
        }
    }

    private let dependencies: Dependencies
    /// Raised by every accepted request and every cancellation, so that an older request's
    /// retries stand down.
    private var request = 0
    private var isOpenActive = false
    private var task: Task<Void, Never>?

    init(dependencies: Dependencies = Dependencies()) {
        self.dependencies = dependencies
    }

    func cancel() {
        request += 1
        isOpenActive = false
        task?.cancel()
        task = nil
    }

    /// Opens System Settings at `url`.
    ///
    /// Returns `false` and takes no action if `url` does not use the
    /// `x-apple.systempreferences` scheme or the system System Settings bundle fails
    /// verification.
    ///
    /// A System Settings that is not running drops the pane in the URL while it restores
    /// the pane it showed last, so after a cold start the URL goes again once its window is
    /// up and settled. A System Settings whose window was left on another Space would pull
    /// the whole screen there, away from the application asking, so it is quit and opened
    /// afresh on this Space.
    @discardableResult
    func open(_ url: URL) -> Bool {
        open(url, mayQuit: true)
    }

    @discardableResult
    private func open(_ url: URL, mayQuit: Bool) -> Bool {
        guard SettingsList.isValidSettingsURL(url), dependencies.canOpenSystemSettings() else {
            return false
        }
        cancel()
        isOpenActive = true
        let settings = dependencies.runningApplication()
        let isCold = settings == nil
        let request = self.request

        if mayQuit, let settings,
           !dependencies.hasWindowOnScreen(), dependencies.hasWindowAnywhere() {
            dependencies.terminate(settings)
            guard request == self.request else { return isOpenActive }
            task = Task { [weak self, dependencies] in
                for _ in 0..<40 {
                    guard !Task.isCancelled, let currentRequest = self?.request, request == currentRequest else {
                        return
                    }
                    if dependencies.isTerminated(settings) { break }
                    await dependencies.sleep(.milliseconds(50))
                }
                guard !Task.isCancelled, let self, request == self.request else { return }
                self.open(url, mayQuit: false)
            }
            return true
        }

        dependencies.openURL(url)
        guard isCold, request == self.request else { return isOpenActive }
        task = Task { [weak self, dependencies] in
            for _ in 0..<100 {
                guard !Task.isCancelled, let currentRequest = self?.request, request == currentRequest else {
                    return
                }
                if dependencies.hasWindowOnScreen() { break }
                await dependencies.sleep(.milliseconds(100))
            }
            guard !Task.isCancelled, let currentRequest = self?.request, request == currentRequest,
                  dependencies.hasWindowOnScreen()
            else { return }
            for delay in [350, 850] {
                await dependencies.sleep(.milliseconds(delay))
                guard !Task.isCancelled, let currentRequest = self?.request, request == currentRequest else {
                    return
                }
                guard dependencies.canOpenSystemSettings() else { return }
                dependencies.openURL(url)
            }
        }
        return true
    }
}
