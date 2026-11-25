// The demo copy never looks like your real app (asked for on November 25, 2026). Wherever the
// app shows itself, the demo copy adds a mark: a "DEMO" band on the Dock icon and on the Dock
// tile of a match or a break, a "D" box before the menu bar crest, and a chip in the sidebar.
// "Demo" here means any copy that is not on your real data (the dev folder or a sandbox).

import AppKit

@MainActor
enum DemoLook {
    /// The dev folder (the demo) or a sandbox: never your real data.
    static var isOn: Bool { AppModel.shared.mode != .real }

    /// A teal the real app never uses, with the logo's pale gold as its edge.
    static let band = NSColor(srgbRed: 0.09, green: 0.56, blue: 0.53, alpha: 1)
    static let edge = NSColor(srgbRed: 0.96, green: 0.87, blue: 0.66, alpha: 1)

    /// Puts the Dock icon in step with the data the app shows (called when data opens).
    static func apply() {
        NSApp.applicationIconImage = nil   // the bundle's own icon
        if isOn, let base = NSApp.applicationIconImage { NSApp.applicationIconImage = marked(base) }
    }

    /// An icon in the Mac's 1024 grid (the icon's own square is the middle 824) with the band
    /// across its lower part. It draws at any size, so it stays sharp when the Dock magnifies.
    static func marked(_ base: NSImage, word: String = "DEMO") -> NSImage {
        NSImage(size: NSSize(width: 512, height: 512), flipped: false) { rect in
            base.draw(in: rect)
            let k = rect.width / 1024
            let r = 92 * k
            let box = NSRect(x: 190 * k, y: 136 * k, width: 644 * k, height: 184 * k)
            NSColor.black.withAlphaComponent(0.35).setFill()
            NSBezierPath(roundedRect: box.offsetBy(dx: 0, dy: -12 * k), xRadius: r, yRadius: r).fill()
            let path = NSBezierPath(roundedRect: box, xRadius: r, yRadius: r)
            band.setFill()
            path.fill()
            edge.setStroke()
            path.lineWidth = 14 * k
            path.stroke()
            let font = NSFont.systemFont(ofSize: 124 * k, weight: .heavy)
            let text = NSAttributedString(string: word, attributes: [.font: font, .foregroundColor: NSColor.white, .kern: 12 * k])
            let ts = text.size()
            text.draw(at: NSPoint(x: box.midX - ts.width / 2, y: box.midY - ts.height / 2 + 4 * k))
            return true
        }
    }
}
