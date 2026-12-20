import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let breaks = BreakController()
    private var statusItem: NSStatusItem?
    private var settings: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Timings.register()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        breaks.onChange = { [weak self] in self?.updateIcon() }
        updateIcon()
        breaks.start()
        openAtLoginOnce()
        #if DEBUG
        // YONDER_DEV_SETTINGS: opens Settings at launch (for its picture).
        if ProcessInfo.processInfo.environment["YONDER_DEV_SETTINGS"] != nil { openSettings() }
        #endif
    }

    private func updateIcon() {
        let paused = breaks.pausedUntil != nil
        statusItem?.button?.image = NSImage(systemSymbolName: paused ? "eye.slash" : "eye",
                                            accessibilityDescription: paused ? "Yonder, paused" : "Yonder")
    }

    static let loginSetKey = "openAtLoginSet"

    /// Yonder opens at login unless you've turned that off: the first launch
    /// from /Applications turns it on, once; after that the menu decides.
    private func openAtLoginOnce() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.loginSetKey),
              Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        defaults.set(true, forKey: Self.loginSetKey)
        if SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        menu.addItem(withTitle: "Yonder \(version)", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: statusLine, action: nil, keyEquivalent: "")
        add(to: menu, "Take a Break Now", #selector(breakNow))
        if breaks.pausedUntil != nil {
            add(to: menu, "Resume Breaks", #selector(resume))
        } else {
            add(to: menu, "Pause for an Hour", #selector(pauseForAnHour))
        }
        menu.addItem(.separator())
        add(to: menu, "Settings…", #selector(openSettings)).keyEquivalent = ","
        let login = add(to: menu, "Open at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Yonder", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private var statusLine: String {
        if breaks.isOnBreak { return "On a break" }
        if let until = breaks.pausedUntil {
            return "Paused until \(until.formatted(date: .omitted, time: .shortened))"
        }
        let left = breaks.nextBreakIn
        if left < 60 { return "Next break in under a minute" }
        return "Next break in \(Int((left / 60).rounded(.up))) min"
    }

    @objc private func openSettings() {
        if settings == nil { settings = SettingsWindowController() }
        settings?.show()
    }

    @objc private func breakNow() {
        breaks.takeBreak()
    }

    @objc private func pauseForAnHour() {
        breaks.pause(for: 60 * 60)
    }

    @objc private func resume() {
        breaks.resume()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        UserDefaults.standard.set(true, forKey: Self.loginSetKey)
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn't change Open at Login"
            alert.runModal()
        }
    }
}
