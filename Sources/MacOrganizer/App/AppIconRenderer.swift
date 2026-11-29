import AppKit
import SwiftUI

/// Draws the app icon and menu-bar icon from the palette so the whole app matches
/// whatever colour the user picked.
enum AppIconRenderer {
    static func icon(accent: Color, soft: Color, dimension: CGFloat = 512) -> NSImage {
        NSImage(size: NSSize(width: dimension, height: dimension), flipped: false) { rect in
            let inset = rect.width * 0.076
            let body = rect.insetBy(dx: inset, dy: inset)
            let radius = body.width * 0.2237
            let plate = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowOffset = NSSize(width: 0, height: -6)
            shadow.shadowBlurRadius = 18
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
            shadow.set()
            NSColor(accent).setFill()
            plate.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSGraphicsContext.saveGraphicsState()
            plate.addClip()
            NSGradient(colors: [NSColor(accent), NSColor(soft)])?.draw(in: body, angle: -45)
            NSGraphicsContext.restoreGraphicsState()

            if let glyph = tintedSymbol(
                named: "tray.2.fill",
                pointSize: body.width * 0.40,
                color: .white
            ) {
                let size = glyph.size
                glyph.draw(in: NSRect(
                    x: body.midX - size.width / 2,
                    y: body.midY - size.height / 2,
                    width: size.width,
                    height: size.height
                ))
            }

            NSColor.white.withAlphaComponent(0.20).setStroke()
            plate.lineWidth = max(1, rect.width * 0.006)
            plate.stroke()
            return true
        }
    }

    static func statusIcon(color: NSColor, pointSize: CGFloat = 15) -> NSImage {
        let image = tintedSymbol(named: "tray.2.fill", pointSize: pointSize, color: color)
            ?? NSImage(size: NSSize(width: 18, height: 18))
        image.isTemplate = false
        return image
    }

    /// Draws an SF Symbol tinted to one colour, on a transparent background.
    static func tintedSymbol(named name: String, pointSize: CGFloat, color: NSColor) -> NSImage? {
        guard let configured = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)) else {
            return nil
        }
        let size = configured.size
        return NSImage(size: size, flipped: false) { rect in
            configured.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
