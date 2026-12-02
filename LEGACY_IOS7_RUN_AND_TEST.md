# Legacy iPhone 4 run and test guide

This is the runbook for the iOS 7 legacy target. It deliberately keeps all
committed changes in `NexumSoftware/vphone-client`; the pinned host submodule
is not committed or changed here.

## Before starting

You need:

- The Mac mini running the vPhone VM and the bridge.
- The iPhone 4 running jailbroken iOS 7.1.2.
- Both devices on the same trusted Wi-Fi/LAN, with client isolation disabled.
- Node.js 18+ on the Mac.
- Xcode and XcodeGen on the Mac.
- An iOS toolchain capable of producing an **armv7** app with an iOS 7.1
  deployment target. Current Xcode releases may no longer support iPhone 4's
  armv7 architecture; if the legacy target cannot select armv7, use a
  compatible older Xcode toolchain. This repository has not been built against
  that toolchain here.

## 1. Get the repository

Open GitHub Desktop and clone `NexumSoftware/vphone-client`. Make sure the
`host/vphone-cli` submodule is initialized; it contains the existing Mac host
application source. Open the cloned repository folder in Visual Studio Code.

The VS Code tasks in `.vscode/tasks.json` run setup/build steps from the
Command Palette, so you do not need to type commands into the macOS Terminal:

1. Open the VS Code Command Palette (**View → Command Palette**).
2. Choose **Tasks: Run Task**.
3. Select **Bridge: install dependencies** once.
4. Repeat **Tasks: Run Task** and select **Bridge: run legacy bridge** whenever
you want the bridge running. Leave that task active; you do not need to type
or paste shell commands.
   Keep that task active.

If VS Code does not show the tasks, use **Tasks: Run Task** from the Command
Palette and select the same task names.

## 2. Configure the bridge

The first bridge launch creates
`~/.vphone-bridge/config.json` and prints a generated token in the VS Code
task output. Keep the token private. Defaults:

- Legacy HTTP port: `8788`
- VM name: `vphone`
- Host control socket: `~/.vphone/VMs/vphone/vphone.sock`

Use the Mac's Wi-Fi IPv4 address in the iPhone app. Do not use
`localhost`/ `127.0.0.1` on the iPhone. Allow incoming TCP port 8788 in the
Mac firewall for the private LAN.

## 3. Build and install the legacy iOS app

1. In VS Code, run **Legacy iOS: generate Xcode project**.
2. Open `ios/VPhoneRemoteLegacy/VPhoneRemoteLegacy.xcodeproj` in Xcode.
3. Select the `VPhoneRemoteLegacy` target and a signing identity appropriate
   for your jailbroken-device install workflow.
4. Confirm the target architecture includes `armv7` and the deployment target
   is iOS 7.1.
5. Build the app and install/sign it for the iPhone 4 using your normal
   jailbreak sideload method.

If Xcode reports that armv7 is unsupported, that Xcode version cannot build
this target for iPhone 4. Do not substitute an arm64 build: iPhone 4 is armv7.

## 4. Enable multitouch testing

The pinned host revision already handles `multiTouch` and injects combined
contacts through `VPhoneVirtualMachineView.injectMultiTouch`. The bridge
passes the command through unchanged.

1. Start the VM and the bridge.
2. Launch VPhone Remote on the iPhone.
3. Enter the Mac's LAN IP, port `8788`, and the generated bridge token.
4. Tap **Connect / Reconnect** and wait for the guest snapshot.
5. In a guest app that supports pinch gestures, place two fingers on the
   remote screen and move them together/apart. Try a two-finger pan as well.
6. Verify that the guest reacts as a simultaneous gesture, not as two
   independent taps.

For a bridge-level check without touching the iPhone UI, open
`tests/legacy-ios7.http` in VS Code with the REST Client extension installed.
Replace the host IP and token at the top, then use **Send Request** above the
three Multi-touch requests in order (down, move, up). A successful response
shows that the bridge reached a host that recognizes `multiTouch`; the guest
screen should also react to the pinch test.

If single-finger works but two-finger gestures do not, the likely boundary is
the guest's active touch-injection mode/capability. The host source chooses
between its Virtualization multi-touch path and guest-HID path based on VM
capabilities. The bridge can be checked separately by observing the host
control response to a multiTouch command; an error such as
`unsupported command` means the running host executable is older than the
pinned source.

## 5. Wire the LAN camera producer into the host build

The producer implementation is committed at
`host/legacy-integration/VPhoneLANCameraProducer.swift`. It is deliberately
outside the submodule so the only GitHub changes remain in your repository.
The pinned host target must include and select it before camera frames can
reach the guest.

In Xcode, open the host package at `host/vphone-cli/Package.swift` (after
initializing the submodule), then make these source edits in that local
submodule checkout:

1. Copy both `VPhoneLANCameraProducer.swift` and
   `VPhoneLANCameraMenuIntegration.swift` from
   `host/legacy-integration/` into `host/vphone-cli/sources/vphone-cli/`.
   Swift Package Manager only compiles files inside the target path.
2. In `VPhoneCameraServer.swift`, add `case lan` to `SourceKind`.
3. Add `case .lan: producer = nil` to the `setSource` switch.
4. Add this method to `VPhoneCameraServer`:

```swift
func setLANSource(frameURL: URL, token: String) {
    let wasStreaming = timer != nil
    if wasStreaming { stopStreaming() }
    sourceKind = .lan
    producer = VPhoneLANCameraProducer(frameURL: frameURL, token: token)
    if wasStreaming, isConnected { startStreaming() }
}
```

5. In `VPhoneMenuCamera.swift`, immediately after adding the existing
   Video File source item to the menu, add this call:

   `addLANCameraSourceItems(to: menu)`

   The new menu integration file adds front/back menu actions and asks for
   the Mac LAN address and bridge token. The resulting Camera menu has
   **Source: iPhone Back Camera…** and **Source: iPhone Front Camera…**.
   Select one, enter the Mac LAN IP and token, then click **Start Streaming**
to send frames over guest vsock port 1338.

6. Build/install the updated host app using the host build process described
   in `host/README.md`. The VS Code tasks include **Host: setup build tools**
   and **Host: build app**; they run those scripts from the submodule folder.
   Stop the VM before replacing the host app, then launch it again.

These local host edits are not commits to the upstream host repository. Keep
them local unless you intentionally decide to maintain a separate host fork.

## 6. Camera end-to-end test

1. Start the bridge and VM.
2. Open VPhone Remote and connect.
3. Tap **Forward Back Camera** (or Front Camera) and allow camera access.
4. Confirm the bridge's `GET /legacy/camera/status` response shows a
   non-null selected camera, increasing `sequence`, and a low `ageMs`.
   You can open this endpoint in a browser only if you also provide the token
   header; use an API client such as an HTTP client extension if needed.
5. In the host Camera menu, choose the iPhone LAN source and enter the same
   Mac LAN IP and bridge token. Select **Start Streaming**.
6. Open a camera-using app inside the guest VM. It should show the live image
   from the selected iPhone camera.

If bridge sequence numbers advance but the guest sees no image, the fault is
after LAN ingest: check that the host producer file is included in the host
target, the host was rebuilt/relaunched, and guest vsock port 1338 is connected.
If sequence numbers do not advance, check the iPhone camera permission, token,
Mac IP, firewall, and Wi-Fi client isolation.

## Current validation status

The repository contains the iOS camera capture, LAN JPEG ingest, host-side
producer source, and bridge-to-host multitouch forwarding. The pinned host
source already contains the multitouch injector. The host camera producer
still requires the local host-target wiring above. No build, simulator, or
physical iPhone 4 / guest-camera test has been run by this assistant.
