import Cocoa

enum Gauge {
    static func draw(in rect: NSRect, color: NSColor) {
        let center = NSPoint(x: rect.midX, y: rect.minY + rect.height * 0.42)
        let unit = rect.width / 18
        color.setStroke()
        color.setFill()
        let arc = NSBezierPath()
        arc.lineWidth = 1.9 * unit
        arc.lineCapStyle = .round
        arc.appendArc(withCenter: center, radius: 7.1 * unit, startAngle: -24, endAngle: 204)
        arc.stroke()
        let needle = NSBezierPath()
        needle.move(to: center)
        needle.line(to: NSPoint(x: center.x + 3.1 * unit, y: center.y + 3.6 * unit))
        needle.lineWidth = 1.8 * unit
        needle.lineCapStyle = .round
        needle.stroke()
        NSBezierPath(ovalIn: NSRect(x: center.x - 1.75 * unit, y: center.y - 1.75 * unit,
                                    width: 3.5 * unit, height: 3.5 * unit)).fill()
        let baseline = NSBezierPath()
        baseline.move(to: NSPoint(x: center.x - 3.4 * unit, y: rect.minY + 2 * unit))
        baseline.line(to: NSPoint(x: center.x + 3.4 * unit, y: rect.minY + 2 * unit))
        baseline.lineWidth = 1.8 * unit
        baseline.lineCapStyle = .round
        baseline.stroke()
    }

    static var menuIcon: NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            draw(in: rect, color: .black)
            return true
        }
        image.isTemplate = true
        return image
    }
}
