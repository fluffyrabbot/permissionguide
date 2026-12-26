# PermissionGuide

Leads the user of a macOS application to grant one permission held in System Settings: a
Privacy & Security list, or the background switches under Login Items.

`PermissionGuide.show()` opens System Settings at the permission's list and docks beside it
a small panel holding the application's tile. The user drags the tile into the list. The
panel follows System Settings, keeps out of sight while another application is in front or
a sheet or system prompt is up, reopens the pane if System Settings is closed with the
permission still missing, and closes itself the moment the permission is granted. Called
from a click in one of the application's windows, the tile flies from the click to the
panel, unless Reduce Motion is on. An application with a window of its own is brought back
to the front after the grant.

For a list that takes no dragged application the panel is a bar that says what to do
instead: add the application, or switch it on where the list holds it already.

```swift
import PermissionGuide

let guide = PermissionGuide(list: .accessibility()) { AXIsProcessTrusted() }
guide.onGrant = { startWorking() }
guide.show()
```

`isGranted` is asked eight times a second while the guide shows, so it has to answer from
the system's current state. `CGPreflightScreenCaptureAccess` does not: it answers from the
process's memory and misses both live grants and live revocations. `PermissionState` holds
answers that do: `allowsAccessibility` and `allowsScreenRecording`.

Because `allowsScreenRecording` checks whether the window server discloses the title of an
on-screen layer-0 window belonging to another application (`.optionOnScreenOnly`), it
returns `false` when no other application has a titled window on the current Space—for
example, on an empty Space—even if Screen Recording is already granted. Since `show()`
evaluates `isGranted()` before System Settings finishes opening asynchronously, calling
`show()` on an empty Space can briefly show the guide before dismissing itself and calling
`onGrant` once System Settings appears.

## Lists

| List | Value | What the user does |
|---|---|---|
| Accessibility | `.accessibility()` | Drags the tile in up to macOS 27.2; adds the application from 27.3, as spaceman records it |
| Screen & System Audio Recording | `.screenRecording()` | Drags the tile in |
| System Audio Recording Only | `.systemAudioRecording` | Drags the tile in (not measured) |
| Speech Recognition | `.speechRecognition` | Switches the application on, once it has asked |
| App Background Activity (Login Items; Allow in the Background before macOS 26) | `.appBackgroundActivity()` | Switches the application on, once it has registered to open at login |

Another list is a `SettingsList` made with its name, its `x-apple.systempreferences` URL and
its `Admission`: `.dragging`, `.adding` or `.switchingOn`. Custom URLs must use the
`x-apple.systempreferences` scheme (`SettingsList.isValidSettingsURL(_:)` /
`hasValidSettingsURL`); non-`x-apple.systempreferences` URLs are rejected when opening System
Settings.

## Credits

The flow, where an application opens System Settings at a privacy list and docks beside
it a panel holding its own tile to drag into the list, was traced back as far as public
sources go:

- **OpenAI's Codex app, Computer Use** is the earliest appearance found: its permission
  onboarding, released in April 2026. Who at OpenAI designed it is not public. The helper
  inside Codex carries the name Sky (`SkyComputerUseService`), the Mac assistant of Software
  Applications Incorporated, which OpenAI acquired in 2025, so the design may have come from
  that team; nothing public confirms it. No application or library with this flow was found
  from before Codex.
- **[PermissionFlow](https://github.com/jaywcjlove/PermissionFlow)** by jaywcjlove (MIT,
  April 2026) is the first open-source version found, written after Codex's, and the first
  seen with a panel that follows System Settings and a tile that flies in from the click.
  No code of it is used here.
- **[spaceman](https://github.com/anomalyco/spaceman)** by Kit Langton (MIT) is this
  package's source. Its Accessibility guide (`native/permission_guide.m`, first committed in
  August 2026 and described in its 0.1.1 release note as "a Codex-style floating guide") is
  what was written again here in Swift, for any list and any application: the panel and
  tile, the placement, hiding under sheets and prompts, reopening the pane, the flight, the
  return to the application, and most of the measurements. Its licence is in
  `THIRD-PARTY-NOTICES.md`.

The idea is credited to Codex and the code to spaceman. Dropping an application's bundle on
a privacy list to add it is macOS's own behaviour.
