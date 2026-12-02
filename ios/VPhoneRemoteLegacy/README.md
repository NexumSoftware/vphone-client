# VPhone Remote — iOS 7 legacy client

Separate Objective-C/UIKit target for iPhone 4 / iOS 7.1.2. It does not
replace the modern SwiftUI target.

## Implemented in this repository

- Configurable Mac LAN IPv4 address, HTTP port, and bridge token.
- Authenticated HTTP bridge API on TCP 8788 (configurable with
  `legacyHttpPort` in `~/.vphone-bridge/config.json`).
- Periodic JPEG screen refresh and reconnect polling.
- Simultaneous touch capture with stable per-contact IDs.
- Home, Power, Volume Down, and Volume Up controls.
- Front/back camera capture using AVFoundation, JPEG encoding, and
  authenticated LAN frame upload.
- Bridge retains the latest JPEG frame per camera and exposes status/latest
  frame endpoints.

## Remaining host-side work

The client captures simultaneous touches and sends a batched `multiTouch`
command. The bridge forwards that command unchanged. The pinned host control
socket still needs to implement it and inject the contact states into the VM;
there is no end-to-end multitouch injection yet.

Camera capture and LAN ingest are implemented: the app uploads front/back
JPEG frames to `POST /legacy/camera/frame`, and the bridge exposes
`GET /legacy/camera/latest` and `GET /legacy/camera/status`. This is not
yet guest camera forwarding. A host-side producer must consume these frames,
convert them to the VM camera protocol, and feed the existing producer/vsock
input. That producer lives in the separate host executable, which this
repository does not modify. See
`docs/legacy-host-input-camera-protocol.md` for the protocol contract.

The legacy screen is still JPEG polling, not H.264 live video. The pinned host
encoder currently emits HEVC, so a host H.264 encoder and matching iPhone 4
decoder/packet path are also still required.

Home/Power/Volume buttons use the host's existing `key` command
(`home`, `power`, `voldown`, `volup`).

## API

All routes require `X-VPhone-Token`:

- `GET /legacy/health`
- `GET /legacy/snapshot` — JPEG screen snapshot.
- `POST /legacy/command` — allowlisted control command.
- `POST /legacy/camera/frame?camera=front|back` — JPEG ingest, maximum
  512 KiB per frame.
- `GET /legacy/camera/latest?camera=front|back` — most recently received
  JPEG.
- `GET /legacy/camera/status` — per-camera sequence and frame age.

## Validation

No iOS 7 build or physical iPhone 4 test has been run in this environment.
The LAN ingest path is implemented in the parent repository; guest camera
injection and guest multitouch injection remain dependent on host changes.
