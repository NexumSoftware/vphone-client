# VPhone Remote — iOS 7 legacy client

Separate Objective-C/UIKit target for iPhone 4 / iOS 7.1.2.

## Open the Xcode project

A native Xcode project is checked in at
`VPhoneRemoteLegacy.xcodeproj`. Open that project directly in Xcode; XcodeGen
is not required. The project targets armv7 and iOS 7.1.

## Implemented in this repository

- Configurable Mac LAN IPv4 address, HTTP port, and bridge token.
- Authenticated HTTP bridge API on TCP 8788.
- Periodic JPEG screen refresh and reconnect polling.
- Simultaneous touch capture with stable per-contact IDs.
- Home, Power, Volume Down, and Volume Up controls.
- Front/back camera capture using AVFoundation and authenticated LAN JPEG upload.
- Latest-frame buffers and camera status endpoints in the bridge.
- Host-side LAN JPEG-to-BGRA producer source at
  `host/legacy-integration/VPhoneLANCameraProducer.swift`.

## Multi-touch status

The pinned host commit already implements the `multiTouch` command in
`VPhoneHostControl.swift`. It validates IDs, phases, and coordinates, then
calls `VPhoneVirtualMachineView.injectMultiTouch`, which emits one combined
multi-touch event or uses the guest HID path when available. The bridge
allowlists and forwards this command unchanged. End-to-end behavior still
needs a live VM test; see `host/legacy-integration/README.md`.

## Camera status

The iOS app captures front/back frames and uploads them to
`POST /legacy/camera/frame`. The bridge exposes
`GET /legacy/camera/latest` and `GET /legacy/camera/status`. The producer
source in `host/legacy-integration/VPhoneLANCameraProducer.swift` polls the
latest-frame endpoint, decodes JPEG to 1280x720 BGRA, and returns frames in
the format expected by the existing host VM camera server.

**The producer is not yet compiled into the pinned host submodule.** The host
target still needs the source added and the `setLANSource` wiring applied as
documented in `host/legacy-integration/README.md`. Guest camera forwarding
is not active until that host build is installed.

## Other known limits

- Screen transport is JPEG polling, not H.264 live video. The existing host
  stream is HEVC and is not decoded by iPhone 4 hardware.
- No iOS 7 build or physical iPhone 4 test has been run in this environment.
- Host multitouch and camera behavior have not been tested against a live VM.

## Bridge API

All routes require `X-VPhone-Token`:

- `GET /legacy/health`
- `GET /legacy/snapshot`
- `POST /legacy/command`
- `POST /legacy/camera/frame?camera=front|back`
- `GET /legacy/camera/latest?camera=front|back`
- `GET /legacy/camera/status`
