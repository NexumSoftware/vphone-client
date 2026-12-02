# Host-side LAN camera producer integration

This repository owns the bridge and the iOS legacy client. The pinned host
executable is a git submodule, so files in this folder are integration sources
for that host target; they do not silently modify the submodule.

## Multi-touch: host support is already present

The pinned host commit `cb910ddb12cd1ccd0e67448acd40b2b507e3b1bd` already
contains `case "multiTouch"` in
`sources/vphone-cli/VPhoneHostControl.swift`. It validates each contact's
ID/phase/coordinates and calls
`VPhoneVirtualMachineView.injectMultiTouch(...)`. That view builds one
combined `_VZMultiTouchEvent` for simultaneous contacts, or uses the guest
HID multi-touch path when the guest advertises support.

The bridge allowlist already includes `multiTouch` and forwards the JSON
command unchanged. The legacy client sends stable IDs and `down`, `move`,
`up` phases. Therefore no extra host-control command implementation is
needed for this pinned host revision. Whether the guest uses the guest-HID
path or Virtualization's private multi-touch path depends on the VM's runtime
capabilities. End-to-end behavior still needs a live VM test.

## Camera producer

`VPhoneLANCameraProducer.swift` implements the existing
`VPhoneFrameProducer` protocol. It fetches authenticated JPEG frames from the
bridge, ignores duplicate sequence numbers, decodes/resizes to 1280x720 BGRA,
and returns `VPhoneCameraFrame` values. The existing
`VPhoneCameraServer` remains responsible for framing and sending those
pixels over guest vsock port 1338.

### Required host target wiring

In the pinned host source:

1. Add `VPhoneLANCameraProducer.swift` to the `vphone-cli` target, next to
   `VPhoneFrameProducer.swift`.
2. In `VPhoneCameraServer.SourceKind`, add `case lan`.
3. Add a method to `VPhoneCameraServer`:

```swift
func setLANSource(frameURL: URL, token: String) {
    let wasStreaming = timer != nil
    if wasStreaming { stopStreaming() }
    sourceKind = .lan
    producer = VPhoneLANCameraProducer(frameURL: frameURL, token: token)
    if wasStreaming, isConnected { startStreaming() }
}
```

4. Add `case .lan: producer = nil` to the existing `setSource` switch
   (the explicit method above configures the producer).
5. At VM startup, after the camera server has connected to guest vsock,
   call `setLANSource(frameURL: URL(string:
   "http://<MAC-LAN-IP>:8788/legacy/camera/latest?camera=back")!,
   token: <bridge-token>)` and `startStreaming()`. Use
   `camera=front` to select the front camera instead.
6. Expose a host UI/setting for the URL and token rather than hard-coding
   credentials before distributing the host build.

The camera app uploads frames only while a camera is selected. The guest
camera stream therefore starts producing frames after the first successful
upload. Keep the Mac and iPhone on the same trusted LAN; the token is a
shared secret and should not be posted publicly.

## Status and test criteria

- `GET /legacy/camera/status` should show an increasing sequence and a
  recent `ageMs` while the iPhone camera is forwarding.
- The host producer should receive a new sequence repeatedly, decode it to
  1280x720 BGRA, and return non-nil frames.
- The host camera server should report a connected guest vsock at port 1338.
- In the guest, an app that uses the camera should show the iPhone camera
  image. A static or black preview means the host-to-guest producer path is
  not yet correctly wired.

The producer source is committed here, but the pinned host target cannot
compile it until the above target wiring is applied to the host checkout and
a new host executable is built. No build or hardware test is claimed here.
