import SwiftUI

enum MeterLevel {
    case normal
    case warning
    case critical

    var color: Color {
        switch self {
        case .normal: return Color.primary.opacity(0.85)
        case .warning: return Color.orange
        case .critical: return Color.red
        }
    }

    static func from(usedPercent: Double) -> MeterLevel {
        if usedPercent >= 90 { return .critical }
        if usedPercent >= 75 { return .warning }
        return .normal
    }
}

struct QuotaWindow: Equatable {
    let label: String          // e.g. "5h", "7d", "24h"
    var usedPercent: Double    // 0...100
    var resetInSeconds: TimeInterval

    var remainingPercent: Double {
        max(0, 100 - usedPercent)
    }

    var level: MeterLevel {
        MeterLevel.from(usedPercent: usedPercent)
    }

    var shortReset: String {
        let totalSeconds = max(0, Int(resetInSeconds))
        let days = totalSeconds / 86400
        let hours = (totalSeconds % 86400) / 3600
        let minutes = (totalSeconds % 3600) / 60
        if days > 0 {
            return "\(days)d \(hours)h"
        }
        if hours > 0 {
            return "\(hours)h \(String(format: "%02d", minutes))m"
        }
        return "\(minutes)m"
    }
}

struct QuotaBonusItem: Identifiable, Equatable {
    let id: String
    let title: String
    let expiresText: String
    let badge: String
}

struct DailyHistoryPoint: Identifiable, Equatable, Sendable {
    let id: String          // yyyy-MM-dd
    let dayLabel: String    // L, M, X, J, V, S, D
    let costUSD: Double
    let isToday: Bool
}

struct ProviderQuota: Identifiable, Equatable {
    let id: String
    let name: String
    var primaryWindow: QuotaWindow
    var weeklyWindow: QuotaWindow? = nil
    var isAPIBalance: Bool = false

    // Spend & Subscription ROI
    var monthlyPlanUSD: Double? = nil
    var estimatedMonthlyValueUSD: Double = 0
    var spentTodayUSD: Double = 0

    // Optional expandable bonuses / limit resets
    var bonusPillLabel: String? = nil
    var bonusItems: [QuotaBonusItem] = []

    var roiMultiplier: Double? {
        guard let plan = monthlyPlanUSD, plan > 0 else { return nil }
        return estimatedMonthlyValueUSD / plan
    }

    /// Real remaining headroom: constrained by whichever window runs out first
    var effectiveRemainingPercent: Double {
        if let weekly = weeklyWindow {
            return min(primaryWindow.remainingPercent, weekly.remainingPercent)
        }
        return primaryWindow.remainingPercent
    }

    /// The tighter (more used) percentage across session & weekly
    var bottleneckUsedPercent: Double {
        if let weekly = weeklyWindow {
            return max(primaryWindow.usedPercent, weekly.usedPercent)
        }
        return primaryWindow.usedPercent
    }

    var isWeeklyBottleneck: Bool {
        guard let weekly = weeklyWindow else { return false }
        return weekly.usedPercent > primaryWindow.usedPercent
    }

    var effectiveLevel: MeterLevel {
        MeterLevel.from(usedPercent: bottleneckUsedPercent)
    }
}
