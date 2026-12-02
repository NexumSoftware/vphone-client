# Legacy host input and camera protocol

## Multi-touch injection

The legacy iOS client posts a `multiTouch` command to
`POST /legacy/command`, with contact IDs, phases (`down`, `move`, `up`),
and guest-pixel coordinates. The bridge allowlists this command and forwards
the JSON unchanged to the host Unix socket.

The pinned host commit
`cb910ddb12cd1ccd0e67448acd40b2b507e3b1bd` already implements this command
in `sources/vphone-cli/VPhoneHostControl.swift`. It parses the contact array
and calls `VPhoneVirtualMachineView.injectMultiTouch`. That view creates one
combined `_VZMultiTouchEvent` for simultaneous contacts, or uses the guest-HID
multi-touch path when the guest supports it. No additional host-control
command implementation is needed for this pinned revision. Live guest
validation is still required.

## Camera LAN ingest

The iOS client captures front/back camera frames as JPEG and uploads them to:

- `POST /legacy/camera/frame?camera=front` (or `back`), one JPEG body.
- `GET /legacy/camera/latest?camera=front` returns the latest JPEG.
- `GET /legacy/camera/status` reports frame sequence, age, and size.

All routes require `X-VPhone-Token`. Frames are limited to 512 KiB; only the
latest frame per camera is retained in memory.

## Host camera producer

`host/legacy-integration/VPhoneLANCameraProducer.swift` implements the
existing `VPhoneFrameProducer` protocol. It polls the latest JPEG endpoint,
uses the response sequence to skip duplicates, decodes/resizes to 1280x720
BGRA, and returns a `VPhoneCameraFrame`. The existing host
`VPhoneCameraServer` sends those pixels to the guest over vsock port 1338.

The producer source must be included in the host `vphone-cli` target and
selected through `VPhoneCameraServer.setLANSource(frameURL:token:)`.
The exact host target integration steps are in
`host/legacy-integration/README.md`. The pinned submodule itself has not
been modified by commits to this parent repository.
