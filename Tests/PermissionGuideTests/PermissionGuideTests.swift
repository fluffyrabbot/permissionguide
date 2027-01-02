import AppKit
import CoreGraphics
import Foundation
import QuartzCore
import Testing
@testable import PermissionGuide

private func version(_ major: Int, _ minor: Int) -> OperatingSystemVersion {
    OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
}

@Suite struct SettingsListTests {
    @Test func accessibilityIsNamedAsEachSystemNamesIt() {
        #expect(SettingsList.accessibility(on: version(26, 7)).name == "Accessibility")
        #expect(SettingsList.accessibility(on: version(27, 2)).name == "Device Control and Data Access")
        #expect(SettingsList.accessibility(on: version(27, 3)).name == "System & App Protection Override")
    }

    @Test func nobodyIsToldToDragIntoAListThatRefusesIt() {
        let dragged = SettingsList.accessibility(on: version(27, 2))
        #expect(dragged.admission == .dragging)
        #expect(dragged.instruction(forApplicationNamed: "Icecap").hasPrefix("Drag Icecap into the Device Control"))

        let refused = SettingsList.accessibility(on: version(27, 3))
        #expect(refused.admission == .adding)
        for list in [refused, .speechRecognition, .appBackgroundActivity()] {
            for line in [list.instruction(forApplicationNamed: "Icecap"), list.guideInstruction(forApplicationNamed: "Icecap")] {
                #expect(!line.contains("Drag"))
            }
        }
        #expect(refused.instruction(forApplicationNamed: "Icecap").contains("Privacy & Security notification"))
    }

    @Test func aListThatHoldsTheApplicationAlreadyAsksForItsSwitch() {
        #expect(SettingsList.speechRecognition.admission == .switchingOn)
        #expect(SettingsList.appBackgroundActivity().admission == .switchingOn)
        #expect(
            SettingsList.appBackgroundActivity(on: version(26, 6)).instruction(forApplicationNamed: "Icecap")
                == "Switch on Icecap under App Background Activity in System Settings."
        )
        #expect(
            SettingsList.speechRecognition.guideInstruction(forApplicationNamed: "Icecap")
                == "Switch on Icecap under Speech Recognition"
        )
        #expect(SettingsList.appBackgroundActivity().settingsURL.absoluteString.hasSuffix("LoginItems-Settings.extension"))
        #expect(SettingsList.speechRecognition.settingsURL.query == "Privacy_SpeechRecognition")
    }

    @Test func theBackgroundSwitchesTookTheirNewNameWithMacOS26() {
        #expect(SettingsList.appBackgroundActivity(on: version(15, 7)).name == "Allow in the Background")
        #expect(SettingsList.appBackgroundActivity(on: version(26, 0)).name == "App Background Activity")
    }

    @Test func screenRecordingTookItsLongerNameWithMacOS15() {
        #expect(SettingsList.screenRecording(on: version(14, 2)).name == "Screen Recording")
        #expect(SettingsList.screenRecording(on: version(15, 0)).name == "Screen & System Audio Recording")
    }

    @Test func onlySystemPreferencesURLsValidate() {
        for list in [
            SettingsList.accessibility(),
            SettingsList.screenRecording(),
            .systemAudioRecording,
            .speechRecognition,
            SettingsList.appBackgroundActivity(),
        ] {
            #expect(list.hasValidSettingsURL)
        }
        let uppercased = URL(string: "X-APPLE.SYSTEMPREFERENCES:com.apple.LoginItems-Settings.extension")!
        #expect(SettingsList.isValidSettingsURL(uppercased))
        #expect(SettingsList(name: "Custom", settingsURL: uppercased, admission: .switchingOn).hasValidSettingsURL)

        for raw in [
            "https://example.com",
            "file:///System/Applications/Calculator.app",
            "javascript:alert(1)",
            "ssh://example.com",
            "x-apple.systempreferences:",
            "x-apple.systempreferences://evil.com/pane",
            "x-apple.systempreferences:user@evil",
            "x-apple.systempreferences:user@evil/pane",
            "x-apple.systempreferences:com.apple.pane:80",
            "x-apple.systempreferences:../com.apple.pane",
            "x-apple.systempreferences:foo/bar",
            "x-apple.systempreferences:foo%5Cbar",
            "x-apple.systempreferences:com.apple.pane%20extra",
            "x-apple.systempreferences:com.apple.pane?a%20b",
        ] {
            let url = URL(string: raw)!
            #expect(!SettingsList.isValidSettingsURL(url), "expected reject for \(raw)")
            #expect(!SettingsList(name: "Bad", settingsURL: url, admission: .dragging).hasValidSettingsURL)
        }
    }
}

@Suite struct GuidePlacementTests {
    private let bar = CGSize(width: 658, height: 52)

    @Test func theTileSitsInTheLowerRightCornerOfSystemSettings() {
        let origin = GuidePlacement.origin(
            settings: CGRect(x: 360, y: 140, width: 720, height: 600),
            visible: CGRect(x: 0, y: 0, width: 1440, height: 875),
            panel: CGSize(width: 480, height: 116), form: .tile
        )
        #expect(origin == CGPoint(x: 360 + 720 - 480 - 16, y: 140 + 16))
    }

    @Test func theBarGoesAboveThenBelowThenToTheTopOfTheScreen() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let above = GuidePlacement.origin(
            settings: CGRect(x: 360, y: 140, width: 720, height: 600), visible: visible, panel: bar, form: .bar
        )
        #expect(above == CGPoint(x: 360 + 360 - 658 / 2, y: 140 + 600 + 12))

        let below = GuidePlacement.origin(
            settings: CGRect(x: 360, y: 250, width: 720, height: 600), visible: visible, panel: bar, form: .bar
        )
        #expect(below.y == CGFloat(186))

        let laptop = CGRect(x: 0, y: 0, width: 1280, height: 775)
        let tall = CGRect(x: 200, y: 15, width: 880, height: 745)
        let top = GuidePlacement.origin(settings: tall, visible: laptop, panel: bar, form: .bar)
        #expect(top.y == CGFloat(711))

        // A display below the main one, at negative heights, behaves the same.
        let lower = GuidePlacement.origin(
            settings: CGRect(x: 360, y: -885, width: 720, height: 845),
            visible: CGRect(x: 0, y: -900, width: 1440, height: 875), panel: bar, form: .bar
        )
        #expect(lower.y == CGFloat(-89))
    }

    @Test func theBarNeverLiesOverTheConfirmationButtons() {
        let visible = CGRect(x: 0, y: 0, width: 1280, height: 720)
        for height in [400.0, 550, 650, 700, 720] {
            for bottom in [0.0, 10, 40, 80, 140, 260] where bottom + height <= visible.height + 40 {
                let settings = CGRect(x: 240, y: bottom, width: 760, height: height)
                let origin = GuidePlacement.origin(settings: settings, visible: visible, panel: bar, form: .bar)
                let band = settings.minY..<(settings.minY + GuidePlacement.confirmationBandHeight)
                #expect(
                    !(origin.y < band.upperBound && origin.y + bar.height > band.lowerBound),
                    "the bar at \(origin.y) lies over the bottom of System Settings at \(settings)"
                )
            }
        }
    }

    @Test func smallSettingsHeightClampsConfirmationBandSafely() {
        // Guard against removing min(confirmationBandHeight, settings.height) (rejected PG-15).
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 100)
        let settings = CGRect(x: 100, y: 10, width: 700, height: 80)
        #expect(settings.height < GuidePlacement.confirmationBandHeight)
        let origin = GuidePlacement.origin(settings: settings, visible: visible, panel: bar, form: .bar)
        let maxY = visible.maxY - bar.height - GuidePlacement.edgeMargin
        #expect(origin.y == maxY)
    }
}

@Suite struct SettingsWindowsTests {
    private let mainFrame = CGRect(x: 300, y: 100, width: 720, height: 620)
    private let sheetFrame = CGRect(x: 430, y: 200, width: 460, height: 360)

    private func window(
        _ owner: ObservedWindow.Owner, _ frame: CGRect, layer: Int = 0, alpha: Double = 1, process: Int32 = 500
    ) -> ObservedWindow {
        ObservedWindow(processIdentifier: process, layer: layer, alpha: alpha, frame: frame, owner: owner)
    }

    private func read(_ windows: [ObservedWindow]) -> SettingsWindows {
        SettingsWindows(windows: windows, ownProcessIdentifier: 999, modalPanelLayer: 8)
    }

    @Test func systemSettingsAloneShowsTheGuide() {
        let alone = read([window(.systemSettings, mainFrame)])
        #expect(alone.settingsFrame == mainFrame)
        #expect(!alone.hasSheetOrPrompt)
        #expect(read([]).settingsFrame == nil)
    }

    @Test func aSheetOfSystemSettingsHidesTheGuide() {
        let main = window(.systemSettings, mainFrame)
        #expect(read([window(.systemSettings, sheetFrame), main]).hasSheetOrPrompt)
        #expect(read([window(.systemSettings, sheetFrame, layer: 8), main]).hasSheetOrPrompt)
        // Its small and its transparent helper windows are not sheets.
        let helpers = [
            window(.systemSettings, CGRect(x: 310, y: 110, width: 24, height: 24)),
            window(.systemSettings, sheetFrame, alpha: 0),
            main,
        ]
        #expect(!read(helpers).hasSheetOrPrompt)
    }

    @Test func aSystemPromptOrASheetFromAnotherProcessHidesTheGuide() {
        let main = window(.systemSettings, mainFrame)
        #expect(read([window(.systemPrompt, sheetFrame, layer: 8, process: 700), main]).hasSheetOrPrompt)
        #expect(read([window(.other, sheetFrame, process: 801), main]).hasSheetOrPrompt)
    }

    @Test func otherWindowsDoNotHideTheGuide() {
        let windows = [
            window(.other, CGRect(x: 300, y: 40, width: 658, height: 52), layer: 3, process: 999),
            window(.other, CGRect(x: 2000, y: 100, width: 900, height: 700), process: 802),
            window(.systemSettings, mainFrame),
            window(.other, mainFrame, process: 803),
        ]
        let read = read(windows)
        #expect(read.settingsFrame == mainFrame)
        #expect(!read.hasSheetOrPrompt)
    }
}

@Suite struct ReturnFromSettingsTests {
    private let inSettings = SettingsFocus(isSettingsFrontmost: true, isApplicationActive: false)
    private let sheetClosing = SettingsFocus(isSettingsFrontmost: false, isApplicationActive: false)
    private let inApplication = SettingsFocus(isSettingsFrontmost: false, isApplicationActive: true)

    private func asked(_ returning: inout ReturnFromSettings, _ time: TimeInterval, _ focus: SettingsFocus) -> Bool {
        returning.shouldReturn(at: time, focus: focus)
    }

    @Test func theApplicationReturnsOnceFromSystemSettings() {
        var returning = ReturnFromSettings()
        #expect(asked(&returning, 0, inSettings) == false)
        returning.noteGrant(at: 0)
        #expect(asked(&returning, 0, inSettings) == true)
        #expect(!returning.isPending)
        #expect(asked(&returning, 0.5, inSettings) == false)
    }

    @Test func itWaitsWhileAPasswordSheetCloses() {
        var returning = ReturnFromSettings()
        returning.noteGrant(at: 0)
        #expect(asked(&returning, 0, sheetClosing) == false)
        #expect(returning.isPending)
        #expect(asked(&returning, 1, inSettings) == true)
    }

    @Test func someoneWhoWentElsewhereKeepsTheirApplication() {
        var returning = ReturnFromSettings()
        returning.noteGrant(at: 0)
        #expect(asked(&returning, 1, sheetClosing) == false)
        #expect(asked(&returning, 4, inSettings) == false)
        #expect(!returning.isPending)

        returning.noteGrant(at: 0)
        #expect(asked(&returning, 0, inApplication) == false)
        #expect(!returning.isPending)
    }
}

@MainActor
@Suite struct SystemSettingsIdentityTests {
    @Test func genuineBundleURLMatchesOnlySystemSettingsPath() {
        #expect(SystemSettings.isGenuineBundleURL(SystemSettings.applicationURL))
        #expect(SystemSettings.isGenuineBundleURL(URL(fileURLWithPath: "/System/Applications/System Settings.app/")))
        #expect(!SystemSettings.isGenuineBundleURL(nil))
        #expect(!SystemSettings.isGenuineBundleURL(URL(fileURLWithPath: "/Applications/System Settings.app")))
        #expect(!SystemSettings.isGenuineBundleURL(URL(fileURLWithPath: "/tmp/System Settings.app")))
        #expect(!SystemSettings.isGenuineBundleURL(URL(string: "https://example.com")))
    }

    @Test func appleSignatureChecksRejectNonSystemProcessesAndBundles() {
        #expect(SystemSettings.hasValidAppleSignature(bundleURL: SystemSettings.applicationURL))
        #expect(!SystemSettings.hasValidAppleSignature(bundleURL: URL(string: "https://example.com")!))
        #expect(!SystemSettings.hasValidAppleSignature(bundleURL: FileManager.default.temporaryDirectory))
        #expect(!SystemSettings.hasValidAppleSignature(processIdentifier: ProcessInfo.processInfo.processIdentifier))
    }

    @Test func spoofedSystemSettingsOwnerNameIsClassifiedAsOther() {
        #expect(
            SystemSettings.classifyOwner(processIdentifier: 4242, ownerName: "System Settings", settingsProcessIdentifier: 4242)
                == .systemSettings
        )
        #expect(
            SystemSettings.classifyOwner(processIdentifier: 9999, ownerName: "System Settings", settingsProcessIdentifier: 4242)
                == .other
        )
        #expect(
            SystemSettings.classifyOwner(processIdentifier: 9999, ownerName: "System Settings", settingsProcessIdentifier: nil)
                == .other
        )
        #expect(
            SystemSettings.classifyOwner(processIdentifier: 100, ownerName: "SecurityAgent", settingsProcessIdentifier: 4242)
                == .systemPrompt
        )
        #expect(
            SystemSettings.classifyOwner(processIdentifier: 101, ownerName: "Dock", settingsProcessIdentifier: 4242)
                == .screenFurniture
        )
        #expect(
            SystemSettings.classifyOwner(processIdentifier: 102, ownerName: "ExampleApp", settingsProcessIdentifier: 4242)
                == .other
        )

        let spoofedFrame = CGRect(x: 300, y: 100, width: 720, height: 620)
        let spoofed = ObservedWindow(
            processIdentifier: 9999,
            layer: 0,
            alpha: 1,
            frame: spoofedFrame,
            owner: SystemSettings.classifyOwner(
                processIdentifier: 9999,
                ownerName: "System Settings",
                settingsProcessIdentifier: 4242
            )
        )
        let alone = SettingsWindows(windows: [spoofed], ownProcessIdentifier: 1, modalPanelLayer: 8)
        #expect(alone.settingsFrame == nil)

        let genuine = ObservedWindow(processIdentifier: 4242, layer: 0, alpha: 1, frame: spoofedFrame, owner: .systemSettings)
        let overlapped = SettingsWindows(windows: [spoofed, genuine], ownProcessIdentifier: 1, modalPanelLayer: 8)
        #expect(overlapped.hasSheetOrPrompt)
    }

    @Test func liveWindowsSnapshotRunsSafely() {
        _ = SystemSettings.windows()
    }
}

@MainActor
@Suite struct SettingsPaneTests {
    private let validURL = SettingsList.speechRecognition.settingsURL

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<200 {
            if condition() { return }
            await Task.yield()
        }
    }

    @Test func invalidURLFailsClosedWithoutOpeningOrTerminating() {
        var opened: [URL] = []
        var terminated = 0
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { .current },
            terminate: { _ in terminated += 1 },
            hasWindowOnScreen: { false },
            hasWindowAnywhere: { true },
            canOpenSystemSettings: { true },
            openURL: { opened.append($0) },
            sleep: { _ in }
        ))

        #expect(!pane.open(URL(string: "https://example.com")!))
        #expect(!pane.open(URL(string: "file:///etc/passwd")!))
        #expect(opened.isEmpty)
        #expect(terminated == 0)
    }

    @Test func rejectedURLLeavesPendingColdStartRunning() async {
        var isWindowUp = false
        var opened: [URL] = []
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: { isWindowUp },
            canOpenSystemSettings: { true },
            openURL: { opened.append($0) },
            sleep: { _ in }
        ))

        #expect(pane.open(validURL))
        #expect(!pane.open(URL(string: "https://example.com")!))
        isWindowUp = true
        await waitUntil { opened.count == 3 }
        #expect(opened == [validURL, validURL, validURL])
    }

    @Test func failedVerificationLeavesPendingReopenRunning() async {
        var canOpen = true
        var hasExited = false
        var terminated = 0
        var opened: [URL] = []
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { hasExited ? nil : .current },
            isTerminated: { _ in hasExited },
            terminate: { _ in terminated += 1 },
            hasWindowOnScreen: { hasExited },
            hasWindowAnywhere: { true },
            canOpenSystemSettings: { canOpen },
            openURL: { opened.append($0) },
            sleep: { _ in }
        ))

        #expect(pane.open(validURL))
        canOpen = false
        #expect(!pane.open(validURL))
        canOpen = true
        hasExited = true
        await waitUntil { opened.count == 3 }
        #expect(terminated == 1)
        #expect(opened == [validURL, validURL, validURL])
    }

    @Test func acceptedRequestSupersedesPendingRequest() async {
        let secondURL = SettingsList.systemAudioRecording.settingsURL
        var opened: [URL] = []
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: { true },
            canOpenSystemSettings: { true },
            openURL: { opened.append($0) },
            sleep: { _ in }
        ))

        #expect(pane.open(validURL))
        #expect(pane.open(secondURL))
        await waitUntil { opened.count == 4 }
        #expect(opened == [validURL, secondURL, secondURL, secondURL])
    }

    @Test func coldStartLoopBreaksPromptlyAndRetriesAt350And850ms() async {
        var checks = 0
        var sleeps: [Duration] = []
        var opened: [URL] = []
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: {
                checks += 1
                return checks >= 2
            },
            canOpenSystemSettings: { true },
            openURL: { opened.append($0) },
            sleep: { sleeps.append($0) }
        ))

        #expect(pane.open(validURL))
        await waitUntil { opened.count == 3 }
        #expect(checks == 3)
        #expect(sleeps == [.milliseconds(100), .milliseconds(350), .milliseconds(850)])
        #expect(opened == [validURL, validURL, validURL])
    }

    @Test func coldStartDoesNotRetryWhenWindowNeverAppears() async {
        var checks = 0
        var sleeps: [Duration] = []
        var opened: [URL] = []
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: {
                checks += 1
                return false
            },
            canOpenSystemSettings: { true },
            openURL: { opened.append($0) },
            sleep: { sleeps.append($0) }
        ))

        #expect(pane.open(validURL))
        await waitUntil { checks == 101 }
        #expect(sleeps.count == 100)
        #expect(opened == [validURL])
    }

    @Test func cancelStopsColdStartPollingPromptly() async {
        var checks = 0
        var opened: [URL] = []
        var pane: SettingsPane?
        pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: {
                checks += 1
                return false
            },
            canOpenSystemSettings: { true },
            openURL: { opened.append($0) },
            sleep: { _ in
                if checks == 1 { pane?.cancel() }
                await Task.yield()
            }
        ))

        #expect(pane?.open(validURL) == true)
        for _ in 0..<20 { await Task.yield() }
        #expect(checks == 1)
        #expect(opened == [validURL])
    }

    @Test func terminateLoopBreaksPromptlyAndReopensWithoutSecondQuit() async {
        var isTerminatedChecks = 0
        var terminated = 0
        var sleeps: [Duration] = []
        var opened: [URL] = []
        var hasExited = false
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { hasExited ? nil : .current },
            isTerminated: { _ in
                isTerminatedChecks += 1
                return isTerminatedChecks >= 2
            },
            terminate: { _ in terminated += 1 },
            hasWindowOnScreen: { isTerminatedChecks >= 2 },
            hasWindowAnywhere: { true },
            canOpenSystemSettings: { true },
            openURL: { opened.append($0) },
            sleep: { duration in
                sleeps.append(duration)
                if duration == .milliseconds(50) { hasExited = true }
            }
        ))

        #expect(pane.open(validURL))
        await waitUntil { opened.count == 3 }
        #expect(terminated == 1)
        #expect(isTerminatedChecks == 2)
        #expect(sleeps == [.milliseconds(50), .milliseconds(350), .milliseconds(850)])
    }

    @Test func coldStartRetriesStopIfBundleVerificationFails() async {
        var canOpen = true
        var opened: [URL] = []
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: { true },
            canOpenSystemSettings: { canOpen },
            openURL: { opened.append($0) },
            sleep: { duration in
                if duration == .milliseconds(350) { canOpen = false }
            }
        ))

        #expect(pane.open(validURL))
        for _ in 0..<40 { await Task.yield() }
        #expect(opened == [validURL])
    }

    @Test func reentrantOpenInsideOpenURLKeepsSupersedingTask() async {
        let secondURL = SettingsList.systemAudioRecording.settingsURL
        var opened: [URL] = []
        var pane: SettingsPane!
        pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: { true },
            canOpenSystemSettings: { true },
            openURL: { url in
                opened.append(url)
                if url == self.validURL {
                    pane.open(secondURL)
                }
            },
            sleep: { _ in }
        ))

        #expect(pane.open(validURL))
        await waitUntil { opened.count == 4 }
        #expect(opened == [validURL, secondURL, secondURL, secondURL])
        pane.cancel()
        let countAfterCancel = opened.count
        for _ in 0..<20 { await Task.yield() }
        #expect(opened.count == countAfterCancel)
    }

    @Test func reentrantCancelInsideOpenURLReturnsFalse() {
        var pane: SettingsPane!
        pane = SettingsPane(dependencies: .init(
            runningApplication: { nil },
            hasWindowOnScreen: { true },
            canOpenSystemSettings: { true },
            openURL: { _ in pane.cancel() },
            sleep: { _ in }
        ))

        #expect(!pane.open(validURL))
    }
}

@MainActor
@Suite struct LifecycleTests {
    private var fakeAppURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PermissionGuideTest.app")
    }

    @Test func closeCancelsReturnTaskAndResetsReturningState() {
        let guide = PermissionGuide(list: .speechRecognition, application: fakeAppURL) { false }
        guide.scheduleReturn(at: ProcessInfo.processInfo.systemUptime)
        let pendingTask = guide.returnTask
        #expect(pendingTask != nil)
        #expect(guide.returning.isPending)

        guide.close()
        #expect(pendingTask?.isCancelled == true)
        #expect(guide.returnTask == nil)
        #expect(!guide.returning.isPending)
    }

    @Test func permissionGuideTimerInvalidatesItselfAfterDeallocation() {
        var opened = 0
        let pane = SettingsPane(dependencies: .init(
            runningApplication: { .current },
            hasWindowOnScreen: { true },
            canOpenSystemSettings: { true },
            openURL: { _ in opened += 1 },
            sleep: { _ in }
        ))

        var leakedTimer: Timer?
        weak var weakGuide: PermissionGuide?
        autoreleasepool {
            let guide = PermissionGuide(list: .speechRecognition, application: fakeAppURL, pane: pane) { false }
            weakGuide = guide
            guide.show()
            leakedTimer = guide.timer
            #expect(leakedTimer?.isValid == true)
        }
        defer { leakedTimer?.invalidate() }
        #expect(opened == 1)
        #expect(weakGuide == nil)
        leakedTimer?.fire()
        #expect(leakedTimer?.isValid == false)
    }

    @Test func tileFlightTimerInvalidatesItselfAfterDeallocation() {
        let tile = ApplicationTile(bundleURL: fakeAppURL)
        var leakedTimer: Timer?
        weak var weakFlight: TileFlight?
        autoreleasepool {
            let flight = TileFlight(tile: tile, size: NSSize(width: 200, height: 44), from: NSPoint(x: 100, y: 100))
            weakFlight = flight
            leakedTimer = flight.timer
            #expect(leakedTimer?.isValid == true)
        }
        defer { leakedTimer?.invalidate() }
        #expect(weakFlight == nil)
        leakedTimer?.fire()
        #expect(leakedTimer?.isValid == false)
    }

    @Test func tileFlightParksLiftTimerAndRearmsOnDepart() {
        let tile = ApplicationTile(bundleURL: fakeAppURL)
        let flight = TileFlight(tile: tile, size: NSSize(width: 200, height: 44), from: NSPoint(x: 100, y: 100))
        defer { flight.end() }

        let base = CACurrentMediaTime()
        flight.step(at: base + 0.25)
        #expect(flight.isLiftSettled)
        let parkedInterval = flight.timer?.fireDate.timeIntervalSinceNow ?? 0
        #expect(parkedInterval > 2.5)

        flight.depart()
        #expect(!flight.isLiftSettled)
        let rearmedInterval = flight.timer?.fireDate.timeIntervalSinceNow ?? .infinity
        #expect(rearmedInterval < 0.2)

        flight.end()
        #expect(flight.timer == nil)
        // Calling depart() after end() must remain a no-op and not revive the flight.
        flight.depart()
        #expect(flight.timer == nil)
    }
}
