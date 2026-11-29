import AppKit
import ServiceManagement

/// Thin wrapper around `SMAppService.mainApp` (macOS 13+).
@MainActor
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func toggle() {
        let service = SMAppService.mainApp
        do {
            if isEnabled {
                try service.unregister()
            } else {
                try service.register()
                // The user may have to allow it in System Settings → General → Login Items.
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Launch at Login"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            // Menu bar apps are usually inactive; bring the alert to the front.
            if #available(macOS 14.0, *) {
                NSApp.activate()
            } else {
                NSApp.activate(ignoringOtherApps: true)
            }
            alert.runModal()
        }
    }
}
