import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var hotKey: HotKey?
    private var statusItem: NSStatusItem?
    private let index = AppIndex()
    private lazy var panel = LauncherPanel(index: index)

    func applicationDidFinishLaunching(_ notification: Notification) {
        index.refresh()
        setUpStatusItem()
        setUpMainMenu()

        // Scriptable toggle, handy for testing or binding from other tools.
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.simedw.dhd.toggle"), object: nil, queue: .main
        ) { [weak self] _ in self?.panel.toggle() }

        let setting = UserDefaults.standard.string(forKey: "hotkey")
        let parsed = setting.flatMap(KeyCombo.parse)
        if let setting, parsed == nil {
            showAlert("DHD doesn't understand the hotkey \"\(setting)\"",
                      "Use modifiers plus one key, like \"cmd+space\" or \"ctrl+opt+d\". "
                      + "Falling back to \(KeyCombo.default).")
        }
        let combo = parsed ?? KeyCombo.default
        hotKey = HotKey(combo: combo) { [weak self] in self?.panel.toggle() }
        if hotKey == nil {
            NSLog("DHD: failed to register hotkey \(combo)")
            showAlert("DHD couldn't register \(combo)",
                      "Another app or a system shortcut probably owns it. "
                      + "Free it in System Settings → Keyboard → Keyboard Shortcuts, or pick another with "
                      + "`defaults write com.simedw.dhd hotkey \"opt+space\"`, then restart DHD.")
        } else {
            NSLog("DHD: registered hotkey \(combo)")
        }
    }

    private func showAlert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        activateApp()
        alert.runModal()
    }

    // Re-opening the app (e.g. from Finder) shows the launcher.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.show()
        return false
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "circle.hexagongrid", accessibilityDescription: "DHD")

        let menu = NSMenu()
        menu.addItem(withTitle: "Open DHD", action: #selector(openPanel), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Reindex Applications", action: #selector(reindex), keyEquivalent: "").target = self
        let login = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLoginItem(_:)), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit DHD", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    /// Accessory apps get no menu bar, but key equivalents (⌘V, ⌘A, ⌘Z…) in text fields are
    /// routed through the main menu, so without this paste — and paste-based dictation — fails.
    private func setUpMainMenu() {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let editItem = NSMenuItem()
        editItem.submenu = edit
        let main = NSMenu()
        main.addItem(NSMenuItem())  // app menu slot
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    @objc private func openPanel() { panel.show() }
    @objc private func reindex() { index.refresh() }

    @objc private func toggleLoginItem(_ sender: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("DHD: login item change failed: \(error)")
        }
        sender.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}

/// Deliberately the deprecated `activate(ignoringOtherApps:)`: on macOS 26 it still takes
/// activation over Terminal, while the newer `NSApp.activate()` is declined there (tested).
func activateApp() {
    NSApp.activate(ignoringOtherApps: true)
}
