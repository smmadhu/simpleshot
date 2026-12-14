import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    private let settings = SettingsStore.shared
    private let coordinator = CaptureCoordinator.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupHotKey()

        settings.onLaunchAtLoginError = { [weak self] message in
            self?.showAlert(title: "Launch at login", message: message)
        }

        coordinator.onRecordingStateChange = { [weak self] _ in
            self?.refreshStatusButton()
            self?.statusItem.menu?.update()
        }

        refreshStatusButton()

        // Register with TCC and show the system prompt on first launch.
        // Without an explicit request the app never appears in
        // Privacy & Security → Screen & System Audio Recording.
        if !ScreenPermission.isGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                ScreenPermission.request()
            }
        }

        // The app has no Dock icon or main window. Show the mode bar once on
        // first launch so it is obvious that it started.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didShowFirstLaunchHint"),
           !CommandLine.arguments.contains("--demo-overlay") {
            defaults.set(true, forKey: "didShowFirstLaunchHint")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                self.coordinator.showModeBar()
            }
        }

        if CommandLine.arguments.contains("--demo-overlay") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self.coordinator.showDemoOverlay()
            }
        }
        if CommandLine.arguments.contains("--demo-modebar") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self.coordinator.showModeBarDemo()
            }
        }
        if let index = CommandLine.arguments.firstIndex(of: "--selftest-capture"),
           CommandLine.arguments.indices.contains(index + 1) {
            let path = CommandLine.arguments[index + 1]
            Task { @MainActor in
                guard let screen = NSScreen.main else { exit(1) }
                do {
                    let captured = try await CaptureService.capture(
                        screen: screen,
                        includeCursor: false
                    )
                    let rep = NSBitmapImageRep(cgImage: captured.image)
                    if let data = rep.representation(using: .png, properties: [:]) {
                        try data.write(to: URL(fileURLWithPath: path))
                        print("Wrote capture \(path) (\(captured.image.width)×\(captured.image.height))")
                    }
                } catch {
                    print("Capture failed: \(error)")
                }
                exit(0)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyManager.shared.unregister()
    }

    // MARK: Setup

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        // The app has no Dock icon or main window, so opening it again while
        // it is already running otherwise does nothing visible.
        if !flag {
            coordinator.showModeBar()
        }
        return true
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(
                systemSymbolName: "camera.viewfinder",
                accessibilityDescription: "SimpleShot"
            )
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = "SimpleShot — \(settings.shortcut.displayString)"
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    private func setupHotKey() {
        HotKeyManager.shared.onHotKey = { [weak self] in
            self?.coordinator.hotKeyPressed()
        }

        if !HotKeyManager.shared.register(settings.shortcut) {
            DispatchQueue.main.async {
                self.showShortcutUnavailable(self.settings.shortcut)
            }
        }

        settings.$shortcut
            .dropFirst()
            .sink { [weak self] combo in
                guard let self else { return }
                let previous = HotKeyManager.shared.current
                if HotKeyManager.shared.register(combo) {
                    self.refreshStatusButton()
                } else {
                    NSSound.beep()
                    if let previous, previous != combo {
                        self.settings.shortcut = previous
                    }
                    self.showShortcutUnavailable(combo)
                }
            }
            .store(in: &cancellables)
    }

    private func refreshStatusButton() {
        let symbol = coordinator.isRecording ? "record.circle.fill" : "camera.viewfinder"
        let image = NSImage(
            systemSymbolName: symbol,
            accessibilityDescription: coordinator.isRecording ? "SimpleShot recording" : "SimpleShot"
        )
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = coordinator.isRecording
            ? "SimpleShot — recording"
            : "SimpleShot — \(settings.shortcut.displayString)"
        statusItem.button?.appearsDisabled = false
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let screenshot = NSMenuItem(
            title: "Take Screenshot",
            action: #selector(takeScreenshot),
            keyEquivalent: ""
        )
        let (key, modifiers) = settings.shortcut.menuKeyEquivalent
        if !key.isEmpty {
            screenshot.keyEquivalent = key
            screenshot.keyEquivalentModifierMask = modifiers
        }
        screenshot.target = self
        menu.addItem(screenshot)

        if coordinator.isRecording {
            let stop = NSMenuItem(
                title: "Stop Recording",
                action: #selector(stopRecording),
                keyEquivalent: ""
            )
            stop.target = self
            menu.addItem(stop)
        } else {
            let video = NSMenuItem(
                title: "Record Video…",
                action: #selector(recordVideo),
                keyEquivalent: ""
            )
            video.target = self
            menu.addItem(video)
        }

        menu.addItem(.separator())

        if !ScreenPermission.isGranted {
            let permission = NSMenuItem(
                title: "Enable Screen Recording…",
                action: #selector(openScreenPermission),
                keyEquivalent: ""
            )
            permission.target = self
            menu.addItem(permission)
        }

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        let about = NSMenuItem(
            title: "About SimpleShot",
            action: #selector(showAbout),
            keyEquivalent: ""
        )
        about.target = self
        menu.addItem(about)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "Quit SimpleShot",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.keyEquivalentModifierMask = [.command]
        quit.target = self
        menu.addItem(quit)
    }

    // MARK: Actions

    @objc private func takeScreenshot() {
        coordinator.takeScreenshot()
    }

    @objc private func recordVideo() {
        coordinator.recordVideo()
    }

    @objc private func stopRecording() {
        coordinator.stopRecording()
    }

    @objc private func openSettings() {
        if let settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView(store: settings))
        let window = NSWindow(contentViewController: hosting)
        window.title = "SimpleShot Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = false
        window.center()
        settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func openScreenPermission() {
        ScreenPermission.openSystemSettings()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "SimpleShot",
            .applicationVersion: "1.0",
            .credits: NSAttributedString(
                string: "A tiny, quiet screenshot tool for macOS.",
                attributes: [.font: NSFont.systemFont(ofSize: 11)]
            )
        ])
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: Alerts

    private func showShortcutUnavailable(_ combo: KeyCombo) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Shortcut unavailable"
        alert.informativeText = "\(combo.displayString) is already used by another app. Choose a different shortcut in Settings."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            openSettings()
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
