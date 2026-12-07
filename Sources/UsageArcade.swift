import AppKit
import SwiftUI

enum ArcadeCockpitLayout: String, CaseIterable {
    case arcade
    case horizon

    var title: String {
        switch self {
        case .arcade: return L("Pixel Horizon", "像素地平线")
        case .horizon: return L("Quiet Horizon", "静默地平线")
        }
    }

    var surfaceWidth: CGFloat {
        switch self {
        case .arcade: return 568
        case .horizon: return 480
        }
    }

    /// Quiet Horizon owns a fixed popover shell. Page content scrolls inside it;
    /// route and data changes never drive the NSPanel's external height.
    var fixedHeight: CGFloat? {
        switch self {
        case .arcade: return nil
        case .horizon: return 654
        }
    }
}

enum ArcadeCockpitExperiment {
    static var design: ArcadeCockpitLayout? {
        if let raw = ProcessInfo.processInfo.environment["QS_ARCADE_DESIGN"] {
            return ArcadeCockpitLayout(rawValue: raw.lowercased())
        }
#if QS_HORIZON_DEFAULT
        return .horizon
#else
        return nil
#endif
    }
}

enum ArcadePage: Equatable {
    case overview
    case provider(String)
    case history
    case settings
}

private struct ArcadeTheme {
    let dark: Bool

    var surface: Color {
        dark ? Color(red: 0.012, green: 0.016, blue: 0.020)
             : Color(red: 0.965, green: 0.958, blue: 0.928)
    }
    var deck: Color {
        dark ? Color(red: 0.035, green: 0.044, blue: 0.052)
             : Color(red: 0.925, green: 0.910, blue: 0.862)
    }
    var well: Color {
        dark ? Color(red: 0.006, green: 0.009, blue: 0.012)
             : Color(red: 0.985, green: 0.980, blue: 0.956)
    }
    var ink: Color {
        dark ? Color(red: 0.955, green: 0.970, blue: 0.937)
             : Color(red: 0.035, green: 0.043, blue: 0.055)
    }
    var muted: Color {
        dark ? Color(red: 0.55, green: 0.60, blue: 0.61)
             : Color.black.opacity(0.55)
    }
    var faint: Color {
        dark ? Color(red: 0.16, green: 0.19, blue: 0.20)
             : Color.black.opacity(0.12)
    }
    var hairline: Color {
        dark ? Color(red: 0.22, green: 0.26, blue: 0.27)
             : Color.black.opacity(0.17)
    }
    var accent: Color {
        dark ? Color(red: 0.66, green: 0.98, blue: 0.24)
             : Color(red: 0.05, green: 0.24, blue: 0.91)
    }
    var hot: Color {
        dark ? Color(red: 1.0, green: 0.29, blue: 0.24)
             : Color(red: 0.82, green: 0.06, blue: 0.10)
    }
    var warning: Color {
        dark ? Color(red: 1.0, green: 0.76, blue: 0.27)
             : Color(red: 0.76, green: 0.43, blue: 0.00)
    }
    var good: Color {
        dark ? Color(red: 0.35, green: 0.95, blue: 0.63)
             : Color(red: 0.00, green: 0.53, blue: 0.31)
    }
    var selectedFill: Color {
        dark ? Color(red: 0.11, green: 0.13, blue: 0.14)
             : Color(red: 0.88, green: 0.89, blue: 0.85)
    }
    var selectedInk: Color {
        ink
    }
    var hover: Color {
        dark ? Color.white.opacity(0.055)
             : Color.black.opacity(0.055)
    }
}

private enum ArcadeStyle {
    static let outerPad: CGFloat = 16
    static let radius: CGFloat = 13
    static let gap: CGFloat = 11
    static let micro: CGFloat = 9.1
    static let label: CGFloat = 10.0
    static let body: CGFloat = 11.6
    static let title: CGFloat = 13.5
    static let control: CGFloat = 31
}

private struct ArcadeRule: View {
    let theme: ArcadeTheme
    var vertical = false
    var color: Color? = nil

    var body: some View {
        Rectangle()
            .fill(color ?? theme.hairline)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}

private struct ArcadeLabel: View {
    let title: String
    var aside: String? = nil
    let theme: ArcadeTheme

    var body: some View {
        HStack(spacing: 7) {
            Rectangle()
                .fill(theme.ink)
                .frame(width: 5, height: 5)
            Text(title.uppercased())
                .font(.system(size: ArcadeStyle.label, weight: .semibold,
                              design: .monospaced))
                .tracking(0.85)
                .foregroundColor(theme.ink)
                .lineLimit(1)
            Spacer(minLength: 6)
            if let aside {
                Text(aside.uppercased())
                    .font(.system(size: ArcadeStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .tracking(0.45)
                    .foregroundColor(theme.muted)
                    .lineLimit(1)
            }
        }
        .frame(height: 16)
    }
}

private struct ArcadePressStyle: ButtonStyle {
    let hover: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Rectangle().fill(configuration.isPressed ? hover : Color.clear)
            )
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

private struct ArcadeProviderPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

private struct ArcadeStatusMark: View {
    let availability: DashboardAvailability
    let theme: ArcadeTheme
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private var color: Color {
        switch availability {
        case .live: return theme.good
        case .stale: return theme.warning
        case .empty: return theme.muted
        case .unavailable: return theme.hot
        }
    }

    var body: some View {
        ZStack {
            if availability == .live {
                Rectangle()
                    .stroke(color.opacity(0.42), lineWidth: 1)
                    .scaleEffect(pulse ? 1.75 : 0.82)
                    .opacity(pulse ? 0 : 0.9)
            }
            Rectangle()
                .fill(color)
                .frame(width: compact ? 5 : 6, height: compact ? 5 : 6)
        }
        .frame(width: compact ? 8 : 11, height: compact ? 8 : 11)
        .onAppear {
            guard !reduceMotion, availability == .live else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
        .accessibilityLabel(Text(availability.title))
    }
}

private struct ArcadeProviderMark: View {
    let provider: DashboardProvider
    let model: UsagePanelModel
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let asset = provider.logoAsset, let image = model.icon(asset) {
                if asset == "kimi-logo-mark" {
                    Rectangle()
                        .fill(Color(red: 0.045, green: 0.050, blue: 0.060))
                        .overlay(
                            Image(nsImage: image)
                                .resizable()
                                .frame(width: size * 0.76, height: size * 0.76)
                        )
                        .overlay(
                            Rectangle()
                                .strokeBorder(Color.white.opacity(0.17), lineWidth: 0.5)
                        )
                        .frame(width: size, height: size)
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .frame(width: size, height: size)
                }
            } else {
                Rectangle()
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

private extension DashboardProvider {
    var arcadeShortName: String {
        switch id {
        case "codex": return "CODEX"
        case "kimi": return "KIMI"
        case "qwen": return "QWEN TP"
        case "qianfan": return "QIANFAN TP"
        case "deepseek": return "DEEPSEEK"
        case "magpie": return "MAGPIE"
        default:
            let words = name.split(separator: " ")
            let raw = words.prefix(2).joined(separator: " ")
            return String(raw.prefix(10)).uppercased()
        }
    }

    var arcadeMainLabel: String {
        switch kind {
        case .rollingQuota:
            return leadingQuota.map { "\($0.label) 剩余" } ?? L("Remaining", "剩余额度")
        case .credits:
            return L("Credits left", "套餐剩余")
        case .balance:
            return L("Balance", "当前余额")
        case .usage:
            return usageLabel
        case .mixed:
            if leadingQuota != nil { return L("Credits left", "套餐剩余") }
            if balanceText != nil { return L("Balance", "当前余额") }
            return usageLabel
        }
    }

    var arcadeCompactLabel: String {
        switch kind {
        case .rollingQuota:
            return leadingQuota.map { "\($0.label) 剩余" } ?? L("剩余", "剩余")
        case .credits:
            return L("套餐", "套餐剩余")
        case .balance:
            return L("余额", "当前余额")
        case .usage, .mixed:
            if leadingQuota != nil { return L("套餐", "套餐剩余") }
            if balanceText != nil { return L("余额", "当前余额") }
            return usageLabel
        }
    }
}

private struct ArcadeDotFigure: View {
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
        "—": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
        " ": ["00", "00", "00", "00", "00", "00", "00"],
    ]

    static func width(text: String, height: CGFloat) -> CGFloat {
        let chars = Array(text)
        let dot = max(1, height / 7)
        let gap = max(1, dot * 0.24)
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
            let gap = max(1, dot * 0.24)
            var column = 0
            for (index, character) in chars.enumerated() {
                let rows = ArcadeDotFigure.glyphs[character]
                    ?? ArcadeDotFigure.glyphs[" "]!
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
        let dot = max(1, height / 7)
        let gap = max(1, dot * 0.24)
        Pixels(text: text, height: height)
            .fill(color)
            .frame(width: Self.width(text: text, height: height),
                   height: dot * 7 + gap * 6, alignment: .topLeading)
            .clipped()
            .accessibilityLabel(Text(text))
            .accessibilityHidden(false)
    }
}

private struct ArcadeDotMetric: View {
    let digits: String
    let unit: String
    let height: CGFloat
    let color: Color
    let unitColor: Color

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 5) {
            ArcadeDotFigure(text: digits, height: height, color: color)
                .frame(width: ArcadeDotFigure.width(text: digits, height: height),
                       height: height)
            Text(unit)
                .font(.system(size: max(11, height * 0.30), weight: .semibold,
                              design: .monospaced))
                .foregroundColor(unitColor)
                .lineLimit(1)
        }
    }
}

private struct ArcadeMeter: View {
    let value: Int?
    let tint: Color
    let theme: ArcadeTheme
    var segments = 14
    var height: CGFloat = 4

    var body: some View {
        let active = value.map {
            Int(round(Double(max(0, min(100, $0))) / 100 * Double(segments)))
        } ?? 0
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { index in
                Rectangle()
                    .fill(index < active ? tint : theme.faint)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: height)
        .accessibilityLabel(value.map { Text("\($0) percent remaining") }
                             ?? Text(L("Unknown", "未知")))
    }
}

private struct ArcadeSparkline: View {
    let values: [Int64]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            if values.count >= 2 {
                let peak = max(values.max() ?? 1, 1)
                let points = values.enumerated().map { index, value -> CGPoint in
                    let x = proxy.size.width * CGFloat(index) / CGFloat(values.count - 1)
                    let ratio = CGFloat(max(0, value)) / CGFloat(peak)
                    let y = proxy.size.height - 2 - ratio * (proxy.size.height - 5)
                    return CGPoint(x: x, y: y)
                }
                Path { path in
                    path.move(to: points[0])
                    for point in points.dropFirst() { path.addLine(to: point) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.6, lineCap: .square,
                                                  lineJoin: .miter))
                if let last = points.last {
                    Rectangle()
                        .fill(tint)
                        .frame(width: 4, height: 4)
                        .position(last)
                }
            } else {
                Rectangle()
                    .fill(tint.opacity(0.12))
                    .frame(height: 1)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ArcadeRangePicker: View {
    let selection: Int
    let theme: ArcadeTheme
    let action: (Int) -> Void

    private let choices = [(7, "7D"), (30, "30D"), (90, "90D"), (365, "1Y")]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                let selected = choice.0 == selection
                Button(choice.1) {
                    action(choice.0)
                }
                .buttonStyle(.plain)
                .font(.system(size: ArcadeStyle.micro, weight: selected ? .bold : .medium,
                              design: .monospaced))
                .foregroundColor(selected ? theme.surface : theme.muted)
                .frame(width: 34, height: 22)
                .background(Rectangle().fill(selected ? theme.ink : Color.clear))
            }
        }
        .overlay(Rectangle().strokeBorder(theme.hairline, lineWidth: 0.7))
    }
}

private struct ArcadeAction: View {
    let symbol: String
    let title: String
    let theme: ArcadeTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title.uppercased())
                    .font(.system(size: ArcadeStyle.micro, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.25)
                    .lineLimit(1)
            }
            .foregroundColor(theme.muted)
            .padding(.horizontal, 7)
            .frame(height: ArcadeStyle.control)
            .contentShape(Rectangle())
        }
        .buttonStyle(ArcadePressStyle(hover: theme.hover))
        .help(title)
        .accessibilityLabel(Text(title))
    }
}

private struct ArcadeProviderCell: View {
    let provider: DashboardProvider
    let selected: Bool
    let compact: Bool
    let model: UsagePanelModel
    let theme: ArcadeTheme
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: compact ? 5 : 6) {
                HStack(spacing: 5) {
                    ArcadeProviderMark(provider: provider, model: model,
                                       size: compact ? 18 : 17)
                    Text(provider.arcadeShortName)
                        .font(.system(size: compact ? 10.2 : 9.1, weight: .bold,
                                      design: .monospaced))
                        .tracking(0.25)
                        .foregroundColor(theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    Spacer(minLength: 2)
                }
                .padding(.trailing, 10)
                .overlay(
                    ArcadeStatusMark(availability: provider.availability,
                                     theme: theme, compact: true),
                    alignment: .topTrailing
                )
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(provider.mainMetric)
                        .font(.system(size: compact ? 21 : 19, weight: .bold,
                                      design: .monospaced))
                        .foregroundColor(provider.lowQuota ? theme.hot : theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                    Text(provider.arcadeCompactLabel)
                        .font(.system(size: compact ? 9 : 8.2, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                ArcadeMeter(value: provider.leadingQuota?.remainingPercent,
                            tint: provider.tone.color(dark: theme.dark),
                            theme: theme, segments: compact ? 12 : 8, height: 3)
                if !compact {
                    Text(provider.leadingQuota.map {
                        DashboardFormat.countdown($0.resetAt)
                    } ?? DashboardFormat.compactTokens(provider.todayTokens))
                        .font(.system(size: 8.1, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(.horizontal, compact ? 11 : 8)
            .padding(.vertical, compact ? 9 : 8)
            .frame(maxWidth: .infinity, minHeight: compact ? 83 : 77,
                   alignment: .topLeading)
            .background(
                Rectangle()
                    .fill(selected ? theme.selectedFill
                                   : (hovering ? theme.hover : theme.deck))
            )
            .overlay(
                Rectangle()
                    .fill(selected ? provider.tone.color(dark: theme.dark)
                                   : theme.hairline.opacity(0.55))
                    .frame(height: selected ? 3 : 1),
                alignment: .top
            )
            .overlay(
                ArcadePixelCue(color: provider.tone.color(dark: theme.dark))
                    .opacity(selected ? 1 : 0)
                    .padding(5),
                alignment: .bottomTrailing
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(ArcadeProviderPressStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .animation(.easeOut(duration: 0.18), value: selected)
        .accessibilityLabel(Text(L("Select \(provider.name)",
                                   "选择 \(provider.name)")))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension DashboardProvider {
    var lowQuota: Bool {
        guard let percent = leadingQuota?.remainingPercent else { return false }
        return percent <= 20
    }
}

private struct ArcadePixelCue: View {
    let color: Color

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            Rectangle().fill(color).frame(width: 2, height: 4)
            Rectangle().fill(color).frame(width: 2, height: 7)
            Rectangle().fill(color).frame(width: 2, height: 10)
        }
        .accessibilityHidden(true)
    }
}

private struct ArcadeCornerFrame: View {
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let length: CGFloat = 12
            Path { path in
                path.move(to: CGPoint(x: 0, y: length))
                path.addLine(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: length, y: 0))

                path.move(to: CGPoint(x: proxy.size.width - length, y: 0))
                path.addLine(to: CGPoint(x: proxy.size.width, y: 0))
                path.addLine(to: CGPoint(x: proxy.size.width, y: length))

                path.move(to: CGPoint(x: 0, y: proxy.size.height - length))
                path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
                path.addLine(to: CGPoint(x: length, y: proxy.size.height))

                path.move(to: CGPoint(x: proxy.size.width - length,
                                      y: proxy.size.height))
                path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
                path.addLine(to: CGPoint(x: proxy.size.width,
                                         y: proxy.size.height - length))
            }
            .stroke(color.opacity(0.42), style: StrokeStyle(lineWidth: 1.2,
                                                             lineCap: .square,
                                                             lineJoin: .miter))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct ArcadeQuotaModule: View {
    let quota: DashboardQuota
    let tone: Color
    let theme: ArcadeTheme
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 6) {
                Rectangle()
                    .fill(tone)
                    .frame(width: 5, height: 5)
                Text(quota.label.uppercased())
                    .font(.system(size: ArcadeStyle.micro, weight: .bold,
                                  design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 3)
                Text(DashboardFormat.countdown(quota.resetAt))
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if let percent = quota.remainingPercent {
                ArcadeDotMetric(
                    digits: "\(percent)",
                    unit: "%",
                    height: compact ? 24 : 27,
                    color: percent <= 20 ? theme.hot : theme.ink,
                    unitColor: percent <= 20 ? theme.hot : theme.muted
                )
            } else {
                Text("—")
                    .font(.system(size: compact ? 24 : 27, weight: .bold,
                                  design: .monospaced))
                    .foregroundColor(theme.muted)
            }
            ArcadeMeter(value: quota.remainingPercent, tint: tone,
                        theme: theme, segments: compact ? 13 : 15, height: 4)
            if let used = quota.usedText, !compact {
                Text(used)
                    .font(.system(size: 7.8, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.muted)
                    .lineLimit(1)
            }
        }
    }
}

private struct ArcadeBucket {
    let label: String
    let tokens: Int64
    let days: Int
}

private struct ArcadeUsageTape: View {
    let days: [MagpieDecode.HeatDay]
    let range: Int
    let theme: ArcadeTheme
    @State private var hovered: Int?

    private var buckets: [ArcadeBucket] {
        let visible = DashboardHistoryWindow.visible(days, range: range)
        guard !visible.isEmpty else { return [] }
        let group = range <= 30 ? 1 : (range <= 90 ? 3 : 7)
        var result: [ArcadeBucket] = []
        var offset = 0
        while offset < visible.count {
            let slice = Array(visible[offset..<min(visible.count, offset + group)])
            guard let first = slice.first, let last = slice.last else { break }
            let label = first.label == last.label
                ? String(first.label.dropFirst(5))
                : String(first.label.dropFirst(5)) + "–" + String(last.label.dropFirst(5))
            result.append(ArcadeBucket(
                label: label,
                tokens: slice.reduce(0) { $0 + $1.tokens },
                days: slice.count
            ))
            offset += group
        }
        return result
    }

    var body: some View {
        GeometryReader { proxy in
            let values = buckets
            let peak = max(values.map(\.tokens).max() ?? 1, 1)
            let gap: CGFloat = values.count > 40 ? 2 : 3
            let barWidth = values.isEmpty ? 1 :
                max(1, (proxy.size.width - gap * CGFloat(values.count - 1))
                    / CGFloat(values.count))
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, bucket in
                    let ratio = min(1, max(0, Double(bucket.tokens) / Double(peak)))
                    let lit = bucket.tokens == 0 ? 0 : max(1, Int(ceil(ratio * 9)))
                    let current = index == values.count - 1
                    VStack(spacing: 2) {
                        ForEach(0..<9, id: \.self) { row in
                            Rectangle()
                                .fill(row >= 9 - lit
                                    ? (hovered == index ? theme.accent
                                       : (current ? theme.accent : theme.ink))
                                    : theme.faint.opacity(hovered == index ? 0.7 : 0.34))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(width: barWidth, height: proxy.size.height - 5,
                           alignment: .bottom)
                    .overlay(
                        Rectangle()
                            .strokeBorder(hovered == index ? theme.ink : Color.clear,
                                          lineWidth: 1)
                    )
                    .help("\(bucket.label) · \(DashboardFormat.compactTokens(bucket.tokens)) token")
                    .onHover { inside in
                        if inside {
                            hovered = index
                        } else if hovered == index {
                            hovered = nil
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .overlay(
            ArcadeRule(theme: theme)
                .frame(maxHeight: .infinity, alignment: .bottom)
        )
        .accessibilityLabel(Text(L("Daily token history", "每日 Token 历史")))
    }
}

struct UsageArcadeView: View {
    @ObservedObject var model: UsagePanelModel
    let layout: ArcadeCockpitLayout
    let fixedPresentation: DashboardSnapshotPresentation?
    let forcedWidth: CGFloat?
    let forcedDarkAppearance: Bool?
    let previewMaterial: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: ArcadePage
    @State private var selectedID: String?
    @State private var historyRange = 30
    @State private var syncing = false

    init(model: UsagePanelModel,
         layout: ArcadeCockpitLayout,
         presentation: DashboardSnapshotPresentation? = nil,
         initialPage: ArcadePage = .overview,
         initialSelectedID: String? = nil,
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
        _selectedID = State(initialValue: initialSelectedID)
    }

    private var theme: ArcadeTheme {
        ArcadeTheme(dark: forcedDarkAppearance ?? (scheme == .dark))
    }

    private var data: DashboardSnapshotPresentation {
        fixedPresentation ?? DashboardPresentation.build(model.snapshot)
    }

    private var width: CGFloat { forcedWidth ?? layout.surfaceWidth }
    private var compact: Bool { width < 500 }

    private var selectedProvider: DashboardProvider? {
        if let selectedID,
           let selected = data.providers.first(where: { $0.id == selectedID }) {
            return selected
        }
        let quotas = data.providers.compactMap { provider -> (DashboardProvider, Int)? in
            guard let percent = provider.leadingQuota?.remainingPercent else { return nil }
            return (provider, percent)
        }
        return quotas.min { $0.1 < $1.1 }?.0
            ?? data.providers.first(where: { $0.isPrimary })
            ?? data.providers.first
    }

    var body: some View {
        if layout == .horizon {
            UsageHorizonView(
                model: model,
                presentation: fixedPresentation,
                initialPage: page,
                initialSelectedID: selectedID,
                forcedWidth: forcedWidth,
                forcedDarkAppearance: forcedDarkAppearance,
                previewMaterial: previewMaterial
            )
        } else {
            legacyBody
        }
    }

    private var legacyBody: some View {
        VStack(spacing: 0) {
            header
            ArcadeRule(theme: theme)
            pageContent
        }
        .padding(.horizontal, ArcadeStyle.outerPad)
        .padding(.top, 11)
        .padding(.bottom, 12)
        .frame(width: width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            ZStack {
                theme.surface
                ArcadePanelTexture(dark: theme.dark)
                    .opacity(theme.dark ? 0.36 : 0.24)
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: ArcadeStyle.radius, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: ArcadeStyle.radius,
                                    style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 7) {
            if page == .overview {
                ArcadeLogoMark(theme: theme)
                Text("QUOTON")
                    .font(.system(size: ArcadeStyle.title, weight: .bold,
                                  design: .monospaced))
                    .tracking(0.8)
                    .foregroundColor(theme.ink)
                Text("/")
                    .font(.system(size: ArcadeStyle.label, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.faint)
                Text("PIXEL HORIZON")
                    .font(.system(size: ArcadeStyle.micro, weight: .semibold,
                                  design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.muted)
            } else {
                Button {
                    navigate(.overview)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 9, weight: .bold))
                        Text(L("OVERVIEW", "总览"))
                            .font(.system(size: ArcadeStyle.micro, weight: .bold,
                                          design: .monospaced))
                    }
                    .foregroundColor(theme.ink)
                    .padding(.horizontal, 6)
                    .frame(height: 25)
                }
                .buttonStyle(ArcadePressStyle(hover: theme.hover))
            }
            Spacer(minLength: 6)
            HStack(spacing: 5) {
                Rectangle()
                    .fill(data.gatewayAvailable ? theme.good : theme.hot)
                    .frame(width: 6, height: 6)
                Text(data.gatewayAvailable ? "MAGPIE ONLINE" : "MAGPIE OFFLINE")
                    .font(.system(size: ArcadeStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.muted)
                    .lineLimit(1)
            }
            .help(data.gatewayNote ?? L("Magpie gateway", "Magpie 网关"))
            iconButton("clock.arrow.circlepath",
                       help: L("History", "历史")) {
                navigate(.history)
            }
            iconButton("slider.horizontal.3",
                       help: L("Settings", "设置")) {
                navigate(.settings)
            }
        }
        .frame(height: 29)
    }

    private func iconButton(_ symbol: String,
                            help: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(theme.muted)
                .frame(width: 25, height: 25)
                .contentShape(Rectangle())
        }
        .buttonStyle(ArcadePressStyle(hover: theme.hover))
        .help(help)
        .accessibilityLabel(Text(help))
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
        VStack(alignment: .leading, spacing: ArcadeStyle.gap) {
            if let provider = selectedProvider {
                hero(provider)
            } else {
                emptyState
            }
            providerBank
            historyDeck
            signalRail
            quickActions
            footer
        }
        .padding(.top, ArcadeStyle.gap)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("NO AGENTS ON DECK", "没有可见 Agent"))
                .font(.system(size: 18, weight: .bold, design: .monospaced))
                .foregroundColor(theme.ink)
            Text(L("Open settings to bring providers back. Their data and Touch Bar configuration are unchanged.",
                   "到设置里重新显示供应商；数据和 Touch Bar 配置没有被修改。"))
                .font(.system(size: ArcadeStyle.body))
                .foregroundColor(theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 18)
    }

    private func hero(_ provider: DashboardProvider) -> some View {
        let token = DashboardFormat.heroTokens(data.todayTokens)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Rectangle()
                    .fill(provider.tone.color(dark: theme.dark))
                    .frame(width: 6, height: 6)
                Text(L("FOCUS", "当前"))
                    .font(.system(size: ArcadeStyle.micro, weight: .bold,
                                  design: .monospaced))
                    .tracking(0.8)
                    .foregroundColor(theme.ink)
                Text(provider.availability.title.uppercased())
                    .font(.system(size: ArcadeStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .tracking(0.35)
                    .foregroundColor(provider.availability == .live
                        ? theme.good : theme.warning)
                Spacer(minLength: 5)
                Button {
                    navigate(.provider(provider.id))
                } label: {
                    HStack(spacing: 4) {
                        Text(L("FULL VIEW", "完整详情"))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 7.5, weight: .bold))
                    }
                    .font(.system(size: ArcadeStyle.micro, weight: .bold,
                                  design: .monospaced))
                    .foregroundColor(theme.ink)
                    .padding(.horizontal, 7)
                    .frame(height: 21)
                    .background(theme.hover)
                }
                .buttonStyle(ArcadePressStyle(hover: theme.hover))
            }
            ArcadeRule(theme: theme)
                .padding(.top, 8)

            if compact {
                VStack(alignment: .leading, spacing: 9) {
                    heroIdentity(provider, iconSize: 26)
                    heroValue(provider, dotHeight: 50)
                    ArcadeRule(theme: theme)
                    heroToday(token)
                    heroFactStrip(provider)
                }
                .padding(.vertical, 11)
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    heroIdentity(provider, iconSize: 28)
                    HStack(alignment: .top, spacing: 0) {
                        heroValue(provider, dotHeight: 58)
                            .frame(maxWidth: .infinity, alignment: .topLeading)

                        ArcadeRule(theme: theme, vertical: true)
                            .padding(.horizontal, 14)

                        heroToday(token)
                            .frame(width: 181, alignment: .topLeading)
                    }
                    heroFactStrip(provider)
                }
                .padding(.vertical, 12)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 1)
        .background(theme.well)
        .overlay(ArcadeCornerFrame(color: provider.tone.color(dark: theme.dark)))
        .id(provider.id)
        .transition(.opacity.combined(with: .scale(scale: 0.995,
                                                    anchor: .center)))
    }

    private func heroIdentity(_ provider: DashboardProvider,
                              iconSize: CGFloat) -> some View {
        HStack(spacing: 9) {
            ArcadeProviderMark(provider: provider, model: model, size: iconSize)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.name)
                    .font(.system(size: 17, weight: .bold, design: .monospaced))
                    .kerning(-0.3)
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                Text([provider.subtitle, provider.availability.title]
                        .joined(separator: " / "))
                    .font(.system(size: ArcadeStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let modelName = provider.models.first?.name {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L("ACTIVE MODEL", "当前模型"))
                        .font(.system(size: 7.6, weight: .bold,
                                      design: .monospaced))
                        .tracking(0.4)
                        .foregroundColor(theme.muted)
                    Text(DashboardFormat.modelName(modelName))
                        .font(.system(size: ArcadeStyle.micro, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(provider.tone.color(dark: theme.dark))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }
        }
    }

    @ViewBuilder
    private func heroValue(_ provider: DashboardProvider,
                           dotHeight: CGFloat) -> some View {
        if provider.quotas.count >= 2 {
            HStack(alignment: .top, spacing: 16) {
                ForEach(Array(provider.quotas.prefix(2).enumerated()),
                        id: \.offset) { _, quota in
                    ArcadeQuotaModule(
                        quota: quota,
                        tone: provider.tone.color(dark: theme.dark),
                        theme: theme,
                        compact: compact
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else if let quota = provider.leadingQuota {
            let percent = quota.remainingPercent
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 12) {
                    if let percent {
                        ArcadeDotMetric(
                            digits: "\(percent)",
                            unit: "%",
                            height: dotHeight,
                            color: percent <= 20 ? theme.hot : theme.ink,
                            unitColor: percent <= 20 ? theme.hot : theme.muted
                        )
                    } else {
                        Text("—")
                            .font(.system(size: dotHeight, weight: .bold,
                                          design: .monospaced))
                            .foregroundColor(theme.ink)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(quota.label.uppercased())
                            .font(.system(size: ArcadeStyle.label, weight: .bold,
                                          design: .monospaced))
                            .tracking(0.4)
                            .foregroundColor(provider.tone.color(dark: theme.dark))
                        HStack(spacing: 6) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 8, weight: .bold))
                            Text(DashboardFormat.countdown(quota.resetAt))
                                .font(.system(size: ArcadeStyle.body,
                                              weight: .medium,
                                              design: .monospaced))
                        }
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                        if let used = quota.usedText {
                            Text(used)
                                .font(.system(size: ArcadeStyle.micro,
                                              weight: .medium,
                                              design: .monospaced))
                                .foregroundColor(theme.muted)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 2)
                }
                ArcadeMeter(value: percent,
                            tint: percent.map { $0 <= 20 ? theme.hot
                                                       : provider.tone.color(dark: theme.dark) }
                                ?? theme.faint,
                            theme: theme, segments: 18, height: 5)
            }
        } else {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(provider.mainMetric)
                    .font(.system(size: min(40, dotHeight - 10), weight: .bold,
                                  design: .monospaced))
                    .kerning(-1.2)
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text(provider.arcadeMainLabel)
                    .font(.system(size: ArcadeStyle.micro, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.muted)
            }
        }
    }

    private func heroToday(_ token: (figure: String, unit: String)) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(L("TODAY / ALL", "今日 / 全部"))
                    .font(.system(size: ArcadeStyle.micro, weight: .bold,
                                  design: .monospaced))
                    .tracking(0.45)
                    .foregroundColor(theme.muted)
                Spacer(minLength: 4)
                Text(pace.label.uppercased())
                    .font(.system(size: ArcadeStyle.micro, weight: .bold,
                                  design: .monospaced))
                    .foregroundColor(pace.color)
            }
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(token.figure)
                    .font(.system(size: 27, weight: .bold, design: .monospaced))
                    .kerning(-1.0)
                    .foregroundColor(theme.ink)
                    .lineLimit(1)
                Text(token.unit)
                    .font(.system(size: ArcadeStyle.body, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.muted)
                    .lineLimit(1)
            }
            ArcadeSparkline(values: data.recentTokens, tint: theme.accent)
                .frame(height: 22)
        }
    }

    private func heroFactStrip(_ provider: DashboardProvider) -> some View {
        VStack(spacing: 7) {
            ArcadeRule(theme: theme)
            HStack(spacing: 12) {
                tickerFact(L("AGENT TODAY", "该代理今日"),
                           DashboardFormat.compactTokens(provider.todayTokens))
                tickerFact(L("SESSIONS", "会话"),
                           data.todaySessions.map(String.init) ?? "—")
                tickerFact(L("ALERTS", "关注"),
                           "\(data.attentionCount)")
                tickerFact(L("RATE", "节奏"),
                           pace.ratio.map { String(format: "%.2fx", $0) } ?? "—")
                Spacer(minLength: 0)
                if !compact {
                    Text(DashboardFormat.age(data.updatedAt))
                        .font(.system(size: ArcadeStyle.micro, weight: .medium,
                                      design: .monospaced))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                }
            }
        }
        .padding(.top, 3)
    }

    private func tickerFact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 7.8, weight: .medium, design: .monospaced))
                .foregroundColor(theme.muted)
            Text(value)
                .font(.system(size: ArcadeStyle.body, weight: .semibold,
                              design: .monospaced))
                .foregroundColor(theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var providerBank: some View {
        VStack(alignment: .leading, spacing: 7) {
            ArcadeLabel(
                title: L("AGENT DECK", "代理选择"),
                aside: L("\(data.providers.count) LIVE SLOTS",
                         "\(data.providers.count) 个可见"),
                theme: theme
            )
            if data.providers.isEmpty {
                Text(L("NO PROVIDERS", "没有供应商"))
                    .font(.system(size: ArcadeStyle.body, weight: .semibold,
                                  design: .monospaced))
                    .foregroundColor(theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .overlay(Rectangle().strokeBorder(theme.hairline, lineWidth: 0.7))
            } else if !compact && data.providers.count <= 5 {
                HStack(spacing: 1) {
                    ForEach(data.providers) { provider in
                        providerCell(provider)
                    }
                }
                .background(theme.hairline)
                .overlay(ArcadeRule(theme: theme), alignment: .top)
                .overlay(ArcadeRule(theme: theme), alignment: .bottom)
            } else {
                let columns = compact ? 2 : min(5, data.providers.count)
                let rows = stride(from: 0, to: data.providers.count,
                                  by: columns).map {
                    Array(data.providers[$0..<min($0 + columns,
                                                   data.providers.count)])
                }
                VStack(spacing: 1) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 1) {
                            ForEach(row) { provider in
                                providerCell(provider)
                            }
                        }
                    }
                }
                .background(theme.hairline)
                .overlay(ArcadeRule(theme: theme), alignment: .top)
                .overlay(ArcadeRule(theme: theme), alignment: .bottom)
            }
        }
    }

    private func providerCell(_ provider: DashboardProvider) -> some View {
        ArcadeProviderCell(
            provider: provider,
            selected: provider.id == selectedProvider?.id,
            compact: compact,
            model: model,
            theme: theme
        ) {
            select(provider.id)
        }
    }

    private var historyDeck: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ArcadeLabel(
                    title: L("HISTORY RAIL", "历史轨道"),
                    aside: L("MAGPIE / DAILY", "MAGPIE / 按日"),
                    theme: theme
                )
                Spacer(minLength: 3)
                ArcadeRangePicker(selection: historyRange, theme: theme) {
                    setHistoryRange($0)
                }
            }
            let days = DashboardHistoryWindow.visible(data.heatDays, range: historyRange)
            if days.contains(where: { $0.tokens > 0 }) {
                ArcadeUsageTape(days: data.heatDays, range: historyRange, theme: theme)
                    .frame(height: 72)
            } else {
                Text(L("NO DAILY HISTORY", "暂无按日历史"))
                    .font(.system(size: ArcadeStyle.body, weight: .medium,
                                  design: .monospaced))
                    .foregroundColor(theme.muted)
                    .frame(height: 72)
            }
            HStack(spacing: 12) {
                tickerFact(L("PEAK", "峰值"),
                           DashboardHistoryWindow.peakText(days))
                tickerFact(L("ACTIVE", "活跃"),
                           "\(DashboardHistoryWindow.activeDays(days))")
                tickerFact(L("TODAY", "今日"),
                           DashboardFormat.compactTokens(data.todayTokens))
            }
        }
    }

    private var signalRail: some View {
        let visible = Array(signals.prefix(compact ? 2 : 3))
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("LIVE", "实时"))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.65)
                    .foregroundColor(theme.accent)
                Text("\(visible.count)")
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.ink)
            }
            .frame(width: 43, alignment: .leading)
            .padding(.leading, 10)

            ForEach(Array(visible.enumerated()), id: \.element.id) { index, signal in
                ArcadeRule(theme: theme, vertical: true)
                HStack(alignment: .top, spacing: 7) {
                    Rectangle()
                        .fill(signal.color(theme))
                        .frame(width: 6, height: 6)
                        .padding(.top, 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(signal.title)
                            .font(.system(size: 8.5, weight: .bold,
                                          design: .monospaced))
                            .foregroundColor(theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.74)
                        Text(signal.detail)
                            .font(.system(size: 7.7, weight: .medium,
                                          design: .monospaced))
                            .foregroundColor(theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, index == 0 ? 10 : 9)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: 48)
        .background(theme.well)
        .overlay(ArcadeRule(theme: theme), alignment: .top)
        .overlay(ArcadeRule(theme: theme), alignment: .bottom)
    }

    private var signalDeck: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArcadeLabel(title: L("LIVE SIGNALS", "实时信号"),
                        aside: L("STATE", "状态"), theme: theme)
            VStack(spacing: 0) {
                ForEach(Array(signals.prefix(3).enumerated()), id: \.element.id) { index, signal in
                    HStack(alignment: .top, spacing: 7) {
                        Rectangle()
                            .fill(signal.color(theme))
                            .frame(width: 6, height: 6)
                            .padding(.top, 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(signal.title)
                                .font(.system(size: ArcadeStyle.label, weight: .bold,
                                              design: .monospaced))
                                .foregroundColor(theme.ink)
                                .lineLimit(1)
                            Text(signal.detail)
                                .font(.system(size: ArcadeStyle.micro, weight: .medium))
                                .foregroundColor(theme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 7)
                    if index < min(2, signals.count - 1) {
                        ArcadeRule(theme: theme)
                    }
                }
            }
        }
    }

    private var signals: [ArcadeSignal] {
        var rows: [ArcadeSignal] = []
        var lowProviders = Set<String>()
        if !data.gatewayAvailable {
            rows.append(ArcadeSignal(
                id: "gateway",
                severity: .critical,
                title: "MAGPIE OFFLINE",
                detail: data.gatewayNote ?? L("No gateway response", "网关无响应")
            ))
        }
        for provider in data.providers {
            if provider.availability == .unavailable {
                rows.append(ArcadeSignal(
                    id: "\(provider.id)-off",
                    severity: .critical,
                    title: "\(provider.arcadeShortName) / OFFLINE",
                    detail: provider.note ?? L("No current reading", "当前读数缺失")
                ))
            } else if provider.availability == .stale {
                rows.append(ArcadeSignal(
                    id: "\(provider.id)-stale",
                    severity: .warning,
                    title: "\(provider.arcadeShortName) / CACHED",
                    detail: provider.note ?? L("Showing last good reading", "显示最后有效读数")
                ))
            }
            for quota in provider.quotas {
                if let remaining = quota.remainingPercent, remaining <= 20 {
                    lowProviders.insert(provider.id)
                    rows.append(ArcadeSignal(
                        id: "\(provider.id)-\(quota.label)-low",
                        severity: remaining <= 5 ? .critical : .warning,
                        title: "\(provider.arcadeShortName) / \(quota.label.uppercased()) \(remaining)%",
                        detail: DashboardFormat.countdown(quota.resetAt)
                    ))
                }
            }
        }
        if let nearest = neatestReset,
           !lowProviders.contains(nearest.provider.id) {
            rows.append(ArcadeSignal(
                id: "reset-\(nearest.provider.id)",
                severity: .notice,
                title: "\(nearest.provider.arcadeShortName) / RESET",
                detail: DashboardFormat.countdown(nearest.quota.resetAt)
            ))
        }
        if rows.isEmpty {
            rows.append(ArcadeSignal(
                id: "clear",
                severity: .calm,
                title: L("ALL SYSTEMS NORMAL", "全部额度正常"),
                detail: L("No stale source or low quota window", "没有旧数据或低额度窗口")
            ))
        }
        let priority: (ArcadeSeverity) -> Int = {
            switch $0 {
            case .critical: return 0
            case .warning: return 1
            case .notice: return 2
            case .calm: return 3
            }
        }
        return rows.sorted { priority($0.severity) < priority($1.severity) }
    }

    private var neatestReset: (provider: DashboardProvider, quota: DashboardQuota)? {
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

    private var pace: (ratio: Double?, label: String, color: Color) {
        let values = Array(data.recentTokens.suffix(7))
        guard let today = values.last else {
            return (nil, L("NO BASE", "无基线"), theme.muted)
        }
        let previous = values.dropLast()
        guard previous.count >= 3 else {
            return (nil, L("BUILDING", "积累中"), theme.muted)
        }
        let average = Double(previous.reduce(0, +)) / Double(previous.count)
        guard average > 0 else { return (nil, L("NO BASE", "无基线"), theme.muted) }
        let ratio = Double(today) / average
        if ratio > 1.25 { return (ratio, L("SURGE", "激增"), theme.hot) }
        if ratio >= 0.9 { return (ratio, L("NORMAL", "正常"), theme.warning) }
        return (ratio, L("CALM", "平稳"), theme.good)
    }

    private var quickActions: some View {
        HStack(spacing: 1) {
            ArcadeAction(symbol: syncing ? "arrow.triangle.2.circlepath" : "arrow.clockwise",
                         title: syncing ? L("SYNC", "同步") : L("REFRESH", "刷新"),
                         theme: theme) {
                withAnimation(.easeOut(duration: 0.16)) { syncing = true }
                model.onRefresh()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    withAnimation(.easeOut(duration: 0.16)) { syncing = false }
                }
            }
            ArcadeAction(symbol: "externaldrive.connected.to.line.below",
                         title: "MAGPIE", theme: theme) {
                model.onOpenMagpie()
            }
            if let provider = selectedProvider {
                ArcadeAction(symbol: "scope", title: L("DETAIL", "详情"),
                             theme: theme) {
                    navigate(.provider(provider.id))
                }
            }
            ArcadeAction(symbol: "clock", title: L("HISTORY", "历史"),
                         theme: theme) {
                navigate(.history)
            }
            ArcadeAction(symbol: "slider.horizontal.3",
                         title: L("SETTINGS", "设置"), theme: theme) {
                navigate(.settings)
            }
            Spacer(minLength: 0)
            ArcadeAction(symbol: "square.and.arrow.up",
                         title: L("EXPORT", "导出"), theme: theme) {
                model.onExportReport()
            }
        }
        .overlay(ArcadeRule(theme: theme), alignment: .top)
        .overlay(ArcadeRule(theme: theme), alignment: .bottom)
    }

    private var footer: some View {
        HStack(spacing: 7) {
            Text(previewMaterial
                ? L("SYNTHETIC PREVIEW / NOT LIVE ACCOUNT DATA",
                    "模拟预览 / 非真实账户读数")
                : L("TRUE READINGS ONLY / STALE IS LABELLED",
                    "只显示真实读数 / 旧数据明确标注"))
                .lineLimit(1)
                .foregroundColor(previewMaterial ? theme.warning : theme.muted)
            Spacer(minLength: 4)
            Text(updatedStamp)
                .lineLimit(1)
        }
        .font(.system(size: ArcadeStyle.micro, weight: .medium,
                      design: .monospaced))
        .foregroundColor(theme.muted)
        .frame(height: 11)
    }

    private var updatedStamp: String {
        guard let at = data.updatedAt else { return L("NOT UPDATED", "尚未更新") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: at)
    }

    private func navigate(_ target: ArcadePage) {
        if reduceMotion {
            page = target
        } else {
            withAnimation(.easeOut(duration: 0.17)) { page = target }
        }
    }

    private func select(_ id: String) {
        if reduceMotion {
            selectedID = id
        } else {
            withAnimation(.easeOut(duration: 0.18)) { selectedID = id }
        }
    }

    private func setHistoryRange(_ value: Int) {
        if reduceMotion {
            historyRange = value
        } else {
            withAnimation(.easeOut(duration: 0.16)) { historyRange = value }
        }
    }

    @ViewBuilder
    private func providerDetail(_ id: String) -> some View {
        if let provider = data.providers.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: ArcadeStyle.gap) {
                HStack(spacing: 9) {
                    ArcadeProviderMark(provider: provider, model: model, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(provider.name)
                            .font(.system(size: 20, weight: .semibold,
                                          design: .monospaced))
                            .foregroundColor(theme.ink)
                        Text([provider.subtitle, provider.availability.title]
                                .joined(separator: " / "))
                            .font(.system(size: ArcadeStyle.micro, weight: .medium,
                                          design: .monospaced))
                            .foregroundColor(theme.muted)
                    }
                    Spacer()
                    ArcadeStatusMark(availability: provider.availability, theme: theme)
                }
                .padding(.top, 12)
                ArcadeRule(theme: theme)

                HStack(alignment: .lastTextBaseline, spacing: 9) {
                    if let quota = provider.leadingQuota,
                       let percent = quota.remainingPercent {
                        ArcadeDotMetric(
                            digits: "\(percent)",
                            unit: "%",
                            height: 58,
                            color: percent <= 20 ? theme.hot : theme.ink,
                            unitColor: percent <= 20 ? theme.hot : theme.muted
                        )
                    } else {
                        Text(provider.mainMetric)
                            .font(.system(size: 44, weight: .semibold,
                                          design: .monospaced))
                            .kerning(-1.2)
                            .foregroundColor(theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    Text(provider.mainMetricLabel)
                        .font(.system(size: ArcadeStyle.body, weight: .medium))
                        .foregroundColor(theme.muted)
                    Spacer()
                }

                if !provider.quotas.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(Array(provider.quotas.enumerated()), id: \.offset) { _, quota in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(quota.label.uppercased())
                                        .font(.system(size: ArcadeStyle.label,
                                                      weight: .bold, design: .monospaced))
                                        .foregroundColor(theme.ink)
                                    Spacer()
                                    Text(DashboardFormat.countdown(quota.resetAt))
                                        .font(.system(size: ArcadeStyle.micro,
                                                      weight: .medium, design: .monospaced))
                                        .foregroundColor(theme.muted)
                                    Text(quota.remainingPercent.map { "\($0)%" } ?? "—")
                                        .font(.system(size: 17, weight: .semibold,
                                                      design: .monospaced))
                                        .foregroundColor((quota.remainingPercent ?? 100) <= 20
                                            ? theme.hot : theme.ink)
                                        .frame(width: 48, alignment: .trailing)
                                }
                                ArcadeMeter(value: quota.remainingPercent,
                                            tint: (quota.remainingPercent ?? 100) <= 20
                                                ? theme.hot : theme.accent,
                                            theme: theme, segments: 26)
                            }
                        }
                    }
                }

                if !provider.models.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ArcadeLabel(title: L("MODEL CHANNELS", "模型通道"),
                                    aside: provider.usageLabel, theme: theme)
                        ForEach(provider.models.prefix(5), id: \.id) { row in
                            HStack {
                                Text(DashboardFormat.modelName(row.name))
                                    .font(.system(size: ArcadeStyle.body,
                                                  weight: .medium, design: .monospaced))
                                    .foregroundColor(theme.muted)
                                    .lineLimit(1)
                                Spacer()
                                Text(DashboardFormat.compactTokens(row.tokens))
                                    .font(.system(size: ArcadeStyle.body,
                                                  weight: .semibold, design: .monospaced))
                                    .foregroundColor(theme.ink)
                            }
                            .frame(height: 25)
                            ArcadeRule(theme: theme)
                        }
                    }
                }
                HStack(spacing: 12) {
                    tickerFact(L("TODAY", "今日"),
                               DashboardFormat.compactTokens(provider.todayTokens))
                    tickerFact(L("BALANCE", "余额"), provider.balanceText ?? "—")
                    tickerFact(L("UPDATED", "更新"),
                               DashboardFormat.age(data.updatedAt))
                }
                if let note = provider.note, !note.isEmpty {
                    Text(note)
                        .font(.system(size: ArcadeStyle.label, weight: .medium))
                        .foregroundColor(theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                quickActions
                footer
            }
        } else {
            Text(L("PROVIDER NO LONGER AVAILABLE", "供应商当前不可用"))
                .font(.system(size: ArcadeStyle.body, weight: .bold,
                              design: .monospaced))
                .foregroundColor(theme.muted)
                .padding(.vertical, 18)
        }
    }

    private var historyPage: some View {
        VStack(alignment: .leading, spacing: ArcadeStyle.gap) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("USAGE HISTORY", "用量历史"))
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .foregroundColor(theme.ink)
                Spacer()
                ArcadeRangePicker(selection: historyRange, theme: theme) {
                    setHistoryRange($0)
                }
            }
            .padding(.top, 11)
            ArcadeRule(theme: theme)
            ArcadeUsageTape(days: data.heatDays, range: historyRange, theme: theme)
                .frame(height: 160)
            let days = DashboardHistoryWindow.visible(data.heatDays, range: historyRange)
            HStack(spacing: 14) {
                tickerFact(L("PEAK DAY", "峰值日"),
                           DashboardHistoryWindow.peakText(days))
                tickerFact(L("ACTIVE DAYS", "活跃天数"),
                           "\(DashboardHistoryWindow.activeDays(days))")
                tickerFact(L("TODAY", "今日"),
                           DashboardFormat.compactTokens(data.todayTokens))
            }
            signalDeck
            quickActions
            footer
        }
    }

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: ArcadeStyle.gap) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("DISPLAY BAYS", "显示控制台"))
                        .font(.system(size: 20, weight: .semibold,
                                      design: .monospaced))
                        .foregroundColor(theme.ink)
                    Text(L("Menu Bar, panel and Touch Bar keep independent providers and order.",
                           "菜单栏、面板与 Touch Bar 各自保存供应商和顺序。"))
                        .font(.system(size: ArcadeStyle.micro, weight: .medium))
                        .foregroundColor(theme.muted)
                }
                Spacer()
            }
            .padding(.top, 11)
            ArcadeRule(theme: theme)
            DisplayConfigCard(
                model: model,
                skin: PanelSkin(dark: theme.dark, selectionInk: theme.accent),
                availableWidth: width - ArcadeStyle.outerPad * 2
            )
            quickActions
            footer
        }
    }
}

private enum ArcadeSeverity {
    case calm
    case notice
    case warning
    case critical

    func color(_ theme: ArcadeTheme) -> Color {
        switch self {
        case .calm: return theme.good
        case .notice: return theme.accent
        case .warning: return theme.warning
        case .critical: return theme.hot
        }
    }
}

private struct ArcadeSignal: Identifiable {
    let id: String
    let severity: ArcadeSeverity
    let title: String
    let detail: String

    func color(_ theme: ArcadeTheme) -> Color { severity.color(theme) }
}

private struct ArcadeLogoMark: View {
    let theme: ArcadeTheme

    var body: some View {
        HStack(spacing: 2) {
            Rectangle()
                .fill(theme.ink)
                .frame(width: 4, height: 12)
            VStack(spacing: 2) {
                Rectangle()
                    .fill(theme.accent)
                    .frame(width: 7, height: 5)
                Rectangle()
                    .fill(theme.ink)
                    .frame(width: 7, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Sparse grid paper behind the opaque panel. This is a Shape rather than
/// Canvas so the experiment keeps the app's macOS 11 deployment target.
private struct ArcadePanelTexture: View {
    let dark: Bool

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let stride: CGFloat = 22
                var x: CGFloat = stride
                while x < proxy.size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: proxy.size.height))
                    x += stride
                }
                var y: CGFloat = stride
                while y < proxy.size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                    y += stride
                }
            }
            .stroke(
                dark ? Color.white.opacity(0.025) : Color.black.opacity(0.028),
                lineWidth: 0.5
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
