import AppKit
import Foundation

/// Add this file to the host vphone-cli target together with
/// VPhoneLANCameraProducer.swift. Then call
/// addLANCameraSourceItems(to: menu) from buildCameraSubmenu().
@MainActor
extension VPhoneMenuController {
    func addLANCameraSourceItems(to menu: NSMenu) {
        menu.addItem(makeItem(
            "Source: iPhone Back Camera…",
            action: #selector(setLANBackCameraSource)
        ))
        menu.addItem(makeItem(
            "Source: iPhone Front Camera…",
            action: #selector(setLANFrontCameraSource)
        ))
    }

    @objc func setLANBackCameraSource() {
        configureLANCameraSource(camera: "back")
    }

    @objc func setLANFrontCameraSource() {
        configureLANCameraSource(camera: "front")
    }

    private func configureLANCameraSource(camera: String) {
        let alert = NSAlert()
        alert.messageText = "Connect iPhone camera"
        alert.informativeText = "Enter the Mac's LAN address and the bridge token."
        alert.addButton(withTitle: "Connect")
        alert.addButton(withTitle: "Cancel")

        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 72))
        let hostField = NSTextField(frame: NSRect(x: 0, y: 42, width: 300, height: 24))
        hostField.placeholderString = "Mac LAN IP (for example 192.168.1.20)"
        hostField.stringValue = "192.168.1.20"
        let tokenField = NSSecureTextField(frame: NSRect(x: 0, y: 8, width: 300, height: 24))
        tokenField.placeholderString = "Bridge token"
        accessory.addSubview(hostField)
        accessory.addSubview(tokenField)
        alert.accessoryView = accessory

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let host = hostField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = tokenField.stringValue
        guard !host.isEmpty, !token.isEmpty,
              let url = URL(string:
                "http://\(host):8788/legacy/camera/latest?camera=\(camera)")
        else { return }

        cameraServer?.setLANSource(frameURL: url, token: token)
        cameraStartStopItem?.isEnabled = cameraServer?.isConnected ?? false
        cameraStartStopItem?.title = "Start Streaming"
    }
}
