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

## Origin

The design and most of the measurements are those of spaceman's Accessibility guide
(`native/permission_guide.m` in <https://github.com/anomalyco/spaceman>), written again in
Swift for any list and any application. Its licence is in `THIRD-PARTY-NOTICES.md`.
