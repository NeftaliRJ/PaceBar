import Foundation

struct LocalClaudeStats: Sendable {
    let fiveHourUsedPercent: Double
    let fiveHourResetSeconds: TimeInterval
    let weeklyUsedPercent: Double
    let weeklyResetSeconds: TimeInterval
    let spentTodayUSD: Double
    let monthlyValueUSD: Double
    let dailyHistory: [DailyHistoryPoint]
    let foundLogs: Bool
}

struct LocalCodexStats: Sendable {
    let fiveHourUsedPercent: Double
    let fiveHourResetSeconds: TimeInterval
    let weeklyUsedPercent: Double
    let weeklyResetSeconds: TimeInterval
    let planCostUSD: Double
    let spentTodayUSD: Double
    let monthlyValueUSD: Double
    let foundLogs: Bool
}

/// Lightweight, read-only local log scanner for Claude Code (~/.claude) and Codex (~/.codex).
/// Scans only recent 7-day files inside autoreleasepool to keep RAM minimal and idle CPU at 0.0%.
enum LocalUsageService {
    static func scanClaudeCode() -> LocalClaudeStats? {
        let fm = FileManager.default
        let projectsURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        guard fm.fileExists(atPath: projectsURL.path) else { return nil }

        let now = Date()
        let fiveHoursAgo = now.addingTimeInterval(-5 * 3600)
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86400)
        let startOfToday = Calendar.current.startOfDay(for: now)

        guard let enumerator = fm.enumerator(
            at: projectsURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var candidates: [(URL, Date)] = []
        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "jsonl" else { continue }
            guard let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  let modDate = values.contentModificationDate,
                  modDate >= sevenDaysAgo,
                  (values.fileSize ?? 0) < 25_000_000 else { continue }
            candidates.append((fileURL, modDate))
        }

        guard !candidates.isEmpty else { return nil }
        candidates.sort { $0.1 > $1.1 }
        let recentFiles = candidates.prefix(40).map(\.0)

        let isoWithFrac = ISO8601DateFormatter()
        isoWithFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        // Weighted active tokens (excludes prompt-cache reads which Anthropic weighs minimally for rate limits)
        var weighted5h: Double = 0
        var weighted7d: Double = 0
        var costToday: Double = 0
        var cost7d: Double = 0
        var earliest5hDate: Date?
        var earliest7dDate: Date?
        var dailyCosts: [String: Double] = [:]

        let dayKeyFormatter = DateFormatter()
        dayKeyFormatter.dateFormat = "yyyy-MM-dd"

        for fileURL in recentFiles {
            autoreleasepool {
                guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe),
                      let content = String(data: data, encoding: .utf8) else { return }

                for line in content.split(separator: "\n") {
                    guard line.contains("\"usage\"") else { continue }
                    guard let lineData = line.data(using: .utf8),
                          let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                          let tsString = json["timestamp"] as? String else { continue }

                    guard let date = isoWithFrac.date(from: tsString) ?? isoPlain.date(from: tsString),
                          date >= sevenDaysAgo else { continue }

                    guard let message = json["message"] as? [String: Any],
                          let usage = message["usage"] as? [String: Any] else { continue }

                    let model = (message["model"] as? String ?? "").lowercased()
                    let inputTokens = Double(usage["input_tokens"] as? Int ?? 0)
                    let outputTokens = Double(usage["output_tokens"] as? Int ?? 0)
                    let cacheWrite = Double(usage["cache_creation_input_tokens"] as? Int ?? 0)
                    let cacheRead = Double(usage["cache_read_input_tokens"] as? Int ?? 0)

                    // Active quota weight: input + output + 10% of cache writes
                    let activeWeight = inputTokens + outputTokens + (cacheWrite * 0.10)

                    let cost = estimateClaudeCostUSD(
                        model: model,
                        input: inputTokens,
                        output: outputTokens,
                        cacheWrite: cacheWrite,
                        cacheRead: cacheRead
                    )

                    weighted7d += activeWeight
                    cost7d += cost
                    let dayKey = dayKeyFormatter.string(from: date)
                    dailyCosts[dayKey, default: 0] += cost
                    if earliest7dDate == nil || date < earliest7dDate! {
                        earliest7dDate = date
                    }
                    if date >= startOfToday {
                        costToday += cost
                    }
                    if date >= fiveHoursAgo {
                        weighted5h += activeWeight
                        if earliest5hDate == nil || date < earliest5hDate! {
                            earliest5hDate = date
                        }
                    }
                }
            }
        }

        // Calibrated against Claude Max / 2x active token budgets (~1.25M weighted / 5h, ~48M / 7d)
        let pct5h = min(100.0, (weighted5h / 1_250_000.0) * 100.0)
        let pct7d = min(100.0, (weighted7d / 48_000_000.0) * 100.0)

        let reset5h: TimeInterval = earliest5hDate.map { max(0, $0.addingTimeInterval(5 * 3600).timeIntervalSince(now)) } ?? 0
        let reset7d: TimeInterval = earliest7dDate.map { max(0, $0.addingTimeInterval(7 * 86400).timeIntervalSince(now)) } ?? 0

        let calendar = Calendar.current
        let weekdaySymbols = ["D", "L", "M", "X", "J", "V", "S"]
        var history: [DailyHistoryPoint] = []
        for offset in stride(from: 6, through: 0, by: -1) {
            if let dayDate = calendar.date(byAdding: .day, value: -offset, to: startOfToday) {
                let key = dayKeyFormatter.string(from: dayDate)
                let weekdayIdx = calendar.component(.weekday, from: dayDate) - 1
                let label = weekdaySymbols[max(0, min(6, weekdayIdx))]
                history.append(
                    DailyHistoryPoint(
                        id: key,
                        dayLabel: label,
                        costUSD: dailyCosts[key] ?? 0,
                        isToday: offset == 0
                    )
                )
            }
        }

        return LocalClaudeStats(
            fiveHourUsedPercent: pct5h,
            fiveHourResetSeconds: reset5h,
            weeklyUsedPercent: pct7d,
            weeklyResetSeconds: reset7d,
            spentTodayUSD: costToday,
            monthlyValueUSD: cost7d * 4.0,
            dailyHistory: history,
            foundLogs: true
        )
    }

    static func scanCodex() -> LocalCodexStats? {
        let fm = FileManager.default
        let sessionsURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions")
        guard fm.fileExists(atPath: sessionsURL.path) else { return nil }

        guard let enumerator = fm.enumerator(
            at: sessionsURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var newestFile: (URL, Date)?
        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "jsonl" else { continue }
            guard let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  let modDate = values.contentModificationDate else { continue }
            if newestFile == nil || modDate > newestFile!.1 {
                newestFile = (fileURL, modDate)
            }
        }

        guard let targetFile = newestFile?.0 else { return nil }

        return autoreleasepool {
            guard let data = try? Data(contentsOf: targetFile, options: .mappedIfSafe),
                  let content = String(data: data, encoding: .utf8) else { return nil }

            let now = Date()
            for line in content.split(separator: "\n").reversed() {
                guard line.contains("\"rate_limits\"") else { continue }
                guard let lineData = line.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                      let payload = json["payload"] as? [String: Any],
                      let limits = payload["rate_limits"] as? [String: Any] else { continue }

                let primary = limits["primary"] as? [String: Any]
                let secondary = limits["secondary"] as? [String: Any]
                let planType = (limits["plan_type"] as? String ?? "plus").lowercased()

                let primaryResetTs = primary?["resets_at"] as? Double ?? 0
                let secondaryResetTs = secondary?["resets_at"] as? Double ?? 0

                let primaryResetIn = max(0, primaryResetTs - now.timeIntervalSince1970)
                let secondaryResetIn = max(0, secondaryResetTs - now.timeIntervalSince1970)

                let primaryPct = primaryResetIn > 0 ? (primary?["used_percent"] as? Double ?? 0) : 0
                let secondaryPct = secondaryResetIn > 0 ? (secondary?["used_percent"] as? Double ?? 0) : 0
                let planCost: Double = planType == "pro" ? 200 : 20

                let estMonthVal = (secondaryPct / 100.0) * planCost * 2.0
                let estToday = (primaryPct / 100.0) * 4.0

                return LocalCodexStats(
                    fiveHourUsedPercent: primaryPct,
                    fiveHourResetSeconds: primaryResetIn,
                    weeklyUsedPercent: secondaryPct,
                    weeklyResetSeconds: secondaryResetIn,
                    planCostUSD: planCost,
                    spentTodayUSD: estToday,
                    monthlyValueUSD: estMonthVal,
                    foundLogs: true
                )
            }
            return nil
        }
    }

    private static func estimateClaudeCostUSD(
        model: String,
        input: Double,
        output: Double,
        cacheWrite: Double,
        cacheRead: Double
    ) -> Double {
        let inPerM: Double
        let outPerM: Double
        if model.contains("opus") {
            inPerM = 15.0; outPerM = 75.0
        } else if model.contains("haiku") {
            inPerM = 0.80; outPerM = 4.0
        } else {
            inPerM = 3.0; outPerM = 15.0
        }
        let inCost = (input / 1_000_000) * inPerM
        let outCost = (output / 1_000_000) * outPerM
        let writeCost = (cacheWrite / 1_000_000) * (inPerM * 1.25)
        let readCost = (cacheRead / 1_000_000) * (inPerM * 0.10)
        return inCost + outCost + writeCost + readCost
    }
}
