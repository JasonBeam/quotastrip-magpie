import AppKit
import SwiftUI

// MARK: - Presentation layer

/// The dashboard deliberately consumes a small presentation model instead of
/// branching on provider IDs in every view. Raw provider data remains in
/// `UsageSnapshot`; this layer only describes what should be shown.
enum DashboardDesign: String, CaseIterable {
    case atlas
    case matrix
    case spotlight
    case adaptive

    var title: String {
        switch self {
        case .atlas: return L("Atlas", "双列流")
        case .matrix: return L("Matrix", "紧凑矩阵")
        case .spotlight: return L("Spotlight", "主次聚焦")
        case .adaptive: return L("Adaptive", "自适应焦点")
        }
    }

    var wideWidth: CGFloat {
        switch self {
        case .atlas, .matrix: return 560
        case .spotlight: return 520
        case .adaptive: return 540
        }
    }
}

/// The refactor is intentionally opt-in until the user chooses a final layout.
/// Set `QS_DASHBOARD_DESIGN=atlas|matrix|spotlight|adaptive` on an experimental
/// run. No production configuration or UserDefaults are changed.
enum DashboardExperiment {
    static var design: DashboardDesign? {
        guard let raw = ProcessInfo.processInfo.environment["QS_DASHBOARD_DESIGN"] else {
            return nil
        }
        return DashboardDesign(rawValue: raw.lowercased())
    }
}

enum DashboardPage: Equatable {
    case overview
    case provider(String)
    case history
    case settings

    var providerID: String? {
        if case .provider(let id) = self { return id }
        return nil
    }
}

enum DashboardProviderKind {
    case rollingQuota
    case credits
    case balance
    case usage
    case mixed
}

enum DashboardTone {
    case codex
    case qwen
    case qianfan
    case kimi
    case deepSeek
    case magpie
    case neutral

    func color(dark: Bool) -> Color {
        switch self {
        case .codex:
            return dark ? Color(red: 0.35, green: 0.86, blue: 0.77)
                        : Color(red: 0.04, green: 0.55, blue: 0.47)
        case .qwen:
            return dark ? Color(red: 0.72, green: 0.62, blue: 1.0)
                        : Color(red: 0.40, green: 0.24, blue: 0.78)
        case .qianfan:
            return dark ? Color(red: 0.36, green: 0.67, blue: 1.0)
                        : Color(red: 0.08, green: 0.40, blue: 0.88)
        case .kimi:
            return dark ? Color(red: 0.44, green: 0.62, blue: 1.0)
                        : Color(red: 0.18, green: 0.34, blue: 0.86)
        case .deepSeek:
            return dark ? Color(red: 0.41, green: 0.58, blue: 1.0)
                        : Color(red: 0.22, green: 0.35, blue: 0.98)
        case .magpie:
            return dark ? Color(red: 0.84, green: 0.84, blue: 0.86)
                        : Color(red: 0.28, green: 0.28, blue: 0.31)
        case .neutral:
            return dark ? Color.white.opacity(0.72) : Color.black.opacity(0.62)
        }
    }
}

enum DashboardAvailability: Equatable {
    case live
    case stale
    case empty
    case unavailable

    var title: String {
        switch self {
        case .live: return L("Live", "实时")
        case .stale: return L("Cached", "旧数据")
        case .empty: return L("No data", "暂无数据")
        case .unavailable: return L("Unavailable", "不可用")
        }
    }
}

struct DashboardQuota: Equatable {
    let label: String
    let remainingPercent: Int?
    let resetAt: Date?
    let windowSeconds: TimeInterval?
    var usedText: String? = nil
}

struct DashboardModelRow: Equatable, Identifiable {
    var id: String { name }
    let name: String
    let tokens: Int64
}

struct DashboardProvider: Equatable, Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let logoAsset: String?
    let fallbackSymbol: String
    let tone: DashboardTone
    let kind: DashboardProviderKind
    let quotas: [DashboardQuota]
    let todayTokens: Int64?
    let usageLabel: String
    let balanceText: String?
    let secondaryBalanceText: String?
    let models: [DashboardModelRow]
    let availability: DashboardAvailability
    let note: String?
    let isPrimary: Bool

    var hasData: Bool {
        quotas.contains { $0.remainingPercent != nil }
            || todayTokens != nil
            || balanceText != nil
            || availability == .stale
    }

    var leadingQuota: DashboardQuota? { quotas.first }

    var mainMetric: String {
        if let quota = leadingQuota, let percent = quota.remainingPercent {
            return "\(percent)%"
        }
        if let balance = balanceText, !balance.isEmpty { return balance }
        if let todayTokens { return DashboardFormat.compactTokens(todayTokens) }
        return "—"
    }

    var mainMetricLabel: String {
        switch kind {
        case .rollingQuota:
            return leadingQuota.map { L("\($0.label) remaining", "\($0.label) 剩余") }
                ?? L("Remaining", "剩余额度")
        case .credits:
            return L("Plan remaining", "套餐剩余")
        case .balance:
            return L("Current balance", "当前余额")
        case .usage:
            return usageLabel
        case .mixed:
            if leadingQuota != nil { return L("Plan remaining", "套餐剩余") }
            if balanceText != nil { return L("Current balance", "当前余额") }
            return usageLabel
        }
    }
}

struct DashboardSnapshotPresentation: Equatable {
    let todayTokens: Int64?
    let weekTokens: Int64?
    let todaySessions: Int?
    let activeSessions: Int
    let recentTokens: [Int64]
    let recentLabels: [String]
    let heatDays: [MagpieDecode.HeatDay]
    let providers: [DashboardProvider]
    let updatedAt: Date?
    let gatewayAvailable: Bool
    let gatewayNote: String?

    var providerCount: Int { providers.count }

    var attentionCount: Int {
        providers.filter { provider in
            provider.availability == .unavailable
                || provider.quotas.contains { quota in
                    guard let percent = quota.remainingPercent else { return false }
                    return percent <= 20
                }
        }.count
    }
}

enum DashboardFormat {
    static func compactTokens(_ value: Int64?) -> String {
        guard let value, value >= 0 else { return "—" }
        if value >= 100_000_000 {
            return String(format: "%.2f亿", Double(value) / 100_000_000)
        }
        if value >= 10_000 {
            return String(format: value >= 1_000_000 ? "%.0f万" : "%.1f万",
                          Double(value) / 10_000)
        }
        return GlanceFormat.grouped(value)
    }

    static func heroTokens(_ value: Int64?) -> (figure: String, unit: String) {
        guard let value, value >= 0 else { return ("—", "tokens") }
        if value >= 100_000_000 {
            return (String(format: "%.2f", Double(value) / 100_000_000), "亿 tokens")
        }
        if value >= 10_000 {
            return (GlanceFormat.figure(Double(value) / 10_000), "万 tokens")
        }
        return (GlanceFormat.grouped(value), "tokens")
    }

    static func reset(_ date: Date?, short: Bool = false) -> String {
        guard let date, date > Date() else { return L("reset time unknown", "重置时间未知") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = short ? "HH:mm" : "MM-dd HH:mm"
        return formatter.string(from: date) + L(" reset", " 重置")
    }

    static func countdown(_ date: Date?) -> String {
        guard let date else { return L("time unknown", "时间未知") }
        let seconds = date.timeIntervalSinceNow
        guard seconds > 0 else { return L("resetting", "正在重置") }
        return GlanceFormat.leftIn(seconds) + L(" left", "后")
    }

    static func age(_ date: Date?) -> String {
        guard let date else { return L("not updated", "尚未更新") }
        return GlanceFormat.relative(date)
    }

    static func balance(_ text: String?) -> String {
        guard let text, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return "—" }
        return GlanceFormat.money(text)
    }

    /// Model IDs are technical identifiers, but a dashboard tile should not clip
    /// a useful name into “deepseek-v4.1-flash…”. Drop the release suffix first,
    /// then use a middle ellipsis only for genuinely long unknown IDs.
    static func modelName(_ raw: String) -> String {
        var name = raw
        if let range = name.range(of: "-1017", options: .backwards) {
            name.removeSubrange(range)
        }
        name = name.replacingOccurrences(of: "-preview", with: "")
        guard name.count > 20 else { return name }
        let head = String(name.prefix(10))
        let tail = String(name.suffix(6))
        return head + "…" + tail
    }
}

enum DashboardHistoryWindow {
    static func visible(_ days: [MagpieDecode.HeatDay], range: Int) -> [MagpieDecode.HeatDay] {
        guard range > 0 else { return [] }
        return Array(days.suffix(range))
    }

    static func activeDays(_ days: [MagpieDecode.HeatDay]) -> Int {
        days.filter { $0.tokens > 0 || $0.calls > 0 }.count
    }

    static func peakText(_ days: [MagpieDecode.HeatDay]) -> String {
        guard let top = days.max(by: { $0.tokens < $1.tokens }), top.tokens > 0 else {
            return "—"
        }
        return String(top.label.dropFirst(5)) + " · " + DashboardFormat.compactTokens(top.tokens)
    }
}

enum DashboardPresentation {
    /// Builds the shared view model once. The order comes from the existing
    /// per-surface display configuration, so this work does not replace the
    /// user's current provider order or visibility.
    static func build(_ snapshot: UsageSnapshot) -> DashboardSnapshotPresentation {
        let visible = Set(DisplayConfig.shared.visibleProviders(.panel))
        let providerOrder = DisplayConfig.shared.visibleProviders(.panel)
        var providers: [DashboardProvider] = []

        for id in providerOrder where id != "magpie" {
            if let provider = provider(id, snapshot: snapshot) {
                providers.append(provider)
            }
        }

        providers.sort { left, right in
            guard let li = providerOrder.firstIndex(of: left.id),
                  let ri = providerOrder.firstIndex(of: right.id) else { return left.name < right.name }
            return li < ri
        }
        if visible.contains("magpie") {
            // Magpie is a gateway/data source, not another AI usage pool. It is
            // represented in the header instead of being counted as a provider.
        }

        let active = snapshot.magpieRequestAt.map {
            Date().timeIntervalSince($0) <= 120 ? 1 : 0
        } ?? {
            if case .live = snapshot.sessionStatus { return 1 }
            return 0
        }()

        return DashboardSnapshotPresentation(
            todayTokens: snapshot.todayAllTokens ?? snapshot.deepSeekTodayTokens,
            weekTokens: snapshot.weekAllTokens,
            todaySessions: snapshot.magpieTodaySessions ?? snapshot.todaySessionCount,
            activeSessions: active,
            recentTokens: snapshot.recentDayTokens,
            recentLabels: snapshot.recentDayLabels,
            heatDays: snapshot.magpieHeatDays,
            providers: providers,
            updatedAt: snapshot.updatedAt,
            gatewayAvailable: snapshot.magpieRunning,
            gatewayNote: snapshot.magpieError
        )
    }

    private static func provider(_ id: String,
                                 snapshot: UsageSnapshot) -> DashboardProvider? {
        switch id {
        case "codex":
            return DashboardProvider(
                id: id,
                name: "Codex",
                subtitle: L("Subscription", "订阅额度"),
                logoAsset: "codex-logo",
                fallbackSymbol: "terminal.fill",
                tone: .codex,
                kind: .rollingQuota,
                quotas: snapshot.codexRows.map(dashboardQuota),
                todayTokens: snapshot.todayOutputTokens,
                usageLabel: L("Output today", "今日输出"),
                balanceText: nil,
                secondaryBalanceText: snapshot.codexCreditsText,
                models: snapshot.codexModelRows.map(dashboardModel),
                availability: snapshot.codexMessage != nil ? .unavailable
                    : (snapshot.codexStale ? .stale : .live),
                note: snapshot.codexMessage,
                isPrimary: true
            )
        case "kimi":
            if snapshot.kimiQuotaRows.isEmpty && snapshot.magpieKimiToday == nil {
                return emptyProvider(id: id, name: "Kimi Code", tone: .kimi,
                                     kind: .rollingQuota, symbol: "k.circle.fill",
                                     stale: snapshot.kimiQuotaStale)
            }
            let usage = snapshot.magpieKimiToday
            return DashboardProvider(
                id: id,
                name: "Kimi Code",
                subtitle: L("5h + weekly", "5h + 每周"),
                logoAsset: "kimi-logo-mark",
                fallbackSymbol: "k.circle.fill",
                tone: .kimi,
                kind: .mixed,
                quotas: snapshot.kimiQuotaRows.map(dashboardQuota),
                todayTokens: usage?.tokens,
                usageLabel: L("Today via Magpie", "今日 · Magpie"),
                balanceText: nil,
                secondaryBalanceText: nil,
                models: usage?.models.map { DashboardModelRow(name: $0.name, tokens: $0.tokens) } ?? [],
                availability: snapshot.kimiQuotaStale ? .stale : .live,
                note: nil,
                isPrimary: false
            )
        case "qwen":
            let plan = snapshot.qwenPlan
            let usage = snapshot.magpieQwenToday
            if plan == nil && usage == nil {
                return emptyProvider(id: id, name: L("Qwen Token Plan", "千问 Token Plan"),
                                     tone: .qwen, kind: .credits, symbol: "sparkles",
                                     stale: snapshot.qwenPlanStale)
            }
            let usedText = plan?.monthlyWindow.flatMap(qwenUsedText)
            let quota = plan?.monthlyWindow.map {
                DashboardQuota(label: $0.label.isEmpty ? L("Credits", "Credits") : $0.label,
                               remainingPercent: Int($0.remainingPercent.rounded()),
                               resetAt: $0.resetAt,
                               windowSeconds: nil,
                               usedText: usedText)
            }
            return DashboardProvider(
                id: id,
                name: L("Qwen Token Plan", "千问 Token Plan"),
                subtitle: [plan?.plan, usedText]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                logoAsset: "qwen-logo",
                fallbackSymbol: "sparkles",
                tone: .qwen,
                kind: .mixed,
                quotas: quota.map { [$0] } ?? [],
                todayTokens: usage?.tokens,
                usageLabel: L("Today via Magpie", "今日 · Magpie"),
                balanceText: nil,
                secondaryBalanceText: nil,
                models: usage?.models.map { DashboardModelRow(name: $0.name, tokens: $0.tokens) } ?? [],
                availability: snapshot.qwenPlanStale || plan?.isStale() == true ? .stale : .live,
                note: snapshot.qwenCrossCheckNote,
                isPrimary: false
            )
        case "qianfan":
            let usage = snapshot.magpieQianfanToday
            if snapshot.qianfanQuotaRows.isEmpty && usage == nil {
                return emptyProvider(id: id, name: L("Qianfan Token Plan", "千帆 Token Plan"),
                                     tone: .qianfan, kind: .credits, symbol: "wind",
                                     stale: snapshot.qianfanQuotaStale)
            }
            return DashboardProvider(
                id: id,
                name: L("Qianfan Token Plan", "千帆 Token Plan"),
                subtitle: L("Token Plan", "Token Plan"),
                logoAsset: "qianfan-logo",
                fallbackSymbol: "wind",
                tone: .qianfan,
                kind: .mixed,
                quotas: snapshot.qianfanQuotaRows.map(dashboardQuota),
                todayTokens: usage?.tokens,
                usageLabel: L("Today via Magpie", "今日 · Magpie"),
                balanceText: nil,
                secondaryBalanceText: nil,
                models: usage?.models.map { DashboardModelRow(name: $0.name, tokens: $0.tokens) } ?? [],
                availability: snapshot.qianfanQuotaStale ? .stale : .live,
                note: nil,
                isPrimary: false
            )
        case "deepseek":
            if snapshot.balanceText == nil && snapshot.deepSeekTodayTokens == nil {
                return emptyProvider(id: id, name: "DeepSeek API", tone: .deepSeek,
                                     kind: .balance, symbol: "fish.fill",
                                     stale: snapshot.deepSeekStale)
            }
            return DashboardProvider(
                id: id,
                name: "DeepSeek API",
                subtitle: L("Pay as you go", "按量付费"),
                logoAsset: "deepseek-logo",
                fallbackSymbol: "fish.fill",
                tone: .deepSeek,
                kind: .mixed,
                quotas: [],
                todayTokens: snapshot.deepSeekTodayTokens,
                usageLabel: L("Today", "今日"),
                balanceText: DashboardFormat.balance(snapshot.balanceText),
                secondaryBalanceText: snapshot.deepSeekSpentText,
                models: snapshot.deepSeekModelRows.map(dashboardModel),
                availability: snapshot.deepSeekMessage != nil ? .unavailable
                    : (snapshot.deepSeekStale ? .stale : .live),
                note: snapshot.deepSeekMessage,
                isPrimary: false
            )
        default:
            return nil
        }
    }

    private static func qwenUsedText(_ window: QwenPlanWindow) -> String? {
        guard let used = window.usedCredits, let limit = window.limit else { return nil }
        return L("used ~", "已用约 ")
            + GlanceFormat.grouped(Int64(used.rounded()))
            + " / " + GlanceFormat.grouped(Int64(limit.rounded()))
    }

    private static func emptyProvider(id: String, name: String, tone: DashboardTone,
                                      kind: DashboardProviderKind, symbol: String,
                                      stale: Bool) -> DashboardProvider {
        DashboardProvider(
            id: id,
            name: name,
            subtitle: L("Data source", "数据来源"),
            logoAsset: ProviderCatalog.info(id)?.logoFile,
            fallbackSymbol: symbol,
            tone: tone,
            kind: kind,
            quotas: [],
            todayTokens: nil,
            usageLabel: L("Today", "今日"),
            balanceText: nil,
            secondaryBalanceText: nil,
            models: [],
            availability: stale ? .stale : .empty,
            note: nil,
            isPrimary: false
        )
    }

    private static func dashboardQuota(_ row: UsageQuotaRow) -> DashboardQuota {
        DashboardQuota(label: row.label,
                       remainingPercent: row.remainingPercent,
                       resetAt: row.resetAt,
                       windowSeconds: row.windowSeconds)
    }

    private static func dashboardModel(_ row: UsageModelRow) -> DashboardModelRow {
        let name: String
        if let slash = row.name.range(of: "/", options: .backwards) {
            name = String(row.name[slash.upperBound...])
        } else {
            name = row.name
        }
        return DashboardModelRow(name: name, tokens: row.tokens)
    }
}

// MARK: - Design tokens

enum DashboardStyle {
    static let radius: CGFloat = 22
    static let pad: CGFloat = 18
    static let topPad: CGFloat = 13
    static let sectionGap: CGFloat = 18
    static let providerGap: CGFloat = 16
    static let rowGap: CGFloat = 8
    static let hairline: CGFloat = 0.7
    static let heroFigure: CGFloat = 38
    static let providerFigure: CGFloat = 18
    static let title: CGFloat = 13.5
    static let body: CGFloat = 12.5
    static let caption: CGFloat = 10.5
    static let micro: CGFloat = 9.5
    static let providerIcon: CGFloat = 19
    static let controlHeight: CGFloat = 28
}

struct DashboardTheme {
    let dark: Bool

    var text: Color { dark ? .white.opacity(0.96) : .black.opacity(0.88) }
    var text2: Color { dark ? .white.opacity(0.70) : .black.opacity(0.64) }
    var text3: Color { dark ? .white.opacity(0.46) : .black.opacity(0.43) }
    var hairline: Color { dark ? .white.opacity(0.10) : .black.opacity(0.08) }
    var track: Color { dark ? .white.opacity(0.14) : .black.opacity(0.09) }
    var raised: Color { dark ? .white.opacity(0.055) : .white.opacity(0.30) }
    var glassInk: Color { dark ? .white.opacity(0.86) : .black.opacity(0.78) }
    var warning: Color { dark ? .orange.opacity(0.94) : .orange.opacity(0.92) }
    var critical: Color { dark ? .red.opacity(0.92) : .red.opacity(0.84) }
    var positive: Color { dark ? .green.opacity(0.88) : .green.opacity(0.78) }
    var hover: Color { dark ? .white.opacity(0.075) : .black.opacity(0.055) }

    func status(_ availability: DashboardAvailability) -> Color {
        switch availability {
        case .live: return text2
        case .stale: return warning
        case .empty: return text3
        case .unavailable: return critical
        }
    }
}

// MARK: - Shared controls

private struct DashboardPressStyle: ButtonStyle {
    let hover: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(configuration.isPressed ? hover : Color.clear)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct DashboardProviderIcon: View {
    let provider: DashboardProvider
    let theme: DashboardTheme
    let model: UsagePanelModel
    var size: CGFloat = DashboardStyle.providerIcon

    var body: some View {
        Group {
            if let asset = provider.logoAsset, let image = model.icon(asset) {
                if asset == "kimi-logo-mark" {
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .fill(Color(red: 0.055, green: 0.06, blue: 0.075))
                        .overlay(
                            Image(nsImage: image)
                                .resizable()
                                .frame(width: size * 0.78, height: size * 0.78)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                        )
                        .frame(width: size, height: size)
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: size, height: size)
                }
            } else {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(provider.tone.color(dark: theme.dark).opacity(theme.dark ? 0.18 : 0.13))
                    .overlay(
                        Image(systemName: provider.fallbackSymbol)
                            .font(.system(size: size * 0.48, weight: .semibold))
                            .foregroundColor(provider.tone.color(dark: theme.dark))
                    )
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct DashboardStatusDot: View {
    let availability: DashboardAvailability
    let theme: DashboardTheme

    var body: some View {
        Circle()
            .fill(theme.status(availability))
            .frame(width: availability == .live ? 5 : 6, height: availability == .live ? 5 : 6)
            .accessibilityLabel(Text(availability.title))
    }
}

private struct DashboardProviderStatus: View {
    let availability: DashboardAvailability
    let theme: DashboardTheme

    var body: some View {
        if availability == .live {
            DashboardStatusDot(availability: availability, theme: theme)
                .accessibilityLabel(Text(availability.title))
        } else {
            HStack(spacing: 4) {
                Circle()
                    .fill(theme.status(availability))
                    .frame(width: 5, height: 5)
                Text(availability.title)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(theme.status(availability))
                    .lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(availability.title))
        }
    }
}

private struct DashboardTrend: View {
    let values: [Int64]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            if values.count >= 2 {
                let peak = max(values.max() ?? 1, 1)
                let points = values.enumerated().map { index, value -> CGPoint in
                    let ratio = Double(value) / Double(peak)
                    return CGPoint(
                        x: proxy.size.width * CGFloat(index) / CGFloat(values.count - 1),
                        y: proxy.size.height - 3 - CGFloat(ratio) * (proxy.size.height - 8)
                    )
                }
                Path { path in
                    path.move(to: CGPoint(x: 0, y: proxy.size.height))
                    for point in points { path.addLine(to: point) }
                    path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint.opacity(0.26), tint.opacity(0.01)],
                                     startPoint: .top, endPoint: .bottom))
                Path { path in
                    path.move(to: points[0])
                    for point in points.dropFirst() { path.addLine(to: point) }
                }
                .stroke(tint.opacity(0.95), style: StrokeStyle(lineWidth: 1.5,
                                                               lineCap: .round,
                                                               lineJoin: .round))
                if let last = points.last {
                    Circle()
                        .fill(tint)
                        .frame(width: 5, height: 5)
                        .position(last)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DashboardMiniMeter: View {
    let percent: Int?
    let tint: Color
    let theme: DashboardTheme

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.track)
                if let percent {
                    Capsule()
                        .fill(percent <= 20 ? theme.critical : tint)
                        .frame(width: proxy.size.width * CGFloat(max(0, min(100, percent))) / 100)
                }
            }
        }
        .frame(height: 4)
    }
}

private struct DashboardQuotaInline: View {
    let quota: DashboardQuota
    let tone: DashboardTone
    let theme: DashboardTheme
    var availableWidth: CGFloat = 200

    var body: some View {
        let percent = quota.remainingPercent
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(quota.label.uppercased())
                    .font(.system(size: DashboardStyle.caption, weight: .semibold))
                    .foregroundColor(theme.text2)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(percent.map { "\($0)%" } ?? "—")
                    .font(.system(size: DashboardStyle.providerFigure, weight: .semibold))
                    .kerning(-0.35)
                    .foregroundColor(percent.map { $0 <= 20 } == true ? theme.critical : theme.text)
                    .lineLimit(1)
            }
            DashboardMiniMeter(percent: percent, tint: tone.color(dark: theme.dark), theme: theme)
            Text([quota.usedText, DashboardFormat.reset(quota.resetAt)]
                .compactMap { $0 }
                .joined(separator: " · "))
                .font(.system(size: DashboardStyle.micro, weight: .medium))
                .foregroundColor(theme.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DashboardMetricPair: View {
    let label: String
    let value: String
    let theme: DashboardTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: DashboardStyle.micro, weight: .medium))
                .foregroundColor(theme.text3)
                .lineLimit(1)
            Text(value)
                .font(.system(size: DashboardStyle.body, weight: .semibold))
                .foregroundColor(theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
    }
}

private struct DashboardModelConstituency: View {
    let rows: [DashboardModelRow]
    let tone: DashboardTone
    let theme: DashboardTheme

    var body: some View {
        let top = Array(rows.prefix(3))
        let total = max(top.reduce(Int64(0)) { $0 + max(0, $1.tokens) }, 1)
        VStack(alignment: .leading, spacing: 7) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(Array(top.enumerated()), id: \.offset) { index, row in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(tone.color(dark: theme.dark)
                                .opacity(max(0.22, 1.0 - Double(index) * 0.22)))
                            .frame(width: max(2, proxy.size.width
                                * CGFloat(row.tokens) / CGFloat(total)))
                    }
                }
                .background(Capsule().fill(theme.track))
                .clipShape(Capsule())
            }
            .frame(height: 4)
            ForEach(Array(top.prefix(2).enumerated()), id: \.offset) { index, row in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(tone.color(dark: theme.dark).opacity(1 - Double(index) * 0.22))
                        .frame(width: 5, height: 5)
                    Text(row.name)
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                        .lineLimit(1)
                    Spacer(minLength: 5)
                    Text(DashboardFormat.compactTokens(row.tokens))
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text2)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - Main dashboard

struct UsageDashboardView: View {
    @ObservedObject var model: UsagePanelModel
    let design: DashboardDesign
    let fixedPresentation: DashboardSnapshotPresentation?
    let forcedWidth: CGFloat?
    let forcedDarkAppearance: Bool?
    let previewMaterial: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: DashboardPage
    @State private var spotlightID: String?
    @State private var historyRange: Int = 180

    init(model: UsagePanelModel, design: DashboardDesign,
         initialPage: DashboardPage = .overview,
         presentation: DashboardSnapshotPresentation? = nil,
         forcedWidth: CGFloat? = nil,
         forcedDarkAppearance: Bool? = nil,
         previewMaterial: Bool = false) {
        self.model = model
        self.design = design
        self.fixedPresentation = presentation
        self.forcedWidth = forcedWidth
        self.forcedDarkAppearance = forcedDarkAppearance
        self.previewMaterial = previewMaterial
        _page = State(initialValue: initialPage)
        _spotlightID = State(initialValue: nil)
    }

    private var theme: DashboardTheme {
        DashboardTheme(dark: forcedDarkAppearance ?? (scheme == .dark))
    }
    private var data: DashboardSnapshotPresentation {
        fixedPresentation ?? DashboardPresentation.build(model.snapshot)
    }
    private var width: CGFloat {
        if let forcedWidth { return forcedWidth }
        if design == .adaptive && data.providerCount > 8 { return 430 }
        return design.wideWidth
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            chrome
            Rectangle().fill(theme.hairline).frame(height: DashboardStyle.hairline)
            pageContent
        }
        .padding(.horizontal, DashboardStyle.pad)
        .padding(.top, DashboardStyle.topPad)
        .padding(.bottom, DashboardStyle.pad)
        .frame(width: width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            Group {
                if previewMaterial {
                    DashboardMaterialBackdrop(dark: theme.dark)
                } else if PanelStyle.nativeGlass {
                    Color.clear
                } else {
                    ZStack {
                        VisualEffectBackground()
                        dashboardWash
                    }
                }
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: DashboardStyle.radius, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [
                        Color.white.opacity(theme.dark ? 0.22 : 0.68),
                        theme.hairline,
                    ], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: DashboardStyle.radius, style: .continuous))
    }

    @ViewBuilder
    private var chrome: some View {
        HStack(spacing: 8) {
            if page != .overview {
                Button {
                    changePage(.overview)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                        Text(L("Overview", "总览"))
                            .font(.system(size: DashboardStyle.caption, weight: .semibold))
                    }
                    .foregroundColor(theme.text2)
                    .frame(height: DashboardStyle.controlHeight)
                    .padding(.horizontal, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DashboardPressStyle(hover: theme.hover))
                .accessibilityLabel(Text(L("Back to overview", "返回总览")))
            } else {
                Circle()
                    .fill(theme.glassInk.opacity(0.9))
                    .frame(width: 6, height: 6)
                Text(L("AI usage", "AI 用量"))
                    .font(.system(size: DashboardStyle.title, weight: .semibold))
                    .foregroundColor(theme.text)
                Text(L("Today", "今日"))
                    .font(.system(size: DashboardStyle.caption, weight: .medium))
                    .foregroundColor(theme.text3)
            }
            Spacer(minLength: 8)
            gatewayStatus
            chromeButton(symbol: "clock.arrow.circlepath",
                         label: L("History", "历史")) {
                changePage(.history)
            }
            chromeButton(symbol: "slider.horizontal.3",
                         label: L("Settings", "设置")) {
                changePage(.settings)
            }
        }
        .frame(height: 30)
    }

    private var gatewayStatus: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(data.gatewayAvailable ? theme.positive : theme.warning)
                .frame(width: 4.5, height: 4.5)
            Text(data.gatewayAvailable
                ? L("Magpie live", "Magpie 在线")
                : L("Magpie offline", "Magpie 离线"))
                .font(.system(size: DashboardStyle.micro, weight: .medium))
                .foregroundColor(theme.text3)
                .lineLimit(1)
        }
        .help(data.gatewayNote ?? L("Magpie gateway status", "Magpie 网关状态"))
    }

    private func chromeButton(symbol: String, label: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(label)
                    .font(.system(size: DashboardStyle.micro, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundColor(theme.text2)
            .padding(.horizontal, 7)
            .frame(height: DashboardStyle.controlHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(DashboardPressStyle(hover: theme.hover))
        .help(label)
        .accessibilityLabel(Text(label))
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .overview:
            if data.providers.isEmpty {
                emptyOverview
            } else {
                switch design {
                case .atlas: atlasOverview
                case .matrix: matrixOverview
                case .spotlight: spotlightOverview
                case .adaptive: adaptiveOverview
                }
            }
        case .provider(let id):
            providerDetail(id)
        case .history:
            historyPage
        case .settings:
            settingsPage
        }
    }

    private var emptyOverview: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer().frame(height: 14)
            heroMetric
            Text(L("All provider rows are hidden for this panel. Display settings were not changed.",
                   "当前面板隐藏了所有供应商；显示配置没有被改动。"))
                .font(.system(size: DashboardStyle.body))
                .foregroundColor(theme.text2)
                .fixedSize(horizontal: false, vertical: true)
            Button(L("Open display settings", "打开显示设置")) {
                changePage(.settings)
            }
            .buttonStyle(.plain)
            .foregroundColor(theme.text)
        }
    }

    private var dashboardWash: some View {
        LinearGradient(colors: [
            DashboardTone.qwen.color(dark: theme.dark).opacity(theme.dark ? 0.09 : 0.055),
            DashboardTone.codex.color(dark: theme.dark).opacity(theme.dark ? 0.075 : 0.04),
            Color.clear,
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func changePage(_ target: DashboardPage) {
        if reduceMotion {
            page = target
        } else {
            withAnimation(.easeOut(duration: 0.17)) { page = target }
        }
    }

    // MARK: Atlas

    @ViewBuilder
    private var atlasOverview: some View {
        if width < 460 {
            VStack(alignment: .leading, spacing: 15) {
                HStack(alignment: .top, spacing: 15) {
                    compactHeroMetric
                        .frame(maxWidth: .infinity, alignment: .leading)
                    compactActivitySummary
                        .frame(width: 142, alignment: .leading)
                }
                Rectangle().fill(theme.hairline).frame(height: DashboardStyle.hairline)
                VStack(spacing: 0) {
                    ForEach(Array(data.providers.prefix(3))) { provider in
                        providerAtlasLedgerRow(provider)
                    }
                }
                moreProvidersRow(shown: 3)
                overviewFooter
            }
            .padding(.top, 11)
        } else {
            VStack(alignment: .leading, spacing: DashboardStyle.sectionGap) {
                HStack(alignment: .top, spacing: 22) {
                    heroMetric
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Rectangle().fill(theme.hairline).frame(width: DashboardStyle.hairline)
                    activitySummary
                        .frame(width: 188, alignment: .leading)
                }
                .padding(.top, 13)
                // Atlas is the menu-bar panel's trusted inventory: show every
                // enabled provider up to a full two-column grid instead of
                // hiding the final provider behind an ambiguous "more" row.
                providerRows(pinnedOnly: min(data.providers.count, 6), columns: 2)
                moreProvidersRow(shown: min(data.providers.count, 6))
                overviewFooter
            }
        }
    }

    private var heroMetric: some View {
        let value = DashboardFormat.heroTokens(data.todayTokens)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("Today", "今日"))
                    .font(.system(size: DashboardStyle.caption, weight: .semibold))
                    .foregroundColor(theme.text3)
                if data.attentionCount > 0 {
                    Text(L("\(data.attentionCount) need attention", "\(data.attentionCount) 项需关注"))
                        .font(.system(size: DashboardStyle.micro, weight: .semibold))
                        .foregroundColor(theme.warning)
                        .lineLimit(1)
                }
            }
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(value.figure)
                    .font(.system(size: DashboardStyle.heroFigure, weight: .semibold))
                    .kerning(DashboardStyle.heroFigure * -0.045)
                    .foregroundColor(theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(value.unit)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(theme.text2)
                    .lineLimit(1)
            }
            DashboardTrend(values: data.recentTokens,
                           tint: DashboardTone.qwen.color(dark: theme.dark))
                .frame(width: 142, height: 29)
        }
    }

    private var compactHeroMetric: some View {
        let value = DashboardFormat.heroTokens(data.todayTokens)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(L("Today", "今日"))
                    .font(.system(size: DashboardStyle.caption, weight: .semibold))
                    .foregroundColor(theme.text3)
                if data.attentionCount > 0 {
                    Text(L("\(data.attentionCount) alerts", "\(data.attentionCount) 项需关注"))
                        .font(.system(size: DashboardStyle.micro, weight: .semibold))
                        .foregroundColor(theme.warning)
                        .lineLimit(1)
                }
            }
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(value.figure)
                    .font(.system(size: 34, weight: .semibold))
                    .kerning(-1.25)
                    .foregroundColor(theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(value.unit)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(theme.text2)
                    .lineLimit(1)
            }
            DashboardTrend(values: data.recentTokens,
                           tint: DashboardTone.qwen.color(dark: theme.dark))
                .frame(height: 25)
        }
    }

    private var compactActivitySummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(data.activeSessions > 0 ? theme.positive : theme.text3)
                    .frame(width: 5, height: 5)
                Text(data.activeSessions > 0
                    ? L("\(data.activeSessions) active", "\(data.activeSessions) 个进行中")
                    : L("No active", "无进行中"))
                    .font(.system(size: DashboardStyle.caption, weight: .medium))
                    .foregroundColor(theme.text2)
                    .lineLimit(1)
            }
            HStack(spacing: 16) {
                DashboardMetricPair(label: L("This week", "本周"),
                                    value: DashboardFormat.compactTokens(data.weekTokens),
                                    theme: theme)
                DashboardMetricPair(label: L("Sessions", "会话"),
                                    value: data.todaySessions.map(String.init) ?? "—",
                                    theme: theme)
            }
            Text(L("Updated \(DashboardFormat.age(data.updatedAt))",
                   "更新于 \(DashboardFormat.age(data.updatedAt))"))
                .font(.system(size: DashboardStyle.micro, weight: .medium))
                .foregroundColor(theme.text3)
                .lineLimit(1)
        }
    }

    private var activitySummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Circle()
                    .fill(data.activeSessions > 0 ? theme.positive : theme.text3)
                    .frame(width: 5, height: 5)
                Text(data.activeSessions > 0
                    ? L("\(data.activeSessions) active now", "\(data.activeSessions) 个会话进行中")
                    : L("No active session", "没有进行中的会话"))
                    .font(.system(size: DashboardStyle.body, weight: .medium))
                    .foregroundColor(theme.text2)
                    .lineLimit(1)
            }
            HStack(spacing: 18) {
                DashboardMetricPair(label: L("This week", "本周"),
                                    value: DashboardFormat.compactTokens(data.weekTokens),
                                    theme: theme)
                DashboardMetricPair(label: L("Sessions today", "今日会话"),
                                    value: data.todaySessions.map(String.init) ?? "—",
                                    theme: theme)
            }
        }
    }

    @ViewBuilder
    private func providerRows(pinnedOnly limit: Int, columns: Int) -> some View {
        let providers = Array(data.providers.prefix(limit))
        let effectiveColumns = min(columns, max(providers.count, 1))
        if effectiveColumns == 1 {
            VStack(spacing: 11) {
                ForEach(providers) { provider in providerAtlasTile(provider) }
            }
        } else if effectiveColumns == 2 {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 22,
                                                        alignment: .top),
                                     count: 2),
                      alignment: .leading, spacing: 13) {
                ForEach(providers) { provider in providerAtlasTile(provider) }
            }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12,
                                                        alignment: .top),
                                     count: effectiveColumns),
                      alignment: .leading, spacing: 10) {
                ForEach(providers) { provider in providerMatrixTile(provider) }
            }
        }
    }

    private func providerAtlasTile(_ provider: DashboardProvider) -> some View {
        Button {
            changePage(.provider(provider.id))
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    DashboardProviderIcon(provider: provider, theme: theme, model: model)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(provider.name)
                            .font(.system(size: DashboardStyle.title, weight: .semibold))
                            .foregroundColor(theme.text)
                            .lineLimit(2)
                        Text(provider.subtitle)
                            .font(.system(size: DashboardStyle.micro, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    DashboardProviderStatus(availability: provider.availability, theme: theme)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(theme.text3)
                }
                providerCompactBody(provider)
                if provider.todayTokens != nil {
                    providerUsageFootnote(provider)
                }
            }
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, minHeight: 81, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DashboardPressStyle(hover: theme.hover))
        .accessibilityLabel(Text(L("Open \(provider.name) details", "查看 \(provider.name) 详情")))
    }

    /// Narrow Atlas deliberately changes information structure instead of squeezing
    /// the two-column card down. Each provider becomes one ledger row: identity,
    /// type-specific quota/balance facts, and reset timing share one baseline grid.
    private func providerAtlasLedgerRow(_ provider: DashboardProvider) -> some View {
        Button {
            changePage(.provider(provider.id))
        } label: {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 9) {
                    DashboardProviderIcon(provider: provider, theme: theme, model: model, size: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(theme.text)
                            .lineLimit(1)
                        Text(provider.subtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                    .frame(minWidth: 82, maxWidth: 120, alignment: .leading)
                    Spacer(minLength: 8)
                    providerAtlasLedgerMetrics(provider)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(theme.text3)
                }
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .center)
                Rectangle()
                    .fill(theme.hairline)
                    .frame(height: 0.6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(DashboardPressStyle(hover: theme.hover))
        .accessibilityLabel(Text(L("Open \(provider.name) details", "查看 \(provider.name) 详情")))
    }

    @ViewBuilder
    private func providerAtlasLedgerMetrics(_ provider: DashboardProvider) -> some View {
        if provider.quotas.count >= 2 {
            HStack(alignment: .top, spacing: 14) {
                ForEach(Array(provider.quotas.prefix(2).enumerated()), id: \.offset) { _, quota in
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(quota.label.uppercased())
                            .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(theme.text3)
                            Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor((quota.remainingPercent ?? 100) <= 20
                                    ? theme.critical : theme.text)
                        }
                        Text(DashboardFormat.countdown(quota.resetAt))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                }
            }
        } else if let quota = provider.leadingQuota {
            VStack(alignment: .trailing, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(quota.label.uppercased())
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(theme.text3)
                    Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor((quota.remainingPercent ?? 100) <= 20
                            ? theme.critical : theme.text)
                }
                Text(DashboardFormat.countdown(quota.resetAt))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(theme.text3)
            }
        } else {
            VStack(alignment: .trailing, spacing: 2) {
                Text(provider.mainMetric)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(theme.text)
                    .lineLimit(1)
                Text(provider.todayTokens.map {
                    provider.usageLabel + " " + DashboardFormat.compactTokens($0)
                } ?? provider.mainMetricLabel)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(theme.text3)
                    .lineLimit(1)
            }
        }
    }

    private func providerUsageFootnote(_ provider: DashboardProvider) -> some View {
        HStack(spacing: 5) {
            Rectangle()
                .fill(provider.tone.color(dark: theme.dark).opacity(0.55))
                .frame(width: 8, height: 1)
            Text(provider.usageLabel)
                .foregroundColor(theme.text3)
            Spacer(minLength: 5)
            Text(DashboardFormat.compactTokens(provider.todayTokens))
                .foregroundColor(theme.text2)
        }
        .font(.system(size: DashboardStyle.micro, weight: .medium))
        .lineLimit(1)
    }

    @ViewBuilder
    private func providerCompactBody(_ provider: DashboardProvider) -> some View {
        if provider.quotas.count >= 2 {
            HStack(alignment: .top, spacing: 15) {
                ForEach(Array(provider.quotas.prefix(2).enumerated()), id: \.offset) { _, quota in
                    DashboardQuotaInline(quota: quota, tone: provider.tone, theme: theme)
                }
            }
        } else if let quota = provider.quotas.first {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.mainMetric)
                        .font(.system(size: 24, weight: .semibold))
                        .kerning(-0.6)
                        .foregroundColor((quota.remainingPercent ?? 100) <= 20
                            ? theme.critical : theme.text)
                    Text(provider.mainMetricLabel)
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                }
                VStack(alignment: .leading, spacing: 6) {
                    DashboardMiniMeter(percent: quota.remainingPercent,
                                       tint: provider.tone.color(dark: theme.dark),
                                       theme: theme)
                    Text(DashboardFormat.reset(quota.resetAt))
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                        .lineLimit(1)
                }
            }
        } else if provider.balanceText != nil {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(provider.balanceText ?? "—")
                    .font(.system(size: 23, weight: .semibold))
                    .kerning(-0.5)
                    .foregroundColor(theme.text)
                Spacer(minLength: 6)
                if let used = provider.secondaryBalanceText {
                    Text(L("Spent \(used)", "已花 \(used)"))
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                        .lineLimit(1)
                }
            }
        } else {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(DashboardFormat.compactTokens(provider.todayTokens))
                    .font(.system(size: 22, weight: .semibold))
                    .kerning(-0.45)
                    .foregroundColor(theme.text)
                Text(provider.usageLabel)
                    .font(.system(size: DashboardStyle.micro, weight: .medium))
                    .foregroundColor(theme.text3)
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Matrix

    @ViewBuilder
    private var matrixOverview: some View {
        if width < 460 {
            VStack(alignment: .leading, spacing: 15) {
                heroMetric
                activitySummary
                Rectangle().fill(theme.hairline).frame(height: DashboardStyle.hairline)
                matrixProviderGrid(pinnedOnly: 4, preferredColumns: 2)
                moreProvidersRow(shown: 4)
                overviewFooter
            }
            .padding(.top, 12)
        } else {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom, spacing: 18) {
                    heroMetric
                        .frame(maxWidth: .infinity, alignment: .leading)
                    activitySummary
                        .frame(width: 205)
                }
                .padding(.top, 12)
                Rectangle().fill(theme.hairline).frame(height: DashboardStyle.hairline)
                matrixProviderGrid(pinnedOnly: 6, preferredColumns: 3)
                moreProvidersRow(shown: 6)
                HStack(spacing: 10) {
                    Text(L("Tap a provider for details", "点击供应商查看详情"))
                    Spacer(minLength: 8)
                    Button(L("Manage display", "管理显示")) {
                        changePage(.settings)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(theme.text2)
                }
                .font(.system(size: DashboardStyle.micro, weight: .medium))
                .foregroundColor(theme.text3)
                .frame(height: 22)
                overviewFooter
            }
        }
    }

    @ViewBuilder
    private func matrixProviderGrid(pinnedOnly limit: Int,
                                    preferredColumns: Int) -> some View {
        let items = Array(data.providers.prefix(limit))
        let columns = matrixColumnCount(items.count, preferred: preferredColumns)
        if items.count == 1, let provider = items.first {
            adaptiveFocus(provider)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12,
                                                        alignment: .top),
                                     count: columns),
                      alignment: .leading, spacing: 10) {
                ForEach(items) { provider in providerMatrixTile(provider) }
            }
        }
    }

    private func matrixColumnCount(_ count: Int, preferred: Int) -> Int {
        if count <= 2 { return max(1, count) }
        if count == 4 { return 2 }
        return preferred
    }

    private func providerMatrixTile(_ provider: DashboardProvider) -> some View {
        Button {
            changePage(.provider(provider.id))
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    DashboardProviderIcon(provider: provider, theme: theme, model: model, size: 17)
                    Text(provider.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(theme.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 3)
                    DashboardProviderStatus(availability: provider.availability, theme: theme)
                }
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(provider.mainMetric)
                        .font(.system(size: 21, weight: .semibold))
                        .kerning(-0.4)
                        .foregroundColor(provider.tone.color(dark: theme.dark))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Spacer(minLength: 2)
                    if let quota = provider.leadingQuota {
                        Text(DashboardFormat.countdown(quota.resetAt))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else if let tokens = provider.todayTokens {
                        Text(DashboardFormat.compactTokens(tokens))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                }
                if let quota = provider.leadingQuota {
                    DashboardMiniMeter(percent: quota.remainingPercent,
                                       tint: provider.tone.color(dark: theme.dark),
                                       theme: theme)
                } else {
                    Rectangle()
                        .fill(theme.hairline)
                        .frame(height: 4)
                        .clipShape(Capsule())
                }
                HStack(spacing: 5) {
                    Text(provider.kind == .balance
                        ? (provider.secondaryBalanceText.map { L("Spent \($0)", "已花 \($0)") } ?? "")
                        : (provider.models.first.map { DashboardFormat.modelName($0.name) }
                            ?? provider.mainMetricLabel))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let today = provider.todayTokens {
                        Text(DashboardFormat.compactTokens(today))
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(theme.text3)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(theme.raised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(theme.hairline, lineWidth: 0.6)
            )
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(DashboardPressStyle(hover: theme.hover))
        .accessibilityLabel(Text(L("Open \(provider.name) details", "查看 \(provider.name) 详情")))
    }

    // MARK: Spotlight

    private var spotlightOverview: some View {
        let primary = data.providers.first(where: { $0.id == spotlightID })
            ?? data.providers.first(where: { $0.isPrimary })
            ?? data.providers[0]
        let secondary = data.providers.filter { $0.id != primary.id }
        return VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Text(L("Primary", "主力"))
                            .font(.system(size: DashboardStyle.micro, weight: .bold))
                            .foregroundColor(primary.tone.color(dark: theme.dark))
                        Spacer(minLength: 6)
                        DashboardProviderStatus(availability: primary.availability, theme: theme)
                    }
                    Button {
                        changePage(.provider(primary.id))
                    } label: {
                        HStack(spacing: 9) {
                            DashboardProviderIcon(provider: primary, theme: theme, model: model, size: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(primary.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(theme.text)
                                Text(primary.subtitle)
                                    .font(.system(size: DashboardStyle.micro, weight: .medium))
                                    .foregroundColor(theme.text3)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(theme.text3)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(DashboardPressStyle(hover: theme.hover))
                    if primary.quotas.count >= 2 {
                        HStack(alignment: .top, spacing: 16) {
                            ForEach(Array(primary.quotas.prefix(2).enumerated()), id: \.offset) { _, quota in
                                DashboardQuotaInline(quota: quota, tone: primary.tone, theme: theme)
                            }
                        }
                    } else if let quota = primary.quotas.first {
                        HStack(alignment: .center, spacing: 12) {
                            Text(primary.mainMetric)
                                .font(.system(size: 34, weight: .semibold))
                                .kerning(-0.8)
                                .foregroundColor(primary.tone.color(dark: theme.dark))
                            VStack(alignment: .leading, spacing: 5) {
                                DashboardMiniMeter(percent: quota.remainingPercent,
                                                   tint: primary.tone.color(dark: theme.dark),
                                                   theme: theme)
                                Text(DashboardFormat.reset(quota.resetAt))
                                    .font(.system(size: DashboardStyle.micro, weight: .medium))
                                    .foregroundColor(theme.text3)
                            }
                        }
                    } else {
                        HStack(alignment: .lastTextBaseline, spacing: 5) {
                            Text(primary.mainMetric)
                                .font(.system(size: 32, weight: .semibold))
                                .kerning(-0.7)
                                .foregroundColor(theme.text)
                            Text(primary.mainMetricLabel)
                                .font(.system(size: DashboardStyle.caption, weight: .medium))
                                .foregroundColor(theme.text3)
                        }
                    }
                }
                .padding(13)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(primary.tone.color(dark: theme.dark).opacity(theme.dark ? 0.07 : 0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(primary.tone.color(dark: theme.dark).opacity(0.16),
                                      lineWidth: 0.7)
                )
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 11) {
                    heroMetric
                    activitySummary
                }
                .frame(width: 210, alignment: .leading)
                .padding(.top, 1)
            }
            .padding(.top, 12)
            Rectangle().fill(theme.hairline).frame(height: DashboardStyle.hairline)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(secondary.prefix(5))) { provider in
                    spotlightRow(provider, active: false)
                }
            }
            moreProvidersRow(shown: min(5, secondary.count) + 1)
            overviewFooter
        }
    }

    private func spotlightRow(_ provider: DashboardProvider, active: Bool) -> some View {
        Button {
            spotlightID = provider.id
        } label: {
            HStack(spacing: 9) {
                DashboardProviderIcon(provider: provider, theme: theme, model: model, size: 17)
                VStack(alignment: .leading, spacing: 1) {
                    Text(provider.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(theme.text)
                        .lineLimit(1)
                    Text(providerRowSubtitle(provider))
                        .font(.system(size: 9)
                            .weight(.medium))
                        .foregroundColor(theme.text3)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let quota = provider.leadingQuota {
                    Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor((quota.remainingPercent ?? 100) <= 20
                            ? theme.critical : theme.text)
                    Text(DashboardFormat.countdown(quota.resetAt))
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                        .frame(width: 92, alignment: .trailing)
                        .lineLimit(1)
                } else {
                    Text(provider.mainMetric)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(theme.text)
                    Text(provider.todayTokens.map(DashboardFormat.compactTokens) ?? "")
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                        .frame(width: 72, alignment: .trailing)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(DashboardPressStyle(hover: theme.hover))
        .accessibilityLabel(Text(L("Make \(provider.name) the focused provider",
                                   "将 \(provider.name) 设为主视图")))
    }

    private func providerRowSubtitle(_ provider: DashboardProvider) -> String {
        guard let today = provider.todayTokens else { return provider.subtitle }
        let usage = provider.usageLabel + " " + DashboardFormat.compactTokens(today)
        return [provider.subtitle, usage].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Adaptive

    private var adaptiveOverview: some View {
        let focused = data.providers.first(where: { $0.id == spotlightID })
            ?? data.providers.first(where: { $0.isPrimary })
            ?? data.providers[0]
        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 16) {
                heroMetric
                    .frame(maxWidth: .infinity, alignment: .leading)
                activitySummary
                    .frame(width: 196, alignment: .leading)
            }
            .padding(.top, 12)
            providerPicker(focused)
            Rectangle().fill(theme.hairline).frame(height: DashboardStyle.hairline)
            adaptiveFocus(focused)
            moreProvidersRow(shown: min(5, data.providers.count))
            overviewFooter
        }
    }

    private func providerPicker(_ focused: DashboardProvider) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(data.providers.prefix(5)) { provider in
                    let active = provider.id == focused.id
                    Button {
                        spotlightID = provider.id
                    } label: {
                        HStack(spacing: 5) {
                            DashboardProviderIcon(provider: provider, theme: theme,
                                                  model: model, size: 14)
                            Text(provider.name)
                                .font(.system(size: 10, weight: active ? .semibold : .medium))
                                .foregroundColor(active ? theme.text : theme.text2)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 25)
                        .background(
                            Capsule().fill(active
                                ? provider.tone.color(dark: theme.dark).opacity(0.15)
                                : theme.raised)
                        )
                        .overlay(
                            Capsule().strokeBorder(active
                                ? provider.tone.color(dark: theme.dark).opacity(0.24)
                                : theme.hairline, lineWidth: 0.6)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
                if data.providers.count > 5 {
                    Button {
                        changePage(.settings)
                    } label: {
                        Text("+\(data.providers.count - 5)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(theme.text2)
                            .padding(.horizontal, 9)
                            .frame(height: 25)
                            .background(Capsule().fill(theme.raised))
                            .overlay(Capsule().strokeBorder(theme.hairline, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                    .help(L("Manage all providers", "管理全部供应商"))
                }
            }
        }
    }

    private func adaptiveFocus(_ provider: DashboardProvider) -> some View {
        Button {
            changePage(.provider(provider.id))
        } label: {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 8) {
                        DashboardProviderIcon(provider: provider, theme: theme,
                                              model: model, size: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(provider.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(theme.text)
                            Text(provider.subtitle)
                                .font(.system(size: DashboardStyle.micro, weight: .medium))
                                .foregroundColor(theme.text3)
                        }
                        Spacer(minLength: 4)
                        DashboardProviderStatus(availability: provider.availability, theme: theme)
                    }
                    if provider.quotas.count >= 2 {
                        HStack(alignment: .top, spacing: 16) {
                            ForEach(Array(provider.quotas.prefix(2).enumerated()), id: \.offset) { _, quota in
                                DashboardQuotaInline(quota: quota, tone: provider.tone, theme: theme)
                            }
                        }
                    } else if let quota = provider.quotas.first {
                        HStack(alignment: .center, spacing: 13) {
                            Text(provider.mainMetric)
                                .font(.system(size: 33, weight: .semibold))
                                .kerning(-0.7)
                                .foregroundColor(provider.tone.color(dark: theme.dark))
                            VStack(alignment: .leading, spacing: 5) {
                                DashboardMiniMeter(percent: quota.remainingPercent,
                                                   tint: provider.tone.color(dark: theme.dark),
                                                   theme: theme)
                                Text(DashboardFormat.reset(quota.resetAt))
                                    .font(.system(size: DashboardStyle.micro, weight: .medium))
                                    .foregroundColor(theme.text3)
                            }
                        }
                    } else {
                        HStack(alignment: .lastTextBaseline, spacing: 6) {
                            Text(provider.mainMetric)
                                .font(.system(size: 31, weight: .semibold))
                                .kerning(-0.65)
                                .foregroundColor(theme.text)
                            Text(provider.mainMetricLabel)
                                .font(.system(size: DashboardStyle.caption, weight: .medium))
                                .foregroundColor(theme.text3)
                        }
                    }
                    HStack(spacing: 20) {
                        DashboardMetricPair(label: provider.usageLabel,
                                            value: DashboardFormat.compactTokens(provider.todayTokens),
                                            theme: theme)
                        if let balance = provider.balanceText {
                            DashboardMetricPair(label: L("Balance", "余额"), value: balance, theme: theme)
                        }
                    }
                }
                if !provider.models.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(L("Models today", "今日模型"))
                            .font(.system(size: DashboardStyle.micro, weight: .semibold))
                            .foregroundColor(theme.text3)
                        DashboardModelConstituency(rows: provider.models,
                                                   tone: provider.tone, theme: theme)
                    }
                    .frame(width: 168, alignment: .leading)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(provider.tone.color(dark: theme.dark).opacity(theme.dark ? 0.065 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(provider.tone.color(dark: theme.dark).opacity(0.15),
                                  lineWidth: 0.7)
            )
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .buttonStyle(DashboardPressStyle(hover: theme.hover))
        .accessibilityLabel(Text(L("Open \(provider.name) details", "查看 \(provider.name) 详情")))
    }

    // MARK: Shared overview pieces

    @ViewBuilder
    private func moreProvidersRow(shown: Int) -> some View {
        if data.providers.count > shown {
            let hidden = Array(data.providers.dropFirst(shown).prefix(3))
                .map(\.name)
                .joined(separator: " · ")
            Button {
                changePage(.settings)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 10, weight: .semibold))
                    Text(L("\(data.providers.count - shown) more providers",
                           "还有 \(data.providers.count - shown) 个供应商"))
                        .font(.system(size: DashboardStyle.caption, weight: .medium))
                    if width >= 460 && !hidden.isEmpty {
                        Text(hidden)
                            .font(.system(size: DashboardStyle.micro, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(L("Manage", "管理"))
                        .font(.system(size: DashboardStyle.micro, weight: .semibold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundColor(theme.text2)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(theme.raised)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(DashboardPressStyle(hover: theme.hover))
        }
    }

    private var overviewFooter: some View {
        HStack(spacing: 8) {
            Text(L("Today and week use Magpie's merged, de-duplicated series when available.",
                   "今日与本周优先使用 Magpie 去重后的合并口径。"))
                .lineLimit(2)
            Spacer(minLength: 6)
            Text(L("Updated \(DashboardFormat.age(data.updatedAt))",
                   "更新于 \(DashboardFormat.age(data.updatedAt))"))
                .lineLimit(1)
        }
        .font(.system(size: DashboardStyle.micro, weight: .medium))
        .foregroundColor(theme.text3)
        .padding(.top, 2)
    }

    // MARK: Provider detail

    @ViewBuilder
    private func providerDetail(_ id: String) -> some View {
        if let provider = data.providers.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    DashboardProviderIcon(provider: provider, theme: theme, model: model, size: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(provider.name)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(theme.text)
                        Text(provider.subtitle)
                            .font(.system(size: DashboardStyle.caption, weight: .medium))
                            .foregroundColor(theme.text3)
                    }
                    Spacer(minLength: 8)
                    Label(provider.availability.title, systemImage: "circle.fill")
                        .font(.system(size: DashboardStyle.micro, weight: .semibold))
                        .foregroundColor(theme.status(provider.availability))
                }
                .padding(.top, 15)
                providerDetailHero(provider)
                if !provider.quotas.isEmpty {
                    detailSection(title: L("Quota windows", "额度周期")) {
                        VStack(spacing: 12) {
                            ForEach(Array(provider.quotas.enumerated()), id: \.offset) { _, quota in
                                HStack(alignment: .top, spacing: 14) {
                                    DashboardQuotaInline(quota: quota, tone: provider.tone, theme: theme)
                                }
                            }
                        }
                    }
                }
                if !provider.models.isEmpty {
                    detailSection(title: L("Models used today", "今日模型用量")) {
                        DashboardModelConstituency(rows: provider.models,
                                                   tone: provider.tone, theme: theme)
                    }
                }
                detailSection(title: L("Data source", "数据来源")) {
                    VStack(alignment: .leading, spacing: 7) {
                        detailLine(L("Last updated", "最后更新"), DashboardFormat.age(data.updatedAt))
                        detailLine(L("Today", "今日"),
                                   DashboardFormat.compactTokens(provider.todayTokens))
                        if let balance = provider.balanceText {
                            detailLine(L("Balance", "余额"), balance)
                        }
                        if let spent = provider.secondaryBalanceText {
                            detailLine(L("Recorded spend", "累计已花"), spent)
                        }
                        if let note = provider.note, !note.isEmpty {
                            Text(note)
                                .font(.system(size: DashboardStyle.caption))
                                .foregroundColor(theme.warning)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        } else {
            Text(L("Provider data is no longer available.", "该供应商数据当前不可用。"))
                .foregroundColor(theme.text2)
                .padding(.top, 20)
        }
    }

    private func providerDetailHero(_ provider: DashboardProvider) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 7) {
            Text(provider.mainMetric)
                .font(.system(size: 42, weight: .semibold))
                .kerning(-1.0)
                .foregroundColor(provider.tone.color(dark: theme.dark))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(provider.mainMetricLabel)
                .font(.system(size: DashboardStyle.body, weight: .medium))
                .foregroundColor(theme.text3)
            Spacer(minLength: 8)
            if let quota = provider.leadingQuota {
                Text(DashboardFormat.countdown(quota.resetAt))
                    .font(.system(size: DashboardStyle.caption, weight: .medium))
                    .foregroundColor(theme.text2)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(provider.tone.color(dark: theme.dark).opacity(theme.dark ? 0.06 : 0.04))
        )
    }

    private func detailSection<Content: View>(title: String,
                                              @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title)
                .font(.system(size: DashboardStyle.caption, weight: .semibold))
                .foregroundColor(theme.text3)
            content()
        }
        .padding(.top, 4)
    }

    private func detailLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundColor(theme.text2)
            Spacer(minLength: 12)
            Text(value)
                .foregroundColor(theme.text)
                .lineLimit(1)
        }
        .font(.system(size: DashboardStyle.caption, weight: .medium))
        .frame(height: 18)
    }

    // MARK: History

    private var historyPage: some View {
        let days = DashboardHistoryWindow.visible(data.heatDays, range: historyRange)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("Usage history", "用量历史"))
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(theme.text)
                Spacer()
                Text(L("Magpie merged series", "Magpie 合并口径"))
                    .font(.system(size: DashboardStyle.micro, weight: .medium))
                    .foregroundColor(theme.text3)
            }
            .padding(.top, 15)
            historyRangePicker
            if days.contains(where: { $0.tokens > 0 }) {
                dashboardHeatmap(days)
            } else {
                Text(L("Daily history is unavailable.", "每日历史暂不可用。"))
                    .font(.system(size: DashboardStyle.body))
                    .foregroundColor(theme.text2)
            }
            HStack(spacing: 26) {
                DashboardMetricPair(label: L("Peak day", "峰值日"),
                                    value: DashboardHistoryWindow.peakText(days),
                                    theme: theme)
                DashboardMetricPair(label: L("Active days", "活跃天"),
                                    value: "\(DashboardHistoryWindow.activeDays(days))",
                                    theme: theme)
                Spacer()
            }
            overviewFooter
        }
    }

    private func dashboardHeatmap(_ days: [MagpieDecode.HeatDay]) -> some View {
        DashboardHeatmapView(days: days,
                             availableWidth: width - DashboardStyle.pad * 2,
                             theme: theme)
    }

    private var historyRangePicker: some View {
        let choices: [(Int, String)] = [
            (30, L("30 days", "30 天")),
            (90, L("3 months", "3 个月")),
            (180, L("6 months", "6 个月")),
            (365, L("1 year", "1 年")),
        ]
        return HStack(spacing: 4) {
            ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                let active = historyRange == choice.0
                Button {
                    if reduceMotion {
                        historyRange = choice.0
                    } else {
                        withAnimation(.easeOut(duration: 0.14)) { historyRange = choice.0 }
                    }
                } label: {
                    Text(choice.1)
                        .font(.system(size: DashboardStyle.micro,
                                      weight: active ? .semibold : .medium))
                        .foregroundColor(active ? theme.text : theme.text3)
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(Capsule().fill(active
                            ? DashboardTone.qwen.color(dark: theme.dark).opacity(0.13)
                            : Color.clear))
                        .overlay(
                            Capsule().strokeBorder(active ? theme.hairline : Color.clear,
                                                   lineWidth: 0.6)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            Spacer()
        }
    }

    // MARK: Settings

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Display & Touch Bar", "显示与 Touch Bar"))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(theme.text)
                    Text(L("Each surface keeps its own providers and order.",
                           "菜单栏、面板与 Touch Bar 各自保存供应商和顺序。"))
                        .font(.system(size: DashboardStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                }
                Spacer()
            }
            .padding(.top, 15)
            DisplayConfigCard(model: model, skin: PanelSkin(dark: theme.dark),
                              availableWidth: width - DashboardStyle.pad * 2)
            qwenCookieSettingsCard
            overviewFooter
        }
    }

    private var qwenCookieSettingsCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "link.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(DashboardTone.qwen.color(dark: theme.dark))
                Text(L("Qwen Token Plan", "千问 Token Plan"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(theme.text)
                Spacer()
                Text(model.qwenCookieConfigured
                    ? L("Official Cookie connected", "官网 Cookie 已连接")
                    : L("Not connected", "未连接"))
                    .font(.system(size: DashboardStyle.micro, weight: .medium))
                    .foregroundColor(model.qwenCookieConfigured ? theme.positive : theme.warning)
            }
            Text(model.qwenCookieMessage
                ?? L("Read-only quota through the Cookie from your signed-in Safari console. The Cookie is stored only in Keychain; it is never read from Safari automatically.",
                     "使用你在 Safari 登录的千问控制台 Cookie 进行只读额度查询。Cookie 只保存到钥匙串，Quoton 不会自动读取 Safari。"))
                .font(.system(size: DashboardStyle.micro, weight: .medium))
                .foregroundColor(model.qwenCookieMessage == nil ? theme.text2 : theme.warning)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 7) {
                cookieSettingsButton(
                    model.qwenCookieConfigured
                        ? L("Replace Cookie", "更换 Cookie")
                        : L("Connect Cookie", "连接 Cookie"),
                    emphasized: true,
                    action: model.onConfigureQwenCookie
                )
                cookieSettingsButton(L("Open official page", "打开官网"),
                                     action: model.onOpenQwenUsage)
                if model.qwenCookieConfigured {
                    cookieSettingsButton(L("Disconnect", "断开"),
                                         action: model.onClearQwenCookie)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(theme.raised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(theme.hairline, lineWidth: 0.7))
    }

    private func cookieSettingsButton(_ title: String,
                                      emphasized: Bool = false,
                                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: DashboardStyle.micro, weight: .semibold))
                .foregroundColor(emphasized
                    ? (theme.dark ? Color.black.opacity(0.86) : Color.white.opacity(0.96))
                    : theme.text2)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Capsule().fill(emphasized
                    ? DashboardTone.qwen.color(dark: theme.dark)
                    : theme.hover))
                .overlay(Capsule().strokeBorder(
                    emphasized ? Color.clear : theme.hairline,
                    lineWidth: 0.7))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// History lives on its own dashboard page now. A single tracking surface owns
/// the grid and maps local coordinates to the anchored date bubble; this avoids
/// the inactive-panel event gaps caused by attaching one AppKit view per square.
struct DashboardHeatmapView: View {
    let days: [MagpieDecode.HeatDay]
    let availableWidth: CGFloat
    let theme: DashboardTheme

    @State private var hovered: (day: MagpieDecode.HeatDay, frame: CGRect)?

    private let gap: CGFloat = 3
    private let weekdayWidth: CGFloat = 17
    private let tooltipWidth: CGFloat = 176
    private let tooltipHeight: CGFloat = 48
    private let debugHover = ProcessInfo.processInfo.environment["QS_DEBUG_HEAT_HOVER"] == "1"

    var body: some View {
        let columns = Self.columns(days)
        let cell = cellSize(columns.count)
        let gridHeight = cell * 7 + gap * 6
        return GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                HStack(alignment: .top, spacing: 7) {
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { row in
                            Text(["一", "", "三", "", "五", "", "日"][row])
                                .font(.system(size: 8, weight: .medium))
                                .foregroundColor(theme.text3)
                                .frame(width: 10, height: cell, alignment: .trailing)
                        }
                    }
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                            VStack(spacing: gap) {
                                ForEach(0..<7, id: \.self) { row in
                                    if let day = column[row] {
                                        cellView(day, cell: cell)
                                    } else {
                                        RoundedRectangle(cornerRadius: 2,
                                                         style: .continuous)
                                            .fill(Color.clear)
                                            .frame(width: cell, height: cell)
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: gridWidth(columns.count, cell: cell),
                           height: gridHeight,
                           alignment: .topLeading)
                    .modifier(
                        // Modern SwiftUI gets continuous local coordinates
                        // directly. Older systems retain the AppKit fallback.
                        DashboardHeatHoverModifier { point in
                            updateHover(at: point,
                                        columns: columns,
                                        cell: cell)
                        }
                    )
                }
                if let hovered {
                    DashboardHeatTooltip(day: hovered.day)
                        .frame(width: tooltipWidth,
                               height: tooltipHeight,
                               alignment: .leading)
                        .position(position(cell: hovered.frame,
                                           bounds: CGSize(width: proxy.size.width,
                                                          height: proxy.size.height)))
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: gridHeight)
        .onChange(of: days.map(\.label)) { _ in
            // A range switch replaces the entire grid; an anchored value from
            // the previous range must not float over unrelated new cells.
            hovered = nil
        }
    }

    private func cellView(_ day: MagpieDecode.HeatDay, cell: CGFloat) -> some View {
        let peak = max(days.map(\.tokens).max() ?? 1, 1)
        let level = min(1.0, max(0.26, Double(day.tokens) / Double(peak)))
        let fill = day.tokens > 0
            ? DashboardTone.qwen.color(dark: theme.dark).opacity(0.25 + level * 0.70)
            : theme.track
        return RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(fill)
            .frame(width: cell, height: cell)
            .accessibilityLabel(Text(DashboardHeatTooltip.lines(day).date + "，"
                                     + DashboardHeatTooltip.lines(day).tokens))
    }

    private func gridWidth(_ columnCount: Int, cell: CGFloat) -> CGFloat {
        guard columnCount > 0 else { return 0 }
        return CGFloat(columnCount) * cell + CGFloat(columnCount - 1) * gap
    }

    private func updateHover(at point: CGPoint?,
                             columns: [[MagpieDecode.HeatDay?]],
                             cell: CGFloat) {
        if debugHover { print("HEAT location", point.map { "\($0.x),\($0.y)" } ?? "nil") }
        guard let point,
              let hit = Self.hitTest(point, columns: columns, cell: cell, gap: gap) else {
            guard hovered != nil else { return }
            withAnimation(.easeOut(duration: 0.12)) { hovered = nil }
            return
        }
        let originX = weekdayWidth + 7
        let frame = CGRect(x: originX + CGFloat(hit.column) * (cell + gap),
                           y: CGFloat(hit.row) * (cell + gap),
                           width: cell,
                           height: cell)
        if hovered?.day.label != hit.day.label || hovered?.frame != frame {
            hovered = (hit.day, frame)
        }
    }

    static func hitTest(_ point: CGPoint,
                        columns: [[MagpieDecode.HeatDay?]],
                        cell: CGFloat,
                        gap: CGFloat) -> (day: MagpieDecode.HeatDay,
                                          column: Int,
                                          row: Int)? {
        guard cell > 0, gap >= 0, point.x >= 0, point.y >= 0 else { return nil }
        let stride = cell + gap
        let column = Int(floor(point.x / stride))
        let row = Int(floor(point.y / stride))
        guard columns.indices.contains(column),
              (0..<7).contains(row) else { return nil }
        let inCellX = point.x - CGFloat(column) * stride
        let inCellY = point.y - CGFloat(row) * stride
        guard inCellX >= 0, inCellX <= cell,
              inCellY >= 0, inCellY <= cell,
              columns[column].indices.contains(row),
              let day = columns[column][row] else { return nil }
        return (day, column, row)
    }

    private func cellSize(_ columnCount: Int) -> CGFloat {
        guard columnCount > 0 else { return 8 }
        let usable = max(24, availableWidth - weekdayWidth)
        return max(6, min(16,
            (usable - CGFloat(columnCount - 1) * gap) / CGFloat(columnCount)))
    }

    private func position(cell: CGRect, bounds: CGSize) -> CGPoint {
        let margin: CGFloat = 3
        let gap: CGFloat = 9
        let x = min(max(cell.midX, margin + tooltipWidth / 2),
                    max(margin + tooltipWidth / 2,
                        bounds.width - margin - tooltipWidth / 2))
        let above = cell.minY - gap - tooltipHeight / 2
        let y: CGFloat
        if above - tooltipHeight / 2 >= margin {
            y = above
        } else {
            let below = cell.maxY + gap + tooltipHeight / 2
            y = min(below,
                    max(margin + tooltipHeight / 2,
                        bounds.height - margin - tooltipHeight / 2))
        }
        return CGPoint(x: x, y: y)
    }

    static func columns(_ days: [MagpieDecode.HeatDay]) -> [[MagpieDecode.HeatDay?]] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let firstDate = days.first.flatMap({ formatter.date(from: $0.label) }),
              let start = calendar.dateInterval(of: .weekOfYear, for: firstDate)?.start else {
            return []
        }
        var result: [[MagpieDecode.HeatDay?]] = []
        var week: [MagpieDecode.HeatDay?] = Array(repeating: nil, count: 7)
        for day in days {
            guard let date = formatter.date(from: day.label) else { continue }
            let weekday = calendar.component(.weekday, from: date)
            let row = (weekday + 5) % 7
            let weekOffset = calendar.dateComponents([.weekOfYear],
                                                     from: start,
                                                     to: date).weekOfYear ?? 0
            while result.count < weekOffset {
                result.append(week)
                week = Array(repeating: nil, count: 7)
            }
            week[row] = day
        }
        result.append(week)
        return result
    }
}

private struct DashboardHeatHoverModifier: ViewModifier {
    let onMove: (CGPoint?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) {
            content
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let location):
                        onMove(location)
                    case .ended:
                        onMove(nil)
                    }
                }
                // Clicking a date is also useful in a transient glass panel,
                // and gives accessibility tooling a deterministic way to
                // reveal the same anchored value without relying on pointer
                // motion events.
                .simultaneousGesture(
                    SpatialTapGesture(coordinateSpace: .local)
                        .onEnded { onMove($0.location) }
                )
        } else {
            content.overlay(DashboardHeatTracking(onMove: onMove))
        }
    }
}

private struct DashboardHeatTracking: NSViewRepresentable {
    let onMove: (CGPoint?) -> Void

    func makeNSView(context: Context) -> DashboardHeatTrackingView {
        let view = DashboardHeatTrackingView()
        view.onMove = onMove
        return view
    }

    func updateNSView(_ view: DashboardHeatTrackingView, context: Context) {
        view.onMove = onMove
    }
}

private final class DashboardHeatTrackingView: NSView {
    var onMove: ((CGPoint?) -> Void)?
    private var tracking: NSTrackingArea?
    private let debugHover = ProcessInfo.processInfo.environment["QS_DEBUG_HEAT_HOVER"] == "1"

    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A non-key capture window does not accept moved events by default.
        // Both this lab window and the production glass panel need them for
        // `.activeAlways` tracking areas to report continuous cell changes.
        window?.acceptsMouseMovedEvents = true
        updateTrackingAreas()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited,
                                            .mouseMoved,
                                            .activeAlways,
                                            .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        if debugHover { print("HEAT entered", bounds) }
        report(event)
    }

    override func mouseMoved(with event: NSEvent) {
        if debugHover { print("HEAT moved", event.locationInWindow) }
        report(event)
    }

    override func mouseExited(with event: NSEvent) {
        if debugHover { print("HEAT exited") }
        onMove?(nil)
    }

    private func report(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        onMove?(bounds.contains(point) ? point : nil)
    }
}

private struct DashboardHeatTooltip: View {
    let day: MagpieDecode.HeatDay

    var body: some View {
        let lines = Self.lines(day)
        VStack(alignment: .leading, spacing: 4) {
            Text(lines.date)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.95))
                .lineLimit(1)
            Text(lines.tokens)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.white.opacity(0.72))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(red: 0.12, green: 0.12, blue: 0.14).opacity(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.28), radius: 7, y: 3)
    }

    static func lines(_ day: MagpieDecode.HeatDay) -> (date: String, tokens: String) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        var date = day.label
        if let value = formatter.date(from: day.label) {
            let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
            let index = Calendar.current.component(.weekday, from: value) - 1
            let parts = day.label.split(separator: "-")
            if parts.count == 3 {
                date = "\(parts[0])年\(Int(parts[1]) ?? 0)月\(Int(parts[2]) ?? 0)日 "
                    + weekdays[index]
            }
        }
        let tokens = day.tokens == 0 && day.calls == 0
            ? L("No usage", "无用量")
            : DashboardFormat.compactTokens(day.tokens) + " token"
        return (date, tokens)
    }
}

/// Design-lab material only. The production panel is already hosted inside the
/// real `NSGlassEffectView` created by `UsagePanelController`; using this there
/// would stack two materials. The preview renderer enables it so screenshots
/// still use an actual AppKit material rather than a hand-painted glass image.
private struct DashboardMaterialBackdrop: NSViewRepresentable {
    let dark: Bool

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        let material: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = DashboardStyle.radius
            glass.style = .clear
            glass.tintColor = NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return isDark ? NSColor(white: 0.02, alpha: 0.055)
                              : NSColor(white: 1.0, alpha: 0.13)
            }
            material = glass
        } else {
            let effect = NSVisualEffectView()
            effect.material = .sidebar
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.isEmphasized = true
            material = effect
        }
        material.autoresizingMask = [.width, .height]
        material.frame = container.bounds
        container.addSubview(material)
        container.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        return container
    }

    func updateNSView(_ view: NSView, context: Context) {
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        view.subviews.first?.frame = view.bounds
    }
}
