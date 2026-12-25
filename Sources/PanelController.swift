import AppKit
import ServiceManagement

final class PanelController: NSObject, NSWindowDelegate {
    let panel: KeyablePanel
    private(set) var instant = Date()
    private(set) var isLive = true
    private var rows: [ZoneRowView] = []
    private var places: [Place] = Places.load()
    private let rowsStack = NSStackView()
    private let picker = CountryPickerView()
    private let addButton = NSButton()
    /// nil = adding a new country, otherwise the row index being changed.
    private var pickerTarget: Int?

    private let grid = DaysGridView()
    private let weekdayLabel = NSTextField(labelWithString: "")
    private let todayLabel = NSTextField(labelWithString: "")
    private let clock = NeonClockView()
    private let scrollHint = HintPill(text: "Scroll to change months", symbol: "arrow.up.arrow.down")
    private let zoneLabel = NSTextField(labelWithString: "")      // the clock's own time zone, just above it
    private var clockTimer: Timer?
    private lazy var monthButton = MenuTitleButton(accessibilityName: "Month", target: self, action: #selector(showMonthMenu(_:)))
    private lazy var yearButton = MenuTitleButton(accessibilityName: "Year", target: self, action: #selector(showYearMenu(_:)))
    private let statusLabel = NSTextField(labelWithString: "")
    private let resetButton = NSButton(title: "Reset to now", target: nil, action: nil)
    private let loginCheckbox = NSButton(checkboxWithTitle: "Open at login", target: nil, action: nil)
    /// "Live" green: deeper in light mode, where the system green is too pale for small text.
    private static let liveColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .systemGreen : NSColor(srgbRed: 0.05, green: 0.48, blue: 0.20, alpha: 1)
    }
    private let contentWidth: CGFloat = 312
    private let inset: CGFloat = 14
    private let beak = NSVisualEffectView()
    private let beakH: CGFloat = 8
    private let beakW: CGFloat = 20
    private var anchorMidX: CGFloat = 0

    override init() {
        panel = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 560),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.onEscape = { [weak self] in self?.dismiss() }
        panel.becomesKeyOnlyIfNeeded = false
        panel.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(menuBegan(_:)),
                                               name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuEnded(_:)),
                                               name: NSMenu.didEndTrackingNotification, object: nil)
        buildUI()
        refresh()
    }

    // MARK: - Layout

    private func buildUI() {
        let container = NSView()
        container.wantsLayer = true
        panel.contentView = container

        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 14
        effect.layer?.masksToBounds = true
        effect.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(BackdropView(frame: effect.bounds, isBeak: false))
        container.addSubview(effect)

        // Upward beak so the popup reads as coming from the menu-bar icon.
        beak.material = .popover
        beak.blendingMode = .behindWindow
        beak.state = .active
        beak.maskImage = Self.beakMask(width: beakW, height: beakH)
        beak.frame = NSRect(x: 0, y: 0, width: beakW, height: beakH)
        beak.addSubview(BackdropView(frame: beak.bounds, isBeak: true))
        container.addSubview(beak)   // on top of effect, so its blur isn't clipped

        NSLayoutConstraint.activate([
            effect.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            effect.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            effect.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            effect.topAnchor.constraint(equalTo: container.topAnchor, constant: beakH),
        ])

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: inset, left: inset, bottom: 12, right: inset)
        stack.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            stack.topAnchor.constraint(equalTo: effect.topAnchor),
            stack.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
            effect.widthAnchor.constraint(equalToConstant: contentWidth + inset * 2),
        ])

        // Today header
        weekdayLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        weekdayLabel.textColor = DockIcon.red
        todayLabel.font = .systemFont(ofSize: 20, weight: .bold)
        let header = NSStackView(views: [weekdayLabel, todayLabel])
        header.orientation = .vertical
        header.alignment = .leading
        header.spacing = 0
        stack.addArrangedSubview(header)

        // The real current time with seconds, on the date's line with its time zone on the line above.
        clock.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(clock)
        NSLayoutConstraint.activate([
            clock.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -inset),
            clock.firstBaselineAnchor.constraint(equalTo: todayLabel.firstBaselineAnchor),
        ])
        zoneLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        zoneLabel.textColor = .secondaryLabelColor
        zoneLabel.alignment = .right
        zoneLabel.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(zoneLabel)
        NSLayoutConstraint.activate([
            zoneLabel.trailingAnchor.constraint(equalTo: clock.trailingAnchor),
            zoneLabel.firstBaselineAnchor.constraint(equalTo: weekdayLabel.firstBaselineAnchor),
        ])

        // Month navigation
        let navSpacer = NSView()
        navSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        navSpacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        let prev = HoverButton(symbol: "chevron.left", label: "Previous month", target: self, action: #selector(prevMonth))
        let todayBtn = HoverButton(title: "Today", target: self, action: #selector(goToday))
        let next = HoverButton(symbol: "chevron.right", label: "Next month", target: self, action: #selector(nextMonth))
        let nav = NSStackView(views: [monthButton, yearButton, navSpacer, prev, todayBtn, next])
        nav.setCustomSpacing(0, after: monthButton)
        nav.distribution = .fill      // label takes the slack, so the buttons never move
        nav.spacing = 4
        addFullWidth(nav, to: stack)

        // Hover hint beside the pointer: scrolling also changes month. It replaces the arrows' own tooltips.
        effect.addSubview(scrollHint)
        for b in [prev, todayBtn, next] {
            b.hint = scrollHint
            b.toolTip = nil
            b.onScroll = { [weak self] e in self?.grid.scrollWheel(with: e) }
        }
        for b in [monthButton, yearButton] {
            b.onScroll = { [weak self] e in self?.grid.scrollWheel(with: e) }
        }

        // Calendar grid
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.onSelect = { [weak self] d in self?.selectDay(d) }
        grid.onScrollMonths = { [weak self] n in self?.shiftMonth(n) }
        grid.menuProvider = { [weak self] in self?.settingsMenu() ?? NSMenu() }
        applyWeekStart()
        addFullWidth(grid, to: stack)
        grid.heightAnchor.constraint(equalToConstant: grid.intrinsicContentSize.height).isActive = true

        addFullWidth(separator(), to: stack)

        // Time zones
        let tzTitle = NSTextField(labelWithString: "TIME ZONES")
        tzTitle.font = .systemFont(ofSize: 12, weight: .heavy)
        tzTitle.textColor = .labelColor
        tzTitle.setContentHuggingPriority(.defaultLow, for: .horizontal)
        statusLabel.font = .systemFont(ofSize: 11, weight: .medium)
        resetButton.target = self
        resetButton.action = #selector(resetToNow)
        resetButton.controlSize = .small
        resetButton.bezelStyle = .rounded
        addButton.image = NSImage(systemSymbolName: "plus.circle.fill", accessibilityDescription: "Add country")?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
        addButton.isBordered = false
        addButton.contentTintColor = .controlAccentColor
        addButton.target = self
        addButton.action = #selector(addCountry)
        addButton.toolTip = "Add a country"
        let tzHeader = NSStackView(views: [tzTitle, statusLabel, resetButton, addButton])
        tzHeader.spacing = 6
        tzHeader.distribution = .fill
        addFullWidth(tzHeader, to: stack)

        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 8
        addFullWidth(rowsStack, to: stack)

        picker.onPick = { [weak self] p in self?.picked(p) }
        picker.onCancel = { [weak self] in self?.closePicker() }
        picker.isHidden = true
        addFullWidth(picker, to: stack)

        rebuildRows()

        addFullWidth(separator(), to: stack)

        loginCheckbox.target = self
        loginCheckbox.action = #selector(toggleLogin)
        loginCheckbox.controlSize = .small
        loginCheckbox.font = .systemFont(ofSize: 11)
        loginCheckbox.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let quit = NSButton(title: "Quit", target: NSApp, action: #selector(NSApplication.terminate(_:)))
        quit.controlSize = .small
        quit.bezelStyle = .rounded
        let gear = HoverButton(symbol: "gearshape", label: "Settings", target: self, action: #selector(showSettings(_:)))
        let footer = NSStackView(views: [loginCheckbox, gear, quit])
        footer.distribution = .fill
        addFullWidth(footer, to: stack)
    }

    // MARK: - Countries

    private func rebuildRows() {
        rowsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        rows = []
        for (i, place) in places.enumerated() {
            let row = ZoneRowView(place: place)
            row.canRemove = places.count > 1
            row.canMoveUp = i > 0
            row.canMoveDown = i < places.count - 1
            row.onCommit = { [weak self] h, m, tz in self?.commit(hour: h, minute: m, in: tz) }
            row.onZoneChanged = { [weak self] p in self?.setPlace(p, at: i) }
            row.onChangeCountry = { [weak self] in self?.openPicker(for: i) }
            row.onRemove = { [weak self] in self?.removePlace(at: i) }
            row.onMove = { [weak self] d in self?.movePlace(at: i, by: d) }
            row.onDragStart = { [weak self] e in self?.dragRow(from: i, event: e) }
            row.canDrag = places.count > 1
            rows.append(row)
            if i > 0 {
                let sep = separator(alpha: 0.5)
                sep.translatesAutoresizingMaskIntoConstraints = false
                rowsStack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
            }
            rowsStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        }
        addButton.isEnabled = places.count < Places.maxCount
        addButton.toolTip = addButton.isEnabled ? "Add a country" : "Up to \(Places.maxCount) countries"
        rows.forEach { $0.update(instant: instant) }
    }

    private func placesChanged() {
        Places.save(places)
        rebuildRows()
        refresh()
        resizeKeepingTop()
    }

    private func setPlace(_ p: Place, at i: Int) {
        guard places.indices.contains(i) else { return }
        places[i] = p
        placesChanged()
    }

    private func removePlace(at i: Int) {
        guard places.count > 1, places.indices.contains(i) else { return }
        places.remove(at: i)
        placesChanged()
    }

    private func movePlace(at i: Int, by d: Int) {
        let j = i + d
        guard places.indices.contains(i), places.indices.contains(j) else { return }
        places.swapAt(i, j)
        placesChanged()
    }

    /// Drag a row by its handle; a blue line marks where it will land.
    private func dragRow(from index: Int, event: NSEvent) {
        guard rows.indices.contains(index), rows.count > 1 else { return }
        panel.makeFirstResponder(nil)
        let dragged = rows[index]
        dragged.alphaValue = 0.4
        let indicator = NSView()
        indicator.wantsLayer = true
        indicator.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        indicator.layer?.cornerRadius = 1
        rowsStack.addSubview(indicator)
        NSCursor.closedHand.push()

        let flipped = rowsStack.isFlipped
        func top(_ v: NSView) -> CGFloat { flipped ? v.frame.minY : v.frame.maxY }
        func bottom(_ v: NSView) -> CGFloat { flipped ? v.frame.maxY : v.frame.minY }
        let towardTop: CGFloat = flipped ? -1 : 1

        var slot = index
        func place(_ e: NSEvent) {
            let p = rowsStack.convert(e.locationInWindow, from: nil)
            slot = rows.filter { flipped ? $0.frame.midY < p.y : $0.frame.midY > p.y }.count
            let y = slot < rows.count ? top(rows[slot]) + 4 * towardTop : bottom(rows[rows.count - 1]) - 4 * towardTop
            indicator.frame = NSRect(x: 0, y: y - 1, width: rowsStack.bounds.width, height: 2)
            let noOp = slot == index || slot == index + 1
            indicator.isHidden = noOp
        }
        place(event)
        while let e = panel.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            place(e)
            if e.type == .leftMouseUp { break }
        }

        NSCursor.pop()
        indicator.removeFromSuperview()
        dragged.alphaValue = 1
        let dest = slot > index ? slot - 1 : slot
        guard dest != index else { return }
        let moved = places.remove(at: index)
        places.insert(moved, at: dest)
        placesChanged()
    }

    /// The Mac's time zone changed (e.g. travelling): move the highlight and day markers.
    func systemTimeZoneChanged() {
        rebuildRows()
        refresh()
        resizeKeepingTop()
    }

    // MARK: - Month / year menus

    static let yearRange = 1900...2100

    @objc private func showMonthMenu(_ sender: NSButton) {
        let cal = Calendar.current
        let current = cal.component(.month, from: grid.month)
        let menu = NSMenu()
        for (i, name) in cal.standaloneMonthSymbols.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(pickMonth(_:)), keyEquivalent: "")
            item.tag = i + 1
            item.target = self
            item.state = i + 1 == current ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: menu.item(withTag: current), at: NSPoint(x: -16, y: 0), in: sender)
    }

    @objc private func showYearMenu(_ sender: NSButton) {
        let current = Calendar.current.component(.year, from: grid.month)
        let thisYear = Calendar.current.component(.year, from: Date())
        let menu = NSMenu()
        for y in Self.yearRange {
            let item = NSMenuItem(title: String(y), action: #selector(pickYear(_:)), keyEquivalent: "")
            item.tag = y
            item.target = self
            item.state = y == current ? .on : .off
            if y == thisYear && y != current {
                item.attributedTitle = NSAttributedString(string: String(y), attributes: [
                    .font: NSFont.menuFont(ofSize: 0), .foregroundColor: DockIcon.red,
                ])
            }
            menu.addItem(item)
        }
        menu.popUp(positioning: menu.item(withTag: current), at: NSPoint(x: -16, y: 0), in: sender)
    }

    @objc private func pickMonth(_ item: NSMenuItem) { jump(month: item.tag, year: nil) }
    @objc private func pickYear(_ item: NSMenuItem) { jump(month: nil, year: item.tag) }

    private func jump(month: Int?, year: Int?) {
        let cal = Calendar.current
        var c = cal.dateComponents([.year, .month], from: grid.month)
        if let month { c.month = month }
        if let year { c.year = year }
        c.day = 1
        guard let d = cal.date(from: c) else { return }
        grid.setMonth(d, animated: true)
        refresh()
    }

    // MARK: - Settings

    private static let weekStartKey = "weekStart"   // 0 = system default, 1...7 = Sunday...Saturday

    private func applyWeekStart() {
        let v = UserDefaults.standard.integer(forKey: Self.weekStartKey)
        grid.firstWeekday = (1...7).contains(v) ? v : Calendar.current.firstWeekday
    }

    func settingsMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let week = NSMenuItem(title: "Week Starts On", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false
        let current = UserDefaults.standard.integer(forKey: Self.weekStartKey)
        let names = Calendar.current.weekdaySymbols
        let sys = NSMenuItem(title: "System Default (\(names[Calendar.current.firstWeekday - 1]))",
                             action: #selector(setWeekStart(_:)), keyEquivalent: "")
        sys.tag = 0
        sub.addItem(sys)
        sub.addItem(.separator())
        for d in 1...7 {
            let item = NSMenuItem(title: names[d - 1], action: #selector(setWeekStart(_:)), keyEquivalent: "")
            item.tag = d
            sub.addItem(item)
        }
        for item in sub.items where !item.isSeparatorItem {
            item.target = self
            item.state = item.tag == current || (item.tag == 0 && !(1...7).contains(current)) ? .on : .off
        }
        week.submenu = sub
        menu.addItem(week)
        menu.addItem(.separator())
        for (title, sel) in [("Export Settings…", #selector(exportSettings)), ("Import Settings…", #selector(importSettings))] {
            let item = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    @objc private func showSettings(_ sender: NSButton) {
        settingsMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    // MARK: - Export / import

    private static let folderKey = "settingsFolder"

    private var settingsFolder: URL {
        if let path = UserDefaults.standard.string(forKey: Self.folderKey) { return URL(fileURLWithPath: path) }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// File dialogs need TimeWarp in front (so typing goes to them). The dropdown steps aside first.
    /// Recent macOS may refuse to activate a menu-bar-only app; if so, TimeWarp briefly becomes a regular
    /// app (a Dock icon shows) for as long as the dialog is open.
    private func runWithAppInFront(_ body: @escaping () -> Void) {
        hide()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            var switched = false
            if !NSApp.isActive {
                NSApp.setActivationPolicy(.regular)
                NSApp.activate(ignoringOtherApps: true)
                switched = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                body()
                if switched { NSApp.setActivationPolicy(.accessory) }
            }
        }
    }

    @objc private func exportSettings() { runWithAppInFront { [weak self] in self?.runExport() } }
    @objc private func importSettings() { runWithAppInFront { [weak self] in self?.runImport() } }

    private func runExport() {
        let save = NSSavePanel()
        save.title = "Export TimeWarp Settings"
        save.message = "Saves your countries, time zones and week start day."
        save.allowedContentTypes = [.json]
        save.nameFieldStringValue = "TimeWarp Settings.json"
        save.directoryURL = settingsFolder
        save.canCreateDirectories = true
        guard save.runModal() == .OK, let url = save.url else { return }
        UserDefaults.standard.set(url.deletingLastPathComponent().path, forKey: Self.folderKey)
        let file = SettingsFile(places: places, weekStart: UserDefaults.standard.integer(forKey: Self.weekStartKey))
        do {
            try file.encoded().write(to: url, options: .atomic)
        } catch {
            alert("Export failed", error.localizedDescription, style: .warning)
        }
    }

    private func runImport() {
        let open = NSOpenPanel()
        open.title = "Import TimeWarp Settings"
        open.message = "Choose a settings file exported from TimeWarp."
        open.allowedContentTypes = [.json]
        open.allowsMultipleSelection = false
        open.directoryURL = settingsFolder
        guard open.runModal() == .OK, let url = open.url else { return }
        UserDefaults.standard.set(url.deletingLastPathComponent().path, forKey: Self.folderKey)

        let result: (settings: SettingsFile, skipped: Int)
        do {
            result = try SettingsFile.decode(try Data(contentsOf: url))
        } catch {
            alert("Couldn't import settings", error.localizedDescription, style: .warning)
            return
        }

        let names = result.settings.places.map { World.byCode[$0.country]?.name ?? $0.country }
        let confirm = NSAlert()
        confirm.messageText = "Replace your countries with the \(names.count) in this file?"
        var info = names.joined(separator: ", ")
        if result.skipped > 0 { info += "\n\n\(result.skipped) invalid or extra entr\(result.skipped == 1 ? "y" : "ies") will be skipped." }
        confirm.informativeText = info
        confirm.addButton(withTitle: "Replace")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        places = result.settings.places
        if let ws = result.settings.weekStart { UserDefaults.standard.set(ws, forKey: Self.weekStartKey) }
        applyWeekStart()
        Places.save(places)
        rebuildRows()
        show()
    }

    private func alert(_ title: String, _ text: String, style: NSAlert.Style) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.alertStyle = style
        a.runModal()
    }

    @objc private func setWeekStart(_ sender: NSMenuItem) {
        UserDefaults.standard.set(sender.tag, forKey: Self.weekStartKey)
        applyWeekStart()
    }

    @objc private func addCountry() {
        guard places.count < Places.maxCount else { NSSound.beep(); return }
        openPicker(for: nil)
    }

    private func openPicker(for index: Int?) {
        pickerTarget = index
        let title = index.map { "Replace \(World.byCode[places[$0].country]?.name ?? places[$0].country) with…" } ?? "Add a country"
        picker.reset(title: title)
        rowsStack.isHidden = true
        picker.isHidden = false
        resizeKeepingTop()
        panel.makeFirstResponder(picker.searchField)
        watchClicksOutsidePicker()
    }

    private var pickerClickMonitor: Any?

    /// While the country list is open, a click anywhere else in the dropdown closes it (and still does what was clicked).
    private func watchClicksOutsidePicker() {
        guard pickerClickMonitor == nil else { return }
        pickerClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] e in
            guard let self, e.window === self.panel, !self.picker.isHidden else { return e }
            let p = self.picker.convert(e.locationInWindow, from: nil)
            if !self.picker.bounds.contains(p) { self.closePicker() }
            return e
        }
    }

    private func closePicker() {
        if let m = pickerClickMonitor { NSEvent.removeMonitor(m); pickerClickMonitor = nil }
        picker.isHidden = true
        rowsStack.isHidden = false
        panel.makeFirstResponder(nil)
        resizeKeepingTop()
    }

    private func picked(_ p: Place) {
        if let i = pickerTarget, places.indices.contains(i) {
            places[i] = p
        } else if places.count < Places.maxCount {
            places.append(p)
        }
        closePicker()
        placesChanged()
    }

    /// Fit the panel to its content while keeping it hanging from the menu bar.
    private func resizeKeepingTop() {
        guard let content = panel.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let size = content.fittingSize
        let top = panel.frame.maxY
        panel.setFrame(NSRect(x: panel.frame.minX, y: top - size.height, width: size.width, height: size.height),
                       display: true)
        layoutBeak()
    }

    /// Alpha mask for the beak: a triangle with its apex at the top.
    private static func beakMask(width: CGFloat, height: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 0, y: 0))
            p.line(to: NSPoint(x: width, y: 0))
            p.line(to: NSPoint(x: width / 2, y: height))
            p.close()
            NSColor.black.setFill()
            p.fill()
            return true
        }
    }

    /// Centre the beak under the menu-bar icon, clamped inside the rounded corners.
    private func layoutBeak() {
        guard let container = panel.contentView else { return }
        let corner: CGFloat = 16
        var cx = anchorMidX - panel.frame.minX
        cx = min(max(cx, corner + beakW / 2), container.bounds.width - corner - beakW / 2)
        beak.frame = NSRect(x: cx - beakW / 2, y: container.bounds.height - beakH, width: beakW, height: beakH)
    }

    private func addFullWidth(_ v: NSView, to stack: NSStackView) {
        v.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(v)
        v.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
    }

    private func separator(alpha: CGFloat = 1) -> NSView {
        let b = NSBox()
        b.boxType = .separator
        b.alphaValue = alpha
        return b
    }

    // MARK: - State

    func refresh() {
        if isLive { instant = Date() }
        let now = Date()
        let wd = DateFormatter(); wd.setLocalizedDateFormatFromTemplate("EEEE")
        let full = DateFormatter(); full.setLocalizedDateFormatFromTemplate("dMMMMyyyy")
        weekdayLabel.stringValue = wd.string(from: now).uppercased()
        todayLabel.stringValue = full.string(from: now)
        let local = TimeZone(identifier: World.canonical(TimeZone.current.identifier)) ?? .current
        zoneLabel.stringValue = TimeMath.zoneSummary(local, at: now)
        zoneLabel.toolTip = "Your Mac's time zone"

        let cal = Calendar.current
        monthButton.setText(cal.standaloneMonthSymbols[cal.component(.month, from: grid.month) - 1])
        yearButton.setText(String(cal.component(.year, from: grid.month)))
        grid.selected = instant
        grid.needsDisplay = true

        rows.forEach { $0.update(instant: instant) }

        if isLive {
            statusLabel.stringValue = "● Live"
            statusLabel.textColor = Self.liveColor
        } else {
            statusLabel.stringValue = "Custom"
            statusLabel.textColor = .systemOrange
        }
        resetButton.isHidden = isLive
        loginCheckbox.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    /// Ticks the header clock on each whole second, only while the popup is open.
    private func startClock() {
        clockTimer?.invalidate()
        clock.show(Date(), animated: false)
        let nextSecond = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down) + 1)
        let timer = Timer(fire: nextSecond, interval: 1, repeats: true) { [weak self] _ in
            self?.clock.show(Date(), animated: true)
        }
        RunLoop.main.add(timer, forMode: .common)      // keeps ticking while a menu is open
        clockTimer = timer
    }

    /// Called periodically: keeps live clocks ticking.
    func tick() { if panel.isVisible { refresh() } }

    func commit(hour: Int, minute: Int, in tz: TimeZone) {
        instant = TimeMath.instant(hour: hour, minute: minute, in: tz, sameDayAs: instant)
        isLive = false
        grid.setMonth(instant, animated: true)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.panel.makeFirstResponder(nil)
            self.refresh()
        }
    }

    private func selectDay(_ day: Date) {
        panel.makeFirstResponder(nil)
        if !Calendar.current.isDate(day, equalTo: grid.month, toGranularity: .month) { grid.setMonth(day, animated: true) }
        let moved = TimeMath.instant(instant, movedToDayOf: day, in: .current)
        if Calendar.current.isDateInToday(day) && isLive { refresh(); return }
        instant = moved
        isLive = false
        refresh()
    }

    @objc private func prevMonth() { shiftMonth(-1) }
    @objc private func nextMonth() { shiftMonth(1) }
    private func shiftMonth(_ n: Int) {
        grid.setMonth(Calendar.current.date(byAdding: .month, value: n, to: grid.month) ?? grid.month, animated: true)
        refresh()
    }

    @objc private func goToday() {
        grid.setMonth(Date(), animated: true)
        resetToNow()
    }

    @objc private func resetToNow() {
        panel.makeFirstResponder(nil)
        isLive = true
        refresh()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("TimeWarp: login item change failed: \(error)")
            NSSound.beep()
        }
        refresh()
    }

    // MARK: - Show / hide

    var isShown: Bool { panel.isVisible }

    /// The menu-bar button the dropdown hangs from.
    weak var anchor: NSStatusBarButton?

    private var outsideClickMonitor: Any?
    private var lastHidden = Date.distantPast

    func toggle() {
        if isShown { dismiss(); return }
        // A click on the menu-bar icon may first close the panel via resign-key; don't reopen it.
        if Date().timeIntervalSince(lastHidden) < 0.25 { return }
        show()
    }

    /// Our own menus (month/year, settings, zone picker, right-click) take focus while open;
    /// that must not count as "clicked away".
    private var menusTracking = 0

    @objc private func menuBegan(_ n: Notification) { menusTracking += 1 }

    @objc private func menuEnded(_ n: Notification) {
        menusTracking = max(0, menusTracking - 1)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isShown, self.menusTracking == 0, !self.panel.isKeyWindow else { return }
            self.panel.makeKey()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // Decide on the next turn of the run loop, once any menu has started tracking.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isShown, self.menusTracking == 0, !self.panel.isKeyWindow else { return }
            self.hide()
        }
    }

    func show() {
        if !picker.isHidden { closePicker() }
        isLive = true
        grid.setMonth(Date(), animated: false)
        refresh()
        panel.contentView?.layoutSubtreeIfNeeded()
        if let size = panel.contentView?.fittingSize { panel.setContentSize(size) }
        startClock()
        positionUnderMenuBar()
        anchor?.highlight(true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(nil)
        if outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.hide()
            }
        }
    }

    /// Close the dropdown.
    func dismiss() { hide() }

    func hide() {
        guard isShown else { return }
        lastHidden = Date()
        clockTimer?.invalidate(); clockTimer = nil
        clock.stopAnimating()
        scrollHint.dismiss()
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m); outsideClickMonitor = nil }
        anchor?.highlight(false)
        panel.makeFirstResponder(nil)
        panel.orderOut(nil)
    }

    private func positionUnderMenuBar() {
        let size = panel.frame.size
        let gap: CGFloat = 4
        if let win = anchor?.window, let screen = win.screen ?? NSScreen.main,
           win.frame.minY > screen.visibleFrame.maxY - 2 {   // ignore until the menu bar has placed the icon
            let b = win.frame          // status item frame in screen coordinates
            let v = screen.visibleFrame
            var x = b.midX - size.width / 2
            x = min(max(x, v.minX + gap), v.maxX - size.width - gap)
            panel.setFrameTopLeftPoint(NSPoint(x: x, y: b.minY - gap))
            anchorMidX = b.midX
            layoutBeak()
        } else if let v = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: v.maxX - size.width - 8, y: v.maxY - gap))
            anchorMidX = v.maxX - 22
            layoutBeak()
        }
    }
}
