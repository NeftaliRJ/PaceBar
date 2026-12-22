import AppKit
import SwiftUI

struct PopoverView: View {
    @ObservedObject var store: QuotaStore
    @State private var showAPIKeyPanel: Bool = false
    @State private var showHistoryChart: Bool = false
    @State private var hoveredID: String? = nil
    @State private var hoveredDayID: String? = nil
    @State private var expandedBonusIDs: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            spendSummaryStrip
                .padding(.horizontal, 14)
                .padding(.bottom, 10)

            if showHistoryChart {
                historyChartSection
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if showAPIKeyPanel {
                apiKeyPanel
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }

            Divider()
                .opacity(0.6)

            VStack(spacing: 0) {
                ForEach(Array(store.providers.enumerated()), id: \.element.id) { index, provider in
                    providerRow(provider)
                    if index < store.providers.count - 1 {
                        Divider()
                            .opacity(0.35)
                            .padding(.horizontal, 14)
                    }
                }
            }
            .padding(.vertical, 4)

            Divider()
                .opacity(0.6)

            footerSection
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        .frame(width: 324)
    }

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 9) {
            VStack(alignment: .leading, spacing: 1) {
                Text("PaceBar")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("Actualizado \(store.lastUpdatedText)")
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                Task { await store.refreshAll() }
            } label: {
                if store.isRefreshing {
                    ProgressView()
                        .controlSize(.mini)
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .disabled(store.isRefreshing)
            .help("Actualizar datos ahora")

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    showHistoryChart.toggle()
                }
            } label: {
                Image(systemName: showHistoryChart ? "chart.bar.fill" : "chart.bar")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(showHistoryChart ? .primary : .secondary)
            .help("Historial de últimos 7 días")

            Button {
                store.alertsEnabled.toggle()
            } label: {
                Image(systemName: store.alertsEnabled ? "bell.fill" : "bell.slash")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(store.alertsEnabled ? .primary : .secondary)
            .help(store.alertsEnabled ? "Alertas activas (≥85% o saldo <$1)" : "Alertas desactivadas")

            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showAPIKeyPanel.toggle()
                }
            } label: {
                Image(systemName: store.deepSeekAPIKey.isEmpty ? "key" : "key.fill")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(store.deepSeekBalance != nil ? .primary : .secondary)
            .help("API Key de DeepSeek")

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Salir")
        }
    }

    private var spendSummaryStrip: some View {
        HStack(spacing: 6) {
            Text(String(format: "Hoy ~$%.2f", store.totalSpentTodayUSD))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.primary)

            Text("·")
                .foregroundStyle(.tertiary)

            Text(String(format: "Mes ~$%.0f", store.totalMonthlyValueUSD))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)

            Spacer(minLength: 4)

            if let roi = store.overallROIMultiplier, roi > 0 {
                let positive = roi >= 1.0
                Text(String(format: "%.1f× plan", roi))
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(positive ? Color.green.opacity(0.14) : Color.primary.opacity(0.06))
                    .foregroundStyle(positive ? Color(red: 0.16, green: 0.68, blue: 0.38) : Color.secondary)
                    .clipShape(Capsule())
                    .help(String(format: "Valor API estimado ~$%.0f vs. $%.0f/mes en planes", store.totalMonthlyValueUSD, store.totalMonthlyPlanUSD))
            }
        }
    }

    private var historyChartSection: some View {
        let points = store.dailyHistory
        let maxVal = max(points.map(\.costUSD).max() ?? 1.0, 0.5)
        let weekTotal = points.reduce(0) { $0 + $1.costUSD }
        let hoveredPoint = points.first(where: { $0.id == hoveredDayID })

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("HISTORIAL 7 DÍAS")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .tracking(0.4)
                Spacer()
                if let pt = hoveredPoint {
                    Text(String(format: "%@: ~$%.2f", pt.id, pt.costUSD))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.primary)
                } else {
                    Text(String(format: "Total ~$%.2f", weekTotal))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if points.isEmpty {
                Text("Sin historial local en los últimos 7 días")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(points) { point in
                        let ratio = max(0.06, min(1.0, point.costUSD / maxVal))
                        let isHovered = hoveredDayID == point.id

                        VStack(spacing: 4) {
                            ZStack(alignment: .bottom) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.08))
                                    .frame(height: 46)

                                Capsule()
                                    .fill(
                                        point.isToday
                                            ? Color.primary.opacity(0.90)
                                            : (isHovered ? Color.primary.opacity(0.65) : Color.primary.opacity(0.35))
                                    )
                                    .frame(height: max(4, 46 * ratio))
                                    .animation(.easeOut(duration: 0.2), value: ratio)
                            }
                            .frame(maxWidth: .infinity)

                            Text(point.dayLabel)
                                .font(.system(size: 9.5, weight: point.isToday ? .semibold : .regular))
                                .foregroundStyle(point.isToday ? .primary : .secondary)
                        }
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            hoveredDayID = hovering ? point.id : (hoveredDayID == point.id ? nil : hoveredDayID)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(9)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }

    private var apiKeyPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("DeepSeek API Key")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if store.isFetchingDeepSeek {
                    ProgressView()
                        .controlSize(.mini)
                } else if let err = store.deepSeekError {
                    Text(err)
                        .font(.system(size: 10))
                        .foregroundStyle(.red)
                }
            }

            HStack(spacing: 6) {
                SecureField("sk-...", text: $store.deepSeekAPIKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))

                Button("Guardar") {
                    Task { await store.refreshDeepSeekBalance() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.isFetchingDeepSeek)
            }
        }
        .padding(8)
        .background(Color.primary.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }

    private func providerRow(_ provider: ProviderQuota) -> some View {
        let isActive = provider.id == store.activeProviderID
        let isHovered = hoveredID == provider.id

        return Button {
            store.selectActiveProvider(provider.id)
        } label: {
            HStack(spacing: 0) {
                // Subtle 2pt active indicator bar on left
                Capsule()
                    .fill(isActive ? Color.primary.opacity(0.75) : Color.clear)
                    .frame(width: 2.5)
                    .padding(.vertical, 6)
                    .padding(.leading, 6)
                    .padding(.trailing, 8)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(provider.name)
                            .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(.primary)

                        if let roi = provider.roiMultiplier, roi > 0 {
                            let positive = roi >= 1.0
                            Text(String(format: "%.1f×", roi))
                                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(positive ? Color(red: 0.16, green: 0.68, blue: 0.38) : Color.secondary)
                                .help(String(format: "Valor API ~$%.2f / $%.0f plan", provider.estimatedMonthlyValueUSD, provider.monthlyPlanUSD ?? 0))
                        }

                        Spacer()

                        if provider.isAPIBalance {
                            if let bal = store.deepSeekBalance {
                                Text(String(format: "$%.2f %@", bal.totalBalance, bal.currency))
                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(.primary)
                            } else {
                                Text("Sin API key")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("Queda \(Int(provider.effectiveRemainingPercent))%")
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(provider.effectiveLevel == .normal ? Color.primary : provider.effectiveLevel.color)
                        }
                    }

                    if provider.isAPIBalance {
                        SimpleMeterBar(
                            percent: provider.primaryWindow.usedPercent,
                            tint: Color.primary.opacity(0.85),
                            height: 4.5
                        )

                        HStack {
                            if store.deepSeekBalance != nil {
                                Text(String(format: "Hoy: -$%.2f", store.deepSeekSpentToday))
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    Task { await store.refreshDeepSeekBalance() }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help("Actualizar saldo")
                            } else {
                                Button("Configurar API key →") {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        showAPIKeyPanel = true
                                    }
                                }
                                .font(.system(size: 10))
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                                Spacer()
                            }
                        }
                    } else {
                        windowLine(
                            window: provider.primaryWindow,
                            height: 4.5,
                            tint: provider.primaryWindow.level.color
                        )

                        if let weekly = provider.weeklyWindow {
                            windowLine(
                                window: weekly,
                                height: 3.0,
                                tint: weekly.level == .normal ? Color.primary.opacity(0.42) : weekly.level.color
                            )
                        }

                        if !provider.bonusItems.isEmpty {
                            bonusDisclosure(for: provider)
                        }
                    }
                }
                .padding(.trailing, 14)
                .padding(.vertical, 8)
            }
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHovered ? Color.primary.opacity(0.055) : (isActive ? Color.primary.opacity(0.03) : Color.clear))
                    .padding(.horizontal, 4)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredID = hovering ? provider.id : (hoveredID == provider.id ? nil : hoveredID)
        }
    }

    private func windowLine(window: QuotaWindow, height: CGFloat, tint: Color) -> some View {
        HStack(alignment: .center, spacing: 7) {
            Text(window.label)
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .leading)

            SimpleMeterBar(
                percent: window.usedPercent,
                tint: tint,
                height: height
            )

            Text(window.resetInSeconds > 0 ? "\(Int(window.usedPercent))% · \(window.shortReset)" : "\(Int(window.usedPercent))%")
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 78, alignment: .trailing)
                .lineLimit(1)
        }
    }

    private func bonusDisclosure(for provider: ProviderQuota) -> some View {
        let isExpanded = expandedBonusIDs.contains(provider.id)
        let label = provider.bonusPillLabel ?? "\(provider.bonusItems.count) bonos"

        return VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    if isExpanded {
                        expandedBonusIDs.remove(provider.id)
                    } else {
                        expandedBonusIDs.insert(provider.id)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(label)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .padding(.top, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(provider.bonusItems) { item in
                        HStack(spacing: 6) {
                            Text(item.badge)
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.08))
                                .clipShape(Capsule())

                            Text(item.title)
                                .font(.system(size: 10))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            Text(item.expiresText)
                                .font(.system(size: 9.5).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var footerSection: some View {
        HStack {
            Toggle(isOn: Binding(
                get: { store.launchAtLogin },
                set: { store.toggleLaunchAtLogin($0) }
            )) {
                Text("Iniciar con macOS")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            .toggleStyle(.checkbox)
            .controlSize(.mini)

            Spacer()

            if store.isUsingLocalLogs {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green.opacity(0.75))
                        .frame(width: 5, height: 5)
                    Text("Logs locales")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
