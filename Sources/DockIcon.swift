import AppKit

enum DockIcon {
    static let red = NSColor(calibratedRed: 0.93, green: 0.25, blue: 0.22, alpha: 1)

    /// Live dock image showing the given date.
    static func image(for date: Date, size: CGFloat = 512) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            draw(date: date, in: rect)
            return true
        }
    }

    /// Draws the icon. `date == nil` draws the static (not-running) bundle icon.
    static func draw(date: Date?, in rect: NSRect) {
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

        guard let date else {
            drawCentered("TIME", in: header, font: .systemFont(ofSize: headerH * 0.5, weight: .bold), color: .white)
            if let clock = NSImage(systemSymbolName: "clock", accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: lower.height * 0.55, weight: .medium)
                    .applying(NSImage.SymbolConfiguration(hierarchicalColor: NSColor(white: 0.2, alpha: 1)))) {
                let sz = clock.size
                clock.draw(in: NSRect(x: lower.midX - sz.width / 2, y: lower.midY - sz.height / 2,
                                      width: sz.width, height: sz.height))
            }
            return
        }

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

    /// Small template image for the menu bar: calendar outline with today's day number.
    static func menuBarImage(for date: Date) -> NSImage {
        let img = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            let body = NSRect(x: 1.5, y: 1, width: 17, height: 15.5)
            let shape = NSBezierPath(roundedRect: body, xRadius: 3.5, yRadius: 3.5)
            NSColor.black.set()
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            NSRect(x: body.minX, y: body.maxY - 4, width: body.width, height: 4).fill()
            NSGraphicsContext.restoreGraphicsState()
            shape.lineWidth = 1.3
            shape.stroke()
            let day = String(Calendar.current.component(.day, from: date))
            let font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .bold)
            drawCentered(day, in: NSRect(x: body.minX, y: body.minY + 0.5, width: body.width, height: body.height - 4),
                         font: font, color: .black)
            return true
        }
        img.isTemplate = true   // adapts to light/dark menu bar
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
