import AppKit

enum ScreenPermission {
    static var isGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    static func request() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// Makes sure the app can record the screen, walking the person through
    /// the system prompt / Settings if needed.
    @MainActor
    static func ensure() -> Bool {
        if isGranted { return true }

        if request() { return true }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "SimpleShot needs Screen Recording access"
        alert.informativeText = """
        Open System Settings → Privacy & Security → Screen & System Audio Recording (called Screen Recording on older macOS) and turn on SimpleShot.

        macOS may ask you to quit and reopen SimpleShot after you grant access.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Quit & Reopen")
        alert.addButton(withTitle: "Cancel")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            openSystemSettings()
        case .alertSecondButtonReturn:
            relaunch()
        default:
            break
        }
        return false
    }

    @MainActor
    static func relaunch() {
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app" {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(
                at: bundleURL,
                configuration: configuration
            ) { _, _ in
                DispatchQueue.main.async {
                    NSApp.terminate(nil)
                }
            }
        } else {
            NSApp.terminate(nil)
        }
    }

    @MainActor
    static func showCaptureFailure(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t capture the screen"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
