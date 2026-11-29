import AppKit

/// Renders the menu bar icon: a small calendar sheet with today's day number.
///
/// The image is a template image, so macOS tints it for light, dark and
/// tinted menu bars automatically. It is drawn with a drawing handler, so it
/// stays sharp at any backing scale. It is regenerated only when the day changes.
enum StatusIcon {
    static func image(day: Int) -> NSImage {
        let label = String(day)
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let sheet = NSRect(x: 1.5, y: 1.5, width: 15, height: 14.5)
            let outline = NSBezierPath(roundedRect: sheet, xRadius: 3, yRadius: 3)
            NSColor.black.set()

            // Filled header band (the "binding" of the calendar sheet).
            NSGraphicsContext.saveGraphicsState()
            outline.addClip()
            NSRect(x: sheet.minX, y: sheet.maxY - 3.5, width: sheet.width, height: 3.5).fill()
            NSGraphicsContext.restoreGraphicsState()

            outline.lineWidth = 1.2
            outline.stroke()

            // Day number, centered (by cap height) in the area below the band.
            let font = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .bold)
            let text = NSAttributedString(string: label, attributes: [.font: font, .foregroundColor: NSColor.black])
            let width = text.size().width
            let bodyMidY = (sheet.minY + sheet.maxY - 3.5) / 2
            let baseline = bodyMidY - font.capHeight / 2
            text.draw(at: NSPoint(x: sheet.midX - width / 2, y: baseline + font.descender))
            return true
        }
        image.isTemplate = true
        return image
    }
}
