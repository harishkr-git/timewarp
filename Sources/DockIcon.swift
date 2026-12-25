import AppKit

enum DockIcon {
    static let red = NSColor(calibratedRed: 0.93, green: 0.25, blue: 0.22, alpha: 1)

    /// Dial colours: cyan to violet to pink and back, so they join up all the way round.
    private static let neon: NSGradient = {
        func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        return NSGradient(colors: [rgb(0.10, 0.95, 0.85), rgb(0.25, 0.55, 1.0), rgb(0.62, 0.35, 1.0), rgb(1.0, 0.32, 0.70),
                                   rgb(0.62, 0.35, 1.0), rgb(0.25, 0.55, 1.0), rgb(0.10, 0.95, 0.85)])!
    }()

    /// Live dock image showing the given date.
    static func image(for date: Date, size: CGFloat = 512) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            draw(date: date, in: rect)
            return true
        }
    }

    /// Draws the icon. `date == nil` draws the static (not-running) bundle icon.
    static func draw(date: Date?, in rect: NSRect) {
        guard let date else { drawAppIcon(in: rect); return }
        let s = rect.width
        // Standard macOS icon grid: 824pt body on a 1024pt canvas.
        let body = rect.insetBy(dx: s * 0.098, dy: s * 0.098)
        let radius = body.width * 0.225
        let shape = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
        shadow.shadowBlurRadius = s * 0.025
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
        shadow.set()
        NSColor.white.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        let headerH = body.height * 0.27
        let header = NSRect(x: body.minX, y: body.maxY - headerH, width: body.width, height: headerH)
        red.setFill()
        header.fill()
        NSGraphicsContext.restoreGraphicsState()

        let lower = NSRect(x: body.minX, y: body.minY, width: body.width, height: body.height - headerH)

        let month = DateFormatter()
        month.dateFormat = "MMM"
        drawCentered(month.string(from: date).uppercased(), in: header,
                     font: .systemFont(ofSize: headerH * 0.52, weight: .bold), color: .white)

        let day = String(Calendar.current.component(.day, from: date))
        let dayArea = NSRect(x: lower.minX, y: lower.minY + lower.height * 0.2, width: lower.width, height: lower.height * 0.8)
        drawCentered(day, in: dayArea, font: .systemFont(ofSize: lower.height * 0.6, weight: .medium),
                     color: NSColor(white: 0.13, alpha: 1))

        let weekday = DateFormatter()
        weekday.dateFormat = "EEEE"
        let wdArea = NSRect(x: lower.minX, y: lower.minY + lower.height * 0.05, width: lower.width, height: lower.height * 0.2)
        drawCentered(weekday.string(from: date), in: wdArea,
                     font: .systemFont(ofSize: lower.height * 0.13, weight: .semibold), color: red)
    }

    /// Bundle icon: a terminal prompt inside a neon dial of 24 ticks, one per hour, on a near-black tile.
    private static func drawAppIcon(in rect: NSRect) {
        let s = rect.width
        let small = s < 64                       // ticks and glow turn to mush in tiny sizes
        let body = rect.insetBy(dx: s * 0.098, dy: s * 0.098)
        let w = body.width
        let shape = NSBezierPath(roundedRect: body, xRadius: w * 0.225, yRadius: w * 0.225)
        func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        func glow(_ color: NSColor, _ radius: CGFloat) {
            guard !small else { return }
            let g = NSShadow()
            g.shadowColor = color
            g.shadowBlurRadius = radius
            g.shadowOffset = .zero
            g.set()
        }

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = s * 0.025
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
        shadow.set()
        rgb(0.05, 0.06, 0.10).setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: [rgb(0.13, 0.14, 0.24), rgb(0.03, 0.04, 0.08)])?.draw(in: shape, angle: -90)

        // Hairline rim, brighter at the top, so the dark tile keeps its edge on dark backgrounds.
        NSGraphicsContext.saveGraphicsState()
        let inner = body.insetBy(dx: w * 0.012, dy: w * 0.012)
        let rim = NSBezierPath(roundedRect: body, xRadius: w * 0.225, yRadius: w * 0.225)
        rim.append(NSBezierPath(roundedRect: inner, xRadius: w * 0.213, yRadius: w * 0.213))
        rim.windingRule = .evenOdd
        NSGradient(colors: [NSColor.white.withAlphaComponent(0.38), NSColor.white.withAlphaComponent(0.10)])?.draw(in: rim, angle: -90)
        NSGraphicsContext.restoreGraphicsState()

        let c = NSPoint(x: body.midX, y: body.midY)
        let steps = small ? 120 : 24
        for i in 0..<steps {
            let t = CGFloat(i) / CGFloat(steps)
            let a = (90 - 360 * t) * .pi / 180
            let color = neon.interpolatedColor(atLocation: t)
            let major = !small && i % 6 == 0
            let r0 = w * (small ? 0.31 : major ? 0.295 : 0.325), r1 = w * 0.395
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: c.x + cos(a) * r0, y: c.y + sin(a) * r0))
            tick.line(to: NSPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1))
            tick.lineWidth = w * (small ? 0.03 : 0.034)
            tick.lineCapStyle = small ? .butt : .round
            NSGraphicsContext.saveGraphicsState()
            glow(color.withAlphaComponent(0.8), w * 0.035)
            color.setStroke()
            tick.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }

        // Prompt: ">" and a cursor.
        let line = w * (small ? 0.085 : 0.062)
        let chevron = NSBezierPath()
        chevron.move(to: NSPoint(x: c.x - w * 0.135, y: c.y + w * 0.105))
        chevron.line(to: NSPoint(x: c.x - w * 0.030, y: c.y))
        chevron.line(to: NSPoint(x: c.x - w * 0.135, y: c.y - w * 0.105))
        chevron.lineWidth = line
        chevron.lineCapStyle = .round
        chevron.lineJoinStyle = .round
        NSColor.white.setStroke()
        chevron.stroke()
        let cursor = NSBezierPath()
        cursor.move(to: NSPoint(x: c.x + w * 0.045, y: c.y - w * 0.105))
        cursor.line(to: NSPoint(x: c.x + w * 0.150, y: c.y - w * 0.105))
        cursor.lineWidth = line
        cursor.lineCapStyle = .round
        let cyan = rgb(0.10, 0.95, 0.85)
        glow(cyan.withAlphaComponent(0.8), w * 0.04)
        cyan.setStroke()
        cursor.stroke()
        NSShadow().set()
    }

    /// Centers text on its cap height so digits look optically centered.
    private static func drawCentered(_ text: String, in rect: NSRect, font: NSFont, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (text as NSString).size(withAttributes: attrs)
        let baselineY = rect.midY - font.capHeight / 2
        let origin = NSPoint(x: rect.midX - size.width / 2, y: baselineY + font.descender)
        (text as NSString).draw(at: origin, withAttributes: attrs)
    }

    /// Writes a .iconset folder (for iconutil) with the static bundle icon.
    static func writeIconset(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = base * scale
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                draw(date: nil, in: NSRect(x: 0, y: 0, width: px, height: px))
                NSGraphicsContext.restoreGraphicsState()
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                try? rep.representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
    }

    /// Menu-bar image: the app icon's neon dial on a dark disc, with today's day number inside.
    /// The 24 ticks are the hours of the day, clockwise from midnight at the top: past hours are lit,
    /// the current one is white and the rest are dim.
    /// Full colour rather than a template; the disc keeps it readable on any menu bar.
    static func menuBarImage(for date: Date) -> NSImage {
        let day = String(Calendar.current.component(.day, from: date))
        let hour = Calendar.current.component(.hour, from: date)
        let side: CGFloat = 22
        let img = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let c = NSPoint(x: rect.midX, y: rect.midY)
            NSColor(srgbRed: 0.05, green: 0.06, blue: 0.11, alpha: 1).setFill()
            NSBezierPath(ovalIn: rect).fill()
            for i in 0..<24 {
                let t = CGFloat(i) / 24, a = (90 - 360 * t) * .pi / 180
                let tick = NSBezierPath()
                tick.move(to: NSPoint(x: c.x + cos(a) * 8.3, y: c.y + sin(a) * 8.3))
                tick.line(to: NSPoint(x: c.x + cos(a) * 10.2, y: c.y + sin(a) * 10.2))
                tick.lineWidth = 1.5
                let color = i == hour ? .white : neon.interpolatedColor(atLocation: t).withAlphaComponent(i < hour ? 1 : 0.28)
                color.setStroke()
                tick.stroke()
            }
            drawCentered(day, in: rect.offsetBy(dx: 0, dy: -1), font: .monospacedDigitSystemFont(ofSize: 10.5, weight: .bold), color: .white)
            return true
        }
        img.accessibilityDescription = "TimeWarp, day \(day)"
        return img
    }

    /// Debug helper: renders the live (dated) icon to a PNG.
    static func writePNG(for date: Date, to path: String, px: Int = 512) {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(date: date, in: NSRect(x: 0, y: 0, width: px, height: px))
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
