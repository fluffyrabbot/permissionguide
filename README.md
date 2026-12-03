# PermissionGuide

Leads the user of a macOS application to grant one Privacy & Security permission.

`PermissionGuide.show()` opens System Settings at the permission's list and docks beside it
a small panel holding the application's tile. The user drags the tile into the list. The
panel follows System Settings, keeps out of sight while another application is in front or
a sheet or system prompt is up, reopens the pane if System Settings is closed with the
permission still missing, and closes itself the moment the permission is granted. Called
from a click in one of the application's windows, the tile flies from the click to the
panel, unless Reduce Motion is on. An application with a window of its own is brought back
to the front after the grant.

For a list that refuses dragged applications the panel is a bar that says what to click
instead.

```swift
import PermissionGuide

let guide = PermissionGuide(list: .accessibility()) { AXIsProcessTrusted() }
guide.onGrant = { startWorking() }
guide.show()
```

`isGranted` is asked eight times a second while the guide shows, so it has to answer from
the system's current state. `CGPreflightScreenCaptureAccess` does not: it answers from the
process's memory. `PermissionState` holds answers that do: `allowsAccessibility` and
`allowsScreenRecording`.

## Lists

| List | Value | Takes a dragged application |
|---|---|---|
| Accessibility | `.accessibility()` | Up to macOS 27.2; not from 27.3, as spaceman records it |
| Screen & System Audio Recording | `.screenRecording()` | Yes |
| System Audio Recording Only | `.systemAudioRecording` | Not measured |

Another list is a `PrivacyList` made with its name, its `x-apple.systempreferences` URL and
whether it takes a dragged application.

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
