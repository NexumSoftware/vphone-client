# vPhone Safari Web App

Use the iPhone 4's Safari browser. No native iOS app, Xcode, XcodeGen, or
App Store installation is needed for remote control.

## Start it on the Mac

1. Open this repository in VS Code.
2. Open **View → Command Palette → Tasks: Run Task**.
3. Choose **vPhone: Start web app on this Mac**. The first run installs the
   bridge dependencies automatically. Leave the task running.

The bridge serves the web app and API on port **8788**, bound to
**0.0.0.0** so other devices on the same LAN can reach it.

## Open it on iPhone 4

1. Find the Mac's Wi-Fi IPv4 address in **System Settings → Network → Wi-Fi**.
2. On the iPhone, open Safari and visit
   `http://MAC-LAN-IP:8788` (replace that example with the Mac's actual IP).
3. Enter the bridge token printed in the VS Code task output.
4. Tap **Connect**. The token is remembered in Safari on that device.

The Mac and iPhone must be on the same Wi-Fi network. Do not use
`localhost` or `127.0.0.1` on the iPhone: those refer to the iPhone itself.
If macOS Firewall asks, allow incoming connections for the bridge.

## Controls

The guest display fills the page. Touch and multi-touch gestures are sent to
the guest. Controls are hidden by default; tap the faint **···** button in
the upper-right corner to reveal Home, Power, volume, and reconnect controls.
Tap **Hide** to dismiss them again.

You can use Safari's **Add to Home Screen** action to launch it in a
web-app-like full-screen view.

## Current limitations

- The display is refreshed as JPEG snapshots every 500 ms; it is not a
  continuous H.264 stream.
- The web app currently provides touch/multi-touch and hardware-key controls.
- iPhone camera forwarding is not exposed in this browser UI. iOS 7 Safari
  does not provide the modern camera APIs needed by this page.
- This is a plain HTTP LAN service. Use it only on a trusted private Wi-Fi
  network; the bridge token is an access secret.
- No physical iPhone 4 or live VM test has been run here.
