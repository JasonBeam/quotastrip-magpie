import AppKit
import Combine
import SwiftUI

/// Quiet Horizon is an opt-in visual study for the menu-bar panel.
///
/// It keeps the dot-matrix signature from the Touch Bar, but treats it as a
/// single focal instrument instead of wallpapering the panel with terminal
/// chrome. Native typography carries labels and actions; pixels are reserved
/// for quota figures, history and selection feedback.
struct UsageHorizonView: View {
    @ObservedObject var model: UsagePanelModel
    let fixedPresentation: DashboardSnapshotPresentation?
    let forcedWidth: CGFloat?
    let forcedDarkAppearance: Bool?
    let previewMaterial: Bool
    let previewHoveredHeatLabel: String?
    let allowsPointerHover: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: ArcadePage
    @State private var selectedID: String?
    @State private var historyRange = 30
    @State private var inspectedHeat: HorizonBucket?
    @State private var hoveredHeat: HorizonBucket?
    @State private var pageScrollOffsets: [String: CGFloat] = [:]
    @State private var liveScrollOffset: CGFloat = 0
    @State private var restoreScrollToken = 0
    @State private var restoreScrollOffset: CGFloat = 0
    @State private var syncing = false
    @State private var hoveredProviderID: String?
    @State private var backHovering = false
    @State private var refreshBaseline: Date?
    @State private var refreshAttempt = 0
    @State private var trendRevealed = false
    @State private var trendHoveredIndex: Int?
    @State private var trendPinnedIndex: Int?

    init(model: UsagePanelModel,
         presentation: DashboardSnapshotPresentation? = nil,
         initialPage: ArcadePage = .overview,
         initialSelectedID: String? = nil,
         forcedWidth: CGFloat? = nil,
         forcedDarkAppearance: Bool? = nil,
         previewMaterial: Bool = false,
         previewHoveredHeatLabel: String? = nil,
         previewSyncing: Bool = false,
         allowsPointerHover: Bool = true) {
        self.model = model
        self.fixedPresentation = presentation
        self.forcedWidth = forcedWidth
        self.forcedDarkAppearance = forcedDarkAppearance
        self.previewMaterial = previewMaterial
        self.previewHoveredHeatLabel = previewHoveredHeatLabel
        self.allowsPointerHover = allowsPointerHover
        _page = State(initialValue: initialPage)
        _selectedID = State(initialValue: initialSelectedID)
        _syncing = State(initialValue: previewSyncing)
    }

    private var theme: HorizonTheme {
        HorizonTheme(dark: forcedDarkAppearance ?? (scheme == .dark))
    }

    private var data: DashboardSnapshotPresentation {
        fixedPresentation ?? DashboardPresentation.build(model.snapshot)
    }

    private var width: CGFloat {
        forcedWidth ?? ArcadeCockpitLayout.horizon.surfaceWidth
    }

    private var shellHeight: CGFloat {
        ArcadeCockpitLayout.horizon.fixedHeight ?? 654
    }

    private var compact: Bool { width < 500 }

    private func seedPreviewHoverIfNeeded() {
        guard let label = previewHoveredHeatLabel else { return }
        hoveredHeat = HorizonHistoryBuckets.make(days: data.heatDays,
                                                 range: historyRange)
            .first { $0.label == label }
    }

    private var selectedProvider: DashboardProvider? {
        if let selectedID,
           let selected = data.providers.first(where: { $0.id == selectedID }) {
            return selected
        }
        return data.providers.min {
            ($0.leadingQuota?.remainingPercent ?? 101)
                < ($1.leadingQuota?.remainingPercent ?? 101)
        } ?? data.providers.first
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(theme.rule)
                .frame(height: 1)
            pageViewport
                .frame(maxHeight: .infinity)
                .padding(.top, 8)
            actionBar
                .padding(.top, 13)
            footer
                .padding(.top, 10)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 13)
        .frame(width: width, height: shellHeight, alignment: .topLeading)
        .background(
            ZStack {
                theme.surface
                HorizonGrain(dark: theme.dark)
                    .opacity(theme.dark ? 0.20 : 0.12)
            }
        )
        .clipShape(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.outerEdge, lineWidth: 0.8)
        )
        .onAppear {
            syncNavigationState()
            seedPreviewHoverIfNeeded()
            if reduceMotion {
                trendRevealed = true
            } else {
                withAnimation(.easeOut(duration: 0.46)) {
                    trendRevealed = true
                }
            }
        }
        .onChange(of: page) { _ in
            trendHoveredIndex = nil
            syncNavigationState()
        }
        .onChange(of: data.recentTokens.count) { count in
            if let index = trendHoveredIndex, index >= count {
                trendHoveredIndex = nil
            }
            if let index = trendPinnedIndex, index >= count {
                trendPinnedIndex = nil
            }
        }
        .onChange(of: inspectedHeat) { _ in
            syncNavigationState()
        }
        .onReceive(model.$snapshot.dropFirst()) { snapshot in
            guard syncing, !previewMaterial else { return }
            if snapshot.updatedAt != refreshBaseline {
                finishRefresh()
            }
        }
        .onReceive(model.$horizonEscapeRequest.dropFirst()) { _ in
            if trendPinnedIndex != nil && page == .overview {
                trendPinnedIndex = nil
                trendHoveredIndex = nil
            } else if inspectedHeat != nil
                        && (page == .overview || page == .history) {
                inspectedHeat = nil
            } else if page != .overview {
                navigate(.overview)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if page == .overview {
                HorizonMark(theme: theme)
                Text("QUOTON")
                    .font(.system(size: 13.5, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.9)
                    .foregroundColor(theme.ink)
            } else {
                Button {
                    navigate(.overview)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9, weight: .bold))
                        Text(L("OVERVIEW", "总览"))
                            .font(.system(size: 9.5, weight: .semibold,
                                          design: .monospaced))
                    }
                    .foregroundColor(theme.ink)
                    .padding(.horizontal, 6)
                    .frame(height: 28)
                    .background(
                        Rectangle().fill(backHovering
                            ? theme.hover : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(HorizonPressStyle(hover: theme.hover))
                .onHover { backHovering = $0 }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                           value: backHovering)
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                HorizonLiveDot(active: data.gatewayAvailable,
                               theme: theme)
                Text(data.gatewayAvailable
                    ? L("MAGPIE LIVE", "MAGPIE 在线")
                    : L("MAGPIE OFFLINE", "MAGPIE 离线"))
                    .font(.system(size: 9, weight: .medium,
                                  design: .monospaced))
                    .tracking(0.3)
                    .foregroundColor(theme.secondary)
                    .lineLimit(1)
            }
            .help(data.gatewayNote ?? L("Magpie gateway", "Magpie 网关"))

            HorizonIconButton(symbol: "clock",
                              theme: theme,
                              help: L("History", "历史")) {
                navigate(.history)
            }
            HorizonIconButton(symbol: "slider.horizontal.3",
                              theme: theme,
                              help: L("Display settings", "显示设置")) {
                navigate(.settings)
            }
        }
        .frame(height: 32)
    }

    private var pageViewport: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                pageContent
                    .id(pageScrollKey(page))
                    .transition(
                        reduceMotion ? .identity
                            : .opacity.combined(with: .offset(x: 8))
                    )
                Color.clear
                    .frame(height: 1)
                    .background(
                        HorizonScrollReporter(
                            offset: $liveScrollOffset,
                            restoreToken: restoreScrollToken,
                            restoreOffset: restoreScrollOffset
                        )
                    )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .animation(reduceMotion ? nil : .easeOut(duration: 0.20),
                   value: page)
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .overview:
            overview
        case .provider(let id):
            providerDetail(id)
        case .history:
            historyPage
        case .settings:
            settingsPage
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let provider = selectedProvider {
                focusInstrument(provider)
            } else {
                emptyState
            }

            providerDeck
                .padding(.top, 14)

            historyBand
                .padding(.top, 18)

            signalBand
                .padding(.top, 16)
        }
    }

    private func focusInstrument(_ provider: DashboardProvider) -> some View {
        let token = DashboardFormat.heroTokens(data.todayTokens)
        return VStack(alignment: .leading, spacing: 0) {
            HorizonFocusHeader(provider: provider,
                               model: model,
                               theme: theme)

            Rectangle()
                .fill(theme.rule)
                .frame(height: 1)
                .padding(.top, 11)
                .padding(.bottom, 13)

            HStack(alignment: .top, spacing: 0) {
                providerInstrument(provider)
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                Rectangle()
                    .fill(theme.rule)
                    .frame(width: 1)
                    .padding(.vertical, 2)
                    .padding(.horizontal, compact ? 13 : 18)

                todayInstrument(token, revealed: trendRevealed)
                    .frame(width: compact ? 136 : 176, alignment: .topLeading)
            }

            HorizonFactRibbon(provider: provider,
                              data: data,
                              theme: theme,
                              compact: compact,
                              openDetails: {
                                  navigate(.provider(provider.id))
                              })
                .padding(.top, 13)
        }
        .animation(reduceMotion
            ? nil
            : .spring(response: 0.34, dampingFraction: 0.88),
                   value: provider.id)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func providerInstrument(_ provider: DashboardProvider) -> some View {
        if provider.quotas.count >= 2 {
            let quotas = Array(provider.quotas.prefix(2))
            HStack(alignment: .top, spacing: 24) {
                ForEach(Array(quotas.enumerated()), id: \.offset) { _, quota in
                    quotaInstrument(
                        quota,
                        tint: provider.tone.color(dark: theme.dark),
                        height: compact ? 38 : 48
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else if let quota = provider.leadingQuota {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .center, spacing: 13) {
                    if let percent = quota.remainingPercent {
                        HorizonDotPercent(
                            value: percent,
                            height: compact ? 46 : 58,
                            color: theme.ink,
                            theme: theme
                        )
                    } else {
                        Text("—")
                            .font(.system(size: compact ? 40 : 52,
                                          weight: .light,
                                          design: .monospaced))
                            .foregroundColor(theme.secondary)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(quota.label.uppercased())
                            .font(.system(size: 9.5, weight: .semibold,
                                          design: .monospaced))
                            .tracking(0.6)
                            .foregroundColor(provider.tone.color(dark: theme.dark))
                        Text(DashboardFormat.countdown(quota.resetAt))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(theme.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        if let used = quota.usedText {
                            Text(used)
                                .font(.system(size: 9.2, weight: .regular))
                                .foregroundColor(theme.tertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.68)
                        }
                    }
                    Spacer(minLength: 0)
                }
                HorizonQuotaTrack(
                    percent: quota.remainingPercent,
                    tint: quotaStateColor(quota,
                                          brand: provider.tone.color(dark: theme.dark)),
                    theme: theme,
                    segments: compact ? 18 : 22
                )
            }
        } else if let balance = provider.balanceText {
            VStack(alignment: .leading, spacing: 5) {
                if HorizonDotFigure.supports(balance) {
                    HorizonDotFigure(text: balance,
                                     height: compact ? 38 : 46,
                                     color: theme.ink)
                        .accessibilityLabel(Text(
                            "\(provider.mainMetricLabel) \(balance)"
                        ))
                } else {
                    Text(balance)
                        .font(.system(size: compact ? 39 : 45,
                                      weight: .semibold,
                                      design: .rounded))
                        .kerning(-1.4)
                        .foregroundColor(theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                HStack(spacing: 8) {
                    Text(provider.mainMetricLabel)
                    if let secondary = provider.secondaryBalanceText {
                        Text(secondary)
                    }
                }
                .font(.system(size: 9.5, weight: .medium,
                              design: .monospaced))
                .foregroundColor(theme.tertiary)
                .lineLimit(1)
            }
        } else {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(provider.mainMetric)
                    .font(.system(size: compact ? 38 : 44,
                                  weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(provider.mainMetricLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(theme.secondary)
            }
        }
    }

    private func quotaInstrument(_ quota: DashboardQuota,
                                 tint: Color,
                                 height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Rectangle()
                    .fill(tint)
                    .frame(width: 5, height: 5)
                Text(quota.label.uppercased())
                    .font(.system(size: 9.5, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.45)
                    .foregroundColor(theme.ink)
                Spacer(minLength: 0)
                Text(DashboardFormat.countdown(quota.resetAt))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(theme.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
            }
            if let percent = quota.remainingPercent {
                HorizonDotPercent(
                    value: percent,
                    height: height,
                    color: theme.ink,
                    theme: theme
                )
            } else {
                Text("—")
                    .font(.system(size: height, weight: .light,
                                  design: .monospaced))
                    .foregroundColor(theme.tertiary)
                    .frame(height: height)
            }
            HorizonQuotaTrack(
                percent: quota.remainingPercent,
                tint: quotaStateColor(quota, brand: tint),
                theme: theme,
                segments: 15
            )
        }
    }

    private func quotaStateColor(_ quota: DashboardQuota,
                                 brand: Color) -> Color {
        guard let percent = quota.remainingPercent else { return theme.rule }
        if percent <= 10 { return theme.critical }
        if percent <= 20 { return theme.warning }
        return brand
    }

    private func todayInstrument(_ token: (figure: String, unit: String),
                                 revealed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(L("TODAY / ALL", "今日 / 全部"))
                    .font(.system(size: 8.5, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.55)
                    .foregroundColor(theme.tertiary)
                Spacer(minLength: 0)
                Text(pace.label)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundColor(pace.color(theme))
            }
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(token.figure)
                    .font(.system(size: compact ? 25 : 28,
                                  weight: .semibold,
                                  design: .rounded))
                    .kerning(-0.8)
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(token.unit)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(theme.secondary)
                    .lineLimit(1)
            }
            HorizonTrace(values: data.recentTokens,
                         labels: data.recentLabels,
                         tint: theme.warm,
                         theme: theme,
                         revealed: revealed,
                         hoveredIndex: $trendHoveredIndex,
                         pinnedIndex: $trendPinnedIndex,
                         allowsPointerHover: allowsPointerHover)
                .frame(height: 27)
                .padding(.top, 2)
            trendReadout(trendHoveredIndex ?? trendPinnedIndex)
        }
    }

    private func trendReadout(_ index: Int?) -> some View {
        let sessionText = data.todaySessions.map {
            L("\($0) sessions today", "今日 \($0) 个会话")
        } ?? L("Session count unavailable", "会话数暂缺")
        let active = index.flatMap { value in
            data.recentTokens.indices.contains(value) ? value : nil
        }

        return ZStack(alignment: .leading) {
            Text(sessionText)
                .foregroundColor(theme.tertiary)
                .opacity(active == nil ? 1 : 0)

            if let active {
                HStack(spacing: 4) {
                    Rectangle()
                        .fill(theme.warm.opacity(0.78))
                        .frame(width: 2, height: 8)
                    Text(trendDetail(at: active))
                        .foregroundColor(theme.secondary)
                        .minimumScaleFactor(0.72)
                    Spacer(minLength: 0)
                    if trendPinnedIndex == active {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 6.5, weight: .semibold))
                            .foregroundColor(theme.warm)
                    }
                }
                .opacity(1)
                .transition(.opacity)
            }
        }
        .font(.system(size: 8.5, weight: .medium,
                      design: .monospaced))
        .lineLimit(1)
        .frame(height: 11)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                   value: active)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(active.map { trendDetail(at: $0) }
            ?? sessionText))
    }

    private func trendDetail(at index: Int) -> String {
        let tokens = DashboardFormat.compactTokens(data.recentTokens[index])
        if data.recentLabels.count == data.recentTokens.count {
            let raw = data.recentLabels[index]
            let day = raw.count >= 10 ? String(raw.dropFirst(5)) : raw
            return "\(day) · \(tokens) TOKENS"
        }
        return L("SAMPLE \(index + 1) · \(tokens) TOKENS",
                 "第 \(index + 1) 个样本 · \(tokens) TOKENS")
    }

    private var providerDeck: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(L("AGENTS", "代理"))
                    .font(.system(size: 9, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.7)
                    .foregroundColor(theme.tertiary)
                Spacer()
                Text(L("CLICK TO FOCUS", "点击切换焦点"))
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundColor(theme.tertiary)
            }
            HorizonProviderDeck(
                providers: data.providers,
                selectedID: selectedProvider?.id,
                compact: compact,
                model: model,
                theme: theme,
                onSelect: select
            )
        }
    }

    private var historyBand: some View {
        let days = DashboardHistoryWindow.visible(data.heatDays,
                                                  range: historyRange)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(L("USAGE MEMORY", "用量记忆"))
                    .font(.system(size: 9, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.7)
                    .foregroundColor(theme.tertiary)
                Spacer(minLength: 6)
                HorizonRangePicker(selection: historyRange, theme: theme) {
                    setHistoryRange($0)
                }
            }

            if days.contains(where: { $0.tokens > 0 }) {
                HorizonHistoryBars(days: data.heatDays,
                                   range: historyRange,
                                   selection: $inspectedHeat,
                                   hover: $hoveredHeat,
                                   theme: theme,
                                   showsHoverBubble: false,
                                   allowsPointerHover: allowsPointerHover)
                    .frame(height: 78)
            } else {
                HStack {
                    Text(L("No daily history yet", "暂无按日历史"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(theme.tertiary)
                    Spacer()
                }
                .frame(height: 52)
            }

            historySummary(days)
        }
    }

    @ViewBuilder
    private func historySummary(_ days: [MagpieDecode.HeatDay]) -> some View {
        if let bucket = hoveredHeat ?? inspectedHeat {
            let selected = inspectedHeat == bucket
            HorizonHeatInspector(
                bucket: bucket,
                theme: theme,
                mode: selected ? .selected : .scanning,
                onClose: selected ? {
                    self.inspectedHeat = nil
                    self.hoveredHeat = nil
                } : nil
            )
        } else {
            HStack(spacing: 18) {
                horizonStat(L("PEAK", "峰值"),
                            DashboardHistoryWindow.peakText(days))
                horizonStat(L("ACTIVE", "活跃"),
                            "\(DashboardHistoryWindow.activeDays(days))" + L(" days", " 天"))
                horizonStat(L("TODAY", "今日"),
                            DashboardFormat.compactTokens(data.todayTokens))
                Spacer(minLength: 0)
                Text(DashboardFormat.age(data.updatedAt))
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundColor(theme.tertiary)
                    .lineLimit(1)
            }
        }
    }

    private func horizonStat(_ label: String, _ value: String) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 5) {
            Text(label)
                .font(.system(size: 8.5, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.tertiary)
            Text(value)
                .font(.system(size: 11, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.secondary)
                .lineLimit(1)
        }
    }

    private var signalBand: some View {
        let visibleSignals = Array(signals.prefix(compact ? 1 : 2))
        return VStack(alignment: .leading, spacing: 7) {
            Text(L("WATCHLIST", "关注"))
                .font(.system(size: 9, weight: .semibold,
                              design: .monospaced))
                .tracking(0.7)
                .foregroundColor(theme.tertiary)

            VStack(spacing: 0) {
                ForEach(Array(visibleSignals.enumerated()), id: \.element.id) { index, signal in
                    HStack(spacing: 9) {
                        Rectangle()
                            .fill(signal.color(theme))
                            .frame(width: 5, height: 5)
                        Text(signal.title)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(theme.ink)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(signal.detail)
                            .font(.system(size: 9, weight: .medium,
                                          design: .monospaced))
                            .foregroundColor(theme.secondary)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 7)
                    if index < visibleSignals.count - 1 {
                        Rectangle()
                            .fill(theme.rule)
                            .frame(height: 1)
                    }
                }
            }
            .overlay(
                Rectangle()
                    .fill(theme.rule)
                    .frame(height: 1),
                alignment: .top
            )
            .overlay(
                Rectangle()
                    .fill(theme.rule)
                    .frame(height: 1),
                alignment: .bottom
            )
        }
    }

    private var actionBar: some View {
        HStack(spacing: 2) {
            HorizonAction(
                symbol: "arrow.clockwise",
                title: syncing ? L("SYNCING", "同步中") : L("REFRESH", "刷新"),
                theme: theme,
                isBusy: syncing
            ) {
                beginRefresh()
            }
            HorizonAction(symbol: "externaldrive.connected.to.line.below",
                          title: "MAGPIE", theme: theme) {
                model.onOpenMagpie()
            }
            if let provider = selectedProvider {
                HorizonAction(symbol: "scope",
                              title: L("DETAIL", "详情"), theme: theme) {
                    navigate(.provider(provider.id))
                }
            }
            HorizonAction(symbol: "clock",
                          title: L("HISTORY", "历史"), theme: theme) {
                navigate(.history)
            }
            HorizonAction(symbol: "slider.horizontal.3",
                          title: L("DISPLAY", "显示"), theme: theme) {
                navigate(.settings)
            }
            Spacer(minLength: 0)
            HorizonAction(symbol: "square.and.arrow.up",
                          title: L("EXPORT", "导出"), theme: theme) {
                model.onExportReport()
            }
        }
        .overlay(
            Rectangle()
                .fill(theme.rule)
                .frame(height: 1),
            alignment: .top
        )
        .overlay(
            Rectangle()
                .fill(theme.rule)
                .frame(height: 1),
            alignment: .bottom
        )
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text(previewMaterial
                ? L("SYNTHETIC PREVIEW / NOT LIVE ACCOUNT DATA",
                    "模拟预览 / 非真实账户读数")
                : L("LIVE READINGS / STALE DATA IS LABELLED",
                    "真实读数 / 旧数据明确标注"))
                .foregroundColor(previewMaterial ? theme.warning : theme.tertiary)
            Spacer(minLength: 4)
            Text(updatedStamp)
                .foregroundColor(theme.tertiary)
        }
        .font(.system(size: 8.5, weight: .medium, design: .monospaced))
        .lineLimit(1)
        .frame(height: 11)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("No agents in view", "没有可见代理"))
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(theme.ink)
            Text(L("Restore providers in Display. Their data and Touch Bar order are unchanged.",
                   "到「显示」里恢复供应商；数据和 Touch Bar 顺序不会被修改。"))
                .font(.system(size: 11))
                .foregroundColor(theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 28)
    }

    private var updatedStamp: String {
        guard let at = data.updatedAt else { return L("NOT UPDATED", "尚未更新") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: at)
    }

    private var pace: HorizonPace {
        let values = Array(data.recentTokens.suffix(7))
        guard let today = values.last else {
            return HorizonPace(ratio: nil, label: L("NO BASE", "无基线"),
                               tone: .neutral)
        }
        let previous = values.dropLast()
        guard previous.count >= 3 else {
            return HorizonPace(ratio: nil, label: L("BUILDING", "积累中"),
                               tone: .neutral)
        }
        let average = Double(previous.reduce(0, +)) / Double(previous.count)
        guard average > 0 else {
            return HorizonPace(ratio: nil, label: L("NO BASE", "无基线"),
                               tone: .neutral)
        }
        let ratio = Double(today) / average
        if ratio > 1.25 {
            return HorizonPace(ratio: ratio, label: L("SURGE", "偏高"),
                               tone: .warning)
        }
        if ratio >= 0.9 {
            return HorizonPace(ratio: ratio, label: L("STEADY", "平稳"),
                               tone: .calm)
        }
        return HorizonPace(ratio: ratio, label: L("QUIET", "偏低"),
                           tone: .quiet)
    }

    private var signals: [HorizonSignal] {
        var rows: [HorizonSignal] = []
        if !data.gatewayAvailable {
            rows.append(HorizonSignal(
                id: "gateway",
                severity: .critical,
                title: L("Magpie gateway offline", "Magpie 网关离线"),
                detail: data.gatewayNote ?? L("No response", "无响应")
            ))
        }
        for provider in data.providers {
            if provider.availability == .unavailable {
                rows.append(HorizonSignal(
                    id: "\(provider.id)-offline",
                    severity: .critical,
                    title: L("\(provider.name) unavailable", "\(provider.name) 不可用"),
                    detail: provider.note ?? L("No current reading", "当前读数缺失")
                ))
            } else if provider.availability == .stale {
                rows.append(HorizonSignal(
                    id: "\(provider.id)-stale",
                    severity: .warning,
                    title: L("\(provider.name) is cached", "\(provider.name) 为旧数据"),
                    detail: provider.note ?? L("Last good reading", "最后有效读数")
                ))
            }
            if let quota = provider.quotas.min(by: {
                ($0.remainingPercent ?? 101) < ($1.remainingPercent ?? 101)
            }), let percent = quota.remainingPercent, percent <= 20 {
                rows.append(HorizonSignal(
                    id: "\(provider.id)-low",
                    severity: percent <= 10 ? .critical : .warning,
                    title: L("\(provider.horizonName) \(quota.label) is \(percent)%",
                             "\(provider.horizonName) \(quota.label) 剩 \(percent)%"),
                    detail: DashboardFormat.countdown(quota.resetAt)
                ))
            }
        }
        if let reset = nearestReset,
           !rows.contains(where: { $0.id.hasPrefix("\(reset.provider.id)-low") }) {
            rows.append(HorizonSignal(
                id: "reset-\(reset.provider.id)",
                severity: .notice,
                title: L("\(reset.provider.horizonName) resets soon",
                         "\(reset.provider.horizonName) 即将恢复"),
                detail: DashboardFormat.countdown(reset.quota.resetAt)
            ))
        }
        if rows.isEmpty {
            rows.append(HorizonSignal(
                id: "healthy",
                severity: .calm,
                title: L("All quota windows are healthy", "全部额度窗口正常"),
                detail: L("No stale source", "没有旧数据")
            ))
        }
        let rank: (HorizonSeverity) -> Int = {
            switch $0 {
            case .critical: return 0
            case .warning: return 1
            case .notice: return 2
            case .calm: return 3
            }
        }
        return rows.sorted { rank($0.severity) < rank($1.severity) }
    }

    private var nearestReset: (provider: DashboardProvider, quota: DashboardQuota)? {
        let now = Date()
        return data.providers.flatMap { provider in
            provider.quotas.compactMap { quota -> (DashboardProvider, DashboardQuota)? in
                guard let reset = quota.resetAt, reset > now else { return nil }
                return (provider, quota)
            }
        }.min {
            ($0.1.resetAt ?? .distantFuture) < ($1.1.resetAt ?? .distantFuture)
        }.map { (provider: $0.0, quota: $0.1) }
    }

    private func navigate(_ target: ArcadePage) {
        hoveredHeat = nil
        pageScrollOffsets[pageScrollKey(page)] = liveScrollOffset
        restoreScrollOffset = pageScrollOffsets[pageScrollKey(target)] ?? 0
        restoreScrollToken += 1
        if reduceMotion {
            page = target
        } else {
            withAnimation(.easeOut(duration: 0.20)) {
                page = target
            }
        }
    }

    private func pageScrollKey(_ route: ArcadePage) -> String {
        switch route {
        case .overview:
            return "overview"
        case .provider(let id):
            return "provider:\(id)"
        case .history:
            return "history"
        case .settings:
            return "settings"
        }
    }

    private func syncNavigationState() {
        model.horizonNavigationDepth = page == .overview ? 0 : 1
        model.horizonInspectorOpen = inspectedHeat != nil
            && (page == .overview || page == .history)
    }

    private func select(_ id: String) {
        // The provider rail swaps between two structurally different cards.
        // Animating that width change leaves both text stacks composited on
        // screen in AppKit-hosted SwiftUI, so selection is intentionally an
        // atomic swap. Hover and focus feedback remain animated elsewhere.
        selectedID = id
    }

    private func setHistoryRange(_ value: Int) {
        inspectedHeat = nil
        hoveredHeat = nil
        if reduceMotion {
            historyRange = value
        } else {
            withAnimation(.easeOut(duration: 0.16)) {
                historyRange = value
            }
        }
    }

    private func beginRefresh() {
        guard !syncing else { return }
        refreshAttempt += 1
        let attempt = refreshAttempt
        refreshBaseline = model.snapshot.updatedAt
        if reduceMotion {
            syncing = true
        } else {
            withAnimation(.easeOut(duration: 0.16)) { syncing = true }
        }
        model.onRefresh()
        let fallback: TimeInterval = previewMaterial ? 0.8 : 5.0
        DispatchQueue.main.asyncAfter(deadline: .now() + fallback) {
            guard refreshAttempt == attempt else { return }
            finishRefresh()
        }
    }

    private func finishRefresh() {
        guard syncing else { return }
        refreshAttempt += 1
        refreshBaseline = nil
        if reduceMotion {
            syncing = false
        } else {
            withAnimation(.easeOut(duration: 0.16)) { syncing = false }
        }
    }

    @ViewBuilder
    private func providerDetail(_ id: String) -> some View {
        if let provider = data.providers.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 11) {
                    HorizonProviderMark(provider: provider, model: model, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(theme.ink)
                        Text(provider.subtitle)
                            .font(.system(size: 10.5))
                            .foregroundColor(theme.secondary)
                    }
                    Spacer()
                    HorizonStatusWord(provider: provider, theme: theme)
                }
                .padding(.top, 14)

                Rectangle()
                    .fill(theme.rule)
                    .frame(height: 1)

                providerInstrument(provider)

                if !provider.models.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("MODEL CHANNELS", "模型通道"))
                            .font(.system(size: 9, weight: .semibold,
                                          design: .monospaced))
                            .foregroundColor(theme.tertiary)
                        ForEach(provider.models.prefix(5), id: \.id) { row in
                            HStack {
                                Text(DashboardFormat.modelName(row.name))
                                    .font(.system(size: 10.5,
                                                  design: .monospaced))
                                    .foregroundColor(theme.secondary)
                                    .lineLimit(1)
                                Spacer()
                                Text(DashboardFormat.compactTokens(row.tokens))
                                    .font(.system(size: 10.5, weight: .semibold,
                                                  design: .monospaced))
                                    .foregroundColor(theme.ink)
                            }
                            .frame(height: 27)
                            if row.id != provider.models.prefix(5).last?.id {
                                Rectangle().fill(theme.rule).frame(height: 1)
                            }
                        }
                    }
                }

                if let note = provider.note, !note.isEmpty {
                    Text(note)
                        .font(.system(size: 10.5))
                        .foregroundColor(provider.availability == .live
                            ? theme.secondary : theme.warning)
                }

            }
        } else {
            Text(L("This provider is no longer visible.", "这个供应商当前不可见。"))
                .font(.system(size: 12))
                .foregroundColor(theme.secondary)
                .padding(.vertical, 24)
        }
    }

    private var historyPage: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("Usage history", "用量历史"))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(theme.ink)
                Spacer()
                HorizonRangePicker(selection: historyRange, theme: theme) {
                    setHistoryRange($0)
                }
            }
            .padding(.top, 14)
            Rectangle().fill(theme.rule).frame(height: 1)
            HorizonHistoryBars(days: data.heatDays,
                               range: historyRange,
                               selection: $inspectedHeat,
                               hover: $hoveredHeat,
                               theme: theme,
                               showsHoverBubble: true,
                               allowsPointerHover: allowsPointerHover)
                .frame(height: 190)
            let days = DashboardHistoryWindow.visible(data.heatDays,
                                                      range: historyRange)
            historySummary(days)
            signalBand
        }
    }

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Display", "显示"))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(theme.ink)
                Text(L("Menu Bar, panel and Touch Bar keep separate providers and order.",
                       "菜单栏、面板与 Touch Bar 各自保存供应商和顺序。"))
                    .font(.system(size: 10.5))
                    .foregroundColor(theme.secondary)
            }
            .padding(.top, 14)
            Rectangle().fill(theme.rule).frame(height: 1)

            HorizonDisplayDeck(
                model: model,
                theme: theme,
                availableWidth: width - 40
            )
        }
    }
}

private enum HorizonTone {
    case neutral
    case calm
    case quiet
    case warning
}

private struct HorizonPace {
    let ratio: Double?
    let label: String
    let tone: HorizonTone

    func color(_ theme: HorizonTheme) -> Color {
        switch tone {
        case .neutral: return theme.tertiary
        case .calm: return theme.calm
        case .quiet: return theme.secondary
        case .warning: return theme.warning
        }
    }
}

private enum HorizonSeverity {
    case calm
    case notice
    case warning
    case critical

    func color(_ theme: HorizonTheme) -> Color {
        switch self {
        case .calm: return theme.calm
        case .notice: return theme.accent
        case .warning: return theme.warning
        case .critical: return theme.critical
        }
    }
}

private struct HorizonSignal: Identifiable {
    let id: String
    let severity: HorizonSeverity
    let title: String
    let detail: String

    func color(_ theme: HorizonTheme) -> Color {
        severity.color(theme)
    }
}

private struct HorizonTheme {
    let dark: Bool

    var surface: Color {
        dark ? Color(red: 0.039, green: 0.044, blue: 0.047)
             : Color(red: 0.955, green: 0.941, blue: 0.905)
    }
    var dock: Color {
        dark ? Color(red: 0.067, green: 0.074, blue: 0.078)
             : Color(red: 0.985, green: 0.974, blue: 0.947)
    }
    var ink: Color {
        dark ? Color(red: 0.965, green: 0.951, blue: 0.908)
             : Color(red: 0.090, green: 0.094, blue: 0.096)
    }
    var secondary: Color {
        dark ? Color(red: 0.635, green: 0.643, blue: 0.624)
             : Color(red: 0.36, green: 0.36, blue: 0.34)
    }
    var tertiary: Color {
        dark ? Color(red: 0.425, green: 0.439, blue: 0.430)
             : Color(red: 0.50, green: 0.49, blue: 0.46)
    }
    var rule: Color {
        dark ? Color.white.opacity(0.105)
             : Color.black.opacity(0.09)
    }
    var outerEdge: Color {
        dark ? Color.white.opacity(0.14)
             : Color.black.opacity(0.11)
    }
    var hover: Color {
        dark ? Color.white.opacity(0.055)
             : Color.black.opacity(0.045)
    }
    var accent: Color {
        dark ? Color(red: 0.985, green: 0.690, blue: 0.260)
             : Color(red: 0.742, green: 0.360, blue: 0.060)
    }
    var warm: Color {
        dark ? Color(red: 0.920, green: 0.790, blue: 0.560)
             : Color(red: 0.620, green: 0.420, blue: 0.145)
    }
    var critical: Color {
        dark ? Color(red: 1.0, green: 0.413, blue: 0.365)
             : Color(red: 0.75, green: 0.13, blue: 0.11)
    }
    var warning: Color {
        dark ? Color(red: 1.0, green: 0.690, blue: 0.270)
             : Color(red: 0.72, green: 0.39, blue: 0.00)
    }
    var calm: Color {
        dark ? Color(red: 0.55, green: 0.84, blue: 0.67)
             : Color(red: 0.05, green: 0.48, blue: 0.28)
    }
}

private struct HorizonPressStyle: ButtonStyle {
    let hover: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Rectangle().fill(configuration.isPressed ? hover : Color.clear)
            )
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1),
                       value: configuration.isPressed)
    }
}

private struct HorizonMark: View {
    let theme: HorizonTheme

    private let rows = [
        "11110",
        "10001",
        "10001",
        "10101",
        "10010",
        "10001",
        "01110",
        "00011",
    ]

    var body: some View {
        GeometryReader { _ in
            ForEach(Array(rows.enumerated()), id: \.offset) { row, bits in
                ForEach(Array(bits.enumerated()), id: \.offset) { column, bit in
                    if bit == "1" {
                        Rectangle()
                            .fill(row >= 6 ? theme.accent : theme.ink)
                            .frame(width: 2, height: 2)
                            .position(x: CGFloat(column) * 2.7 + 1,
                                      y: CGFloat(row) * 2.7 + 1)
                    }
                }
            }
        }
        .frame(width: 14, height: 22)
        .accessibilityHidden(true)
    }
}

private struct HorizonLiveDot: View {
    let active: Bool
    let theme: HorizonTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        ZStack {
            if active {
                Rectangle()
                    .stroke((active ? theme.calm : theme.critical).opacity(0.35),
                            lineWidth: 1)
                    .frame(width: 7, height: 7)
                    .scaleEffect(pulse ? 2.0 : 0.9)
                    .opacity(pulse ? 0 : 1)
            }
            Rectangle()
                .fill(active ? theme.calm : theme.critical)
                .frame(width: 5, height: 5)
        }
        .frame(width: 11, height: 11)
        .onAppear {
            guard active, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

private struct HorizonIconButton: View {
    let symbol: String
    let theme: HorizonTheme
    let help: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(hovering ? theme.ink : theme.secondary)
                .frame(width: 29, height: 27)
                .background(
                    Rectangle().fill(hovering ? theme.hover : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(HorizonPressStyle(hover: theme.hover))
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                   value: hovering)
        .help(help)
        .accessibilityLabel(Text(help))
    }
}

private struct HorizonSurfaceTab: View {
    let item: DisplaySurface
    let active: Bool
    let theme: HorizonTheme
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(item.title)
                    .font(.system(size: 10.5,
                                  weight: active ? .semibold : .medium))
                    .foregroundColor(active || hovering
                        ? theme.ink : theme.tertiary)
                Rectangle()
                    .fill(active
                        ? theme.accent
                        : (hovering ? theme.secondary.opacity(0.32)
                            : Color.clear))
                    .frame(height: 2)
            }
            .padding(.horizontal, 9)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                   value: hovering)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct HorizonStatusWord: View {
    let provider: DashboardProvider
    let theme: HorizonTheme

    var body: some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(color)
                .frame(width: 4, height: 4)
            Text(provider.availability.title.uppercased())
                .font(.system(size: 8, weight: .semibold,
                              design: .monospaced))
                .tracking(0.45)
                .foregroundColor(color)
                .lineLimit(1)
        }
    }

    private var color: Color {
        switch provider.availability {
        case .live: return provider.remainingIsLow ? theme.warning : theme.calm
        case .stale: return theme.warning
        case .empty: return theme.tertiary
        case .unavailable: return theme.critical
        }
    }
}

private struct HorizonFocusHeader: View {
    let provider: DashboardProvider
    let model: UsagePanelModel
    let theme: HorizonTheme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownProvider: DashboardProvider
    @State private var outgoingProvider: DashboardProvider?
    @State private var handoff: CGFloat = 1
    @State private var generation = 0

    init(provider: DashboardProvider,
         model: UsagePanelModel,
         theme: HorizonTheme) {
        self.provider = provider
        self.model = model
        self.theme = theme
        _shownProvider = State(initialValue: provider)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let outgoingProvider {
                content(outgoingProvider)
                    .opacity(Double(1 - handoff))
                    .offset(x: -3 * handoff)
                    .scaleEffect(1.008 - 0.008 * handoff,
                                 anchor: .leading)
                    .accessibilityHidden(true)
            }

            content(shownProvider)
                .opacity(Double(handoff))
                .offset(x: 6 * (1 - handoff))
                .scaleEffect(0.985 + 0.015 * handoff,
                             anchor: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: provider) { next in
            guard next.id != shownProvider.id else {
                shownProvider = next
                return
            }

            generation += 1
            let token = generation
            outgoingProvider = shownProvider
            shownProvider = next

            if reduceMotion {
                outgoingProvider = nil
                handoff = 1
            } else {
                handoff = 0
                DispatchQueue.main.async {
                    withAnimation(.spring(response: 0.34,
                                          dampingFraction: 0.88)) {
                        handoff = 1
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) {
                    guard generation == token else { return }
                    outgoingProvider = nil
                    handoff = 1
                }
            }
        }
    }

    private func content(_ value: DashboardProvider) -> some View {
        HStack(alignment: .top, spacing: 11) {
            HorizonProviderMark(provider: value, model: model, size: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(value.name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(theme.ink)
                        .lineLimit(1)
                    HorizonStatusWord(provider: value, theme: theme)
                }
                Text(subtitle(for: value))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(theme.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 10)

            if let modelName = value.models.first?.name {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(L("ACTIVE MODEL", "当前模型"))
                        .font(.system(size: 8, weight: .semibold,
                                      design: .monospaced))
                        .tracking(0.6)
                        .foregroundColor(theme.tertiary)
                    Text(DashboardFormat.modelName(modelName))
                        .font(.system(size: 10.5, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
    }

    private func subtitle(for value: DashboardProvider) -> String {
        switch value.kind {
        case .credits, .mixed:
            if value.leadingQuota != nil {
                return value.subtitle
                    .components(separatedBy: " · ")
                    .first ?? value.subtitle
            }
        case .rollingQuota, .balance, .usage:
            break
        }
        return value.subtitle
    }
}

private struct HorizonProviderMark: View {
    let provider: DashboardProvider
    let model: UsagePanelModel
    var size: CGFloat = 26

    var body: some View {
        Group {
            if let asset = provider.logoAsset, let image = model.icon(asset) {
                if asset == "kimi-logo-mark" {
                    RoundedRectangle(cornerRadius: size * 0.24,
                                     style: .continuous)
                        .fill(Color(red: 0.035, green: 0.040, blue: 0.048))
                        .overlay(
                            Image(nsImage: image)
                                .resizable()
                                .frame(width: size * 0.76,
                                       height: size * 0.76)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.24,
                                             style: .continuous)
                                .strokeBorder(Color.white.opacity(0.15),
                                              lineWidth: 0.7)
                        )
                        .frame(width: size, height: size)
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: size, height: size)
                }
            } else {
                RoundedRectangle(cornerRadius: size * 0.24,
                                 style: .continuous)
                    .fill(provider.tone.color(dark: true).opacity(0.15))
                    .overlay(
                        Image(systemName: provider.fallbackSymbol)
                            .font(.system(size: size * 0.43,
                                          weight: .medium))
                            .foregroundColor(provider.tone.color(dark: true))
                    )
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct HorizonDotPercent: View {
    let value: Int
    let height: CGFloat
    let color: Color
    let theme: HorizonTheme

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 7) {
            let text = value < 10 ? "0\(value)" : "\(value)"
            HorizonDotFigure(text: text, height: height, color: color)
                .frame(width: HorizonDotFigure.width(text: text,
                                                     height: height),
                       height: height)
            VStack(alignment: .leading, spacing: 2) {
                Text("%")
                    .font(.system(size: max(16, height * 0.31),
                                  weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text(L("LEFT", "剩余"))
                    .font(.system(size: 7.5, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.4)
                    .foregroundColor(theme.tertiary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.bottom, 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("\(value) percent left",
                                   "剩余 \(value)%")))
    }
}

private struct HorizonDotFigure: View {
    let text: String
    let height: CGFloat
    let color: Color

    private static let glyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
        "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "10000", "11110", "00001", "00001", "11110"],
        "6": ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
        "¥": ["10001", "10001", "01010", "00100", "11111", "00100", "00100"],
        "$": ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
        ".": ["00000", "00000", "00000", "00000", "00000", "00110", "00110"],
        ",": ["00000", "00000", "00000", "00000", "00110", "00110", "00100"],
        " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
        "—": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    ]

    static func supports(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { glyphs[$0] != nil }
    }

    static func width(text: String, height: CGFloat) -> CGFloat {
        let dot = max(1, height / 7)
        let gap = max(1, dot * 0.23)
        let chars = Array(text)
        let columns = chars.reduce(0) { sum, character in
            sum + (glyphs[character]?.first?.count ?? 2)
        } + max(0, chars.count - 1)
        return max(1, CGFloat(columns) * (dot + gap) - gap)
    }

    private struct Pixels: Shape {
        let text: String
        let height: CGFloat

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let chars = Array(text)
            let dot = max(1, height / 7)
            let gap = max(1, dot * 0.23)
            var column = 0
            for (index, character) in chars.enumerated() {
                let rows = HorizonDotFigure.glyphs[character]
                    ?? HorizonDotFigure.glyphs["0"]!
                let glyphWidth = rows.first?.count ?? 5
                for (row, bits) in rows.enumerated() {
                    for (position, bit) in bits.enumerated() where bit == "1" {
                        path.addRect(CGRect(
                            x: rect.minX + CGFloat(column + position) * (dot + gap),
                            y: rect.minY + CGFloat(row) * (dot + gap),
                            width: dot,
                            height: dot
                        ))
                    }
                }
                column += glyphWidth
                if index < chars.count - 1 { column += 1 }
            }
            return path
        }
    }

    var body: some View {
        let dot = max(1, height / 7)
        let gap = max(1, dot * 0.23)
        Pixels(text: text, height: height)
            .fill(color)
            .frame(width: Self.width(text: text, height: height),
                   height: dot * 7 + gap * 6,
                   alignment: .topLeading)
            .clipped()
            .accessibilityLabel(Text(text))
    }
}

private struct HorizonQuotaTrack: View {
    let percent: Int?
    let tint: Color
    let theme: HorizonTheme
    let segments: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealedFilled = 0

    var body: some View {
        let filled = percent.map {
            Int(round(Double(max(0, min(100, $0))) / 100 * Double(segments)))
        } ?? 0
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(index < revealedFilled
                        ? tint.opacity(index == filled - 1 ? 1 : 0.82)
                        : theme.rule.opacity(0.62))
                    .frame(maxWidth: .infinity)
                    .animation(
                        reduceMotion
                            ? nil
                            : .easeOut(duration: 0.16)
                                .delay(Double(index) * 0.009),
                        value: revealedFilled
                    )
            }
        }
        .frame(height: 5)
        .onAppear {
            reveal(filled)
        }
        .onChange(of: filled) { next in
            reveal(next)
        }
        .accessibilityLabel(percent.map {
            Text(L("\($0) percent left", "剩余 \($0)%"))
        } ?? Text(L("Quota unknown", "额度未知")))
    }

    private func reveal(_ target: Int) {
        if reduceMotion {
            revealedFilled = target
        } else {
            revealedFilled = 0
            withAnimation(.easeOut(duration: 0.28).delay(0.04)) {
                revealedFilled = target
            }
        }
    }
}

private enum HorizonInteractionFeedback {
    static func selection() {
        guard NSApp?.isActive == true else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(
            .alignment,
            performanceTime: .now
        )
    }
}

private struct HorizonTrace: View {
    let values: [Int64]
    let labels: [String]
    let tint: Color
    let theme: HorizonTheme
    let revealed: Bool
    @Binding var hoveredIndex: Int?
    @Binding var pinnedIndex: Int?
    let allowsPointerHover: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pinPulseExpanded = true

    private var activeIndex: Int? {
        let candidate = hoveredIndex ?? pinnedIndex
        guard let candidate, values.indices.contains(candidate) else {
            return nil
        }
        return candidate
    }

    var body: some View {
        GeometryReader { proxy in
            if values.count >= 2 {
                let peak = max(values.max() ?? 1, 1)
                let points = values.enumerated().map { index, value -> CGPoint in
                    let x = proxy.size.width * CGFloat(index)
                        / CGFloat(values.count - 1)
                    let ratio = CGFloat(max(0, value)) / CGFloat(peak)
                    let y = proxy.size.height - 3
                        - ratio * (proxy.size.height - 7)
                    return CGPoint(x: x, y: y)
                }
                let line = smoothPath(points: points,
                                      maxY: proxy.size.height)
                let area = smoothAreaPath(points: points,
                                          maxY: proxy.size.height)
                area
                    .fill(
                        LinearGradient(colors: [tint.opacity(0.20), .clear],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .opacity(revealed ? 1 : 0)
                line
                    .trim(from: 0, to: revealed ? 1 : 0)
                    .stroke(tint, style: StrokeStyle(lineWidth: 1.45,
                                                    lineCap: .round,
                                                    lineJoin: .round))
                if let activeIndex {
                    Rectangle()
                        .fill(tint.opacity(0.34))
                        .frame(width: 1, height: proxy.size.height)
                        .position(x: points[activeIndex].x,
                                  y: proxy.size.height / 2)
                        .opacity(revealed ? 1 : 0)
                        .transition(.opacity)
                }
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    Rectangle()
                        .fill(tint.opacity(
                            index == activeIndex || index == points.count - 1
                                ? 1
                                : 0.48
                        ))
                        .frame(
                            width: index == activeIndex
                                ? 5
                                : (index == points.count - 1 ? 4 : 1.7),
                            height: index == activeIndex
                                ? 5
                                : (index == points.count - 1 ? 4 : 1.7)
                        )
                        .position(point)
                        .opacity(revealed ? 1 : 0)
                }
                if let activeIndex {
                    Rectangle()
                        .stroke(tint.opacity(0.28), lineWidth: 1)
                        .frame(width: 10, height: 10)
                        .position(points[activeIndex])
                        .opacity(revealed ? 1 : 0)
                        .transition(.opacity)
                    if pinnedIndex == activeIndex {
                        Circle()
                            .stroke(tint.opacity(pinPulseExpanded ? 0 : 0.46),
                                    lineWidth: 1)
                            .frame(width: 12, height: 12)
                            .scaleEffect(pinPulseExpanded ? 1.95 : 0.82)
                            .position(points[activeIndex])
                            .opacity(revealed ? 1 : 0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                ForEach(values.indices, id: \.self) { index in
                    let spacing = proxy.size.width
                        / CGFloat(max(1, values.count - 1))
                    let hitWidth = max(5, spacing)
                    let center = min(max(points[index].x, hitWidth / 2),
                                     max(hitWidth / 2,
                                         proxy.size.width - hitWidth / 2))
                    Button {
                        HorizonInteractionFeedback.selection()
                        if pinnedIndex == index {
                            pinnedIndex = nil
                        } else {
                            pinnedIndex = index
                            if reduceMotion {
                                pinPulseExpanded = true
                            } else {
                                pinPulseExpanded = false
                                DispatchQueue.main.async {
                                    withAnimation(.easeOut(duration: 0.34)) {
                                        pinPulseExpanded = true
                                    }
                                }
                            }
                        }
                    } label: {
                        Rectangle()
                            .fill(Color.clear)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(width: hitWidth,
                           height: max(18, proxy.size.height))
                    .position(x: center, y: proxy.size.height / 2)
                    .onHover { inside in
                        guard allowsPointerHover else { return }
                        if inside {
                            hoveredIndex = index
                        } else if hoveredIndex == index {
                            hoveredIndex = nil
                        }
                    }
                    .help(helpText(at: index))
                    .accessibilityLabel(Text(accessibilityText(at: index)))
                    .accessibilityHint(Text(L(
                        "Click to pin or unpin this daily sample",
                        "点击锁定或取消这一个按日样本"
                    )))
                    .accessibilityAddTraits(
                        pinnedIndex == index ? .isSelected : []
                    )
                }
            } else {
                Rectangle()
                    .fill(theme.rule)
                    .frame(height: 1)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                   value: activeIndex)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(L("Seven-day token trend",
                                   "七日 Token 趋势")))
    }

    private func sampleLabel(at index: Int) -> String {
        guard labels.count == values.count else {
            return L("SAMPLE \(index + 1)", "第 \(index + 1) 个样本")
        }
        let raw = labels[index]
        return raw.count >= 10 ? String(raw.dropFirst(5)) : raw
    }

    private func helpText(at index: Int) -> String {
        "\(sampleLabel(at: index)) · "
            + "\(DashboardFormat.compactTokens(values[index])) TOKENS"
            + L(" · hover to scan; click to pin",
                " · 扫过查看，点击锁定")
    }

    private func accessibilityText(at index: Int) -> String {
        "\(sampleLabel(at: index)) · "
            + "\(DashboardFormat.compactTokens(values[index])) TOKENS"
    }

    private func smoothPath(points: [CGPoint], maxY: CGFloat) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last,
                  points.count > 1 else { return }
            path.move(to: first)
            for index in 0..<(points.count - 1) {
                let before = points[max(0, index - 1)]
                let current = points[index]
                let next = points[index + 1]
                let after = points[min(points.count - 1, index + 2)]
                let firstControl = CGPoint(
                    x: current.x + (next.x - before.x) / 6,
                    y: min(max(0, current.y + (next.y - before.y) / 6), maxY)
                )
                let secondControl = CGPoint(
                    x: next.x - (after.x - current.x) / 6,
                    y: min(max(0, next.y - (after.y - current.y) / 6), maxY)
                )
                path.addCurve(to: next,
                              control1: firstControl,
                              control2: secondControl)
            }
            path.addLine(to: CGPoint(x: last.x, y: last.y))
        }
    }

    private func smoothAreaPath(points: [CGPoint], maxY: CGFloat) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last,
                  points.count > 1 else { return }
            path.move(to: CGPoint(x: first.x, y: maxY))
            path.addLine(to: first)
            for index in 0..<(points.count - 1) {
                let before = points[max(0, index - 1)]
                let current = points[index]
                let next = points[index + 1]
                let after = points[min(points.count - 1, index + 2)]
                let firstControl = CGPoint(
                    x: current.x + (next.x - before.x) / 6,
                    y: min(max(0, current.y + (next.y - before.y) / 6), maxY)
                )
                let secondControl = CGPoint(
                    x: next.x - (after.x - current.x) / 6,
                    y: min(max(0, next.y - (after.y - current.y) / 6), maxY)
                )
                path.addCurve(to: next,
                              control1: firstControl,
                              control2: secondControl)
            }
            path.addLine(to: CGPoint(x: last.x, y: maxY))
            path.closeSubpath()
        }
    }
}

private struct HorizonFactRibbon: View {
    let provider: DashboardProvider
    let data: DashboardSnapshotPresentation
    let theme: HorizonTheme
    let compact: Bool
    let openDetails: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                fact(L("AGENT TODAY", "该代理今日"),
                     DashboardFormat.compactTokens(provider.todayTokens))
                fact(L("SESSIONS", "会话"),
                     data.todaySessions.map(String.init) ?? "—")
                if !compact {
                    fact(L("ALERTS", "关注"), "\(data.attentionCount)")
                }
                fact(L("UPDATED", "更新"), DashboardFormat.age(data.updatedAt))
            }

            HorizonModelUsage(provider: provider,
                              theme: theme,
                              compact: compact,
                              openDetails: openDetails)
        }
        .padding(.top, 9)
        .overlay(
            Rectangle()
                .fill(theme.rule)
                .frame(height: 1),
            alignment: .top
        )
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 7.5, weight: .semibold,
                              design: .monospaced))
                .tracking(0.35)
                .foregroundColor(theme.tertiary)
            Text(value)
                .font(.system(size: 10, weight: .medium,
                              design: .monospaced))
                .foregroundColor(theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HorizonModelUsage: View {
    let provider: DashboardProvider
    let theme: HorizonTheme
    let compact: Bool
    let openDetails: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsAllModels = false

    private var limit: Int { compact ? 4 : 6 }
    private var visibleModels: [DashboardModelRow] {
        showsAllModels
            ? provider.models
            : Array(provider.models.prefix(limit))
    }

    private var hiddenModels: [DashboardModelRow] {
        Array(provider.models.dropFirst(limit))
    }

    private var hiddenTokens: Int64 {
        hiddenModels.reduce(0) { $0 + max(0, $1.tokens) }
    }

    private var displayNames: [String: String] {
        let grouped = Dictionary(grouping: provider.models) {
            DashboardFormat.modelName($0.name)
        }
        return provider.models.reduce(into: [:]) { names, row in
            let base = DashboardFormat.modelName(row.name)
            guard (grouped[base]?.count ?? 0) > 1 else {
                names[row.id] = base
                return
            }
            let suffix: String
            if row.name.hasPrefix(base) {
                suffix = String(row.name.dropFirst(base.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: "-/ "))
            } else {
                suffix = ""
            }
            names[row.id] = suffix.isEmpty
                ? base
                : "\(base) · \(suffix)"
        }
    }

    private var totalTokens: Double {
        provider.models.reduce(0) {
            $0 + Double(max(0, $1.tokens))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(theme.rule)
                .frame(height: 1)
                .padding(.top, 8)

            HStack {
                Text(L("MODEL USAGE", "模型用量"))
                Spacer()
                Text(L("TODAY TOKENS", "今日 TOKENS"))
            }
            .font(.system(size: 7.2, weight: .semibold,
                          design: .monospaced))
            .foregroundColor(theme.tertiary)
            .padding(.top, 7)
            .padding(.bottom, 4)

            if visibleModels.isEmpty {
                HStack {
                    Text(L("No model breakdown", "暂无按模型数据"))
                    Spacer()
                    Text("—")
                }
                .font(.system(size: 9.5, weight: .medium,
                              design: .monospaced))
                .foregroundColor(theme.secondary)
                .frame(height: 19)
            } else {
                ForEach(Array(visibleModels.enumerated()),
                        id: \.element.id) { index, row in
                    HorizonModelUsageRow(
                        row: row,
                        displayName: displayNames[row.id]
                            ?? DashboardFormat.modelName(row.name),
                        share: totalTokens > 0
                            ? min(1, Double(max(0, row.tokens)) / totalTokens)
                            : 0,
                        tint: provider.tone.color(dark: theme.dark),
                        theme: theme,
                        index: index,
                        openDetails: openDetails
                    )
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .offset(y: -4)),
                            removal: .opacity
                        )
                    )
                }

                if !hiddenModels.isEmpty {
                    HorizonModelOverflowButton(
                        hiddenCount: hiddenModels.count,
                        hiddenTokens: hiddenTokens,
                        expanded: showsAllModels,
                        theme: theme,
                        reduceMotion: reduceMotion
                    ) {
                        if reduceMotion {
                            showsAllModels.toggle()
                        } else {
                            withAnimation(.easeOut(duration: 0.22)) {
                                showsAllModels.toggle()
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: provider.id) { _ in
            showsAllModels = false
        }
    }
}

private struct HorizonModelOverflowButton: View {
    let hiddenCount: Int
    let hiddenTokens: Int64
    let expanded: Bool
    let theme: HorizonTheme
    let reduceMotion: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(expanded
                    ? L("Collapse model list", "收起模型列表")
                    : L("\(hiddenCount) more models", "其余 \(hiddenCount) 个模型"))
                Spacer(minLength: 4)
                Text(expanded
                    ? L("COLLAPSE", "收起")
                    : DashboardFormat.compactTokens(hiddenTokens))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
                    .rotationEffect(.degrees(expanded ? 180 : 0))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18),
                               value: expanded)
            }
            .font(.system(size: 9, weight: .medium,
                          design: .monospaced))
            .foregroundColor(hovering ? theme.secondary : theme.tertiary)
            .padding(.horizontal, 4)
            .frame(height: 23)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(hovering ? theme.hover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(HorizonPressStyle(hover: theme.hover))
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                   value: hovering)
        .help(expanded
            ? L("Collapse additional model usage", "收起其余模型用量")
            : L("Show all model usage", "展开查看全部模型用量"))
        .accessibilityLabel(Text(expanded
            ? L("Collapse model list", "收起模型列表")
            : L("\(hiddenCount) more models", "其余 \(hiddenCount) 个模型")))
        .accessibilityAddTraits(expanded ? .isSelected : [])
    }
}

private struct HorizonModelUsageRow: View {
    let row: DashboardModelRow
    let displayName: String
    let share: Double
    let tint: Color
    let theme: HorizonTheme
    let index: Int
    let openDetails: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @State private var revealed = false
    @State private var appeared = false

    var body: some View {
        Button(action: openDetails) {
            VStack(spacing: 4) {
                HStack(spacing: 7) {
                    Rectangle()
                        .fill(tint)
                        .frame(width: 4, height: 4)
                        .scaleEffect(hovering && !reduceMotion ? 1.35 : 1)
                    Text(displayName)
                        .font(.system(size: 9.7, weight: .regular,
                                      design: .monospaced))
                        .foregroundColor(hovering ? theme.ink : theme.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Spacer(minLength: 8)
                    Text(DashboardFormat.compactTokens(row.tokens))
                        .font(.system(size: 9.7, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(theme.ink)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 6.5, weight: .bold))
                        .foregroundColor(theme.tertiary)
                        .frame(width: 7)
                        .opacity(hovering ? 1 : 0)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(theme.rule.opacity(0.55))
                        Capsule()
                            .fill(tint.opacity(hovering ? 0.95 : 0.62))
                            .frame(width: max(2, proxy.size.width
                                * CGFloat(min(max(share, 0), 1))))
                            .scaleEffect(x: revealed ? 1 : 0,
                                         y: 1,
                                         anchor: .leading)
                    }
                }
                .frame(height: 2)
            }
            .padding(.horizontal, 4)
            .frame(height: 27)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(hovering ? theme.hover : Color.clear)
            )
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(HorizonPressStyle(hover: theme.hover))
        .onHover { hovering = $0 }
        .onAppear {
            if reduceMotion {
                revealed = true
                appeared = true
            } else {
                withAnimation(.easeOut(duration: 0.38)
                    .delay(Double(min(index, 7)) * 0.035)) {
                    revealed = true
                    appeared = true
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                   value: hovering)
        .help(L("Open provider details", "查看供应商详情"))
        .accessibilityHint(Text(L("Opens quota, model and reset details",
                                  "打开额度、模型与重置详情")))
    }
}

private struct HorizonDisplayDeck: View {
    @ObservedObject var model: UsagePanelModel
    let theme: HorizonTheme
    let availableWidth: CGFloat

    @ObservedObject private var publisher = DisplayConfigPublisher.shared
    @State private var surface: DisplaySurface = .touchBar
    @State private var dragging: String?

    private var config: DisplayConfig { DisplayConfig.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(DisplaySurface.allCases, id: \.self) { item in
                    let active = surface == item
                    HorizonSurfaceTab(item: item,
                                      active: active,
                                      theme: theme) {
                        withAnimation(.easeOut(duration: 0.16)) {
                            surface = item
                        }
                    }
                }
                Spacer(minLength: 8)
                Text(L("\(config.visibleProviders(surface).count) visible",
                       "\(config.visibleProviders(surface).count) 个显示"))
                    .font(.system(size: 8.5, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.tertiary)
            }
            .overlay(
                Rectangle()
                    .fill(theme.rule)
                    .frame(height: 1)
                    .padding(.top, 31),
                alignment: .top
            )

            surfacePreview

            VStack(spacing: 0) {
                ForEach(orderedIDs, id: \.self) { id in
                    row(id)
                    Rectangle()
                        .fill(theme.rule.opacity(0.7))
                        .frame(height: 1)
                }
            }

            Text(L("Hiding changes only this surface. Readings and Magpie configuration are kept.",
                   "隐藏只影响当前区域；读数保留，也不改写 Magpie 配置。"))
                .font(.system(size: 9.5))
                .foregroundColor(theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var surfacePreview: some View {
        Group {
            switch surface {
            case .touchBar:
                let providers = config.visibleProviders(.touchBar)
                    .compactMap { TouchBarProviderKind(configID: $0) }
                let stripWidth = TouchBarStripView.stripWidth(for: providers.count)
                let scale = min(1, availableWidth
                    / max(1, stripWidth + 12))
                let height = TouchBarStripView.viewHeight * scale
                HStack {
                    TouchBarPreview(
                        feed: model.displayFeed,
                        providers: providers,
                        revision: publisher.version
                    )
                    .frame(width: stripWidth,
                           height: TouchBarStripView.viewHeight)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: stripWidth * scale,
                           height: height,
                           alignment: .topLeading)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity,
                       minHeight: max(38, height + 12),
                       alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 11,
                                     style: .continuous)
                        .fill(Color.black)
                )
            case .menuBar:
                HStack(spacing: 12) {
                    ForEach(menuBarItems, id: \.id) { item in
                        HStack(spacing: 4) {
                            providerIcon(item.id, file: item.logo, size: 13)
                            Text(item.label)
                                .font(.system(size: 9, weight: .semibold,
                                              design: .monospaced))
                                .foregroundColor(theme.ink)
                }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 40,
                       alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 11,
                                     style: .continuous)
                        .fill(theme.dock)
                )
            case .panel:
                HStack(spacing: 9) {
                    ForEach(panelPreviewProviders.prefix(6)) { provider in
                        HorizonProviderMark(provider: provider,
                                            model: model,
                                            size: 22)
                    }
                    Spacer(minLength: 4)
                    Text(L("Quiet Horizon", "静默地平线"))
                        .font(.system(size: 10, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.secondary)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 44,
                       alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 11,
                                     style: .continuous)
                        .fill(theme.dock)
                )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(theme.rule, lineWidth: 0.7)
        )
    }

    private var menuBarItems: [(id: String, logo: String?, label: String)] {
        config.visibleProviders(.menuBar).compactMap { id in
            guard let info = ProviderCatalog.info(id) else { return nil }
            let metrics = config.metrics(id, .menuBar)
            let value: String
            if metrics.contains(.balance),
               let provider = dashboardProvider(id),
               let balance = provider.balanceText {
                value = balance
            } else if metrics.contains(.windowRemaining),
                      let percent = dashboardProvider(id)?.leadingQuota?.remainingPercent {
                value = "\(percent)%"
            } else if metrics.contains(.todayTokens),
                      let tokens = dashboardProvider(id)?.todayTokens {
                value = DashboardFormat.compactTokens(tokens)
            } else {
                value = "—"
            }
            return (id: id, logo: info.logoFile,
                    label: "\(info.title) \(value)")
        }
    }

    private var panelPreviewProviders: [DashboardProvider] {
        let ids = config.visibleProviders(.panel)
        return ids.compactMap(dashboardProvider)
    }

    private var orderedIDs: [String] {
        ProviderCatalog.all.map(\.id).sorted {
            let lhs = config.entry($0, surface).order
            let rhs = config.entry($1, surface).order
            return lhs == rhs ? $0 < $1 : lhs < rhs
        }
    }

    private func row(_ id: String) -> some View {
        let entry = config.entry(id, surface)
        let info = ProviderCatalog.info(id)
        let state = providerState(id)
        return HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(theme.tertiary)
                .frame(width: 17, height: 30)
                .contentShape(Rectangle())
                .onDrag {
                    dragging = id
                    return NSItemProvider(object: id as NSString)
                }
                .help(L("Drag to reorder", "拖动排序"))

            providerIcon(id, file: info?.logoFile, size: 17)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(providerTitle(id))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(entry.enabled ? theme.ink
                                                       : theme.tertiary)
                        .lineLimit(1)
                    if model.magpieConfigured.contains(id) {
                        Rectangle()
                            .fill(theme.calm)
                            .frame(width: 4, height: 4)
                            .help(L("Configured in Magpie", "Magpie 已配置"))
                    }
                }
                if let state {
                    Text(state.title)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(state.color)
                }
            }

            Spacer(minLength: 3)

            if surface != .panel {
                metricChips(id, enabled: entry.enabled)
            }

            Button {
                config.setEnabled(id, surface, !entry.enabled)
            } label: {
                Text(entry.enabled ? L("ON", "显示") : L("OFF", "隐藏"))
                    .font(.system(size: 8.2, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.25)
                    .foregroundColor(entry.enabled
                        ? (theme.dark ? theme.surface : theme.surface)
                        : theme.tertiary)
                    .frame(width: 43, height: 21)
                    .background(
                        Capsule(style: .continuous)
                            .fill(entry.enabled ? theme.ink : theme.rule)
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(entry.enabled
                ? L("Hide on this surface", "在该区域隐藏")
                : L("Show on this surface", "在该区域显示"))
        }
        .frame(height: 40)
        .opacity(entry.enabled ? 1 : 0.62)
        .onDrop(
            of: [.text],
            delegate: HorizonProviderDropDelegate(
                target: id,
                surface: surface,
                dragging: $dragging
            )
        )
    }

    private func metricChips(_ id: String, enabled: Bool) -> some View {
        let selected = config.metrics(id, surface)
        let available = TouchBarProviderKind(configID: id)?
            .availableMetrics ?? []
        return HStack(spacing: 3) {
            ForEach(available, id: \.self) { metric in
                let active = selected.contains(metric)
                Button {
                    var next = selected
                    if active {
                        next.removeAll { $0 == metric }
                    } else {
                        next.append(metric)
                    }
                    config.setMetrics(id, surface, next)
                } label: {
                    Text(metric.shortTitle)
                        .font(.system(size: 8.7, weight: .medium))
                        .foregroundColor(active ? theme.ink : theme.tertiary)
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(
                            Capsule(style: .continuous)
                                .fill(active ? theme.hover : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(active ? theme.rule
                                                     : theme.rule.opacity(0.65),
                                              lineWidth: 0.6)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.55)
                .help(metric.title)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func providerIcon(_ id: String, file: String?,
                              size: CGFloat) -> some View {
        Group {
            if let file, let image = model.icon(file) {
                if id == "kimi" {
                    RoundedRectangle(cornerRadius: 4,
                                     style: .continuous)
                        .fill(Color(red: 0.045, green: 0.05, blue: 0.06))
                        .overlay(
                            Image(nsImage: image)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: size * 0.72,
                                       height: size * 0.72)
                        )
                        .frame(width: size, height: size)
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: size, height: size)
                }
            } else {
                RoundedRectangle(cornerRadius: 4,
                                 style: .continuous)
                    .fill(theme.rule)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }

    private func dashboardProvider(_ id: String) -> DashboardProvider? {
        DashboardPresentation.build(model.snapshot).providers
            .first { $0.id == id }
    }

    private func providerTitle(_ id: String) -> String {
        switch id {
        case "qwen": return L("Qwen Token Plan", "千问 Token Plan")
        case "qianfan": return L("Qianfan Token Plan", "千帆 Token Plan")
        case "kimi": return L("Kimi Code", "Kimi Code")
        default: return ProviderCatalog.info(id)?.title ?? id
        }
    }

    private func providerState(_ id: String) -> (title: String, color: Color)? {
        let stale: Bool
        switch id {
        case "codex": stale = model.snapshot.codexStale
        case "kimi": stale = model.snapshot.kimiQuotaStale
        case "qwen": stale = model.snapshot.qwenPlanStale
        case "qianfan": stale = model.snapshot.qianfanQuotaStale
        case "deepseek": stale = model.snapshot.deepSeekStale
        case "magpie": stale = model.snapshot.magpieError != nil
        default: stale = false
        }
        if stale {
            return (L("Cached", "旧数据"), theme.warning)
        }
        guard let provider = dashboardProvider(id) else {
            return (L("No data", "暂无数据"), theme.tertiary)
        }
        if provider.availability == .empty {
            return (L("No data", "暂无数据"), theme.tertiary)
        }
        if provider.availability == .unavailable {
            return (L("Unavailable", "不可用"), theme.critical)
        }
        return nil
    }
}

private struct HorizonProviderDropDelegate: DropDelegate {
    let target: String
    let surface: DisplaySurface
    @Binding var dragging: String?

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target else { return }
        let ids = DisplayConfig.shared.visibleProviders(surface)
        guard ids.contains(dragging),
              let destination = ids.firstIndex(of: target) else {
            return
        }
        DisplayConfig.shared.move(dragging, surface, to: destination)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

private struct HorizonProviderDeck: View {
    let providers: [DashboardProvider]
    let selectedID: String?
    let compact: Bool
    let model: UsagePanelModel
    let theme: HorizonTheme
    let onSelect: (String) -> Void

    var body: some View {
        GeometryReader { proxy in
            let count = max(1, providers.count)
            let gap: CGFloat = 4
            let totalGap = gap * CGFloat(max(0, count - 1))
            let compactSelectedWidth = min(
                184,
                max(164, (proxy.size.width - totalGap) * 0.43)
            )
            let wideSelectedWidth = min(
                192,
                max(180, (proxy.size.width - totalGap) * 0.36)
            )
            let selectedWidth = compact
                ? compactSelectedWidth
                : wideSelectedWidth
            let normalWidth = max(48,
                (proxy.size.width - totalGap - selectedWidth)
                / CGFloat(max(1, count - 1)))

            HStack(spacing: gap) {
                ForEach(providers) { provider in
                    let selected = provider.id == selectedID
                    HorizonProviderKey(
                        provider: provider,
                        selected: selected,
                        compact: compact,
                        model: model,
                        theme: theme
                    ) {
                        if provider.id != selectedID {
                            HorizonInteractionFeedback.selection()
                        }
                        onSelect(provider.id)
                    }
                    // Compact and focused cards are different information
                    // architectures. A stable identity lets AppKit reuse a
                    // stale text layer while their widths change.
                    .id("\(provider.id)-\(selected ? "focused" : "slot")")
                    .frame(width: selected ? selectedWidth : normalWidth,
                           height: compact ? 72 : 78)
                }
            }
        }
        .frame(height: compact ? 72 : 78)
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(theme.dock)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(theme.rule.opacity(0.8), lineWidth: 0.7)
        )
    }
}

private struct HorizonProviderKey: View {
    let provider: DashboardProvider
    let selected: Bool
    let compact: Bool
    let model: UsagePanelModel
    let theme: HorizonTheme
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Group {
                if selected {
                    HStack(spacing: 8) {
                        HorizonProviderMark(provider: provider,
                                            model: model,
                                            size: compact ? 23 : 27)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(provider.horizonName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(theme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                            Text(provider.leadingQuota.map {
                                DashboardFormat.countdown($0.resetAt)
                            } ?? DashboardFormat.age(provider.todayTokens == nil
                                ? nil : Date()))
                                .font(.system(size: 7.8, weight: .medium,
                                              design: .monospaced))
                                .foregroundColor(theme.tertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 2)
                        VStack(alignment: .trailing, spacing: 0) {
                            providerMetricText(size: compact ? 17 : 19)
                            Text(provider.horizonMetricLabel)
                                .font(.system(size: 7.2, weight: .medium))
                                .foregroundColor(theme.tertiary)
                                .lineLimit(1)
                        }
                    }
                } else {
                    VStack(spacing: 4) {
                        HorizonProviderMark(provider: provider,
                                            model: model,
                                            size: compact ? 20 : 22)
                        Text(provider.horizonName)
                            .font(.system(size: 7.8, weight: .medium))
                            .foregroundColor(theme.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.62)
                        providerMetricText(size: compact ? 12 : 13)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, selected ? 11 : 5)
            .padding(.vertical, selected ? 9 : 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: selected ? .leading : .center)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected
                        ? provider.tone.color(dark: theme.dark).opacity(theme.dark
                            ? 0.105 : 0.075)
                        : (hovering ? theme.hover : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(selected
                        ? provider.tone.color(dark: theme.dark).opacity(0.30)
                        : Color.clear,
                        lineWidth: 0.8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(HorizonPressStyle(hover: theme.hover))
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14),
                   value: hovering)
        .help(L("Focus \(provider.name)", "聚焦 \(provider.name)"))
        .accessibilityLabel(Text(L("Focus \(provider.name)",
                                   "聚焦 \(provider.name)")))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func providerMetricText(size: CGFloat) -> some View {
        Text(provider.mainMetric)
            .font(.system(size: size, weight: .semibold, design: .monospaced))
            .foregroundColor(theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
    }
}

private struct HorizonRangePicker: View {
    let selection: Int
    let theme: HorizonTheme
    let action: (Int) -> Void

    private let choices = [(7, "7D"), (30, "30D"), (90, "90D"), (365, "1Y")]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                let active = selection == choice.0
                HorizonRangeChoice(label: choice.1,
                                   active: active,
                                   theme: theme) {
                    action(choice.0)
                }
            }
        }
    }
}

private struct HorizonRangeChoice: View {
    let label: String
    let active: Bool
    let theme: HorizonTheme
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(label, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 8.5, weight: active ? .semibold : .medium,
                          design: .monospaced))
            .foregroundColor(active || hovering ? theme.ink : theme.tertiary)
            .frame(width: 32, height: 22)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(active
                        ? theme.hover
                        : (hovering ? theme.hover.opacity(0.62) : Color.clear))
            )
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                       value: hovering)
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct HorizonBucket: Equatable {
    let label: String
    let tokens: Int64
    let calls: Int64
    let dayCount: Int
}

private enum HorizonHistoryBuckets {
    static func make(days: [MagpieDecode.HeatDay],
                     range: Int) -> [HorizonBucket] {
        let visible = DashboardHistoryWindow.visible(days, range: range)
        guard !visible.isEmpty else { return [] }
        let group = range <= 30 ? 1 : (range <= 90 ? 3 : 7)
        var result: [HorizonBucket] = []
        var index = 0
        while index < visible.count {
            let slice = Array(visible[index..<min(visible.count,
                                                  index + group)])
            guard let first = slice.first, let last = slice.last else { break }
            let label = first.label == last.label
                ? String(first.label.dropFirst(5))
                : String(first.label.dropFirst(5)) + "–" + String(last.label.dropFirst(5))
            result.append(HorizonBucket(
                label: label,
                tokens: slice.reduce(0) { $0 + $1.tokens },
                calls: slice.reduce(0) { $0 + Int64($1.calls) },
                dayCount: slice.count
            ))
            index += group
        }
        return result
    }
}

private struct HorizonHeatColumn: View {
    let rows: Int
    let litRows: Int
    let current: Bool
    let active: Bool
    let selected: Bool
    let scanning: Bool
    let cellHeight: CGFloat
    let theme: HorizonTheme

    private func fill(for row: Int) -> Color {
        if row < rows - litRows {
            return theme.rule.opacity(active ? 0.9 : 0.48)
        }
        if current {
            return theme.accent
        }
        return active ? theme.warm : theme.ink.opacity(0.66)
    }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 2) {
                ForEach(0..<rows, id: \.self) { row in
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(fill(for: row))
                        .frame(height: cellHeight)
                }
            }
            if scanning {
                Rectangle()
                    .fill(theme.accent.opacity(0.82))
                    .frame(maxWidth: .infinity)
                    .frame(height: 1)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(selected
                    ? theme.accent.opacity(0.09)
                    : (scanning ? theme.accent.opacity(0.055) : Color.clear))
        )
    }
}

private struct HorizonHistoryBars: View {
    let days: [MagpieDecode.HeatDay]
    let range: Int
    @Binding var selection: HorizonBucket?
    @Binding var hover: HorizonBucket?
    let theme: HorizonTheme
    let showsHoverBubble: Bool
    let allowsPointerHover: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var buckets: [HorizonBucket] {
        HorizonHistoryBuckets.make(days: days, range: range)
    }

    var body: some View {
        GeometryReader { proxy in
            let values = buckets
            let peak = max(values.map(\.tokens).max() ?? 1, 1)
            let gap: CGFloat = values.count > 40 ? 2 : 3
            let rowCount = 6
            let barWidth = values.isEmpty ? 1
                : max(1, (proxy.size.width - gap * CGFloat(values.count - 1))
                    / CGFloat(values.count))
            let cellHeight = max(2,
                (proxy.size.height - CGFloat(rowCount - 1) * 2)
                / CGFloat(rowCount))
            let bubbleWidth = min(124, max(104, proxy.size.width * 0.29))

            ZStack(alignment: .topLeading) {
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(Array(values.enumerated()), id: \.offset) { index, bucket in
                        let ratio = min(1, max(0, Double(bucket.tokens) / Double(peak)))
                        let lit = bucket.tokens == 0 ? 0 : max(1, Int(ceil(ratio * Double(rowCount))))
                        let current = index == values.count - 1
                        let selected = selection == bucket
                        let hoveredHere = hover == bucket
                        let scanning = hoveredHere && !selected
                        let active = selected || hoveredHere
                        Button {
                            HorizonInteractionFeedback.selection()
                            selection = selected ? nil : bucket
                        } label: {
                            HorizonHeatColumn(
                                rows: rowCount,
                                litRows: lit,
                                current: current,
                                active: active,
                                selected: selected,
                                scanning: scanning,
                                cellHeight: cellHeight,
                                theme: theme
                            )
                            .frame(width: barWidth, height: proxy.size.height,
                                   alignment: .bottom)
                            .contentShape(Rectangle())
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                                       value: active)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                                       value: scanning)
                        }
                        .buttonStyle(.plain)
                        .help("\(bucket.label) · \(DashboardFormat.compactTokens(bucket.tokens)) token · "
                              + "\(GlanceFormat.grouped(bucket.calls)) " + L("calls", "次调用")
                              + L(" · hover to scan; click to lock",
                                  " · 扫过查看，点击锁定"))
                        .onHover { inside in
                            guard allowsPointerHover else { return }
                            if inside {
                                hover = bucket
                            }
                        }
                        .accessibilityLabel(Text(
                            "\(bucket.label) · \(DashboardFormat.compactTokens(bucket.tokens)) token · "
                            + "\(GlanceFormat.grouped(bucket.calls)) " + L("calls", "次调用")
                        ))
                        .accessibilityHint(Text(L(
                            "Hover to scan this day; click to lock its details",
                            "扫过查看这一天的用量，点击后锁定明细"
                        )))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }

                if showsHoverBubble,
                   let hovered = hover,
                   let index = values.firstIndex(of: hovered) {
                    let center = CGFloat(index) * (barWidth + gap) + barWidth / 2
                    let halfWidth = bubbleWidth / 2
                    let clampedX = min(max(center, halfWidth),
                                       max(halfWidth, proxy.size.width - halfWidth))
                    HorizonHeatHoverBubble(bucket: hovered, theme: theme)
                        .frame(width: bubbleWidth, height: 32)
                        .offset(x: clampedX - halfWidth, y: 5)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .zIndex(2)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                       value: hover?.label)
            .contentShape(Rectangle())
            .onHover { inside in
                guard allowsPointerHover else { return }
                if !inside { hover = nil }
            }
        }
        .accessibilityLabel(Text(L("Daily token history", "每日 Token 历史")))
    }
}

private struct HorizonHeatHoverBubble: View {
    let bucket: HorizonBucket
    let theme: HorizonTheme

    var body: some View {
        HStack(spacing: 7) {
            Text(bucket.label)
                .font(.system(size: 9, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 2)
            Text(DashboardFormat.compactTokens(bucket.tokens))
                .font(.system(size: 11, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.warm)
                .lineLimit(1)
            Text("TOK")
                .font(.system(size: 6.5, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.tertiary)
        }
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(theme.dock.opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(theme.accent.opacity(0.46), lineWidth: 0.8)
        )
    }
}

private enum HorizonHeatInspectorMode {
    case scanning
    case selected
}

private struct HorizonHeatInspector: View {
    let bucket: HorizonBucket
    let theme: HorizonTheme
    let mode: HorizonHeatInspectorMode
    let onClose: (() -> Void)?

    private var average: Int64 {
        guard bucket.dayCount > 0 else { return bucket.tokens }
        return Int64((Double(bucket.tokens) / Double(bucket.dayCount)).rounded())
    }

    var body: some View {
        HStack(spacing: 9) {
            Rectangle()
                .fill(theme.accent)
                .frame(width: 4, height: 22)

            VStack(alignment: .leading, spacing: 1) {
                Text(bucket.label)
                    .font(.system(size: 11, weight: .semibold,
                                  design: .monospaced))
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                Text(inspectorCaption)
                    .font(.system(size: 7.2, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.45)
                    .foregroundColor(theme.tertiary)
            }

            Spacer(minLength: 8)

            HStack(alignment: .lastTextBaseline, spacing: 5) {
                Text(DashboardFormat.compactTokens(bucket.tokens))
                    .font(.system(size: 16, weight: .semibold,
                                  design: .monospaced))
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                Text("TOKEN")
                    .font(.system(size: 7, weight: .semibold,
                                  design: .monospaced))
                    .foregroundColor(theme.tertiary)
            }

            VStack(alignment: .trailing, spacing: 1) {
                Text("\(GlanceFormat.grouped(bucket.calls))"
                     + L(" calls", " 次"))
                    .font(.system(size: 8.5, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.secondary)
                if bucket.dayCount > 1 {
                    Text(L("avg ", "日均 ")
                         + DashboardFormat.compactTokens(average))
                        .font(.system(size: 7.3, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.tertiary)
                }
            }
            .lineLimit(1)

            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(theme.secondary)
                        .frame(width: 24, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Close day details", "收起日期明细"))
                .accessibilityLabel(Text(L("Close day details", "收起日期明细")))
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 38)
        .background(theme.hover)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(
            "\(bucket.label) · \(DashboardFormat.compactTokens(bucket.tokens)) token · "
            + "\(GlanceFormat.grouped(bucket.calls)) " + L("calls", "次调用")
        ))
    }

    private var inspectorCaption: String {
        let range = bucket.dayCount == 1
            ? L("day", "日")
            : L("\(bucket.dayCount)-day", "\(bucket.dayCount) 日")
        switch mode {
        case .scanning:
            return L("SCANNING · \(range.uppercased())",
                     "扫描 · \(range)用量")
        case .selected:
            return bucket.dayCount == 1
                ? L("SELECTED DAY", "已锁定日期")
                : L("\(bucket.dayCount)-DAY TOTAL", "\(bucket.dayCount) 日合计")
        }
    }
}

private struct HorizonAction: View {
    let symbol: String
    let title: String
    let theme: HorizonTheme
    var isBusy = false
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isBusy {
                    ProgressView()
                        .progressViewStyle(
                            CircularProgressViewStyle(tint: theme.ink)
                        )
                        .scaleEffect(0.56)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 9.5, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 8.3, weight: .medium,
                                  design: .monospaced))
                    .tracking(0.2)
                    .lineLimit(1)
            }
            .foregroundColor(hovering || isBusy ? theme.ink : theme.secondary)
            .padding(.horizontal, 6)
            .frame(height: 30)
            .background(
                Rectangle().fill(hovering ? theme.hover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(HorizonPressStyle(hover: theme.hover))
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12),
                   value: hovering)
        .help(title)
        .accessibilityLabel(Text(title))
    }
}

private struct HorizonGrain: View {
    let dark: Bool

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                var y: CGFloat = 0
                while y < proxy.size.height {
                    path.addRect(CGRect(x: 0, y: y,
                                        width: proxy.size.width,
                                        height: 0.5))
                    y += 4
                }
            }
            .fill(Color.white.opacity(dark ? 0.010 : 0.014))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Bridges SwiftUI's single route viewport to the enclosing AppKit scroll view.
///
/// Keeping every Horizon route alive was expensive because the history page
/// alone renders up to 365 heat buckets. The current route is therefore the
/// only one in the hierarchy, while this small representable remembers one
/// scroll offset per route and restores it after navigation.
private struct HorizonScrollReporter: NSViewRepresentable {
    @Binding var offset: CGFloat
    let restoreToken: Int
    let restoreOffset: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(offset: $offset)
    }

    func makeNSView(context: Context) -> ReporterView {
        let view = ReporterView()
        view.coordinator = context.coordinator
        context.coordinator.requestRestore(token: restoreToken,
                                           offset: restoreOffset,
                                           from: view)
        return view
    }

    func updateNSView(_ view: ReporterView, context: Context) {
        view.coordinator = context.coordinator
        context.coordinator.attach(from: view)
        context.coordinator.requestRestore(token: restoreToken,
                                           offset: restoreOffset,
                                           from: view)
    }

    static func dismantleNSView(_ view: ReporterView, coordinator: Coordinator) {
        coordinator.detach()
        view.coordinator = nil
    }

    final class Coordinator {
        private var offset: Binding<CGFloat>
        private weak var clipView: NSClipView?
        private weak var scrollView: NSScrollView?
        private var boundsObserver: NSObjectProtocol?
        private var pendingReport: DispatchWorkItem?
        private var pendingRestore: DispatchWorkItem?
        private var lastReportedOffset: CGFloat = -.greatestFiniteMagnitude
        private var lastRestoreToken = 0
        private var isRestoring = false

        init(offset: Binding<CGFloat>) {
            self.offset = offset
        }

        deinit {
            detach()
        }

        func attach(from source: NSView) {
            guard let scroll = source.enclosingScrollView else {
                // AppKit may finish inserting the representable one run-loop
                // after SwiftUI updates it. Retry once from the view itself.
                DispatchQueue.main.async { [weak self, weak source] in
                    guard let self, let source else { return }
                    self.attach(from: source)
                }
                return
            }
            guard scrollView !== scroll else {
                scheduleReport()
                return
            }

            detach()
            scrollView = scroll
            clipView = scroll.contentView
            scroll.contentView.postsBoundsChangedNotifications = true
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scroll.contentView,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleReport()
            }
            scheduleReport()
        }

        func detach() {
            pendingReport?.cancel()
            pendingRestore?.cancel()
            pendingReport = nil
            pendingRestore = nil
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
            boundsObserver = nil
            clipView = nil
            scrollView = nil
            isRestoring = false
        }

        func requestRestore(token: Int, offset: CGFloat, from source: NSView) {
            guard token != lastRestoreToken else { return }
            lastRestoreToken = token
            guard token > 0 else { return }

            pendingRestore?.cancel()
            let restore = DispatchWorkItem { [weak self, weak source] in
                guard let self, let source else { return }
                self.attach(from: source)
                self.restore(offset: offset)
            }
            pendingRestore = restore
            // The route transition has installed and laid out its new content
            // before this short delay expires, while staying below one frame of
            // visible hesitation at normal interaction speed.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.045,
                                          execute: restore)
        }

        private func scheduleReport() {
            guard !isRestoring else { return }
            pendingReport?.cancel()
            let report = DispatchWorkItem { [weak self] in
                self?.report()
            }
            pendingReport = report
            // Bounds notifications can arrive once per display pass. Reporting
            // at roughly 20 Hz keeps SwiftUI state churn out of the scroll path.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: report)
        }

        private func report() {
            guard let clipView, let document = scrollView?.documentView else {
                return
            }
            let current = Self.visibleOffset(clip: clipView, document: document)
            guard abs(current - lastReportedOffset) >= 0.5 else { return }
            lastReportedOffset = current
            offset.wrappedValue = current
        }

        private func restore(offset targetOffset: CGFloat) {
            guard let scrollView,
                  let clipView,
                  let document = scrollView.documentView else { return }

            let maximum = max(0, document.bounds.height - clipView.bounds.height)
            let target = min(maximum, max(0, targetOffset))
            let origin: NSPoint
            if document.isFlipped {
                origin = NSPoint(
                    x: clipView.bounds.minX,
                    y: document.bounds.minY + target
                )
            } else {
                origin = NSPoint(
                    x: clipView.bounds.minX,
                    y: document.bounds.maxY - clipView.bounds.height - target
                )
            }

            isRestoring = true
            clipView.scroll(to: origin)
            scrollView.reflectScrolledClipView(clipView)
            lastReportedOffset = target
            offset.wrappedValue = target

            let finish = DispatchWorkItem { [weak self] in
                self?.isRestoring = false
                self?.scheduleReport()
            }
            pendingRestore?.cancel()
            pendingRestore = finish
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08,
                                          execute: finish)
        }

        private static func visibleOffset(clip: NSClipView,
                                          document: NSView) -> CGFloat {
            if document.isFlipped {
                return max(0, clip.bounds.minY - document.bounds.minY)
            }
            return max(0, document.bounds.maxY - clip.bounds.maxY)
        }
    }

    final class ReporterView: NSView {
        weak var coordinator: Coordinator?

        override var isOpaque: Bool { false }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewDidMoveToSuperview() {
            super.viewDidMoveToSuperview()
            DispatchQueue.main.async { [weak self] in
                guard let self, let coordinator else { return }
                coordinator.attach(from: self)
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                guard let self, let coordinator else { return }
                coordinator.attach(from: self)
            }
        }

        override func layout() {
            super.layout()
            coordinator?.attach(from: self)
        }
    }
}

private extension DashboardProvider {
    var horizonName: String {
        switch id {
        case "codex": return "Codex"
        case "kimi": return "Kimi"
        case "qwen": return "千问"
        case "qianfan": return "千帆"
        case "deepseek": return "DeepSeek"
        case "magpie": return "Magpie"
        default: return String(name.prefix(9))
        }
    }

    var horizonMetricLabel: String {
        switch kind {
        case .rollingQuota:
            return leadingQuota.map { "\($0.label) \(L("left", "剩余"))" }
                ?? L("Remaining", "剩余")
        case .credits:
            return L("Plan left", "套餐剩余")
        case .balance:
            return L("Balance", "余额")
        case .usage:
            return L("Today", "今日")
        case .mixed:
            if leadingQuota != nil {
                return L("Plan left", "套餐剩余")
            }
            if balanceText != nil {
                return L("Balance", "余额")
            }
            return L("Today", "今日")
        }
    }

    var remainingIsLow: Bool {
        guard let percent = leadingQuota?.remainingPercent else {
            return false
        }
        return percent <= 20
    }
}
