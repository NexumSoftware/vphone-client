# VPhone Remote — iOS 7 legacy client

Separate Objective-C/UIKit target for iPhone 4 / iOS 7.1.2. It does not
replace the modern SwiftUI target.

## Implemented in this repository

- Configurable Mac LAN IPv4 address, HTTP port, and bridge token.
- Authenticated HTTP bridge API on TCP 8788 (configurable with
  `legacyHttpPort` in `~/.vphone-bridge/config.json`).
- Periodic JPEG screen refresh and reconnect polling.
- Tap/drag touch event capture, including simultaneous touch IDs in the client.
- Home, Power, Volume Down, and Volume Up controls.
- Commands are sent through the bridge to the existing VM Unix socket.
- Front/back camera capture using AVFoundation, JPEG encoding, and authenticated LAN frame upload.
- The bridge keeps the latest JPEG per camera and exposes camera status/latest-frame endpoints.
- Front/back camera capture using AVFoundation, JPEG encoding, and authenticated LAN frame upload.
- Bridge retains the latest JPEG frame per camera and exposes camera status/latest-frame endpoints.

## Current transport and host limitations

The legacy screen is still JPEG polling, **not H.264 live video**. The existing
host-side encoder in the pinned `host/vphone-cli` submodule currently emits
HEVC. An iPhone 4 client needs a host H.264 encoder plus a matching H.264
decoder/packet path. The parent repository's bridge cannot change the codec
inside that separate host executable.

The client now captures multiple simultaneous touches, but the pinned host
control socket must implement a matching `multiTouch` command before those
events can be injected into the guest. Single-finger tap/drag requires the
corresponding host commands.

The iOS app can access its cameras using AVFoundation, but camera forwarding
is not complete: the host VM camera server currently accepts frames from its
own producer over guest vsock. A LAN camera-ingest endpoint and a host-side
producer that feeds those frames into the VM camera server are still needed.
This requires changing the host executable or bringing its relevant source
into this repository; the submodule itself has not been modified.

Home/Power/Volume buttons are sent using the host's existing `key` command
(`home`, `power`, `voldown`, `volup`).

## API

All routes require `X-VPhone-Token`:

- `GET /legacy/health`
- `GET /legacy/snapshot` — JPEG; dimensions in `X-Screen-Width` and
  `X-Screen-Height` response headers.
- `POST /legacy/command` — tap, swipe, key, type, typeText, touch, multiTouch.
- `POST /legacy/camera/frame?camera=front|back` — authenticated JPEG ingest (512 KiB maximum).
- `GET /legacy/camera/latest?camera=front|back` — latest received JPEG.
- `GET /legacy/camera/status` — per-camera sequence and freshness.
- `POST /legacy/camera/frame?camera=front|back` — authenticated JPEG ingest (512 KiB maximum).
- `GET /legacy/camera/latest?camera=front|back` — most recently received JPEG.
- `GET /legacy/camera/status` — per-camera sequence and freshness.

## Validation

This target has not been built with an iOS 7 SDK or tested on physical iPhone 4
hardware in this environment. The client-side multi-touch capture is present;
end-to-end multi-touch depends on host support described above.
