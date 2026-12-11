import CoreGraphics
import Foundation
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
