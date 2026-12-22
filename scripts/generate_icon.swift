import AppKit

// Generates a 1024x1024 minimalist macOS app icon matching PaceBar's concentric AI gauge
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size, flipped: false) { rect in
    // 1) Dark sleek squircle background with subtle vertical gradient
    let bgRect = rect.insetBy(dx: 64, dy: 64)
    let cornerRadius: CGFloat = 210
    let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: cornerRadius, yRadius: cornerRadius)

    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.13, green: 0.14, blue: 0.16, alpha: 1.0),
        ending: NSColor(calibratedRed: 0.07, green: 0.07, blue: 0.09, alpha: 1.0)
    )
    gradient?.draw(in: bgPath, angle: -90)

    // Subtle rim border
    NSColor.white.withAlphaComponent(0.10).setStroke()
    bgPath.lineWidth = 6
    bgPath.stroke()

    let center = NSPoint(x: rect.midX, y: rect.midY)

    func drawRing(radius: CGFloat, lineWidth: CGFloat, percent: Double, trackAlpha: CGFloat, strokeColor: NSColor) {
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
        track.lineWidth = lineWidth
        NSColor.white.withAlphaComponent(trackAlpha).setStroke()
        track.stroke()

        let startAngle: CGFloat = 90
        let endAngle: CGFloat = 90 - (360 * CGFloat(percent / 100.0))
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        arc.lineWidth = lineWidth
        arc.lineCapStyle = .round
        strokeColor.setStroke()
        arc.stroke()
    }

    // 2) Outer ring (5h session)
    drawRing(
        radius: 295,
        lineWidth: 68,
        percent: 68,
        trackAlpha: 0.12,
        strokeColor: NSColor.white.withAlphaComponent(0.95)
    )

    // 3) Inner ring (7d weekly)
    drawRing(
        radius: 190,
        lineWidth: 46,
        percent: 42,
        trackAlpha: 0.09,
        strokeColor: NSColor.white.withAlphaComponent(0.48)
    )

    // 4) Center 4-point AI spark
    let r: CGFloat = 96
    let inner = r * 0.26
    let spark = NSBezierPath()
    spark.move(to: NSPoint(x: center.x, y: center.y + r))
    spark.curve(
        to: NSPoint(x: center.x + r, y: center.y),
        controlPoint1: NSPoint(x: center.x + inner, y: center.y + inner),
        controlPoint2: NSPoint(x: center.x + inner, y: center.y + inner)
    )
    spark.curve(
        to: NSPoint(x: center.x, y: center.y - r),
        controlPoint1: NSPoint(x: center.x + inner, y: center.y - inner),
        controlPoint2: NSPoint(x: center.x + inner, y: center.y - inner)
    )
    spark.curve(
        to: NSPoint(x: center.x - r, y: center.y),
        controlPoint1: NSPoint(x: center.x - inner, y: center.y - inner),
        controlPoint2: NSPoint(x: center.x - inner, y: center.y - inner)
    )
    spark.curve(
        to: NSPoint(x: center.x, y: center.y + r),
        controlPoint1: NSPoint(x: center.x - inner, y: center.y + inner),
        controlPoint2: NSPoint(x: center.x - inner, y: center.y + inner)
    )
    spark.close()
    NSColor.white.withAlphaComponent(0.95).setFill()
    spark.fill()

    return true
}

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to render PNG\n", stderr)
    exit(1)
}

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
try png.write(to: URL(fileURLWithPath: outPath))
print("Wrote \(outPath)")
