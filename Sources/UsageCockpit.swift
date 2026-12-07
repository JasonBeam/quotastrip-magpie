import AppKit
import SwiftUI

// Experimental menu-bar cockpit. It is opt-in through QS_COCKPIT_DESIGN and
// intentionally consumes the existing presentation model. It never reads
// credentials, changes provider configuration, or invents cross-provider totals.

enum CockpitLayout: String, CaseIterable {
    case signal
    case focus
    case receipt

    var title: String {
        switch self {
        case .signal: return L("Signal Desk", "信号驾驶台")
        case .focus: return L("Focus Console", "焦点控制台")
        case .receipt: return L("Receipt Ledger", "小票账本")
        }
    }

    var surfaceWidth: CGFloat {
        switch self {
        case .signal: return 560
        case .focus: return 580
        case .receipt: return 520
        }
    }
}

enum CockpitExperiment {
    static var design: CockpitLayout? {
        guard let raw = ProcessInfo.processInfo.environment["QS_COCKPIT_DESIGN"] else {
            return nil
        }
        return CockpitLayout(rawValue: raw.lowercased())
    }
}

enum CockpitPage: Equatable {
    case overview
    case provider(String)
    case history
    case settings
}

private enum CockpitSeverity: Int {
    case calm
    case notice
    case warning
    case critical

    func color(_ theme: CockpitTheme) -> Color {
        switch self {
        case .calm: return theme.text2
        case .notice: return theme.accent
        case .warning: return theme.warning
        case .critical: return theme.critical
        }
    }
}

private struct CockpitQuotaRef {
    let provider: DashboardProvider
    let quota: DashboardQuota
    let remaining: Int
}

private struct CockpitSignal: Identifiable {
    let id: String
    let severity: CockpitSeverity
    let title: String
    let detail: String
}

private struct CockpitTightState {
    let lowest: CockpitQuotaRef?
    let nearestReset: (provider: DashboardProvider, quota: DashboardQuota)?
    let attentionCount: Int
}

private struct CockpitTheme {
    let dark: Bool

    var text: Color { dark ? .white.opacity(0.96) : .black.opacity(0.90) }
    var text2: Color { dark ? .white.opacity(0.76) : .black.opacity(0.78) }
    var text3: Color { dark ? .white.opacity(0.56) : .black.opacity(0.62) }
    var hairline: Color { dark ? .white.opacity(0.11) : .black.opacity(0.12) }
    var strongLine: Color { dark ? .white.opacity(0.19) : .black.opacity(0.18) }
    var track: Color { dark ? .white.opacity(0.14) : .black.opacity(0.12) }
    var plate: Color { dark ? .white.opacity(0.05) : .white.opacity(0.44) }
    var hover: Color { dark ? .white.opacity(0.08) : .black.opacity(0.055) }
    var accent: Color { Color(red: 0.42, green: 0.82, blue: 0.78) }
    var warning: Color { Color(red: 0.94, green: 0.67, blue: 0.26) }
    var critical: Color { Color(red: 0.94, green: 0.28, blue: 0.30) }
    var positive: Color { Color(red: 0.44, green: 0.78, blue: 0.51) }
    var dot: Color { dark ? .white : .black }
}

private enum CockpitStyle {
    static let outerPad: CGFloat = 16
    static let topPad: CGFloat = 12
    static let radius: CGFloat = 18
    static let gap: CGFloat = 13
    static let compactGap: CGFloat = 8
    static let hairline: CGFloat = 0.7
    static let micro: CGFloat = 9
    static let caption: CGFloat = 10
    static let body: CGFloat = 11.5
    static let title: CGFloat = 13
    static let control: CGFloat = 27
}

private struct CockpitPressStyle: ButtonStyle {
    let hover: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(configuration.isPressed ? hover : Color.clear)
            )
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

private struct CockpitMaterialBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = true
    }
}

private struct CockpitRule: View {
    let theme: CockpitTheme
    var strong = false

    var body: some View {
        Rectangle()
            .fill(strong ? theme.strongLine : theme.hairline)
            .frame(height: strong ? 1 : CockpitStyle.hairline)
    }
}

private struct CockpitSectionLabel: View {
    let title: String
    let aside: String?
    let theme: CockpitTheme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: CockpitStyle.caption, weight: .semibold,
                              design: .monospaced))
                .tracking(0.8)
                .foregroundColor(theme.text2)
                .lineLimit(1)
            Spacer(minLength: 6)
            if let aside {
                Text(aside.uppercased())
                    .font(.system(size: CockpitStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .tracking(0.55)
                    .foregroundColor(theme.text3)
                    .lineLimit(1)
            }
        }
    }
}

private struct CockpitStatusMark: View {
    let availability: DashboardAvailability
    let theme: CockpitTheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    private var color: Color {
        switch availability {
        case .live: return theme.positive
        case .stale: return theme.warning
        case .empty: return theme.text3
        case .unavailable: return theme.critical
        }
    }

    var body: some View {
        ZStack {
            if availability == .live {
                Circle()
                    .stroke(color.opacity(0.48), lineWidth: 1)
                    .scaleEffect(pulsing ? 1.85 : 0.8)
                    .opacity(pulsing ? 0 : 0.8)
            }
            Circle()
                .fill(color)
                .frame(width: availability == .live ? 4.5 : 5.5,
                       height: availability == .live ? 4.5 : 5.5)
        }
        .frame(width: 10, height: 10)
        .onAppear {
            guard !reduceMotion, availability == .live else { return }
            withAnimation(.easeOut(duration: 1.35).repeatForever(autoreverses: false)) {
                pulsing = true
            }
        }
        .accessibilityLabel(Text(availability.title))
    }
}

private struct CockpitProviderMark: View {
    let provider: DashboardProvider
    let model: UsagePanelModel
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let asset = provider.logoAsset, let image = model.icon(asset) {
                if asset == "kimi-logo-mark" {
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .fill(Color(red: 0.055, green: 0.06, blue: 0.075))
                        .overlay(
                            Image(nsImage: image)
                                .resizable()
                                .frame(width: size * 0.76, height: size * 0.76)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.13), lineWidth: 0.5)
                        )
                        .frame(width: size, height: size)
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: size, height: size)
                }
            } else {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(provider.tone.color(dark: true).opacity(0.16))
                    .overlay(
                        Image(systemName: provider.fallbackSymbol)
                            .font(.system(size: size * 0.46, weight: .semibold))
                            .foregroundColor(provider.tone.color(dark: true))
                    )
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct CockpitDotGlyph: View {
    let rows: [String]
    let dot: CGFloat
    let color: Color

    var body: some View {
        VStack(spacing: dot) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: dot) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, pixel in
                        Rectangle()
                            .fill(pixel == "1" ? color : Color.clear)
                            .frame(width: dot, height: dot)
                    }
                }
            }
        }
    }
}

private struct CockpitDotFigure: View {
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
        ".": ["000", "000", "000", "000", "000", "011", "011"],
        "%": ["11001", "11010", "00100", "00100", "01000", "10011", "10011"],
        "×": ["00000", "10001", "01010", "00100", "01010", "10001", "00000"],
        "—": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
        " ": ["00", "00", "00", "00", "00", "00", "00"],
    ]

    static func requiredWidth(text: String, height: CGFloat) -> CGFloat {
        let chars = Array(text)
        let dot = max(1, height / 7)
        let gap = max(1, dot * 0.26)
        let glyphWidths = chars.map { CGFloat(glyphs[$0]?.first?.count ?? 2) }
        let columns = glyphWidths.reduce(0, +) + CGFloat(max(0, chars.count - 1))
        return max(1, columns * dot + max(0, columns - 1) * gap)
    }

    private struct Pixels: Shape {
        let text: String
        let height: CGFloat

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let chars = Array(text)
            let dot = max(1, height / 7)
            let gap = max(1, dot * 0.26)
            var column = 0
            for (index, character) in chars.enumerated() {
                let rows = CockpitDotFigure.glyphs[character]
                    ?? CockpitDotFigure.glyphs[" "]!
                let rowCount = min(7, rows.count)
                let glyphWidth = rows.first?.count ?? 2
                for row in 0..<rowCount {
                    let pixels = Array(rows[row])
                    for position in 0..<glyphWidth where position < pixels.count {
                        guard pixels[position] == "1" else { continue }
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
        let chars = Array(text)
        let glyphWidths = chars.map { CGFloat(Self.glyphs[$0]?.first?.count ?? 2) }
        let columns = max(glyphWidths.reduce(0, +) + CGFloat(max(0, chars.count - 1)), 1)
        let dot = max(1, height / 7)
        let gap = max(1, dot * 0.26)
        let width = max(1, columns * dot + max(0, columns - 1) * gap)

        Pixels(text: text, height: height)
            .fill(color)
        .frame(width: width, height: dot * 7 + gap * 6, alignment: .topLeading)
        .clipped()
        .accessibilityLabel(Text(text))
        .accessibilityHidden(false)
        .layoutPriority(1)
    }
}

private struct CockpitDotMetric: View {
    let digits: String
    let unit: String
    let height: CGFloat
    let color: Color
    let unitColor: Color

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 4) {
            CockpitDotFigure(text: digits, height: height, color: color)
                .frame(width: CockpitDotFigure.requiredWidth(text: digits,
                                                             height: height))
            Text(unit)
                .font(.system(size: max(10, height * 0.28), weight: .semibold,
                              design: .monospaced))
                .foregroundColor(unitColor)
                .lineLimit(1)
        }
    }
}

private struct CockpitMiniMeter: View {
    let value: Int?
    let tint: Color
    let theme: CockpitTheme
    var segments = 18

    var body: some View {
        let count = value.map { Int(round(Double($0) / 100 * Double(segments))) } ?? 0
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { index in
                Rectangle()
                    .fill(index < count
                        ? (value ?? 100 <= 20 ? theme.critical : tint)
                        : theme.track)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 4)
        .accessibilityLabel(value.map { Text("\($0) percent remaining") }
                             ?? Text(L("Unknown", "未知")))
    }
}

private struct CockpitProviderCard: View {
    let provider: DashboardProvider
    let selected: Bool
    let model: UsagePanelModel
    let theme: CockpitTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    CockpitProviderMark(provider: provider, model: model)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(provider.name)
                            .font(.system(size: CockpitStyle.body, weight: .semibold))
                            .foregroundColor(theme.text)
                            .lineLimit(1)
                        Text(provider.subtitle)
                            .font(.system(size: CockpitStyle.micro, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    CockpitStatusMark(availability: provider.availability, theme: theme)
                }

                providerMetric
                providerFooter
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? theme.hover : theme.plate)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(selected ? provider.tone.color(dark: theme.dark).opacity(0.52)
                                          : theme.hairline,
                                  lineWidth: selected ? 1 : 0.6)
            )
            .overlay(
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(selected ? provider.tone.color(dark: theme.dark)
                                       : Color.clear)
                        .frame(width: 2)
                        .padding(.vertical, 11)
                    Spacer(minLength: 0)
                }
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(CockpitPressStyle(hover: theme.hover))
        .accessibilityLabel(Text(L("Open \(provider.name) details",
                                   "查看 \(provider.name) 详情")))
    }

    @ViewBuilder
    private var providerMetric: some View {
        if provider.quotas.count >= 2 {
            HStack(alignment: .top, spacing: 14) {
                ForEach(Array(provider.quotas.prefix(2).enumerated()), id: \.offset) { _, quota in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(quota.label.uppercased())
                                .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                              design: .monospaced))
                                .foregroundColor(theme.text3)
                            Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                                .font(.system(size: 16, weight: .semibold,
                                              design: .monospaced))
                                .foregroundColor((quota.remainingPercent ?? 100) <= 20
                                    ? theme.critical : theme.text)
                                .lineLimit(1)
                        }
                        CockpitMiniMeter(value: quota.remainingPercent,
                                         tint: provider.tone.color(dark: theme.dark),
                                         theme: theme, segments: 12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else if let quota = provider.leadingQuota {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(quota.label.uppercased())
                        .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(theme.text3)
                    Spacer(minLength: 4)
                    Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                        .font(.system(size: 19, weight: .semibold, design: .monospaced))
                        .foregroundColor((quota.remainingPercent ?? 100) <= 20
                            ? theme.critical : provider.tone.color(dark: theme.dark))
                }
                CockpitMiniMeter(value: quota.remainingPercent,
                                 tint: provider.tone.color(dark: theme.dark),
                                 theme: theme)
            }
        } else if let balance = provider.balanceText {
            HStack(alignment: .lastTextBaseline, spacing: 7) {
                Text(balance)
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .kerning(-0.35)
                    .foregroundColor(theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
                Spacer(minLength: 4)
                if let spent = provider.secondaryBalanceText {
                    Text(L("spent \(spent)", "已花 \(spent)"))
                        .font(.system(size: CockpitStyle.micro, weight: .medium))
                        .foregroundColor(theme.text3)
                        .lineLimit(1)
                }
            }
        } else {
            HStack(alignment: .lastTextBaseline, spacing: 5) {
                Text(DashboardFormat.compactTokens(provider.todayTokens))
                    .font(.system(size: 19, weight: .semibold, design: .monospaced))
                    .foregroundColor(theme.text)
                Text(provider.usageLabel)
                    .font(.system(size: CockpitStyle.micro, weight: .medium))
                    .foregroundColor(theme.text3)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
    }

    private var providerFooter: some View {
        HStack(spacing: 6) {
            if provider.quotas.count >= 2 {
                Text(provider.quotas.prefix(2).map {
                    "\($0.label.uppercased()) \(cockpitCountdown($0.resetAt))"
                }.joined(separator: " · "))
                    .lineLimit(1)
            } else if let quota = provider.leadingQuota {
                Text(cockpitCountdown(quota.resetAt))
                    .lineLimit(1)
            } else if let spent = provider.secondaryBalanceText {
                Text(L("SPENT \(spent)", "已花 \(spent)"))
                    .lineLimit(1)
            } else {
                Text(provider.usageLabel)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(provider.models.first.map {
                DashboardFormat.modelName($0.name) + " · "
                + DashboardFormat.compactTokens($0.tokens)
            } ?? DashboardFormat.compactTokens(provider.todayTokens))
                .lineLimit(1)
        }
        .font(.system(size: CockpitStyle.micro, weight: .medium,
                      design: .monospaced))
        .foregroundColor(theme.text3)
        .frame(height: 11)
    }

    private func cockpitCountdown(_ date: Date?) -> String {
        guard let date else { return "—" }
        let seconds = Int(date.timeIntervalSinceNow)
        guard seconds > 0 else { return L("RESETTING", "正在重置") }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(max(1, minutes))m"
    }
}

private struct CockpitAreaChart: View {
    let values: [Int64]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            if values.count >= 2 {
                let maxValue = max(values.max() ?? 1, 1)
                let points = values.enumerated().map { index, value -> CGPoint in
                    let ratio = CGFloat(Double(max(0, value)) / Double(maxValue))
                    return CGPoint(
                        x: proxy.size.width * CGFloat(index) / CGFloat(values.count - 1),
                        y: proxy.size.height - 3 - ratio * (proxy.size.height - 8)
                    )
                }
                Path { path in
                    path.move(to: CGPoint(x: 0, y: proxy.size.height))
                    for point in points { path.addLine(to: point) }
                    path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
                    path.closeSubpath()
                }
                .fill(tint.opacity(0.10))
                Path { path in
                    path.move(to: points[0])
                    for point in points.dropFirst() { path.addLine(to: point) }
                }
                .stroke(tint.opacity(0.92),
                        style: StrokeStyle(lineWidth: 1.4, lineCap: .round,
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

private struct CockpitRangePicker: View {
    let selection: Int
    let theme: CockpitTheme
    let change: (Int) -> Void

    private let choices: [(Int, String)] = [
        (7, "7D"), (30, "30D"), (90, "90D"), (365, "1Y"),
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                let active = selection == choice.0
                Button(choice.1) {
                    change(choice.0)
                }
                .buttonStyle(.plain)
                .font(.system(size: CockpitStyle.micro,
                              weight: active ? .semibold : .medium,
                              design: .monospaced))
                .foregroundColor(active ? theme.text : theme.text3)
                .padding(.horizontal, 6)
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(active ? theme.hover : Color.clear)
                )
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

private struct CockpitActionButton: View {
    let symbol: String
    let title: String
    let theme: CockpitTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(title.uppercased())
                    .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.35)
                    .lineLimit(1)
            }
            .foregroundColor(theme.text2)
            .padding(.horizontal, 7)
            .frame(height: CockpitStyle.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(CockpitPressStyle(hover: theme.hover))
        .help(title)
        .accessibilityLabel(Text(title))
    }
}

struct UsageCockpitView: View {
    @ObservedObject var model: UsagePanelModel
    let layout: CockpitLayout
    let fixedPresentation: DashboardSnapshotPresentation?
    let forcedWidth: CGFloat?
    let forcedDarkAppearance: Bool?
    let previewMaterial: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: CockpitPage
    @State private var focusedID: String?
    @State private var historyRange = 30
    @State private var refreshPulse = false

    init(model: UsagePanelModel,
         layout: CockpitLayout,
         presentation: DashboardSnapshotPresentation? = nil,
         initialPage: CockpitPage = .overview,
         forcedWidth: CGFloat? = nil,
         forcedDarkAppearance: Bool? = nil,
         previewMaterial: Bool = false) {
        self.model = model
        self.layout = layout
        self.fixedPresentation = presentation
        self.forcedWidth = forcedWidth
        self.forcedDarkAppearance = forcedDarkAppearance
        self.previewMaterial = previewMaterial
        _page = State(initialValue: initialPage)
    }

    private var theme: CockpitTheme {
        CockpitTheme(dark: forcedDarkAppearance ?? (scheme == .dark))
    }

    private var data: DashboardSnapshotPresentation {
        fixedPresentation ?? DashboardPresentation.build(model.snapshot)
    }

    private var width: CGFloat { forcedWidth ?? layout.surfaceWidth }

    private var focusedProvider: DashboardProvider? {
        data.providers.first { $0.id == focusedID }
            ?? data.providers.first { $0.isPrimary }
            ?? data.providers.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            chrome
            CockpitRule(theme: theme)
            pageContent
        }
        .padding(.horizontal, CockpitStyle.outerPad)
        .padding(.top, CockpitStyle.topPad)
        .padding(.bottom, CockpitStyle.outerPad)
        .frame(width: width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            Group {
                ZStack {
                if previewMaterial {
                    CockpitMaterialBackdrop()
                } else {
                    VisualEffectBackground()
                }
                (theme.dark ? Color.black : Color.white)
                    .opacity(theme.dark ? 0.18 : 0.14)
                }
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: CockpitStyle.radius, style: .continuous)
                .strokeBorder(theme.strongLine, lineWidth: 0.7)
        )
        .clipShape(RoundedRectangle(cornerRadius: CockpitStyle.radius,
                                    style: .continuous))
    }

    private var chrome: some View {
        HStack(spacing: 7) {
            if page != .overview {
                Button {
                    changePage(.overview)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9, weight: .semibold))
                        Text(L("OPS", "总览"))
                            .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                          design: .monospaced))
                    }
                    .foregroundColor(theme.text2)
                    .padding(.horizontal, 6)
                    .frame(height: 24)
                }
                .buttonStyle(CockpitPressStyle(hover: theme.hover))
            } else {
                Rectangle()
                    .fill(theme.dot)
                    .frame(width: 5, height: 5)
                Text("QUOTON")
                    .font(.system(size: CockpitStyle.caption, weight: .bold,
                                  design: .monospaced))
                    .tracking(0.8)
                    .foregroundColor(theme.text)
                Rectangle()
                    .fill(theme.hairline)
                    .frame(width: 1, height: 11)
                Text(L("AI OPS", "AI 调度"))
                    .font(.system(size: CockpitStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .tracking(0.55)
                    .foregroundColor(theme.text3)
            }
            Spacer(minLength: 8)
            gatewayBadge
            iconButton("clock.arrow.circlepath", help: L("History", "历史")) {
                changePage(.history)
            }
            iconButton("slider.horizontal.3", help: L("Settings", "设置")) {
                changePage(.settings)
            }
        }
        .frame(height: 27)
    }

    private var gatewayBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(data.gatewayAvailable ? theme.positive : theme.critical)
                .frame(width: 4, height: 4)
            Text(data.gatewayAvailable ? "MAGPIE LIVE" : "MAGPIE OFFLINE")
                .font(.system(size: CockpitStyle.micro, weight: .medium,
                              design: .monospaced))
                .foregroundColor(theme.text3)
                .lineLimit(1)
        }
        .help(data.gatewayNote ?? L("Magpie gateway", "Magpie 网关"))
    }

    private func iconButton(_ symbol: String, help: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(theme.text2)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(CockpitPressStyle(hover: theme.hover))
        .help(help)
        .accessibilityLabel(Text(help))
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .overview:
            if data.providers.isEmpty {
                emptyOverview
            } else {
                switch layout {
                case .signal: signalOverview
                case .focus: focusOverview
                case .receipt: receiptOverview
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
        VStack(alignment: .leading, spacing: 12) {
            Text(L("NO VISIBLE PROVIDERS", "没有可见供应商"))
                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                .foregroundColor(theme.text2)
            Text(L("The panel display list is empty. Provider data and Touch Bar settings were not changed.",
                   "面板显示清单为空；供应商数据与 Touch Bar 设置没有被修改。"))
                .font(.system(size: CockpitStyle.body))
                .foregroundColor(theme.text3)
                .fixedSize(horizontal: false, vertical: true)
            actionBar
        }
        .padding(.top, 18)
    }

    // MARK: Shared metrics

    private var tightState: CockpitTightState {
        let refs = data.providers.flatMap { provider in
            provider.quotas.compactMap { quota -> CockpitQuotaRef? in
                guard let remaining = quota.remainingPercent else { return nil }
                return CockpitQuotaRef(provider: provider, quota: quota,
                                       remaining: remaining)
            }
        }
        let now = Date()
        let future = data.providers.flatMap { provider in
            provider.quotas.compactMap { quota -> (DashboardProvider, DashboardQuota)? in
                guard let reset = quota.resetAt, reset > now else { return nil }
                return (provider, quota)
            }
        }
        return CockpitTightState(
            lowest: refs.min { $0.remaining < $1.remaining },
            nearestReset: future.min { lhs, rhs in
                (lhs.1.resetAt ?? .distantFuture) < (rhs.1.resetAt ?? .distantFuture)
            }.map { (provider: $0.0, quota: $0.1) },
            attentionCount: data.attentionCount
        )
    }

    private var currentTokens: (figure: String, unit: String) {
        DashboardFormat.heroTokens(data.todayTokens)
    }

    private var pace: (ratio: Double?, label: String, color: Color) {
        let values = Array(data.recentTokens.suffix(7))
        guard let today = values.last else {
            return (nil, L("NO BASELINE", "无基线"), theme.text3)
        }
        let previous = Array(values.dropLast())
        guard previous.count >= 3 else {
            return (nil, L("BUILDING BASELINE", "基线积累中"), theme.text3)
        }
        let average = Double(previous.reduce(0, +)) / Double(previous.count)
        guard average > 0 else {
            return (nil, L("NO BASELINE", "无基线"), theme.text3)
        }
        let ratio = Double(today) / average
        if ratio > 1.25 {
            return (ratio, L("AGGRESSIVE", "偏高"), theme.critical)
        }
        if ratio >= 0.9 {
            return (ratio, L("MODERATE", "正常"), theme.warning)
        }
        return (ratio, L("SAFE", "平稳"), theme.positive)
    }

    private var primaryContext: String {
        let provider = focusedProvider
        let model = provider?.models.first.map { DashboardFormat.modelName($0.name) }
        return [provider?.name, model].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Signal Desk

    private var signalOverview: some View {
        VStack(alignment: .leading, spacing: 12) {
            signalHero
            providerGrid(limit: min(data.providers.count, 6),
                         columns: width < 500 ? 1 : 2)
            heatmapModule(height: 152)
            if width < 500 {
                VStack(alignment: .leading, spacing: 12) {
                    forecastModule
                    eventModule
                }
            } else {
                HStack(alignment: .top, spacing: 13) {
                    forecastModule
                        .frame(width: (width - CockpitStyle.outerPad * 2 - 13) * 0.52,
                               alignment: .topLeading)
                    eventModule
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            actionBar
            footer
        }
        .padding(.top, 11)
    }

    private var signalHero: some View {
        let tight = tightState
        let token = currentTokens
        return Group {
            if width < 500 {
                VStack(alignment: .leading, spacing: 10) {
                    signalHeroNarrative(tight, dotHeight: 44)
                    CockpitRule(theme: theme)
                    signalHeroTelemetry(token, tight: tight, compact: true)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    signalHeroNarrative(tight, dotHeight: 48)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Rectangle()
                        .fill(theme.hairline)
                        .frame(width: 1)
                        .padding(.vertical, 1)
                        .padding(.horizontal, 14)

                    signalHeroTelemetry(token, tight: tight, compact: false)
                        .frame(width: 146, alignment: .leading)
                }
            }
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(theme.plate)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.65)
        )
    }

    private func signalHeroNarrative(_ tight: CockpitTightState,
                                     dotHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("CRITICAL POOL", "临界额度"))
                    .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.7)
                    .foregroundColor(theme.text3)
                if let lowest = tight.lowest {
                    Text(lowest.remaining <= 20
                         ? L("ACTION NEEDED", "需要处理")
                         : L("WITHIN LIMIT", "额度正常"))
                        .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(lowest.remaining <= 20
                            ? theme.critical : theme.positive)
                }
            }
            if let lowest = tight.lowest {
                HStack(alignment: .center, spacing: 9) {
                    CockpitDotMetric(
                        digits: "\(lowest.remaining)",
                        unit: "%",
                        height: dotHeight,
                        color: lowest.remaining <= 20 ? theme.critical : theme.dot,
                        unitColor: lowest.remaining <= 20
                            ? theme.critical : theme.text2
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(lowest.provider.name) · \(lowest.quota.label.uppercased())")
                            .font(.system(size: CockpitStyle.caption, weight: .semibold,
                                          design: .monospaced))
                            .foregroundColor(theme.text2)
                            .lineLimit(1)
                        Text(DashboardFormat.countdown(lowest.quota.resetAt))
                            .font(.system(size: CockpitStyle.body, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                        Text(primaryContext)
                            .font(.system(size: CockpitStyle.micro, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 9) {
                    CockpitDotMetric(digits: "—", unit: "",
                                     height: dotHeight, color: theme.dot,
                                     unitColor: theme.text3)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("NO QUOTA WINDOWS", "没有额度窗口"))
                            .font(.system(size: CockpitStyle.caption, weight: .semibold,
                                          design: .monospaced))
                            .foregroundColor(theme.text2)
                        Text(primaryContext)
                            .font(.system(size: CockpitStyle.micro, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func signalHeroTelemetry(_ token: (figure: String, unit: String),
                                     tight: CockpitTightState,
                                     compact: Bool) -> some View {
        if compact {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    metricLine(L("TODAY", "今日"), token.figure + " " + token.unit)
                    Text(pace.ratio.map { String(format: "%.2fx", $0) } ?? "—")
                        .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(pace.color)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                CockpitAreaChart(values: data.recentTokens, tint: theme.accent)
                    .frame(height: 22)
                HStack(alignment: .top, spacing: 12) {
                    receiptMetric(L("SESSIONS", "会话"),
                                  data.todaySessions.map(String.init) ?? "—")
                    receiptMetric(L("ATTENTION", "关注"), "\(tight.attentionCount)")
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                metricLine(L("TODAY", "今日"), token.figure + " " + token.unit)
                HStack(spacing: 7) {
                    CockpitAreaChart(values: data.recentTokens,
                                     tint: theme.accent)
                        .frame(height: 26)
                    Text(pace.ratio.map { String(format: "%.2fx", $0) } ?? "—")
                        .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(pace.color)
                        .lineLimit(1)
                }
                metricLine(L("SESSIONS", "会话"),
                           data.todaySessions.map(String.init) ?? "—")
                metricLine(L("ATTENTION", "关注"),
                           "\(tight.attentionCount)")
            }
        }
    }

    private func metricLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(label)
                .font(.system(size: CockpitStyle.micro, weight: .semibold,
                              design: .monospaced))
                .tracking(0.5)
                .foregroundColor(theme.text3)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: CockpitStyle.body, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.74)
        }
        .frame(height: 15)
    }

    // MARK: Focus Console

    private var focusOverview: some View {
        let selected = focusedProvider
        return VStack(alignment: .leading, spacing: 12) {
            providerFocusRail(selected)
            if let selected {
                focusHero(selected)
            }
            providerLedger(excluding: selected?.id)
            HStack(alignment: .top, spacing: 13) {
                heatmapModule(height: 150)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 12) {
                    forecastModule
                    eventModule
                }
                .frame(width: 206)
            }
            actionBar
            footer
        }
        .padding(.top, 10)
    }

    private func providerFocusRail(_ selected: DashboardProvider?) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                ForEach(data.providers) { provider in
                    let active = provider.id == selected?.id
                    Button {
                        setFocus(provider.id)
                    } label: {
                        VStack(spacing: 3) {
                            Text(provider.name.uppercased())
                                .font(.system(size: CockpitStyle.micro,
                                              weight: active ? .semibold : .medium,
                                              design: .monospaced))
                                .foregroundColor(active ? theme.text : theme.text3)
                                .lineLimit(1)
                            Rectangle()
                                .fill(active ? provider.tone.color(dark: theme.dark)
                                             : Color.clear)
                                .frame(height: 1.5)
                        }
                        .padding(.horizontal, 7)
                        .frame(height: 26)
                    }
                    .buttonStyle(CockpitPressStyle(hover: theme.hover))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }

    private func focusHero(_ provider: DashboardProvider) -> some View {
        Button {
            changePage(.provider(provider.id))
        } label: {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        CockpitProviderMark(provider: provider, model: model, size: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(provider.name)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(theme.text)
                            Text(provider.subtitle)
                                .font(.system(size: CockpitStyle.micro, weight: .medium))
                                .foregroundColor(theme.text3)
                        }
                        Spacer(minLength: 5)
                        CockpitStatusMark(availability: provider.availability,
                                          theme: theme)
                    }
                    if let quota = provider.leadingQuota {
                        HStack(alignment: .center, spacing: 11) {
                            if let percent = quota.remainingPercent {
                                CockpitDotMetric(
                                    digits: "\(percent)",
                                    unit: "%",
                                    height: 43,
                                    color: percent <= 20
                                        ? theme.critical
                                        : provider.tone.color(dark: theme.dark),
                                    unitColor: percent <= 20
                                        ? theme.critical : theme.text2
                                )
                            } else {
                                Text(provider.mainMetric)
                                    .font(.system(size: 30, weight: .semibold,
                                                  design: .monospaced))
                                    .foregroundColor(theme.text)
                                    .lineLimit(1)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(quota.label.uppercased())
                                    .font(.system(size: CockpitStyle.micro,
                                                  weight: .semibold,
                                                  design: .monospaced))
                                    .foregroundColor(theme.text3)
                                Text(DashboardFormat.countdown(quota.resetAt))
                                    .font(.system(size: CockpitStyle.body,
                                                  weight: .medium))
                                    .foregroundColor(theme.text2)
                                CockpitMiniMeter(value: quota.remainingPercent,
                                                 tint: provider.tone.color(dark: theme.dark),
                                                 theme: theme, segments: 24)
                                    .frame(width: 120)
                            }
                        }
                    } else if let balance = provider.balanceText {
                        Text(balance)
                            .font(.system(size: 34, weight: .semibold,
                                          design: .monospaced))
                            .kerning(-0.8)
                            .foregroundColor(theme.text)
                    } else {
                        Text(DashboardFormat.compactTokens(provider.todayTokens))
                            .font(.system(size: 34, weight: .semibold,
                                          design: .monospaced))
                            .foregroundColor(theme.text)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    metricLine(L("TODAY", "今日"),
                               DashboardFormat.compactTokens(provider.todayTokens))
                    if let modelName = provider.models.first?.name {
                        metricLine(L("MODEL", "模型"),
                                   DashboardFormat.modelName(modelName))
                    }
                    if provider.quotas.count >= 2 {
                        ForEach(Array(provider.quotas.prefix(2).enumerated()),
                                id: \.offset) { _, quota in
                            metricLine(quota.label.uppercased(),
                                       quota.remainingPercent.map { "\($0)%" } ?? "—")
                        }
                    }
                    Spacer(minLength: 1)
                    HStack(spacing: 4) {
                        Text(L("OPEN DETAIL", "查看详情"))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                  design: .monospaced))
                    .foregroundColor(theme.text3)
                }
                .frame(width: 170, alignment: .leading)
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.plate)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(provider.tone.color(dark: theme.dark).opacity(0.24),
                                  lineWidth: 0.7)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(CockpitPressStyle(hover: theme.hover))
    }

    // MARK: Receipt Ledger

    private var receiptOverview: some View {
        VStack(alignment: .leading, spacing: 10) {
            receiptHero
            receiptProviderLedger
            receiptHeatmap
            receiptForecastAndEvents
            actionBar
            footer
        }
        .padding(.top, 10)
    }

    private var receiptHero: some View {
        let token = currentTokens
        let tight = tightState
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("AI USAGE / TODAY")
                    .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                  design: .monospaced))
                    .tracking(1.1)
                    .foregroundColor(theme.text3)
                Spacer()
                Text(updatedStamp)
                    .font(.system(size: CockpitStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.text3)
            }
            HStack(alignment: .lastTextBaseline, spacing: 7) {
                Text(token.figure)
                    .font(.system(size: 42, weight: .medium, design: .monospaced))
                    .kerning(-2.1)
                    .foregroundColor(theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
                Text(token.unit)
                    .font(.system(size: CockpitStyle.body, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.text2)
                Spacer(minLength: 6)
                Text(pace.label)
                    .font(.system(size: CockpitStyle.micro, weight: .semibold,
                                  design: .monospaced))
                    .foregroundColor(pace.color)
            }
            CockpitAreaChart(values: data.recentTokens, tint: theme.accent)
                .frame(height: 35)
            receiptRule
            HStack(spacing: 0) {
                receiptMetric(L("SESSIONS", "会话"),
                              data.todaySessions.map(String.init) ?? "—")
                receiptMetric(L("ATTENTION", "关注"),
                              "\(tight.attentionCount)")
                receiptMetric(L("NEXT RESET", "最近重置"),
                              tight.nearestReset.map {
                                  DashboardFormat.countdown($0.quota.resetAt)
                              } ?? "—")
            }
        }
        .padding(.vertical, 3)
    }

    private var receiptRule: some View {
        HStack(spacing: 3) {
            ForEach(0..<52, id: \.self) { _ in
                Rectangle()
                    .fill(theme.hairline)
                    .frame(maxWidth: .infinity, maxHeight: 0.7)
            }
        }
        .frame(height: 1)
    }

    private func receiptMetric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: CockpitStyle.micro, weight: .semibold,
                              design: .monospaced))
                .tracking(0.5)
                .foregroundColor(theme.text3)
            Text(value)
                .font(.system(size: CockpitStyle.title, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var receiptProviderLedger: some View {
        VStack(alignment: .leading, spacing: 0) {
            CockpitSectionLabel(title: L("PROVIDER LEDGER", "供应商账本"),
                                aside: L("\(data.providers.count) SOURCES",
                                         "\(data.providers.count) 个来源"),
                                theme: theme)
                .padding(.bottom, 5)
            ForEach(data.providers) { provider in
                Button {
                    setFocus(provider.id)
                    changePage(.provider(provider.id))
                } label: {
                    HStack(spacing: 8) {
                        CockpitProviderMark(provider: provider, model: model, size: 17)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(provider.name)
                                .font(.system(size: CockpitStyle.body, weight: .semibold))
                                .foregroundColor(theme.text)
                                .lineLimit(1)
                            Text(provider.subtitle)
                                .font(.system(size: CockpitStyle.micro, weight: .medium))
                                .foregroundColor(theme.text3)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let quota = provider.leadingQuota {
                            Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                                .font(.system(size: 15, weight: .semibold,
                                              design: .monospaced))
                                .foregroundColor((quota.remainingPercent ?? 100) <= 20
                                    ? theme.critical : theme.text)
                            Text(DashboardFormat.countdown(quota.resetAt))
                                .font(.system(size: CockpitStyle.micro, weight: .medium))
                                .foregroundColor(theme.text3)
                                .frame(width: 86, alignment: .trailing)
                                .lineLimit(1)
                        } else {
                            Text(provider.mainMetric)
                                .font(.system(size: 14, weight: .semibold,
                                              design: .monospaced))
                                .foregroundColor(theme.text)
                            Text(DashboardFormat.compactTokens(provider.todayTokens))
                                .font(.system(size: CockpitStyle.micro, weight: .medium))
                                .foregroundColor(theme.text3)
                                .frame(width: 64, alignment: .trailing)
                                .lineLimit(1)
                        }
                        CockpitStatusMark(availability: provider.availability, theme: theme)
                    }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CockpitPressStyle(hover: theme.hover))
                CockpitRule(theme: theme)
            }
        }
    }

    private var receiptHeatmap: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                CockpitSectionLabel(
                    title: L("LIVING HEATMAP", "活跃热力图"),
                    aside: L("DAILY · MAGPIE", "按日 · MAGPIE"),
                    theme: theme
                )
                Spacer()
                CockpitRangePicker(selection: historyRange, theme: theme) {
                    setHistoryRange($0)
                }
            }
            let days = DashboardHistoryWindow.visible(data.heatDays, range: historyRange)
            if days.contains(where: { $0.tokens > 0 }) {
                DashboardHeatmapView(days: days,
                                     availableWidth: width - CockpitStyle.outerPad * 2,
                                     theme: DashboardTheme(dark: theme.dark))
            } else {
                Text(L("DAILY HISTORY UNAVAILABLE", "暂无按日历史"))
                    .font(.system(size: CockpitStyle.body, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.text3)
                    .frame(height: 48, alignment: .center)
            }
        }
    }

    private var receiptForecastAndEvents: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 7) {
                CockpitSectionLabel(title: L("RHYTHM", "使用节奏"),
                                    aside: pace.label, theme: theme)
                HStack(spacing: 7) {
                    Text(pace.ratio.map { String(format: "%.2f", $0) } ?? "—")
                        .font(.system(size: 24, weight: .semibold, design: .monospaced))
                        .foregroundColor(pace.color)
                    Text(L("× 6D MEAN", "× 近六日均值"))
                        .font(.system(size: CockpitStyle.micro, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.text3)
                }
                Text(L("A cross-currency “days remaining” total is intentionally not shown.",
                       "跨订阅百分比、Credits 与货币余额的“剩余天数”不强行相加。"))
                    .font(.system(size: CockpitStyle.micro, weight: .medium))
                    .foregroundColor(theme.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                CockpitSectionLabel(title: L("SIGNALS", "实时信号"),
                                    aside: nil, theme: theme)
                ForEach(signals.prefix(3)) { signal in
                    HStack(alignment: .top, spacing: 6) {
                        Circle()
                            .fill(signal.severity.color(theme))
                            .frame(width: 4, height: 4)
                            .padding(.top, 4)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(signal.title)
                                .font(.system(size: CockpitStyle.caption,
                                              weight: .semibold,
                                              design: .monospaced))
                                .foregroundColor(theme.text2)
                                .lineLimit(1)
                            Text(signal.detail)
                                .font(.system(size: CockpitStyle.micro,
                                              weight: .medium))
                                .foregroundColor(theme.text3)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .frame(width: 205, alignment: .leading)
        }
    }

    // MARK: Shared modules

    private func providerGrid(limit: Int, columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            CockpitSectionLabel(
                title: L("PROVIDER STATUS", "供应商状态"),
                aside: data.providers.count > limit
                    ? L("+\(data.providers.count - limit) MORE", "另有 \(data.providers.count - limit) 个")
                    : L("\(data.providers.count) SOURCES", "\(data.providers.count) 个来源"),
                theme: theme
            )
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8,
                                                        alignment: .top),
                                     count: max(1, min(columns, data.providers.count))),
                      alignment: .leading, spacing: 8) {
                ForEach(Array(data.providers.prefix(limit))) { provider in
                    CockpitProviderCard(
                        provider: provider,
                        selected: provider.id == focusedProvider?.id,
                        model: model,
                        theme: theme
                    ) {
                        setFocus(provider.id)
                        changePage(.provider(provider.id))
                    }
                }
            }
        }
    }

    private func providerLedger(excluding: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CockpitSectionLabel(
                title: L("SYSTEM INVENTORY", "系统清单"),
                aside: L("TAP TO FOCUS · OPEN FOR DETAILS",
                         "点击聚焦 · 打开详情"),
                theme: theme
            )
            .padding(.bottom, 5)
            ForEach(data.providers.filter { $0.id != excluding }) { provider in
                Button {
                    setFocus(provider.id)
                } label: {
                    HStack(spacing: 8) {
                        CockpitProviderMark(provider: provider, model: model, size: 16)
                        Text(provider.name)
                            .font(.system(size: CockpitStyle.body, weight: .semibold))
                            .foregroundColor(theme.text)
                            .lineLimit(1)
                        Text(provider.subtitle)
                            .font(.system(size: CockpitStyle.micro, weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text(provider.mainMetric)
                            .font(.system(size: 12, weight: .semibold,
                                          design: .monospaced))
                            .foregroundColor(theme.text)
                            .lineLimit(1)
                        CockpitStatusMark(availability: provider.availability, theme: theme)
                    }
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CockpitPressStyle(hover: theme.hover))
                CockpitRule(theme: theme)
            }
        }
    }

    private func heatmapModule(height: CGFloat) -> some View {
        let days = DashboardHistoryWindow.visible(data.heatDays, range: historyRange)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                CockpitSectionLabel(
                    title: L("ACTIVITY", "活跃热力"),
                    aside: L("MAGPIE MERGED", "MAGPIE 合并口径"),
                    theme: theme
                )
                CockpitRangePicker(selection: historyRange, theme: theme) {
                    setHistoryRange($0)
                }
            }
            if days.contains(where: { $0.tokens > 0 }) {
                DashboardHeatmapView(
                    days: days,
                    availableWidth: (width - CockpitStyle.outerPad * 2) - 1,
                    theme: DashboardTheme(dark: theme.dark)
                )
            } else {
                Text(L("DAILY HISTORY UNAVAILABLE", "暂无按日历史"))
                    .font(.system(size: CockpitStyle.body, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.text3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .frame(height: height, alignment: .topLeading)
    }

    private var forecastModule: some View {
        VStack(alignment: .leading, spacing: 8) {
            CockpitSectionLabel(title: L("RHYTHM / FORECAST", "节奏 / 预测"),
                                aside: pace.label, theme: theme)
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(pace.ratio.map { String(format: "%.2f×", $0) } ?? "—")
                        .font(.system(size: 27, weight: .semibold, design: .monospaced))
                        .foregroundColor(pace.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .layoutPriority(1)
                    Text(L("TODAY VS 6D MEAN", "今日 / 近六日均值"))
                        .font(.system(size: CockpitStyle.micro, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.text3)
                }
                Spacer(minLength: 5)
                CockpitAreaChart(values: data.recentTokens, tint: pace.color)
                    .frame(minWidth: 54, idealWidth: 104, maxWidth: 104,
                           minHeight: 34, idealHeight: 34, maxHeight: 34)
            }
            CockpitRule(theme: theme)
            HStack(spacing: 12) {
                smallFact(L("TODAY", "今日"),
                          DashboardFormat.compactTokens(data.todayTokens))
                smallFact(L("NEXT RESET", "最近重置"),
                          tightState.nearestReset.map {
                              DashboardFormat.countdown($0.quota.resetAt)
                          } ?? "—")
            }
            Text(L("No aggregate days-left estimate: quota %, Credits and currency are not additive.",
                   "不提供总剩余天数：百分比、Credits 与货币余额不能相加。"))
                .font(.system(size: CockpitStyle.micro, weight: .medium))
                .foregroundColor(theme.text3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func smallFact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: CockpitStyle.micro, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.text3)
            Text(value)
                .font(.system(size: CockpitStyle.caption, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var eventModule: some View {
        VStack(alignment: .leading, spacing: 7) {
            CockpitSectionLabel(title: L("LIVE SIGNALS", "实时信号"),
                                aside: L("STATE TRANSITIONS", "状态变化"),
                                theme: theme)
            ForEach(signals.prefix(3)) { signal in
                HStack(alignment: .top, spacing: 7) {
                    Circle()
                        .fill(signal.severity.color(theme))
                        .frame(width: 4, height: 4)
                        .padding(.top, 4)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(signal.title)
                            .font(.system(size: CockpitStyle.caption,
                                          weight: .semibold,
                                          design: .monospaced))
                            .foregroundColor(theme.text2)
                            .lineLimit(1)
                        Text(signal.detail)
                            .font(.system(size: CockpitStyle.micro,
                                          weight: .medium))
                            .foregroundColor(theme.text3)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var actionBar: some View {
        HStack(spacing: 2) {
            CockpitActionButton(symbol: refreshPulse ? "arrow.triangle.2.circlepath" : "arrow.clockwise",
                                title: refreshPulse ? L("SYNCING", "同步中") : L("REFRESH", "刷新"),
                                theme: theme) {
                withAnimation(.easeOut(duration: 0.18)) { refreshPulse = true }
                model.onRefresh()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    withAnimation(.easeOut(duration: 0.18)) { refreshPulse = false }
                }
            }
            CockpitActionButton(symbol: "externaldrive.connected.to.line.below",
                                title: "MAGPIE", theme: theme) {
                model.onOpenMagpie()
            }
            if let focused = focusedProvider {
                CockpitActionButton(symbol: "scope",
                                    title: L("DETAIL", "详情"), theme: theme) {
                    changePage(.provider(focused.id))
                }
            }
            CockpitActionButton(symbol: "clock",
                                title: L("HISTORY", "历史"), theme: theme) {
                changePage(.history)
            }
            CockpitActionButton(symbol: "slider.horizontal.3",
                                title: L("SETTINGS", "设置"), theme: theme) {
                changePage(.settings)
            }
            Spacer(minLength: 0)
            CockpitActionButton(symbol: "square.and.arrow.up",
                                title: L("EXPORT", "导出"), theme: theme) {
                model.onExportReport()
            }
        }
        .padding(.top, 1)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(L("Live semantics: remaining values only; stale data is never shown as live.",
                   "口径：只显示真实剩余；旧数据不会伪装成实时。"))
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(updatedStamp)
                .lineLimit(1)
        }
        .font(.system(size: CockpitStyle.micro, weight: .medium,
                      design: .monospaced))
        .foregroundColor(theme.text3)
        .frame(height: 12)
    }

    private var updatedStamp: String {
        guard let date = data.updatedAt else { return L("NOT UPDATED", "尚未更新") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    private var signals: [CockpitSignal] {
        var rows: [CockpitSignal] = []
        if !data.gatewayAvailable {
            rows.append(CockpitSignal(
                id: "gateway-offline",
                severity: .critical,
                title: L("MAGPIE OFFLINE", "MAGPIE 离线"),
                detail: data.gatewayNote ?? L("Local gateway is not responding",
                                               "本地网关没有响应")
            ))
        }
        for provider in data.providers {
            if provider.availability == .unavailable {
                rows.append(CockpitSignal(
                    id: "\(provider.id)-offline",
                    severity: .critical,
                    title: "\(provider.name.uppercased()) · OFFLINE",
                    detail: provider.note ?? L("No current reading", "当前读数缺失")
                ))
            } else if provider.availability == .stale {
                rows.append(CockpitSignal(
                    id: "\(provider.id)-stale",
                    severity: .warning,
                    title: "\(provider.name.uppercased()) · CACHED",
                    detail: provider.note ?? L("Showing the last good reading",
                                                "正在显示最后有效读数")
                ))
            }
            for quota in provider.quotas {
                if let remaining = quota.remainingPercent, remaining <= 20 {
                    rows.append(CockpitSignal(
                        id: "\(provider.id)-\(quota.label)-low",
                        severity: remaining <= 5 ? .critical : .warning,
                        title: "\(provider.name.uppercased()) · \(quota.label.uppercased()) \(remaining)%",
                        detail: DashboardFormat.countdown(quota.resetAt)
                    ))
                }
            }
        }
        if data.activeSessions > 0 {
            rows.append(CockpitSignal(
                id: "active-session",
                severity: .calm,
                title: L("SESSION ACTIVE", "会话进行中"),
                detail: L("Magpie received a request within two minutes",
                          "Magpie 两分钟内收到了请求")
            ))
        }
        if let nearest = tightState.nearestReset {
            rows.append(CockpitSignal(
                id: "nearest-reset-\(nearest.provider.id)",
                severity: .notice,
                title: "\(nearest.provider.name.uppercased()) · RESET QUEUED",
                detail: DashboardFormat.countdown(nearest.quota.resetAt)
            ))
        }
        if rows.isEmpty {
            rows.append(CockpitSignal(
                id: "all-clear",
                severity: .calm,
                title: L("ALL SYSTEMS WITHIN LIMIT", "所有系统额度正常"),
                detail: L("No stale sources or low quota windows",
                          "没有旧数据源或低额度窗口")
            ))
        }
        let priority = { (signal: CockpitSignal) in
            switch signal.severity {
            case .critical: return 0
            case .warning: return 1
            case .notice: return 2
            case .calm: return 3
            }
        }
        return rows.sorted { priority($0) < priority($1) }
    }

    // MARK: Detail

    @ViewBuilder
    private func providerDetail(_ id: String) -> some View {
        if let provider = data.providers.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    CockpitProviderMark(provider: provider, model: model, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(provider.name)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundColor(theme.text)
                        Text([provider.subtitle, provider.availability.title]
                                .joined(separator: " · "))
                            .font(.system(size: CockpitStyle.caption, weight: .medium,
                                          design: .monospaced))
                            .foregroundColor(theme.text3)
                    }
                    Spacer()
                    CockpitStatusMark(availability: provider.availability, theme: theme)
                }
                .padding(.top, 13)
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    if let quota = provider.leadingQuota,
                       let remaining = quota.remainingPercent {
                        CockpitDotMetric(
                            digits: "\(remaining)",
                            unit: "%",
                            height: 54,
                            color: remaining <= 20
                                ? theme.critical
                                : provider.tone.color(dark: theme.dark),
                            unitColor: remaining <= 20
                                ? theme.critical : theme.text2
                        )
                    } else {
                        Text(provider.mainMetric)
                            .font(.system(size: 43, weight: .semibold,
                                          design: .monospaced))
                            .kerning(-1.4)
                            .foregroundColor(theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    Text(provider.mainMetricLabel)
                        .font(.system(size: CockpitStyle.caption, weight: .medium))
                        .foregroundColor(theme.text3)
                    Spacer()
                }
                if !provider.quotas.isEmpty {
                    VStack(spacing: 11) {
                        ForEach(Array(provider.quotas.enumerated()), id: \.offset) { _, quota in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(quota.label.uppercased())
                                        .font(.system(size: CockpitStyle.caption,
                                                      weight: .semibold,
                                                      design: .monospaced))
                                        .foregroundColor(theme.text2)
                                    Spacer()
                                    Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                                        .font(.system(size: 17, weight: .semibold,
                                                      design: .monospaced))
                                        .foregroundColor((quota.remainingPercent ?? 100) <= 20
                                            ? theme.critical : theme.text)
                                }
                                CockpitMiniMeter(value: quota.remainingPercent,
                                                 tint: provider.tone.color(dark: theme.dark),
                                                 theme: theme, segments: 24)
                                Text(DashboardFormat.countdown(quota.resetAt))
                                    .font(.system(size: CockpitStyle.micro,
                                                  weight: .medium))
                                    .foregroundColor(theme.text3)
                            }
                        }
                    }
                }
                if !provider.models.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        CockpitSectionLabel(title: L("MODELS TODAY", "今日模型"),
                                            aside: provider.usageLabel, theme: theme)
                        ForEach(provider.models.prefix(5), id: \.id) { row in
                            HStack {
                                Text(DashboardFormat.modelName(row.name))
                                    .font(.system(size: CockpitStyle.body,
                                                  weight: .medium))
                                    .foregroundColor(theme.text2)
                                    .lineLimit(1)
                                Spacer()
                                Text(DashboardFormat.compactTokens(row.tokens))
                                    .font(.system(size: CockpitStyle.body,
                                                  weight: .semibold,
                                                  design: .monospaced))
                                    .foregroundColor(theme.text)
                            }
                            CockpitRule(theme: theme)
                        }
                    }
                }
                HStack(spacing: 12) {
                    smallFact(L("TODAY", "今日"),
                              DashboardFormat.compactTokens(provider.todayTokens))
                    smallFact(L("BALANCE", "余额"), provider.balanceText ?? "—")
                    smallFact(L("UPDATED", "更新"), DashboardFormat.age(data.updatedAt))
                }
                if let note = provider.note, !note.isEmpty {
                    Text(note)
                        .font(.system(size: CockpitStyle.caption, weight: .medium))
                        .foregroundColor(theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                actionBar
                footer
            }
        } else {
            Text(L("PROVIDER NO LONGER AVAILABLE", "该供应商当前不可用"))
                .font(.system(size: CockpitStyle.body, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.text2)
                .padding(.vertical, 18)
        }
    }

    // MARK: History and settings

    private var historyPage: some View {
        let days = DashboardHistoryWindow.visible(data.heatDays, range: historyRange)
        return VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("USAGE HISTORY", "用量历史"))
                        .font(.system(size: 18, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(theme.text)
                    Text(L("Magpie merged daily series", "Magpie 合并按日口径"))
                        .font(.system(size: CockpitStyle.micro, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.text3)
                }
                Spacer()
                CockpitRangePicker(selection: historyRange, theme: theme) {
                    setHistoryRange($0)
                }
            }
            .padding(.top, 13)
            if days.contains(where: { $0.tokens > 0 }) {
                DashboardHeatmapView(
                    days: days,
                    availableWidth: width - CockpitStyle.outerPad * 2,
                    theme: DashboardTheme(dark: theme.dark)
                )
            } else {
                Text(L("DAILY HISTORY UNAVAILABLE", "暂无按日历史"))
                    .font(.system(size: CockpitStyle.body, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.text3)
            }
            HStack(spacing: 16) {
                smallFact(L("PEAK DAY", "峰值日"),
                          DashboardHistoryWindow.peakText(days))
                smallFact(L("ACTIVE DAYS", "活跃天数"),
                          "\(DashboardHistoryWindow.activeDays(days))")
                smallFact(L("TODAY", "今日"),
                          DashboardFormat.compactTokens(data.todayTokens))
            }
            actionBar
            footer
        }
    }

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("DISPLAY & TOUCH BAR", "显示与 TOUCH BAR"))
                    .font(.system(size: 18, weight: .semibold, design: .monospaced))
                    .foregroundColor(theme.text)
                Text(L("Each surface keeps its own providers and order.",
                       "菜单栏、面板与 Touch Bar 各自保存供应商及顺序。"))
                    .font(.system(size: CockpitStyle.micro, weight: .medium))
                    .foregroundColor(theme.text3)
            }
            .padding(.top, 13)
            DisplayConfigCard(model: model,
                              skin: PanelSkin(dark: theme.dark),
                              availableWidth: width - CockpitStyle.outerPad * 2)
            actionBar
            footer
        }
    }

    private func changePage(_ target: CockpitPage) {
        if reduceMotion {
            page = target
        } else {
            withAnimation(.easeOut(duration: 0.16)) {
                page = target
            }
        }
    }

    private func setFocus(_ id: String) {
        if reduceMotion {
            focusedID = id
        } else {
            withAnimation(.easeOut(duration: 0.18)) {
                focusedID = id
            }
        }
    }

    private func setHistoryRange(_ value: Int) {
        if reduceMotion {
            historyRange = value
        } else {
            withAnimation(.easeOut(duration: 0.15)) {
                historyRange = value
            }
        }
    }
}

enum UsageCockpitReport {
    static func plainText(_ data: DashboardSnapshotPresentation,
                          generatedAt: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        var lines = [
            "Quoton usage report",
            "generated_at\t\(formatter.string(from: generatedAt))",
            "data_updated_at\t\(data.updatedAt.map { formatter.string(from: $0) } ?? "unknown")",
            "today_tokens\t\(data.todayTokens.map(String.init) ?? "unknown")",
            "week_tokens\t\(data.weekTokens.map(String.init) ?? "unknown")",
            "today_sessions\t\(data.todaySessions.map(String.init) ?? "unknown")",
            "active_sessions\t\(data.activeSessions)",
            "magpie_live\t\(data.gatewayAvailable)",
            "",
            "provider\tavailability\tsubtitle\tmain_metric\ttoday_tokens\treset_or_detail",
        ]
        for provider in data.providers {
            let detail: String
            if provider.quotas.count >= 2 {
                detail = provider.quotas.map {
                    "\($0.label)=\($0.remainingPercent.map { "\($0)%" } ?? "unknown")"
                }.joined(separator: "|")
            } else if let quota = provider.leadingQuota {
                detail = "\(quota.label) reset="
                    + (quota.resetAt.map { formatter.string(from: $0) } ?? "unknown")
            } else if let balance = provider.balanceText {
                detail = "balance=\(balance)"
            } else {
                detail = "today=\(DashboardFormat.compactTokens(provider.todayTokens))"
            }
            let cells = [
                provider.name,
                provider.availability.title,
                provider.subtitle,
                provider.mainMetric,
                provider.todayTokens.map(String.init) ?? "unknown",
                detail,
            ]
            lines.append(cells.joined(separator: "\t"))
        }
        lines.append("")
        lines.append("Unknown values are left as unknown; mixed quota/credits/currency are never aggregated.")
        return lines.joined(separator: "\n")
    }
}
