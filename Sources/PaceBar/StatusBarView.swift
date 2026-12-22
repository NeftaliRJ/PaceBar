import AppKit
import SwiftUI

/// Simple, standard single-fill progress bar used in the popover.
struct SimpleMeterBar: View {
    let percent: Double
    let tint: Color
    var height: CGFloat = 5

    var body: some View {
        let clamped = min(100.0, max(0.0, percent)) / 100.0

        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.14))

                Capsule()
                    .fill(tint)
                    .frame(width: max(clamped > 0 ? height : 0, geo.size.width * clamped))
                    .animation(.easeOut(duration: 0.2), value: clamped)
            }
        }
        .frame(height: height)
    }
}

/// Dynamic concentric AI gauge icon rendered in pure CoreGraphics (18x18pt native Menu Bar proportions)
/// - Outer arc: 5h session (or single-window / API balance)
/// - Inner subtle arc: 7d weekly limit (when present)
/// - Center 4-point AI spark (✦)
enum StatusBarRenderer {
    static func renderImage(
        provider: ProviderQuota,
        deepSeekBalance: DeepSeekBalanceResult?
    ) -> NSImage {
        let size = NSSize(width: 20, height: 18)

        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)

            // 1) Outer ring: primary window (5h / 24h / API balance)
            let outerRadius: CGFloat = 7.2
            let outerLineWidth: CGFloat = 2.0
            let outerColor: NSColor = provider.isAPIBalance
                ? NSColor.labelColor.withAlphaComponent(0.9)
                : nsColor(for: provider.primaryWindow.level)

            drawRing(
                center: center,
                radius: outerRadius,
                lineWidth: outerLineWidth,
                percent: provider.primaryWindow.usedPercent,
                trackColor: NSColor.labelColor.withAlphaComponent(0.18),
                fillColor: outerColor
            )

            // 2) Inner subtle ring: weekly 7d limit (if provider has one)
            if let weekly = provider.weeklyWindow {
                let innerRadius: CGFloat = 4.5
                let innerLineWidth: CGFloat = 1.4
                let innerColor: NSColor = weekly.level == .normal
                    ? NSColor.labelColor.withAlphaComponent(0.50)
                    : nsColor(for: weekly.level)

                drawRing(
                    center: center,
                    radius: innerRadius,
                    lineWidth: innerLineWidth,
                    percent: weekly.usedPercent,
                    trackColor: NSColor.labelColor.withAlphaComponent(0.12),
                    fillColor: innerColor
                )
            }

            // 3) Center 4-point AI spark (✦)
            let sparkRadius: CGFloat = provider.weeklyWindow != nil ? 2.5 : 3.4
            let sparkColor: NSColor = provider.isAPIBalance
                ? (deepSeekBalance != nil ? NSColor.labelColor : NSColor.secondaryLabelColor)
                : nsColor(for: provider.effectiveLevel)

            drawSpark(center: center, radius: sparkRadius, color: sparkColor)

            return true
        }
        image.isTemplate = false
        return image
    }

    static func tooltip(provider: ProviderQuota, deepSeekBalance: DeepSeekBalanceResult?) -> String {
        if provider.isAPIBalance {
            if let bal = deepSeekBalance {
                return String(format: "%@ · $%.2f %@", provider.name, bal.totalBalance, bal.currency)
            }
            return "\(provider.name) · Sin API key"
        }
        if let weekly = provider.weeklyWindow {
            return "\(provider.name) · 5h: \(Int(provider.primaryWindow.usedPercent))% · 7d: \(Int(weekly.usedPercent))%"
        }
        return "\(provider.name) · \(Int(provider.primaryWindow.usedPercent))%"
    }

    private static func drawRing(
        center: NSPoint,
        radius: CGFloat,
        lineWidth: CGFloat,
        percent: Double,
        trackColor: NSColor,
        fillColor: NSColor
    ) {
        // Full background track
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
        track.lineWidth = lineWidth
        trackColor.setStroke()
        track.stroke()

        // Progress arc clockwise from 12 o'clock (90°)
        let clamped = min(100.0, max(0.0, percent)) / 100.0
        guard clamped > 0.01 else { return }

        let startAngle: CGFloat = 90
        let endAngle: CGFloat = 90 - (360 * clamped)

        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        arc.lineWidth = lineWidth
        arc.lineCapStyle = .round
        fillColor.setStroke()
        arc.stroke()
    }

    private static func drawSpark(center: NSPoint, radius: CGFloat, color: NSColor) {
        let inner = radius * 0.28
        let path = NSBezierPath()
        path.move(to: NSPoint(x: center.x, y: center.y + radius))
        path.curve(
            to: NSPoint(x: center.x + radius, y: center.y),
            controlPoint1: NSPoint(x: center.x + inner, y: center.y + inner),
            controlPoint2: NSPoint(x: center.x + inner, y: center.y + inner)
        )
        path.curve(
            to: NSPoint(x: center.x, y: center.y - radius),
            controlPoint1: NSPoint(x: center.x + inner, y: center.y - inner),
            controlPoint2: NSPoint(x: center.x + inner, y: center.y - inner)
        )
        path.curve(
            to: NSPoint(x: center.x - radius, y: center.y),
            controlPoint1: NSPoint(x: center.x - inner, y: center.y - inner),
            controlPoint2: NSPoint(x: center.x - inner, y: center.y - inner)
        )
        path.curve(
            to: NSPoint(x: center.x, y: center.y + radius),
            controlPoint1: NSPoint(x: center.x - inner, y: center.y + inner),
            controlPoint2: NSPoint(x: center.x - inner, y: center.y + inner)
        )
        path.close()
        color.setFill()
        path.fill()
    }

    private static func nsColor(for level: MeterLevel) -> NSColor {
        switch level {
        case .normal: return NSColor.labelColor.withAlphaComponent(0.90)
        case .warning: return .systemOrange
        case .critical: return .systemRed
        }
    }
}
