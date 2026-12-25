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
    private static let feedbackURL = URL(
        string: "https://docs.google.com/forms/d/e/1FAIpQLSdwcOCSL-W5x1R8MqnzXCi0EBNMNp3D8rUO5OUZZDWgNGUNrQ/viewform?usp=publish-editor"
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        // CLI capture self-test: run before any menu-bar/hotkey/onboarding
        // side effects so it does not mutate first-launch state.
        if let index = CommandLine.arguments.firstIndex(of: "--selftest-capture"),
           CommandLine.arguments.indices.contains(index + 1) {
            let path = CommandLine.arguments[index + 1]
            Task { @MainActor in
                guard let screen = NSScreen.main else {
                    print("Capture failed: no main screen")
                    exit(1)
                }
                do {
                    let captured = try await CaptureService.capture(
                        screen: screen,
                        includeCursor: false
                    )
                    let rep = NSBitmapImageRep(cgImage: captured.image)
                    guard let data = rep.representation(using: .png, properties: [:]) else {
                        print("Capture failed: could not encode PNG")
                        exit(1)
                    }
                    try data.write(to: URL(fileURLWithPath: path))
                    print("Wrote capture \(path) (\(captured.image.width)×\(captured.image.height))")
                    exit(0)
                } catch {
                    print("Capture failed: \(error)")
                    exit(1)
                }
            }
            return
        }

        setupMainMenu()
        setupStatusItem()
        setupHotKey()

        settings.onLaunchAtLoginError = { [weak self] message in
            self?.showAlert(title: "Launch at login", message: message)
        }

        coordinator.onRecordingStateChange = { [weak self] _ in
            self?.refreshStatusButton()
            self?.statusItem.menu?.update()
        }

        coordinator.onOpenSettings = { [weak self] in
            self?.openSettings()
        }

        refreshStatusButton()

        let isDemoPreview = ["--demo-overlay", "--demo-modebar", "--demo-ocr"]
            .contains { CommandLine.arguments.contains($0) }

        // Register with TCC and show the system prompt on first launch.
        // Without an explicit request the app never appears in
        // Privacy & Security → Screen & System Audio Recording. Preview modes
        // use a synthetic image and must not prompt for screen access.
        if !ScreenPermission.isGranted, !isDemoPreview {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                ScreenPermission.request()
            }
        }

        // The app has no Dock icon or main window. Show the mode bar once on
        // first launch so it is obvious that it started.
        let defaults = UserDefaults.standard
        if !defaults.bool(forKey: "didShowFirstLaunchHint"),
           !isDemoPreview {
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
        if CommandLine.arguments.contains("--demo-ocr") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                self.coordinator.showDemoOCR()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyManager.shared.unregister()
    }

    // MARK: Setup

    private func setupMainMenu() {
        // SimpleShot lives in the menu bar, but a minimal app menu is needed
        // so standard key equivalents such as ⌘, and ⌘Q work when the
        // status-item menu is closed.
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)

        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit SimpleShot",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        appMenu.addItem(quitItem)

        appItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows _: Bool
    ) -> Bool {
        // The app has no Dock icon or main window, so opening it again while
        // it is already running otherwise does nothing visible. Always show
        // (or reposition) the mode bar near the pointer.
        coordinator.showModeBar()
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
            // @Published emits in willSet, before the new shortcut is stored.
            // Hop to the main queue so reads/reverts see the committed value.
            .receive(on: DispatchQueue.main)
            .sink { [weak self] combo in
                guard let self else { return }
                let previous = HotKeyManager.shared.current
                if combo == previous {
                    self.refreshStatusButton()
                    return
                }
                if HotKeyManager.shared.register(combo) {
                    self.refreshStatusButton()
                } else {
                    NSSound.beep()
                    if let previous, previous != combo {
                        self.settings.shortcut = previous
                    }
                    self.refreshStatusButton()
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

        let scroll = NSMenuItem(
            title: "Scrolling Capture…",
            action: #selector(scrollingCapture),
            keyEquivalent: ""
        )
        scroll.target = self
        menu.addItem(scroll)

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

            let gif = NSMenuItem(
                title: "Record as GIF…",
                action: #selector(recordGIF),
                keyEquivalent: ""
            )
            gif.target = self
            menu.addItem(gif)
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

        let feedbackItem = NSMenuItem(
            title: "Send Feedback…",
            action: #selector(openFeedback),
            keyEquivalent: ""
        )
        feedbackItem.target = self
        menu.addItem(feedbackItem)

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

    @objc private func scrollingCapture() {
        coordinator.scrollingCapture()
    }

    @objc private func recordGIF() {
        coordinator.recordGIF()
    }

    @objc private func stopRecording() {
        coordinator.stopRecording()
    }

    @objc private func openSettings() {
        coordinator.clearPreviousApp()
        settings.refreshLaunchAtLogin()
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

    @objc private func openFeedback() {
        guard let url = Self.feedbackURL else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func openScreenPermission() {
        ScreenPermission.openSystemSettings()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            // Version and build number come from Info.plist, so they always
            // match the release.
            .applicationName: "SimpleShot",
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
