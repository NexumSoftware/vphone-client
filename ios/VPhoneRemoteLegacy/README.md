# VPhone Remote — iOS 7 legacy client

This is a separate Objective-C/UIKit target for older devices such as iPhone 4
running iOS 7.1.2. It does not replace the modern SwiftUI/iOS 17 target.

## Current compatibility path

The legacy app uses Foundation's `NSURLConnection` and a small authenticated
HTTP API exposed by the bridge on TCP port **8788** (configurable with
`legacyHttpPort` in `~/.vphone-bridge/config.json`). It polls JPEG snapshots
and sends tap/drag commands. Configure the Mac's LAN IPv4 address, HTTP port,
and bridge token in the app. The bridge token is printed when the bridge starts
and is also stored in its local config file.

The bridge still talks to the existing VM Unix socket, so the pinned host
submodule must already support the existing `screenshot`, `tap`, and `touch`
commands. This implementation changes only this repository; it does not modify
the submodule repository.

## API

All routes require `X-VPhone-Token`:

- `GET /legacy/health` — bridge/API health.
- `GET /legacy/snapshot` — JPEG screenshot; screen dimensions are returned in
  `X-Screen-Width` and `X-Screen-Height`.
- `POST /legacy/command` — JSON command object; currently allows tap, swipe,
  key, type, typeText, touch, and multiTouch.

## Explicit limitations

This is an initial legacy compatibility client, not feature parity with the
modern client. The current display path is periodic JPEG snapshots rather than
a continuous H.264 stream, so expect lower frame rate and higher bandwidth.
The current UI sends single-finger tap/drag only. Camera forwarding, hardware
buttons, power/home controls, and full multitouch UI are not implemented here.
The existing host dependency still supplies the actual VM capture and input
injection implementation.

The iOS 7 target has not been built or run on an iPhone 4 in this environment.
