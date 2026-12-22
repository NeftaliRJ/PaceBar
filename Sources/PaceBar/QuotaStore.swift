import Foundation
import SwiftUI

@MainActor
final class QuotaStore: ObservableObject {
    @Published var providers: [ProviderQuota]
    @Published var activeProviderID: String = "claude-code"

    // DeepSeek real API key & balance
    @Published var deepSeekAPIKey: String {
        didSet {
            UserDefaults.standard.set(deepSeekAPIKey, forKey: "deepseek_api_key")
        }
    }
    @Published var deepSeekBalance: DeepSeekBalanceResult?
    @Published var deepSeekSpentToday: Double = 0
    @Published var deepSeekError: String?
    @Published var isFetchingDeepSeek: Bool = false

    // System & alerts state
    @Published var alertsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(alertsEnabled, forKey: "pacebar_alerts_enabled")
            if alertsEnabled {
                NotificationService.shared.requestAuthorizationIfNeeded()
                evaluateAlerts()
            }
        }
    }
    @Published var launchAtLogin: Bool = false
    @Published var isRefreshing: Bool = false
    @Published var lastUpdated: Date = Date()
    @Published var isUsingLocalLogs: Bool = false
    @Published var dailyHistory: [DailyHistoryPoint] = []

    private var timer: Timer?
    private var autoRefreshTimer: Timer?

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    var lastUpdatedText: String {
        Self.timeFormatter.string(from: lastUpdated)
    }

    var totalSpentTodayUSD: Double {
        providers.reduce(0) { sum, p in
            sum + (p.isAPIBalance ? deepSeekSpentToday : p.spentTodayUSD)
        }
    }

    var totalMonthlyPlanUSD: Double {
        providers.compactMap(\.monthlyPlanUSD).reduce(0, +)
    }

    var totalMonthlyValueUSD: Double {
        providers.filter { !$0.isAPIBalance }.reduce(0) { $0 + $1.estimatedMonthlyValueUSD }
    }

    var overallROIMultiplier: Double? {
        guard totalMonthlyPlanUSD > 0 else { return nil }
        return totalMonthlyValueUSD / totalMonthlyPlanUSD
    }

    init() {
        let savedKey = UserDefaults.standard.string(forKey: "deepseek_api_key")
            ?? ProcessInfo.processInfo.environment["DEEPSEEK_API_KEY"]
            ?? ""
        self.deepSeekAPIKey = savedKey
        self.alertsEnabled = UserDefaults.standard.object(forKey: "pacebar_alerts_enabled") as? Bool ?? true
        self.launchAtLogin = LaunchAtLoginService.isEnabled
        self.providers = Self.defaultProviders()
        startCountdownTimer()

        if alertsEnabled {
            NotificationService.shared.requestAuthorizationIfNeeded()
        }

        Task { await refreshAll() }
    }

    static func defaultProviders() -> [ProviderQuota] {
        [
            ProviderQuota(
                id: "claude-code",
                name: "Claude Code",
                primaryWindow: QuotaWindow(label: "5h", usedPercent: 9, resetInSeconds: 3 * 3600 + 35 * 60),
                weeklyWindow: QuotaWindow(label: "7d", usedPercent: 6, resetInSeconds: 4 * 86400 + 11 * 3600),
                monthlyPlanUSD: 100,
                estimatedMonthlyValueUSD: 0,
                spentTodayUSD: 0,
                bonusPillLabel: "2× · 3 resets",
                bonusItems: [
                    QuotaBonusItem(
                        id: "claude-promo-2x",
                        title: "Uso de fin de año",
                        expiresText: "Finaliza 3 ene",
                        badge: "2×"
                    ),
                    QuotaBonusItem(
                        id: "claude-reset-full",
                        title: "Restablecimiento completo",
                        expiresText: "Vence 25 dic, 2:59 a.m.",
                        badge: "×1"
                    ),
                    QuotaBonusItem(
                        id: "claude-reset-fable",
                        title: "Restablecimiento de Fable",
                        expiresText: "Vence 9 mar 2027",
                        badge: "×2"
                    )
                ]
            ),
            ProviderQuota(
                id: "codex",
                name: "Codex",
                primaryWindow: QuotaWindow(label: "5h", usedPercent: 0, resetInSeconds: 0),
                weeklyWindow: QuotaWindow(label: "7d", usedPercent: 0, resetInSeconds: 0),
                monthlyPlanUSD: 20,
                estimatedMonthlyValueUSD: 0,
                spentTodayUSD: 0
            ),
            ProviderQuota(
                id: "gemini",
                name: "Gemini",
                primaryWindow: QuotaWindow(label: "24h", usedPercent: 22, resetInSeconds: 11 * 3600 + 10 * 60),
                monthlyPlanUSD: 0,
                estimatedMonthlyValueUSD: 6.40,
                spentTodayUSD: 0.55
            ),
            ProviderQuota(
                id: "deepseek",
                name: "DeepSeek",
                primaryWindow: QuotaWindow(label: "API", usedPercent: 0, resetInSeconds: 0),
                isAPIBalance: true
            )
        ]
    }

    var activeProvider: ProviderQuota {
        providers.first(where: { $0.id == activeProviderID }) ?? providers[0]
    }

    func selectActiveProvider(_ id: String) {
        activeProviderID = id
    }

    func toggleLaunchAtLogin(_ enabled: Bool) {
        launchAtLogin = LaunchAtLoginService.setEnabled(enabled)
    }

    func refreshIfStale() {
        if Date().timeIntervalSince(lastUpdated) > 60 {
            Task { await refreshAll() }
        }
    }

    func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true

        // Scan local Claude Code & Codex logs on a background utility task
        async let claudeResult = Task.detached(priority: .utility) { LocalUsageService.scanClaudeCode() }.value
        async let codexResult = Task.detached(priority: .utility) { LocalUsageService.scanCodex() }.value

        let (claudeStats, codexStats) = await (claudeResult, codexResult)

        var foundAnyLocal = false
        if let stats = claudeStats, let idx = providers.firstIndex(where: { $0.id == "claude-code" }) {
            foundAnyLocal = true
            providers[idx].primaryWindow.usedPercent = stats.fiveHourUsedPercent
            providers[idx].primaryWindow.resetInSeconds = stats.fiveHourResetSeconds
            providers[idx].weeklyWindow?.usedPercent = stats.weeklyUsedPercent
            providers[idx].weeklyWindow?.resetInSeconds = stats.weeklyResetSeconds
            providers[idx].spentTodayUSD = stats.spentTodayUSD
            providers[idx].estimatedMonthlyValueUSD = stats.monthlyValueUSD
            dailyHistory = stats.dailyHistory
        }

        if let stats = codexStats, let idx = providers.firstIndex(where: { $0.id == "codex" }) {
            foundAnyLocal = true
            providers[idx].primaryWindow.usedPercent = stats.fiveHourUsedPercent
            providers[idx].primaryWindow.resetInSeconds = stats.fiveHourResetSeconds
            providers[idx].weeklyWindow?.usedPercent = stats.weeklyUsedPercent
            providers[idx].weeklyWindow?.resetInSeconds = stats.weeklyResetSeconds
            providers[idx].monthlyPlanUSD = stats.planCostUSD
            providers[idx].spentTodayUSD = stats.spentTodayUSD
            providers[idx].estimatedMonthlyValueUSD = stats.monthlyValueUSD
        }
        isUsingLocalLogs = foundAnyLocal

        let key = deepSeekAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            await refreshDeepSeekBalance()
        }

        lastUpdated = Date()
        evaluateAlerts()
        isRefreshing = false
    }

    func refreshDeepSeekBalance() async {
        let key = deepSeekAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            deepSeekBalance = nil
            deepSeekSpentToday = 0
            deepSeekError = nil
            updateDeepSeekBar(percent: 0)
            return
        }

        isFetchingDeepSeek = true
        deepSeekError = nil
        do {
            let result = try await DeepSeekService.fetchBalance(apiKey: key)
            deepSeekBalance = result
            trackDeepSeekDailySpend(currentBalance: result.totalBalance)

            let reference = max(10.0, result.totalBalance)
            let fillPercent = min(100.0, max(0.0, (result.totalBalance / reference) * 100.0))
            updateDeepSeekBar(percent: fillPercent)
            evaluateAlerts()
        } catch {
            deepSeekError = error.localizedDescription
            updateDeepSeekBar(percent: 0)
        }
        isFetchingDeepSeek = false
    }

    private func trackDeepSeekDailySpend(currentBalance: Double) {
        let todayKey = Self.dayFormatter.string(from: Date())
        let savedDay = UserDefaults.standard.string(forKey: "deepseek_day_key")

        if savedDay != todayKey {
            UserDefaults.standard.set(todayKey, forKey: "deepseek_day_key")
            UserDefaults.standard.set(currentBalance, forKey: "deepseek_day_start_balance")
            deepSeekSpentToday = 0
        } else {
            let startBalance = UserDefaults.standard.double(forKey: "deepseek_day_start_balance")
            if currentBalance > startBalance {
                UserDefaults.standard.set(currentBalance, forKey: "deepseek_day_start_balance")
                deepSeekSpentToday = 0
            } else {
                deepSeekSpentToday = max(0, startBalance - currentBalance)
            }
        }
    }

    private func evaluateAlerts() {
        guard alertsEnabled else { return }
        let todayKey = Self.dayFormatter.string(from: Date())

        for provider in providers {
            if provider.isAPIBalance {
                if let bal = deepSeekBalance, bal.totalBalance < 1.0 {
                    NotificationService.shared.notifyOnce(
                        key: "deepseek.low.\(todayKey)",
                        title: "Saldo DeepSeek bajo",
                        body: String(format: "Te quedan $%.2f %@ en tu API key.", bal.totalBalance, bal.currency)
                    )
                }
            } else {
                if provider.primaryWindow.usedPercent >= 85 {
                    NotificationService.shared.notifyOnce(
                        key: "\(provider.id).5h.\(todayKey)",
                        title: "\(provider.name) al \(Int(provider.primaryWindow.usedPercent))%",
                        body: "Te queda \(Int(provider.primaryWindow.remainingPercent))% en tu sesión (\(provider.primaryWindow.label))."
                    )
                }
                if let weekly = provider.weeklyWindow, weekly.usedPercent >= 85 {
                    NotificationService.shared.notifyOnce(
                        key: "\(provider.id).7d.\(todayKey)",
                        title: "\(provider.name) semanal al \(Int(weekly.usedPercent))%",
                        body: "Tu cuota semanal está cerca del tope (\(Int(weekly.remainingPercent))% libre)."
                    )
                }
            }
        }
    }

    private func updateDeepSeekBar(percent: Double) {
        if let idx = providers.firstIndex(where: { $0.id == "deepseek" }) {
            providers[idx].primaryWindow.usedPercent = percent
        }
    }

    private func startCountdownTimer() {
        let scheduled = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                for i in self.providers.indices where !self.providers[i].isAPIBalance {
                    if self.providers[i].primaryWindow.resetInSeconds >= 60 {
                        self.providers[i].primaryWindow.resetInSeconds -= 60
                    }
                    if var weekly = self.providers[i].weeklyWindow, weekly.resetInSeconds >= 60 {
                        weekly.resetInSeconds -= 60
                        self.providers[i].weeklyWindow = weekly
                    }
                }
            }
        }
        scheduled.tolerance = 10.0
        timer = scheduled

        // Background auto-refresh every 5 minutes (coalesced for battery efficiency)
        let bgRefresh = Timer.scheduledTimer(withTimeInterval: 300.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.refreshAll()
            }
        }
        bgRefresh.tolerance = 30.0
        autoRefreshTimer = bgRefresh
    }
}
