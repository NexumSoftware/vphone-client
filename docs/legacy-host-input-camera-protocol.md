# Legacy host integration protocol

This document defines the remaining host-side contract. It is intentionally
kept in this repository so the client and bridge wire formats stay aligned.

## Multi-touch injection

The legacy client posts this JSON to `POST /legacy/command`:

```json
{
  "t": "multiTouch",
  "screen": false,
  "touches": [
    { "id": 17, "phase": "down", "x": 120, "y": 240 },
    { "id": 29, "phase": "move", "x": 260, "y": 240 },
    { "id": 17, "phase": "up", "x": 120, "y": 240 }
  ]
}
```

Coordinates are guest-screen pixels (640x960 for the legacy target).
Phases are `down`, `move`, and `up`. IDs remain stable for the lifetime
of a finger contact. The host control socket must maintain active contacts
by ID, apply all events in one batch, and release contacts on `up` or client
disconnect. It must inject into the guest input system, not the Mac host UI.
The bridge currently forwards this command unchanged; it does not emulate
multi-touch by issuing independent taps.

## Camera LAN ingest

The iOS 7 client captures front or back camera frames as JPEG and posts them
to the bridge over the local network:

- `POST /legacy/camera/frame?camera=front` (or `back`), body is one JPEG.
- `GET /legacy/camera/latest?camera=front` returns the latest JPEG.
- `GET /legacy/camera/status` reports sequence, age, and size.

All routes require `X-VPhone-Token`. Frames are limited to 512 KiB and only
the latest frame for each camera is retained in memory. This is a LAN ingest
buffer, not yet a VM camera source.

## Required host camera producer

A host-side producer still must consume the latest frame stream and feed the
existing VM camera server's producer/vsock input. The producer must:
1. Read the selected camera's latest JPEG (or poll at a bounded frame rate).
2. Decode JPEG to pixel buffers and convert to the pixel format expected by
   the VM camera producer protocol.
3. Send timestamped frames through the existing producer/vsock channel.
4. Handle camera changes, stale frames, disconnects, and guest VM shutdown.

The current host executable remains a separate pinned git submodule and is
not modified by this repository. Therefore LAN ingest is implemented here,
but guest camera injection is not complete until that producer is integrated
into the host executable.
