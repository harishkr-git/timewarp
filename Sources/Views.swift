import AppKit

/// Borderless panel that can still take keyboard focus (for typing times).
final class KeyablePanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

/// Mostly solid backing over the popup's blur, so whatever is behind the window can't muddy the colours.
final class BackdropView: NSView {
    private static let color = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.12, green: 0.13, blue: 0.14, alpha: 0.80)
            : NSColor(srgbRed: 0.98, green: 0.98, blue: 0.99, alpha: 0.88)
    }
    /// Draws an upward triangle (the beak) instead of filling the whole view.
    private let isBeak: Bool

    init(frame: NSRect, isBeak: Bool) {
        self.isBeak = isBeak
        super.init(frame: frame)
        autoresizingMask = [.width, .height]
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidChangeEffectiveAppearance() { needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        Self.color.setFill()
        guard isBeak else { bounds.fill(); return }
        let p = NSBezierPath()
        p.move(to: .zero)
        p.line(to: NSPoint(x: bounds.maxX, y: 0))
        p.line(to: NSPoint(x: bounds.midX, y: bounds.maxY))
        p.close()
        p.fill()
    }
}

/// Header clock. The seconds roll like an odometer and shift from cyan to pink over the minute,
/// while a thin line underneath fills up and sweeps back to empty when the minute turns.
final class NeonClockView: NSView {
    private(set) var text = ""
    private var head = "", tail = ""                       // the time before and after the seconds
    private var digits: [Character] = [], oldDigits: [Character] = []
    private var second: CGFloat = 0, oldSecond: CGFloat = 0
    private var progress: CGFloat = 1
    private var animTimer: Timer?
    private let animDuration: TimeInterval = 0.35

    private let font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
    private let secondsFont = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .heavy)
    private lazy var baseline = ceil(font.ascender)
    private lazy var digitW = ceil(("0" as NSString).size(withAttributes: [.font: secondsFont]).width)

    /// Same hues as the app icon; deeper in light mode so the digits stay readable.
    private static let darkNeon = NSGradient(colors: [
        NSColor(srgbRed: 0.10, green: 0.95, blue: 0.85, alpha: 1), NSColor(srgbRed: 0.35, green: 0.65, blue: 1.00, alpha: 1),
        NSColor(srgbRed: 0.72, green: 0.52, blue: 1.00, alpha: 1), NSColor(srgbRed: 1.00, green: 0.42, blue: 0.72, alpha: 1)])!
    private static let lightNeon = NSGradient(colors: [
        NSColor(srgbRed: 0.00, green: 0.50, blue: 0.52, alpha: 1), NSColor(srgbRed: 0.05, green: 0.38, blue: 0.90, alpha: 1),
        NSColor(srgbRed: 0.48, green: 0.22, blue: 0.90, alpha: 1), NSColor(srgbRed: 0.83, green: 0.10, blue: 0.48, alpha: 1)])!

    override init(frame: NSRect) {
        super.init(frame: frame)
        toolTip = "Current time"
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("Current time")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var firstBaselineOffsetFromTop: CGFloat { baseline }
    override var intrinsicContentSize: NSSize {
        NSSize(width: ceil(width(head) + digitW * CGFloat(digits.count) + width(tail)), height: baseline + 9)
    }
    private func width(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }

    func show(_ date: Date, animated: Bool) {
        // Split the locale's own format around the seconds, so 12/24-hour and other styles all work.
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("jmmss")
        let pattern = f.dateFormat ?? "HH:mm:ss"
        func string(_ p: Substring) -> String {
            guard !p.isEmpty else { return "" }
            f.dateFormat = String(p)
            return f.string(from: date)
        }
        let r = pattern.range(of: "ss") ?? pattern.range(of: "s") ?? pattern.endIndex..<pattern.endIndex
        oldDigits = digits
        oldSecond = second
        head = string(pattern[..<r.lowerBound])
        digits = Array(string(pattern[r]))
        tail = string(pattern[r.upperBound...])
        text = head + String(digits) + tail
        second = CGFloat(Calendar.current.component(.second, from: date))
        setAccessibilityValue(text)
        invalidateIntrinsicContentSize()

        stopAnimating()
        guard animated, oldDigits.count == digits.count,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        progress = 0
        let start = Date()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            self.progress = min(1, CGFloat(Date().timeIntervalSince(start) / self.animDuration))
            if self.progress >= 1 { timer.invalidate() }
            self.needsDisplay = true
        }
        RunLoop.main.add(t, forMode: .common)
        animTimer = t
    }

    func stopAnimating() {
        animTimer?.invalidate()
        animTimer = nil
        progress = 1
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let neon = dark ? Self.darkNeon : Self.lightNeon
        let e = 1 - pow(1 - progress, 3)                        // ease-out cubic
        let color = neon.interpolatedColor(atLocation: second / 59)
        let plain: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        let top = baseline - font.ascender

        var x: CGFloat = 0
        (head as NSString).draw(at: NSPoint(x: x, y: top), withAttributes: plain)
        x += width(head)

        NSGraphicsContext.saveGraphicsState()
        NSRect(x: 0, y: 0, width: bounds.width, height: baseline + 3).clip()
        let roll: CGFloat = 13
        for (i, d) in digits.enumerated() {
            func draw(_ ch: Character, dy: CGFloat, alpha: CGFloat) {
                guard alpha > 0.01 else { return }
                let attrs: [NSAttributedString.Key: Any] = [.font: secondsFont, .foregroundColor: color.withAlphaComponent(alpha)]
                let w = (String(ch) as NSString).size(withAttributes: attrs).width
                (String(ch) as NSString).draw(at: NSPoint(x: x + (digitW - w) / 2, y: top + dy), withAttributes: attrs)
            }
            if progress < 1, i < oldDigits.count, oldDigits[i] != d {
                draw(oldDigits[i], dy: -roll * e, alpha: 1 - e)
                draw(d, dy: roll * (1 - e), alpha: e)
            } else {
                draw(d, dy: 0, alpha: 1)
            }
            x += digitW
        }
        NSGraphicsContext.restoreGraphicsState()
        (tail as NSString).draw(at: NSPoint(x: x, y: top), withAttributes: plain)

        // Minute line: the gradient spans the full width and is revealed as the seconds pass.
        let track = NSRect(x: 0, y: baseline + 6, width: bounds.width, height: 2.5)
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: 1.25, yRadius: 1.25).fill()
        let filled = track.width * (oldSecond + (second - oldSecond) * (progress < 1 ? e : 1)) / 59
        if filled > 0.5 {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: NSRect(x: 0, y: track.minY, width: max(filled, 2.5), height: track.height),
                         xRadius: 1.25, yRadius: 1.25).addClip()
            neon.draw(in: track, angle: 0)
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

/// Month grid: a left gutter of week numbers, weekday header + 6 rows of days. Today = red circle, selected = accent tint.
/// Scrolling changes month (down = future, up = past) with a short slide-and-fade.
final class DaysGridView: NSView {
    private(set) var month = Date()
    var selected: Date? { didSet { needsDisplay = true } }
    var firstWeekday = Calendar.current.firstWeekday { didSet { needsDisplay = true } }
    var onSelect: ((Date) -> Void)?
    var onScrollMonths: ((Int) -> Void)?
    var menuProvider: (() -> NSMenu)?

    private let headerH: CGFloat = 22
    private let rowH: CGFloat = 30
    private let gutterW: CGFloat = 32          // left column showing the week number
    /// Blue-green for the week numbers: bright on dark backgrounds, deeper on light ones.
    static let weekColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.25, green: 0.90, blue: 0.82, alpha: 1)
            : NSColor(srgbRed: 0.00, green: 0.50, blue: 0.52, alpha: 1)
    }

    // Transition state
    private var oldMonth: Date?
    private var direction: CGFloat = 1
    private var progress: CGFloat = 1
    private var animStart = Date()
    private var animTimer: Timer?
    private let animDuration: TimeInterval = 0.22

    // Scroll state
    private var scrollAccum: CGFloat = 0
    private var lastStep = Date.distantPast

    private var cal: Calendar {
        var c = Calendar.current
        c.firstWeekday = firstWeekday
        return c
    }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 292, height: headerH + rowH * 6) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func setMonth(_ newMonth: Date, animated: Bool) {
        let c = cal
        let same = c.isDate(newMonth, equalTo: month, toGranularity: .month)
        guard !same else { month = newMonth; needsDisplay = true; return }
        let forward = newMonth > month
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            oldMonth = month
            direction = forward ? 1 : -1
            progress = 0
            animStart = Date()
            animTimer?.invalidate()
            let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                let p = min(1, Date().timeIntervalSince(self.animStart) / self.animDuration)
                self.progress = CGFloat(p)
                if p >= 1 { timer.invalidate(); self.oldMonth = nil }
                self.needsDisplay = true
            }
            RunLoop.main.add(t, forMode: .common)
            animTimer = t
        }
        month = newMonth
        needsDisplay = true
    }

    private func gridStart(for m: Date, _ c: Calendar) -> Date {
        let first = c.date(from: c.dateComponents([.year, .month], from: m))!
        let offset = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        return c.date(byAdding: .day, value: -offset, to: first)!
    }

    override func draw(_ dirtyRect: NSRect) {
        let c = cal
        let cw = (bounds.width - gutterW) / 7
        let symbols = c.veryShortStandaloneWeekdaySymbols
        let headAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .heavy),
            .foregroundColor: NSColor.labelColor,
        ]
        // Soft side lines and tint that set the week numbers apart from the dates; open at the top and bottom.
        let column = NSRect(x: 0.5, y: 0, width: gutterW - 3, height: bounds.height)
        let tint = Self.weekColor.withAlphaComponent(0.08), clear = Self.weekColor.withAlphaComponent(0)
        NSGradient(colorsAndLocations: (clear, 0), (tint, 0.2), (tint, 0.8), (clear, 1))?.draw(in: column, angle: 90)
        let sides = NSBezierPath()
        for x in [column.minX, column.maxX] {
            sides.move(to: NSPoint(x: x, y: column.minY))
            sides.line(to: NSPoint(x: x, y: column.maxY))
        }
        Self.weekColor.withAlphaComponent(0.35).setStroke()
        sides.stroke()
        drawCentered("WK", in: NSRect(x: 0, y: 0, width: gutterW - 2, height: headerH), attrs: [
            .font: NSFont.systemFont(ofSize: 12, weight: .heavy),
            .foregroundColor: Self.weekColor,
        ])
        for i in 0..<7 {
            let sym = symbols[(c.firstWeekday - 1 + i) % 7]
            drawCentered(sym, in: NSRect(x: gutterW + CGFloat(i) * cw, y: 0, width: cw, height: headerH), attrs: headAttrs)
        }

        let days = NSRect(x: 0, y: headerH, width: bounds.width, height: bounds.height - headerH)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: days).addClip()
        if let old = oldMonth, progress < 1 {
            let e = 1 - pow(1 - progress, 3)                  // ease-out cubic
            let travel = rowH * 2.2 * direction               // subtle: slide ~2 rows, not a full page
            drawDays(old, c, dy: -travel * e, alpha: 1 - e)
            drawDays(month, c, dy: travel * (1 - e), alpha: e)
        } else {
            drawDays(month, c, dy: 0, alpha: 1)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawDays(_ m: Date, _ c: Calendar, dy: CGFloat, alpha: CGFloat) {
        guard alpha > 0.01 else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(alpha)
        let cw = (bounds.width - gutterW) / 7
        let start = gridStart(for: m, c)
        let thisMonth = c.component(.month, from: m)
        // Week number for each of the 6 rows, down the left gutter.
        let wkAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: Self.weekColor,
        ]
        for row in 0..<6 {
            let rowStart = c.date(byAdding: .day, value: row * 7, to: start)!
            let y = headerH + CGFloat(row) * rowH + dy
            var attrs = wkAttrs
            if (0..<7).contains(where: { c.isDateInToday(c.date(byAdding: .day, value: $0, to: rowStart)!) }) {
                // Current week: a soft band across the row and a bolder number.
                Self.weekColor.withAlphaComponent(0.07).setFill()
                NSBezierPath(roundedRect: NSRect(x: 0, y: y, width: bounds.width, height: rowH), xRadius: 8, yRadius: 8).fill()
                attrs[.font] = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .heavy)
            }
            let wk = TimeMath.isoWeek(ofRowStarting: rowStart)
            drawCentered(String(wk), in: NSRect(x: 0, y: y, width: gutterW - 2, height: rowH), attrs: attrs)
        }
        for i in 0..<42 {
            let d = c.date(byAdding: .day, value: i, to: start)!
            let r = NSRect(x: gutterW + CGFloat(i % 7) * cw, y: headerH + CGFloat(i / 7) * rowH + dy, width: cw, height: rowH)
            let circle = NSRect(x: r.midX - 13, y: r.midY - 13, width: 26, height: 26)
            let isToday = c.isDateInToday(d)
            let isSel = selected.map { c.isDate($0, inSameDayAs: d) } ?? false
            let inMonth = c.component(.month, from: d) == thisMonth

            var color: NSColor = inMonth ? .labelColor : .labelColor.withAlphaComponent(0.4)
            if i == hoverIndex && m == month && !isToday && !isSel {
                NSColor.labelColor.withAlphaComponent(0.1).setFill()
                NSBezierPath(ovalIn: circle).fill()
            }
            if isToday {
                DockIcon.red.setFill()
                NSBezierPath(ovalIn: circle).fill()
                color = .white
            }
            if isSel && !isToday {
                NSColor.controlAccentColor.withAlphaComponent(0.25).setFill()
                NSBezierPath(ovalIn: circle).fill()
            } else if isSel && isToday {
                NSColor.controlAccentColor.setStroke()
                let ring = NSBezierPath(ovalIn: circle.insetBy(dx: -2, dy: -2))
                ring.lineWidth = 1.5
                ring.stroke()
            }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: isToday ? .bold : .regular),
                .foregroundColor: color,
            ]
            drawCentered(String(c.component(.day, from: d)), in: r, attrs: attrs)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawCentered(_ s: String, in r: NSRect, attrs: [NSAttributedString.Key: Any]) {
        let size = (s as NSString).size(withAttributes: attrs)
        (s as NSString).draw(at: NSPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2), withAttributes: attrs)
    }

    /// Index (0..<42) of the clickable day at a point, or nil. Only the circle around each number counts.
    /// Days of the previous and next month are clickable too; choosing one moves to its month.
    private func dayIndex(at p: NSPoint) -> Int? {
        let cw = (bounds.width - gutterW) / 7
        guard p.y >= headerH, p.y < headerH + rowH * 6, p.x >= gutterW, p.x < bounds.width else { return nil }
        let col = Int((p.x - gutterW) / cw), row = Int((p.y - headerH) / rowH)
        let center = NSPoint(x: gutterW + (CGFloat(col) + 0.5) * cw, y: headerH + (CGFloat(row) + 0.5) * rowH)
        guard hypot(p.x - center.x, p.y - center.y) <= 15 else { return nil }
        return row * 7 + col
    }

    private var hoverIndex: Int? { didSet { if hoverIndex != oldValue { needsDisplay = true } } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseMoved(with event: NSEvent) { hoverIndex = dayIndex(at: convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { hoverIndex = nil }

    override func mouseDown(with event: NSEvent) {
        guard let i = dayIndex(at: convert(event.locationInWindow, from: nil)) else { return }
        let c = cal
        if let d = c.date(byAdding: .day, value: i, to: gridStart(for: month, c)) { onSelect?(d) }
    }

    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() }

    /// Down = future, up = past (follows the system's scroll direction setting).
    /// Mouse wheel: one notch = one month. Trackpad: a deliberate ~40pt swipe per month; inertia is ignored.
    override func scrollWheel(with e: NSEvent) {
        if !e.momentumPhase.isEmpty { return }
        if e.phase == .began || e.phase == .mayBegin { scrollAccum = 0 }
        let dy = e.scrollingDeltaY
        let now = Date()
        if !e.hasPreciseScrollingDeltas {
            guard abs(dy) > 0.1, now.timeIntervalSince(lastStep) > 0.12 else { return }
            lastStep = now
            onScrollMonths?(dy < 0 ? 1 : -1)
            return
        }
        scrollAccum += dy
        if abs(scrollAccum) >= 40, now.timeIntervalSince(lastStep) > 0.2 {
            onScrollMonths?(scrollAccum < 0 ? 1 : -1)
            scrollAccum = 0
            lastStep = now
        }
        if e.phase == .ended || e.phase == .cancelled { scrollAccum = 0 }
    }
}

/// Small borderless button with a soft rounded background that brightens on hover and press.
final class HoverButton: NSButton {
    private var hovering = false { didSet { updateTint(); needsDisplay = true } }
    /// The shared hint to show beside the pointer while it's over this button.
    weak var hint: HintPill?
    var onScroll: ((NSEvent) -> Void)?

    convenience init(symbol: String, label: String, target: AnyObject?, action: Selector) {
        self.init(frame: .zero)
        title = ""
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        imagePosition = .imageOnly
        toolTip = label
        setAccessibilityLabel(label)
        self.target = target
        self.action = action
        setup(width: 28)
    }

    convenience init(title: String, target: AnyObject?, action: Selector) {
        self.init(frame: .zero)
        self.title = title
        font = .systemFont(ofSize: 11.5, weight: .medium)
        self.target = target
        self.action = action
        setup(width: nil)
    }

    private func setup(width: CGFloat?) {
        isBordered = false
        bezelStyle = .regularSquare
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 24).isActive = true
        if let width { widthAnchor.constraint(equalToConstant: width).isActive = true }
        else { widthAnchor.constraint(greaterThanOrEqualToConstant: intrinsicContentSize.width + 18).isActive = true }
        setContentHuggingPriority(.required, for: .horizontal)
        updateTint()
    }

    private func updateTint() {
        contentTintColor = hovering ? .labelColor : .secondaryLabelColor
        if !title.isEmpty {
            attributedTitle = NSAttributedString(string: title, attributes: [
                .font: font ?? .systemFont(ofSize: 11.5), .foregroundColor: hovering ? NSColor.labelColor : .secondaryLabelColor,
            ])
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true; hint?.show(at: event.locationInWindow) }
    override func mouseMoved(with event: NSEvent) { hint?.move(to: event.locationInWindow) }
    override func mouseExited(with event: NSEvent) { hovering = false; hint?.hide() }
    override func mouseDown(with event: NSEvent) { hint?.dismiss(); super.mouseDown(with: event) }
    override func scrollWheel(with event: NSEvent) {
        hint?.dismiss()
        if let onScroll { onScroll(event) } else { super.scrollWheel(with: event) }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let alpha: CGFloat = isHighlighted ? 0.24 : hovering ? 0.15 : 0.07
        NSColor.labelColor.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        super.draw(dirtyRect)
    }
}

/// Calendar title piece ("December ⌄", "2026 ⌄"): reads as text, shows a soft background on hover, opens a menu.
final class MenuTitleButton: NSButton {
    private var hovering = false { didSet { needsDisplay = true } }
    var onScroll: ((NSEvent) -> Void)?

    convenience init(accessibilityName: String, target: AnyObject?, action: Selector) {
        self.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        self.target = target
        self.action = action
        image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 8, weight: .bold))
        imagePosition = .imageTrailing
        contentTintColor = .tertiaryLabelColor
        toolTip = "Choose \(accessibilityName.lowercased())"
        setAccessibilityHelp("Choose \(accessibilityName.lowercased())")
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 24).isActive = true
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    func setText(_ text: String) {
        guard title != text else { return }
        title = text
        attributedTitle = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.labelColor,
        ])
        invalidateIntrinsicContentSize()
    }

    override var intrinsicContentSize: NSSize {
        let s = super.intrinsicContentSize
        return NSSize(width: s.width + 12, height: 24)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true; contentTintColor = .secondaryLabelColor }
    override func mouseExited(with event: NSEvent) { hovering = false; contentTintColor = .tertiaryLabelColor }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func scrollWheel(with event: NSEvent) {
        if let onScroll { onScroll(event) } else { super.scrollWheel(with: event) }
    }

    override func draw(_ dirtyRect: NSRect) {
        if hovering || isHighlighted {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.2 : 0.1).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        super.draw(dirtyRect)
    }
}

/// Small rounded hint that appears just below the pointer and follows it, staying inside its superview.
final class HintPill: NSView {
    private let label = NSTextField(labelWithString: "")
    private let margin: CGFloat = 8

    init(text: String, symbol: String) {
        super.init(frame: .zero)
        let s = NSMutableAttributedString()
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold)) {
            let a = NSTextAttachment()
            a.image = img
            s.append(NSAttributedString(attachment: a))
            s.append(NSAttributedString(string: " "))
        }
        s.append(NSAttributedString(string: text))
        s.addAttributes([.font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
                         .foregroundColor: NSColor.labelColor], range: NSRange(location: 0, length: s.length))
        label.attributedStringValue = s
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
        ])
        setFrameSize(fittingSize)
        alphaValue = 0
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        // Solid, because it floats over the calendar.
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let box = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: box, xRadius: box.height / 2, yRadius: box.height / 2)
        NSColor(white: dark ? 0.27 : 1, alpha: 1).setFill()
        path.fill()
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        path.stroke()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // never blocks clicks

    private var pending: DispatchWorkItem?
    private(set) var isShown = false

    /// Shows the hint at once.
    func show(at windowPoint: NSPoint) {
        pending?.cancel()
        move(to: windowPoint)
        set(visible: true, duration: 0)
    }

    /// Fades out after a short grace period, so crossing the gap between two buttons doesn't flicker.
    func hide() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.set(visible: false, duration: 0.2) }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: w)
    }

    /// Gone at once: the user clicked, scrolled or closed the popup.
    func dismiss() {
        pending?.cancel()
        set(visible: false, duration: 0)
    }

    func move(to windowPoint: NSPoint) {
        guard let host = superview else { return }
        let p = host.convert(windowPoint, from: nil)
        let gap: CGFloat = 20                                   // clears the arrow pointer
        let x = min(max(p.x - frame.width / 2, margin), host.bounds.width - frame.width - margin)
        setFrameOrigin(NSPoint(x: round(x), y: round(host.isFlipped ? p.y + gap : p.y - gap - frame.height)))
    }

    private func set(visible: Bool, duration: TimeInterval) {
        isShown = visible
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            animator().alphaValue = visible ? 1 : 0
        }
    }
}

/// Grip on the left of a row; pressing it starts a drag to reorder.
final class DragHandleView: NSImageView {
    var onDrag: ((NSEvent) -> Void)?
    override func mouseDown(with event: NSEvent) { onDrag?(event) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

/// Selects everything on the first click, so typing replaces the value. Clicking again places the cursor as usual.
final class SelectAllTextField: NSTextField {
    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)      // returns on mouse-up; later clicks go straight to the field editor
        currentEditor()?.selectAll(nil)
    }
}

/// One country row: flag/name (click to change), zone picker or city, editable time + date.
final class ZoneRowView: NSView, NSTextFieldDelegate {
    let place: Place
    let country: Country?
    let isLocal: Bool
    var onCommit: ((Int, Int, TimeZone) -> Void)?
    var onZoneChanged: ((Place) -> Void)?
    var onChangeCountry: (() -> Void)?
    var onRemove: (() -> Void)?
    var onMove: ((Int) -> Void)?
    var onDragStart: ((NSEvent) -> Void)?
    var canRemove = true
    var canDrag = true { didSet { handle.isHidden = !canDrag } }
    let handle = DragHandleView()
    var canMoveUp = true
    var canMoveDown = true

    let timeField = SelectAllTextField()
    let nameButton = NSButton(title: "", target: nil, action: nil)
    let removeButton = NSButton()
    private(set) var popup: NSPopUpButton?
    private let cityLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let dateLabel = NSTextField(labelWithString: "")
    private let phaseIcon = NSImageView()
    private var phase: DayPhase? { didSet { if phase != oldValue { showPhase() } } }
    private var lastShown = ""

    /// Your own time: white in dark mode, deep blue in light. (To go back to plain blue, use `.controlAccentColor`.)
    private static let ownTimeColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .white : NSColor(srgbRed: 0.00, green: 0.33, blue: 0.80, alpha: 1)
    }

    var timeZone: TimeZone { TimeZone(identifier: place.zone) ?? .current }

    init(place: Place) {
        self.place = place
        self.country = World.byCode[place.country]
        self.isLocal = World.isLocal(place)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let name = country?.name ?? place.country
        let flag = country?.flag ?? ""
        nameButton.isBordered = false
        nameButton.target = self
        nameButton.action = #selector(changeCountry)
        nameButton.attributedTitle = NSAttributedString(string: "\(flag)  \(name)", attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.labelColor,
        ])
        nameButton.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Change country")?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
        nameButton.imagePosition = .imageTrailing
        nameButton.contentTintColor = .tertiaryLabelColor
        nameButton.toolTip = "Change country"
        nameButton.setAccessibilityLabel(name)
        (nameButton.cell as? NSButtonCell)?.lineBreakMode = .byTruncatingTail
        nameButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        removeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Remove")
        removeButton.isBordered = false
        removeButton.contentTintColor = .tertiaryLabelColor
        removeButton.target = self
        removeButton.action = #selector(remove)
        removeButton.toolTip = "Remove"
        removeButton.isHidden = true      // shown on hover; hidden views take no space in the stack
        removeButton.setContentHuggingPriority(.required, for: .horizontal)

        var nameViews: [NSView] = [nameButton]
        if isLocal {
            let badge = NSTextField(labelWithString: " YOUR TIME ")
            badge.font = .systemFont(ofSize: 8.5, weight: .bold)
            badge.textColor = .white
            badge.drawsBackground = true
            badge.backgroundColor = NSColor.controlAccentColor
            badge.wantsLayer = true
            badge.layer?.cornerRadius = 3
            badge.layer?.masksToBounds = true
            badge.toolTip = "This is your Mac's time zone"
            badge.setContentCompressionResistancePriority(.required, for: .horizontal)
            nameViews.append(badge)
            toolTip = "Your Mac's time zone"
        }
        nameViews.append(removeButton)
        let nameRow = NSStackView(views: nameViews)
        nameRow.spacing = 2

        cityLabel.font = .systemFont(ofSize: 11)
        cityLabel.textColor = .secondaryLabelColor
        detailLabel.font = .systemFont(ofSize: 11)
        detailLabel.textColor = .secondaryLabelColor
        dateLabel.font = .systemFont(ofSize: 11)
        dateLabel.textColor = .secondaryLabelColor
        dateLabel.alignment = .right

        var leftViews: [NSView] = [nameRow]
        if let c = country, c.options.count > 1 {
            let p = NSPopUpButton(frame: .zero, pullsDown: false)
            p.controlSize = .small
            p.font = .systemFont(ofSize: 11)
            for o in c.options {
                p.addItem(withTitle: o.label)
                p.lastItem?.representedObject = o.id
                p.lastItem?.toolTip = o.members.map(World.cityName).joined(separator: ", ")
            }
            if let o = c.option(containing: place.zone), let i = c.options.firstIndex(where: { $0.id == o.id }) {
                p.selectItem(at: i)
            }
            p.target = self
            p.action = #selector(zonePicked(_:))
            p.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            popup = p
            leftViews.append(p)
        } else {
            cityLabel.stringValue = country?.option(containing: place.zone)?.label ?? World.cityName(place.zone)
            leftViews.append(cityLabel)
        }
        leftViews.append(detailLabel)

        timeField.font = .monospacedDigitSystemFont(ofSize: 19, weight: isLocal ? .bold : .medium)
        timeField.alignment = .right
        timeField.isBezeled = true
        timeField.bezelStyle = .roundedBezel
        timeField.focusRingType = .exterior
        timeField.delegate = self
        timeField.placeholderString = "time"
        timeField.toolTip = "Type a time (e.g. 3:30 pm, 15:30, 9a) and press Return"
        timeField.setAccessibilityLabel("\(name) time")
        timeField.translatesAutoresizingMaskIntoConstraints = false
        timeField.widthAnchor.constraint(equalToConstant: 110).isActive = true

        let left = NSStackView(views: leftViews)
        left.orientation = .vertical
        left.alignment = .leading
        left.spacing = 2
        left.setContentHuggingPriority(.defaultLow, for: .horizontal)
        left.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        phaseIcon.setContentHuggingPriority(.required, for: .horizontal)
        let dateRow = NSStackView(views: [phaseIcon, dateLabel])
        dateRow.spacing = 4
        dateRow.setHuggingPriority(.required, for: .horizontal)   // keeps the date flush right
        dateLabel.setContentHuggingPriority(.required, for: .horizontal)
        let right = NSStackView(views: [timeField, dateRow])
        right.orientation = .vertical
        right.alignment = .trailing
        right.spacing = 2
        right.setContentCompressionResistancePriority(.required, for: .horizontal)

        handle.image = NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: "Drag to reorder")?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        handle.contentTintColor = .tertiaryLabelColor
        handle.toolTip = "Drag to reorder"
        handle.alphaValue = 0.45
        handle.onDrag = { [weak self] e in self?.onDragStart?(e) }
        handle.translatesAutoresizingMaskIntoConstraints = false
        handle.widthAnchor.constraint(equalToConstant: 14).isActive = true
        handle.heightAnchor.constraint(equalToConstant: 30).isActive = true
        handle.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView(views: [handle, left, right])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])
        if isLocal { timeField.textColor = Self.ownTimeColor }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Icon and colour for the time of day in this zone.
    private var phaseStyle: (symbol: String, color: NSColor)? {
        switch phase {
        case .morning: return ("sunrise.fill", .systemOrange)
        case .day: return ("sun.max.fill", .systemYellow)
        case .evening: return ("sunset.fill", .systemOrange)
        case .night: return ("moon.stars.fill", .systemIndigo)
        case nil: return nil
        }
    }

    private func showPhase() {
        guard let phase, let style = phaseStyle else { return }
        phaseIcon.image = NSImage(systemSymbolName: style.symbol, accessibilityDescription: phase.rawValue)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        phaseIcon.contentTintColor = style.color
        phaseIcon.toolTip = phase.rawValue
        needsDisplay = true
    }

    /// Card behind the row: outlined blue for your own time zone, otherwise a soft time-of-day tint.
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        guard isLocal else {
            (phase == .night ? NSColor.systemIndigo.withAlphaComponent(0.20) : NSColor.systemOrange.withAlphaComponent(0.10)).setFill()
            if phase != nil { path.fill() }
            return
        }
        NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
        path.fill()
        NSColor.controlAccentColor.withAlphaComponent(0.45).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    // Hover shows the remove button.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) {
        if canRemove { removeButton.isHidden = false }
        handle.animator().alphaValue = 1
    }
    override func mouseExited(with event: NSEvent) {
        removeButton.isHidden = true
        handle.animator().alphaValue = 0.45
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let m = NSMenu()
        m.autoenablesItems = false
        func add(_ title: String, _ sel: Selector, _ enabled: Bool = true) {
            let i = m.addItem(withTitle: title, action: sel, keyEquivalent: "")
            i.target = self
            i.isEnabled = enabled
        }
        add("Change Country…", #selector(changeCountry))
        m.addItem(.separator())
        add("Move Up", #selector(moveRowUp), canMoveUp)
        add("Move Down", #selector(moveRowDown), canMoveDown)
        m.addItem(.separator())
        add("Remove", #selector(remove), canRemove)
        return m
    }

    func update(instant: Date) {
        let tz = timeZone
        if timeField.currentEditor() == nil {
            lastShown = TimeMath.timeString(instant, in: tz)
            timeField.stringValue = lastShown
            timeField.textColor = isLocal ? Self.ownTimeColor : .labelColor
        }
        phase = TimeMath.dayPhase(instant, in: tz)
        detailLabel.stringValue = TimeMath.zoneSummary(tz, at: instant)

        var dateText = TimeMath.dateString(instant, in: tz)
        let delta = TimeMath.dayDelta(instant, in: tz, relativeTo: .current)
        if delta != 0 {
            dateText += delta > 0 ? "  (+\(delta)d)" : "  (\u{2212}\(-delta)d)"
            dateLabel.textColor = .systemOrange
        } else {
            dateLabel.textColor = .secondaryLabelColor
        }
        dateLabel.stringValue = dateText
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        let text = timeField.stringValue
        guard text != lastShown else { return }
        if let (h, m) = TimeMath.parse(text) {
            onCommit?(h, m, timeZone)
        } else {
            NSSound.beep()
            timeField.textColor = .systemRed
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard let self else { return }
                self.timeField.stringValue = self.lastShown
                self.timeField.textColor = self.isLocal ? Self.ownTimeColor : .labelColor
            }
        }
    }

    @objc private func zonePicked(_ sender: NSPopUpButton) {
        guard let id = sender.selectedItem?.representedObject as? String else { return }
        onZoneChanged?(Place(country: place.country, zone: id))
    }
    @objc private func changeCountry() { onChangeCountry?() }
    @objc private func remove() { if canRemove { onRemove?() } }
    @objc private func moveRowUp() { onMove?(-1) }
    @objc private func moveRowDown() { onMove?(1) }
}

/// Inline searchable list of every country (and city) for adding or changing a row.
final class CountryPickerView: NSView, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    let searchField = NSSearchField()
    let titleLabel = NSTextField(labelWithString: "")
    var onPick: ((Place) -> Void)?
    var onCancel: (() -> Void)?

    private let table = NSTableView()
    private let scroll = NSScrollView()
    private var results: [SearchResult] = []

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancel.controlSize = .small
        cancel.bezelStyle = .rounded
        let top = NSStackView(views: [titleLabel, cancel])
        top.distribution = .fill

        searchField.placeholderString = "Search country or city"
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = true

        let col = NSTableColumn(identifier: .init("c"))
        table.addTableColumn(col)
        table.headerView = nil
        table.rowHeight = 24
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.heightAnchor.constraint(equalToConstant: 240).isActive = true

        let v = NSStackView(views: [top, searchField, scroll])
        v.orientation = .vertical
        v.alignment = .leading
        v.spacing = 8
        v.translatesAutoresizingMaskIntoConstraints = false
        addSubview(v)
        for sub in [top, searchField, scroll] as [NSView] {
            sub.translatesAutoresizingMaskIntoConstraints = false
            sub.widthAnchor.constraint(equalTo: v.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: leadingAnchor), v.trailingAnchor.constraint(equalTo: trailingAnchor),
            v.topAnchor.constraint(equalTo: topAnchor), v.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func reset(title: String) {
        titleLabel.stringValue = title
        searchField.stringValue = ""
        reload()
    }

    private func reload() {
        results = World.search(searchField.stringValue)
        table.reloadData()
        if !results.isEmpty {
            table.selectRowIndexes([0], byExtendingSelection: false)
            table.scrollRowToVisible(0)
        }
    }

    func controlTextDidChange(_ obj: Notification) { reload() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.moveDown(_:)): step(1); return true
        case #selector(NSResponder.moveUp(_:)): step(-1); return true
        case #selector(NSResponder.insertNewline(_:)): pick(table.selectedRow); return true
        case #selector(NSResponder.cancelOperation(_:)): cancel(); return true
        default: return false
        }
    }

    private func step(_ d: Int) {
        guard !results.isEmpty else { return }
        let r = min(max(table.selectedRow + d, 0), results.count - 1)
        table.selectRowIndexes([r], byExtendingSelection: false)
        table.scrollRowToVisible(r)
    }

    @objc private func clicked() { pick(table.clickedRow) }
    @objc private func cancel() { onCancel?() }

    private func pick(_ row: Int) {
        guard row >= 0, row < results.count else { NSSound.beep(); return }
        let r = results[row]
        onPick?(Place(country: r.country.code, zone: r.zone))
    }

    func numberOfRows(in tableView: NSTableView) -> Int { results.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("cell")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView ?? {
            let c = NSTableCellView()
            c.identifier = id
            let t = NSTextField(labelWithString: "")
            t.lineBreakMode = .byTruncatingTail
            t.translatesAutoresizingMaskIntoConstraints = false
            c.addSubview(t)
            c.textField = t
            NSLayoutConstraint.activate([
                t.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 4),
                t.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -4),
                t.centerYAnchor.constraint(equalTo: c.centerYAnchor),
            ])
            return c
        }()
        let r = results[row]
        let s = NSMutableAttributedString(string: "\(r.country.flag)  \(r.country.name)",
                                          attributes: [.font: NSFont.systemFont(ofSize: 13)])
        s.append(NSAttributedString(string: "   \(r.subtitle)", attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
        ]))
        cell.textField?.attributedStringValue = s
        cell.setAccessibilityLabel("\(r.country.name) \(r.subtitle)")
        return cell
    }
}
