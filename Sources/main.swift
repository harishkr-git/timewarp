import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: PanelController!
    private var timer: Timer?
    private var shownHour = ""
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        panel = PanelController()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusClicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            panel.anchor = button
        }
        refreshIcon()

        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            self?.refreshIcon()
        }
        NotificationCenter.default.addObserver(forName: NSNotification.Name.NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            NSTimeZone.resetSystemTimeZone()
            self?.refreshIcon()
            self?.panel.systemTimeZoneChanged()
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshIcon()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            self?.refreshIcon()
            self?.panel.tick()
        }

        if !launchedAsLoginItem() {
            // Give the menu bar a moment to place the icon so the dropdown hangs from it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.panel.show() }
        }
    }

    @objc private func statusClicked() {
        if NSApp.currentEvent?.type == .rightMouseDown {
            let m = NSMenu()
            m.addItem(withTitle: "Show Calendar", action: #selector(showPanel), keyEquivalent: "")
            m.addItem(.separator())
            m.addItem(withTitle: "Quit TimeWarp", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            panel.hide()
            statusItem.menu = m
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
            return
        }
        panel.toggle()
    }

    /// Re-opening the app (e.g. from Finder/Spotlight) shows the dropdown.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.toggle()
        return false
    }

    /// Clicking anywhere outside closes the dropdown, like a menu.
    func applicationDidResignActive(_ notification: Notification) {
        if panel.isShown { panel.hide() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc private func showPanel() { panel.show() }

    private func refreshIcon() {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH"          // the icon shows the day and lights up hour by hour
        let now = Date()
        let hour = f.string(from: now)
        guard hour != shownHour else { return }
        shownHour = hour
        statusItem?.button?.image = DockIcon.menuBarImage(for: now)
        let tip = DateFormatter(); tip.dateStyle = .full
        statusItem?.button?.toolTip = tip.string(from: now)
        panel?.refresh()
    }

    private func launchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == kAEOpenApplication &&
            event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Show Calendar", action: #selector(showPanel), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit TimeWarp", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        NSApp.mainMenu = main
    }
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--render-iconset"), i + 1 < args.count {
    DockIcon.writeIconset(to: args[i + 1])
    exit(0)
}
if let i = args.firstIndex(of: "--render-dock-png"), i + 1 < args.count {
    DockIcon.writePNG(for: Date(), to: args[i + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu-bar only, no Dock icon
app.run()
