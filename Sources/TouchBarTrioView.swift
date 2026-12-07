import AppKit

enum TouchBarTrioStyle: String, CaseIterable {
    /// Compact editorial hero metric installed in production.
    case focusComplication
    /// Two equal metric rows with no decorative container.
    case metricStack
    /// One primary metric with a quieter supporting row.
    case focus
    /// Two values side by side on one baseline, with a compact provider caption.
    case splitRule
    /// Equal-weight 5H/7D rows for comparing both quota windows at a glance.
    case dualWindows
    /// Equal-weight 5H/7D columns with reset times underneath.
    case dualColumns
    /// Keep 7D as the hero and promote 5H to a clear secondary metric.
    case focusSidecar
    /// Preserve the focus composition and give 5H a full-width progress rail.
    case focusRail
    /// Promote the more constrained quota window to the hero position.
    case smartFocus
    /// Two inset metrics with no provider caption and reset times underneath.
    case twinInset
    /// Symmetric 5H and 7D around the provider mark.
    case centerpiece
    /// Twin Inset that expands one provider into a touch-focused detail lane.
    case touchLens
    /// Nothing-style dot-matrix digits with a dotted progress rail; same Touch Lens
    /// tap-to-pin interaction, dot matrix owns the primary metric.
    case dotMatrix

    var title: String {
        switch self {
        case .focusComplication: return "Focus Complication"
        case .metricStack: return "Metric Stack"
        case .focus: return "Focus"
        case .splitRule: return "Split Rule"
        case .dualWindows: return "Dual Windows"
        case .dualColumns: return "Dual Columns"
        case .focusSidecar: return "Focus Sidecar"
        case .focusRail: return "Focus Rail"
        case .smartFocus: return "Smart Focus"
        case .twinInset: return "Twin Inset"
        case .centerpiece: return "Centerpiece"
        case .touchLens: return "Touch Lens"
        case .dotMatrix: return "Dot Matrix"
        }
    }

    /// 与 Touch Lens 共用的交互语义（专注/钉住/再点收起）；点阵只是另一种画法。
    var usesLensInteraction: Bool { self == .touchLens || self == .dotMatrix }
}

struct TouchBarTrioProviderData {
    var fiveHour: Double?
    var week: Double?
    var fiveHourReset: Date?
    var weekReset: Date?
    var tokenPlan: Double?
    /// 余额类供应商的主指标是货币文本，不能换算成百分比。
    var planDisplay: String?
    var todayTokens: Int64?
    var stale = false
    var unavailable = false
    var attention = false
}

/// Codex 栏位的读数：视图层不认 QuotaService（它住在 main.swift 里），
/// 面板预览、Touch Bar 与测试夹具共用这一份装配结果，口径不会漂移。
struct CodexLaneData: Equatable {
    var fiveHour: Double?
    var week: Double?
    var fiveHourReset: Date?
    var weekReset: Date?
    var stale = false
    var unavailable = false
    var attention = false
}

/// Shipping three-provider Touch Bar surface.
///
/// A single fixed-width item avoids the 8pt spacing macOS inserts between adjacent
/// Touch Bar items. The container itself is not clickable; each provider is a separate
/// 114pt child with its own hit area and accessibility button semantics.
final class TouchBarTrioView: NSView {
    // The design study used 685pt without the close box. A live system-modal bar
    // reserves that box before the custom item; 600pt preserves the composition
    // with enough safety margin that Magpie's full percentage stays visible.
    static let viewWidth: CGFloat = 600
    static let viewHeight: CGFloat = 30

    let codexCell: TouchBarProviderCell
    let kimiCell: TouchBarProviderCell
    let magpieCell: TouchBarProviderCell

    var style: TouchBarTrioStyle {
        didSet {
            for cell in cells {
                cell.style = style
            }
        }
    }

    /// Nil keeps the three equal lanes. A quick tap pins one provider so the
    /// expanded state remains after its desktop action launches; a press-and-hold
    /// is still available as a temporary preview.
    private(set) var focusedProvider: TouchBarProviderKind? {
        didSet { needsLayout = true }
    }
    private(set) var pinnedProvider: TouchBarProviderKind?

    var onCodexTap: (() -> Void)? {
        get { codexCell.onTap }
        set { codexCell.onTap = newValue }
    }
    var onKimiTap: (() -> Void)? {
        get { kimiCell.onTap }
        set { kimiCell.onTap = newValue }
    }
    var onMagpieTap: (() -> Void)? {
        get { magpieCell.onTap }
        set { magpieCell.onTap = newValue }
    }

    private var cells: [TouchBarProviderCell] {
        [codexCell, kimiCell, magpieCell]
    }

    init(style: TouchBarTrioStyle = .dotMatrix) {
        self.style = style
        self.codexCell = TouchBarProviderCell(provider: .codex, style: style)
        self.kimiCell = TouchBarProviderCell(provider: .kimi, style: style)
        self.magpieCell = TouchBarProviderCell(provider: .magpie, style: style)
        super.init(frame: NSRect(x: 0, y: 0, width: Self.viewWidth, height: Self.viewHeight))
        setAccessibilityElement(false)
        for cell in cells {
            let provider = cell.provider
            // White space is the divider. Full-height rules turned the compact strip
            // into three cramped table columns.
            cell.showsLeadingDivider = false
            cell.onFocusChange = { [weak self] focused in
                guard let self, self.style.usesLensInteraction else { return }
                self.setFocusedProvider(focused ? provider : self.pinnedProvider, animated: true)
            }
            cell.onPersistentTap = { [weak self] in
                guard let self, self.style.usesLensInteraction else { return false }
                return self.togglePinnedProvider(provider, animated: true)
            }
            addSubview(cell)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var intrinsicContentSize: NSSize {
        NSSize(width: Self.viewWidth, height: Self.viewHeight)
    }

    override func layout() {
        super.layout()
        let width = bounds.width > 0 ? bounds.width : Self.viewWidth
        let height = bounds.height > 0 ? bounds.height : Self.viewHeight
        let focused = focusedProvider
        let frames = targetFrames(focused: focused, width: width, height: height)
        for (cell, frame) in zip(cells, frames) {
            cell.frame = frame
            cell.isFocused = cell.provider == focused
        }
    }

    /// Expands one provider while keeping all three visible. The animation changes
    /// only cell frames; immediately afterward each cell redraws itself at the
    /// correct density, so values never cross-fade into an unreadable midpoint.
    func setFocusedProvider(_ provider: TouchBarProviderKind?, animated: Bool) {
        guard focusedProvider != provider else { return }
        focusedProvider = provider
        for cell in cells {
            cell.isFocused = cell.provider == provider
        }

        guard animated else {
            needsLayout = true
            return
        }

        needsLayout = false
        let width = bounds.width > 0 ? bounds.width : Self.viewWidth
        let height = bounds.height > 0 ? bounds.height : Self.viewHeight
        let frames = targetFrames(focused: provider, width: width, height: height)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for (cell, frame) in zip(cells, frames) {
                cell.animator().frame = frame
                cell.needsDisplay = true
            }
        }
    }

    /// A normal touch tap commits the expanded lane. The provider action runs in
    /// the same tap, so Codex can open its desktop app while Touch Lens remains in
    /// the focused state instead of snapping back on finger-up.
    func setPinnedProvider(_ provider: TouchBarProviderKind?, animated: Bool) {
        pinnedProvider = provider
        setFocusedProvider(provider, animated: animated)
    }

    /// A tap on a different provider switches and launches that provider's action.
    /// A tap on the provider that is already pinned is the exit gesture: it collapses
    /// back to equal lanes and consumes the action so the desktop app is not reopened.
    @discardableResult
    func togglePinnedProvider(_ provider: TouchBarProviderKind, animated: Bool) -> Bool {
        if pinnedProvider == provider {
            setPinnedProvider(nil, animated: animated)
            return true
        }
        setPinnedProvider(provider, animated: animated)
        return false
    }

    private func targetFrames(focused: TouchBarProviderKind?, width: CGFloat,
                              height: CGFloat) -> [NSRect] {
        guard let focused,
              let focusedIndex = cells.firstIndex(where: { $0.provider == focused })
        else {
            let cellWidth = width / 3
            return cells.indices.map {
                NSRect(x: CGFloat($0) * cellWidth, y: 0, width: cellWidth, height: height)
            }
        }

        let regularWidth = width / CGFloat(cells.count)
        let maximumFocusWidth = width - TouchBarStripView.minLaneWidth * CGFloat(cells.count - 1)
        let focusWidth = min(300, max(regularWidth, maximumFocusWidth))
        let compactWidth = (width - focusWidth) / CGFloat(cells.count - 1)
        var frames: [NSRect] = []
        var x: CGFloat = 0
        for index in cells.indices {
            let cellWidth = index == focusedIndex ? focusWidth : compactWidth
            frames.append(NSRect(x: x, y: 0, width: cellWidth, height: height))
            x += cellWidth
        }
        return frames
    }

    func updateCodex(_ lane: CodexLaneData?) {
        codexCell.data = TouchBarTrioProviderData(
            fiveHour: lane?.fiveHour,
            week: lane?.week,
            fiveHourReset: lane?.fiveHourReset,
            weekReset: lane?.weekReset,
            stale: lane?.stale == true,
            unavailable: lane == nil || lane?.unavailable == true,
            attention: lane?.attention == true
        )
    }

    func updateKimi(_ quota: MagpieQuota?, stale: Bool = false) {
        kimiCell.data = TouchBarTrioProviderData(
            fiveHour: Self.percent("5 hours", from: quota),
            week: Self.percent("7 days", from: quota),
            fiveHourReset: quota?.window(named: "5 hours")?.resetsAt,
            weekReset: quota?.window(named: "7 days")?.resetsAt,
            stale: quota != nil && (stale || quota?.error != nil),
            unavailable: !(quota?.hasQuotaWindows ?? false)
        )
    }

    func updateMagpie(_ data: MagpieLiveTouchBarView.Data) {
        magpieCell.data = TouchBarTrioProviderData(
            tokenPlan: data.remainingPercent,
            todayTokens: data.todayTokens,
            stale: data.stale,
            unavailable: data.remainingPercent == nil && data.todayTokens == nil
        )
    }

    func cell(at point: NSPoint) -> TouchBarProviderCell? {
        cells.first { $0.frame.contains(point) }
    }

    @discardableResult
    func refreshCountdowns() -> Int {
        for cell in cells {
            cell.needsDisplay = true
        }
        return cells.count
    }

    /// 窗口剩余百分比：只认上游真实 remaining，不做 100-used 猜测。
    /// Magpie 在短暂失败时会同时保留上次有效窗口和 error；窗口仍可展示，
    /// 由调用方把它标成 stale，不能因此把已经拿到的数字丢掉。
    /// TouchBarStripView 复用同一个函数，保证两处口径永远一致。
    static func percent(_ windowName: String, from quota: MagpieQuota?) -> Double? {
        guard let quota, quota.hasQuotaWindows,
              let window = quota.window(named: windowName),
              let remaining = window.remaining,
              remaining.isFinite else { return nil }
        return min(100, max(0, remaining))
    }

    static func resetDate(_ timestamp: Double?) -> Date? {
        guard let timestamp, timestamp.isFinite else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }
}

enum TouchBarProviderKind {
    case codex
    case kimi
    case magpie
    case qwen
    case qianfan
    case deepseek

    /// 配置层与面板共用的稳定 id。
    var configID: String {
        switch self {
        case .codex: return "codex"
        case .kimi: return "kimi"
        case .magpie: return "magpie"
        case .qwen: return "qwen"
        case .qianfan: return "qianfan"
        case .deepseek: return "deepseek"
        }
    }

    var title: String {
        switch self {
        case .codex: return "Codex"
        case .kimi: return "Kimi Code"
        case .magpie: return "Magpie"
        case .qwen: return "Qwen Token Plan"
        case .qianfan: return "QianFan Token Plan"
        case .deepseek: return "DeepSeek"
        }
    }

    var fileName: String {
        switch self {
        case .codex: return "codex-logo"
        case .kimi: return "kimi-logo-mark"
        case .magpie: return "magpie-logo"
        case .qwen: return "qwen-logo"
        case .qianfan: return "qianfan-logo"
        case .deepseek: return "deepseek-logo"
        }
    }

    /// 套餐/余额类供应商画单窗口 + 今日 token；订阅类画 5H/7D 两列。
    /// cell 的 dataShape 与此共用同一份分类，菜单栏文字也靠它选写法。
    var isPlanShape: Bool {
        switch self {
        case .codex, .kimi: return false
        case .magpie, .qwen, .qianfan, .deepseek: return true
        }
    }

    var availableMetrics: [ProviderMetric] {
        switch self {
        case .codex: return [.windowRemaining, .resetCountdown]
        case .kimi: return [.windowRemaining, .todayTokens, .resetCountdown]
        case .magpie: return [.todayTokens]
        case .qwen, .qianfan: return [.windowRemaining, .todayTokens]
        case .deepseek: return [.balance, .todayTokens]
        }
    }
}

/// 一个栏位的数据形态。不能把套餐、全局用量和货币余额都塞进同一个
/// “单窗口 + 今日 token”模板里，否则切换供应商时只是在换字，信息层级不变。
enum TouchBarDataShape {
    case windows
    case tokenPlan
    case aggregate
    case balance
}

struct TouchBarMetricLine {
    let labelWidth: CGFloat
    let valueStart: CGFloat
    let valueWidth: CGFloat
    let valueSize: CGFloat
    let valueScale: CGFloat
    let textWidth: CGFloat

    init(label: String, value: String, x: CGFloat, right: CGFloat,
         labelSize: CGFloat, valueSize preferredSize: CGFloat, minimumOffset: CGFloat) {
        let labelFont = NSFont.monospacedDigitSystemFont(ofSize: labelSize, weight: .semibold)
        labelWidth = ceil((label as NSString).size(withAttributes: [.font: labelFont]).width)
        valueStart = x + max(minimumOffset, labelWidth + 5)
        valueWidth = max(0, right - valueStart)
        let valueFont = NSFont.monospacedDigitSystemFont(ofSize: preferredSize, weight: .semibold)
        let naturalWidth = ceil((value as NSString).size(withAttributes: [.font: valueFont]).width)
        valueSize = naturalWidth <= valueWidth ? preferredSize
            : max(8, floor(preferredSize * valueWidth / max(naturalWidth, 1) * 2) / 2)
        let fittedFont = NSFont.monospacedDigitSystemFont(ofSize: valueSize, weight: .semibold)
        let fittedWidth = ceil((value as NSString).size(withAttributes: [.font: fittedFont]).width)
        valueScale = min(1, valueWidth / max(fittedWidth, 1))
        textWidth = fittedWidth * valueScale
    }
}

final class TouchBarProviderCell: NSView, NSGestureRecognizerDelegate {
    let provider: TouchBarProviderKind
    var style: TouchBarTrioStyle {
        didSet { needsDisplay = true }
    }
    var isFocused = false {
        didSet {
            guard oldValue != isFocused else { return }
            needsDisplay = true
        }
    }
    var showsLeadingDivider = false {
        didSet { needsDisplay = true }
    }
    var data = TouchBarTrioProviderData() {
        didSet {
            let oldValue = Self.primaryValue(provider: provider, data: oldValue)
            let newValue = Self.primaryValue(provider: provider, data: data)
            if let oldValue, let newValue, abs(oldValue - newValue) > 0.0001 {
                beginHeroTransition()
            }
            updateAccessibilityDescription()
            needsDisplay = true
        }
    }
    var visibleMetrics: Set<ProviderMetric> {
        didSet {
            updateAccessibilityDescription()
            needsDisplay = true
        }
    }
    var showsWindowRemaining: Bool {
        visibleMetrics.contains(.windowRemaining) ||
            (provider == .deepseek && visibleMetrics.contains(.balance))
    }
    var showsTodayTokens: Bool { visibleMetrics.contains(.todayTokens) }
    var showsResetCountdown: Bool { visibleMetrics.contains(.resetCountdown) }
    /// 主题的标准版式只在指标完整时使用；用户自定义后走紧凑的通用布局，
    /// 绝不因为主题不支持就显示已关闭的指标。
    var usesCustomMetricLayout: Bool {
        provider == .magpie || visibleMetrics != Set(provider.availableMetrics)
    }
    var onTap: (() -> Void)?
    var onFocusChange: ((Bool) -> Void)?
    /// Returns true when the tap was a collapse gesture and must not also launch the
    /// provider's desktop action.
    var onPersistentTap: (() -> Bool)?

    /// 数据形态决定绘制语法，而不是只根据“是不是套餐”分两种模板。
    var dataShape: TouchBarDataShape {
        switch provider {
        case .codex, .kimi: return .windows
        case .qwen, .qianfan: return .tokenPlan
        case .magpie: return .aggregate
        case .deepseek: return .balance
        }
    }

    /// 主指标标签：套餐类供应商各自的窗口名，避免所有栏位都写死 "TP"。
    var primaryLabel: String {
        switch provider {
        case .qianfan: return "月套餐"
        case .deepseek: return "余额"
        default: return "TP"
        }
    }

    /// 主指标数值：套餐剩余百分比或余额百分比。
    var planValue: Double? { data.tokenPlan }

    /// 主指标显示文本：余额直接给货币串，套餐给百分比。
    var planDisplayValue: String { data.planDisplay ?? percentValue(planValue) }

    /// 主指标颜色：余额没有阈值语义，用中性白；套餐走剩余度阈值色。
    var planDisplayColor: NSColor {
        if data.planDisplay != nil {
            return data.stale ? white.withAlphaComponent(0.62) : white
        }
        return displayColor(planValue)
    }

    private let logo: NSImage?
    private let white = NSColor(calibratedWhite: 0.96, alpha: 1)
    private let secondary = NSColor(calibratedWhite: 0.70, alpha: 1)
    private let tertiary = NSColor(calibratedWhite: 0.57, alpha: 1)
    private let hairline = NSColor.white.withAlphaComponent(0.14)
    private let warning = NSColor.systemYellow
    private let danger = NSColor.systemRed
    private var heroTransitionStartedAt: TimeInterval?
    private var heroTransitionTimer: Timer?
    private var tapFeedbackStartedAt: TimeInterval?
    private var tapFeedbackTimer: Timer?
    private var suppressNextClick = false

    init(provider: TouchBarProviderKind, style: TouchBarTrioStyle) {
        self.provider = provider
        self.style = style
        self.visibleMetrics = Set(provider.availableMetrics)
        let bundlePath = Bundle.main.path(forResource: provider.fileName, ofType: "png")
        let resourceRoot = ProcessInfo.processInfo.environment["QS_RESOURCE_DIR"]
        let overridePath = resourceRoot.map { ($0 as NSString).appendingPathComponent(provider.fileName + ".png") }
        self.logo = (bundlePath ?? overridePath).flatMap { NSImage(contentsOfFile: $0) }
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(provider.title)
        setAccessibilityHelp(accessibilityActionDescription)
        updateAccessibilityDescription()
        let click = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        click.allowedTouchTypes = [.direct]
        click.delegate = self
        addGestureRecognizer(click)

        let press = NSPressGestureRecognizer(target: self, action: #selector(pressed(_:)))
        press.minimumPressDuration = 0.18
        press.allowableMovement = 8
        press.allowedTouchTypes = [.direct]
        press.delegate = self
        addGestureRecognizer(press)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        heroTransitionTimer?.invalidate()
        tapFeedbackTimer?.invalidate()
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let accent = providerAccent
        let feedbackAge = tapFeedbackStartedAt.map { ProcessInfo.processInfo.systemUptime - $0 }
        let flashing = feedbackAge.map { $0 >= 0 && $0 < 0.22 } ?? false
        if style == .dotMatrix && (isFocused || flashing) {
            accent.withAlphaComponent(flashing ? 0.14 : 0.08).setFill()
            NSRect(x: 1, y: 1, width: bounds.width - 2, height: bounds.height - 2).fill()
            drawPixelFocusBrackets(accent: accent.withAlphaComponent(flashing ? 1.0 : 0.88))
        } else {
            if flashing {
                accent.withAlphaComponent(0.13).setFill()
                NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5),
                             xRadius: 4, yRadius: 4).fill()
            }
            if isFocused || flashing {
                accent.withAlphaComponent(isFocused ? 0.88 : 1).setFill()
                let railWidth = min(bounds.width - 12, isFocused ? 54 : 34)
                NSBezierPath(roundedRect: NSRect(x: max(6, (bounds.width - railWidth) / 2),
                                                 y: bounds.height - 1.4,
                                                 width: railWidth, height: 1.4),
                             xRadius: 0.7, yRadius: 0.7).fill()
            }
        }

        if showsLeadingDivider {
            if style == .dotMatrix {
                white.withAlphaComponent(0.24).setFill()
                for tick in 0..<6 {
                    NSRect(x: 0.5, y: 3.5 + CGFloat(tick) * 4.2, width: 1.0, height: 2.0).fill()
                }
            } else {
                hairline.setFill()
                NSRect(x: 0, y: 3, width: 0.7, height: 24).fill()
            }
        }

        let inset: CGFloat = style == .dotMatrix ? (bounds.width < 165 ? 4 : 8)
            : (style == .focusComplication || style == .dualWindows
                || style == .dualColumns ? 8
                : (style == .metricStack ? 7 : 4))
        let iconRect = logoRect(for: provider, x: inset)
        if style != .focusComplication, style != .dualWindows, style != .dualColumns,
           style != .focusSidecar, style != .focusRail,
           style != .smartFocus, style != .twinInset, style != .centerpiece,
           style != .touchLens, style != .dotMatrix,
           provider == .kimi {
            // Kimi's official mark is a dark circular bitmap. A faint neutral optical
            // backplate keeps its apparent size aligned with the square Codex/Magpie marks.
            NSColor.white.withAlphaComponent(0.065).setFill()
            NSBezierPath(ovalIn: NSRect(x: inset - 0.5, y: 0.5, width: 29, height: 29)).fill()
            NSColor.white.withAlphaComponent(0.06).setStroke()
            let outline = NSBezierPath(ovalIn: NSRect(x: inset - 0.5, y: 0.5, width: 29, height: 29))
            outline.lineWidth = 0.7
            outline.stroke()
        }

        logo?.draw(
            in: iconRect,
            from: .zero,
            operation: .sourceOver,
            fraction: style == .focusComplication
                ? 1
                : (data.stale ? 0.62 : (data.unavailable ? 0.42 : 1)),
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high]
        )

        switch style {
        case .focusComplication:
            drawFocusComplication(contentX: 34)
        case .metricStack:
            drawMetricStack(contentX: iconRect.maxX + 6)
        case .focus:
            drawFocus(contentX: iconRect.maxX + 8)
        case .splitRule:
            drawSplitRule(contentX: iconRect.maxX + 8)
        case .dualWindows:
            drawDualWindows(contentX: 34)
        case .dualColumns:
            drawDualColumns(contentX: 34)
        case .focusSidecar:
            drawFocusSidecar(contentX: 34)
        case .focusRail:
            drawFocusRail(contentX: 34)
        case .smartFocus:
            drawSmartFocus(contentX: 34)
        case .twinInset:
            drawTwinInset(contentX: 34)
        case .centerpiece:
            drawCenterpiece()
        case .touchLens:
            drawTouchLens(contentX: 34)
        case .dotMatrix:
            // Dot Matrix 保留统一视觉语言，但每家供应商按自己的计费模型换
            // 信息结构：订阅窗口、套餐、全局用量、货币余额不是同一个模板。
            let compact = bounds.width < 165
            drawPixelAccentSpine(x: iconRect.maxX + (compact ? 3.5 : 4.5), compact: compact)
            drawSemanticDotMatrix(contentX: iconRect.maxX + (compact ? 7 : 10))
        }

        if data.attention {
            danger.setFill()
            NSRect(x: 1.2, y: 4, width: 2, height: 22).fill()
        }
    }

    private func drawConfiguredMetrics(contentX: CGFloat) {
        let right = bounds.width - 8
        text(providerCaption, x: contentX, y: 2.0, size: 7.4, weight: .semibold,
             color: statusColorForCaption)
        let topY: CGFloat = 10.5
        let bottomY: CGFloat = 22.0
        if dataShape == .windows {
            if showsWindowRemaining {
                let values = "5H \(percentValue(data.fiveHour))   7D \(percentValue(data.week))"
                text(values, x: contentX, y: topY, size: 11.0, weight: .semibold,
                     color: displayColor(data.fiveHour))
                if showsTodayTokens {
                    rightText(tokenValue(data.todayTokens), right: right, y: topY,
                              size: 9.5, weight: .medium, color: secondary)
                }
                if showsResetCountdown {
                    let five = Self.compactResetText(data.fiveHourReset).0
                    let week = Self.compactResetText(data.weekReset).0
                    text("5H \(five)   7D \(week)", x: contentX, y: bottomY,
                         size: 7.4, weight: .medium, color: secondary)
                }
            } else if showsResetCountdown {
                rightText("5H " + Self.compactResetText(data.fiveHourReset).0,
                          right: right, y: topY - 1.0, size: 9.0, weight: .medium, color: secondary)
                rightText("7D " + Self.compactResetText(data.weekReset).0,
                          right: right, y: bottomY - 1.0, size: 9.0, weight: .medium, color: secondary)
            } else if showsTodayTokens {
                text(L("Today", "今日"), x: contentX, y: topY,
                     size: 7.8, weight: .semibold, color: providerAccent)
                rightText(tokenValue(data.todayTokens), right: right, y: bottomY - 1.0,
                          size: 10.5, weight: .semibold, color: secondary)
            }
        } else {
            if showsWindowRemaining {
                text(primaryLabel, x: contentX, y: topY, size: 7.8, weight: .semibold, color: providerAccent)
                rightText(planDisplayValue, right: right, y: topY - 1.0,
                          size: 11.5, weight: .semibold, color: planDisplayColor)
            }
            if showsTodayTokens {
                text(L("Today", "今日"), x: contentX, y: showsWindowRemaining ? bottomY : topY,
                     size: 7.8, weight: .semibold, color: providerAccent)
                rightText(tokenValue(data.todayTokens), right: right,
                          y: (showsWindowRemaining ? bottomY : topY) - 1.0,
                          size: 11.0, weight: .semibold, color: secondary)
            } else if showsResetCountdown {
                rightText(Self.compactResetText(data.weekReset).0, right: right, y: bottomY,
                          size: 8.0, weight: .medium, color: secondary)
            }
        }
        drawStateBadge()
    }

    override func accessibilityPerformPress() -> Bool {
        guard onTap != nil || onPersistentTap != nil else { return false }
        performTap()
        return true
    }

    @objc private func tapped() {
        if suppressNextClick {
            suppressNextClick = false
            return
        }
        performTap()
    }

    private func performTap() {
        flashTapFeedback()
        let consumed = onPersistentTap?() ?? false
        if !consumed { onTap?() }
    }

    private func flashTapFeedback() {
        tapFeedbackTimer?.invalidate()
        tapFeedbackStartedAt = ProcessInfo.processInfo.systemUptime
        needsDisplay = true
        tapFeedbackTimer = Timer.scheduledTimer(withTimeInterval: 0.24, repeats: false) { [weak self] _ in
            self?.tapFeedbackStartedAt = nil
            self?.needsDisplay = true
        }
    }

    @objc private func pressed(_ recognizer: NSPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            suppressNextClick = true
            onFocusChange?(true)
        case .ended, .cancelled, .failed:
            onFocusChange?(false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { [weak self] in
                self?.suppressNextClick = false
            }
        default:
            break
        }
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: NSGestureRecognizer) -> Bool {
        true
    }

    private func drawMetricStack(contentX: CGFloat) {
        let right = bounds.width - 10
        switch provider {
        case .codex:
            metricRow("5h", value: percentValue(data.fiveHour),
                      x: contentX, right: right, y: 0.5,
                      valueColor: displayColor(data.fiveHour), reset: data.fiveHourReset,
                      showStatus: true)
            metricRow("7d", value: percentValue(data.week),
                      x: contentX, right: right, y: 15.5,
                      valueColor: displayColor(data.week), reset: data.weekReset)
        case .kimi:
            metricRow("5h", value: percentValue(data.fiveHour),
                      x: contentX, right: right, y: 0.5,
                      valueColor: displayColor(data.fiveHour), reset: data.fiveHourReset,
                      showStatus: true)
            metricRow("7d", value: percentValue(data.week),
                      x: contentX, right: right, y: 15.5,
                      valueColor: displayColor(data.week), reset: data.weekReset)
        case .magpie, .qwen, .qianfan, .deepseek:
            metricRow(primaryLabel, value: planDisplayValue,
                      x: contentX, right: right, y: 0.5,
                      valueColor: displayColor(data.tokenPlan), showStatus: true)
            metricRow("今日", value: tokenValue(data.todayTokens),
                      x: contentX, right: right, y: 15.5,
                      valueColor: data.stale ? white.withAlphaComponent(0.62) : white)
        }
    }

    private func drawFocusComplication(contentX: CGFloat) {
        let right = bounds.width - 9
        let accent: NSColor
        switch provider {
        case .codex:
            accent = NSColor(calibratedRed: 0.45, green: 0.68, blue: 1.0, alpha: 1)
        case .kimi:
            accent = NSColor(calibratedRed: 0.23, green: 0.78, blue: 0.96, alpha: 1)
        case .magpie, .qwen, .qianfan, .deepseek:
            accent = NSColor(calibratedRed: 0.68, green: 0.52, blue: 1.0, alpha: 1)
        }

        let label: String
        let value: String
        let valueColor: NSColor
        let reset: Date?
        let support: String
        let supportColor: NSColor
        let supportReset: Date?
        switch provider {
        case .codex:
            label = "7D"
            value = percentValue(data.week)
            valueColor = displayColor(data.week)
            reset = data.weekReset
            support = "5H " + percentValue(data.fiveHour)
            supportColor = data.stale
                ? secondary.withAlphaComponent(0.62)
                : secondary
            supportReset = data.fiveHourReset
        case .kimi:
            label = "7D"
            value = percentValue(data.week)
            valueColor = displayColor(data.week)
            reset = data.weekReset
            support = "5H " + percentValue(data.fiveHour)
            supportColor = data.stale
                ? secondary.withAlphaComponent(0.62)
                : secondary
            supportReset = data.fiveHourReset
        case .magpie, .qwen, .qianfan, .deepseek:
            label = primaryLabel
            value = planDisplayValue
            valueColor = displayColor(data.tokenPlan)
            reset = nil
            support = "今日 " + tokenValue(data.todayTokens)
            supportColor = data.stale
                ? white.withAlphaComponent(0.62)
                : white
            supportReset = nil
        }

        accent.withAlphaComponent(0.64).setFill()
        NSRect(x: 29, y: 5, width: 0.8, height: 20).fill()

        text(focusCaption, x: contentX, y: 0.3,
             size: 7.6, weight: .semibold, color: statusColorForCaption)

        if let reset {
            let countdown = Self.compactResetText(reset)
            text(countdown.0, x: contentX, y: 10.0,
                 size: 8.0, weight: .medium, color: countdown.1)
        }

        let heroFont = NSFont.monospacedDigitSystemFont(ofSize: 17.0, weight: .semibold)
        let heroWidth = (value as NSString).size(withAttributes: [.font: heroFont]).width
        text(label, x: right - heroWidth - 18, y: 9.3,
             size: 7.5, weight: .semibold, color: accent.withAlphaComponent(0.88))
        rightText(value, right: right, y: 3.0 - heroTransitionLift(),
                  size: 17.0, weight: .semibold, color: valueColor)

        text(support, x: contentX, y: 20.7,
             size: 8.3, weight: .medium, color: supportColor)
        if let supportReset {
            let countdown = Self.compactResetText(supportReset)
            rightText(countdown.0, right: right, y: 20.6,
                      size: 7.8, weight: .medium, color: countdown.1)
        }
    }

    private func drawFocus(contentX: CGFloat) {
        let right = bounds.width - 5
        switch provider {
        case .codex:
            focusRow("7d", value: percentValue(data.week),
                     x: contentX, right: right, y: 0,
                     valueColor: displayColor(data.week))
            text("5h " + percentValue(data.fiveHour),
                 x: contentX, y: 18, size: 10, weight: .medium,
                 color: data.stale ? secondary.withAlphaComponent(0.62) : secondary)
        case .kimi:
            focusRow("7d", value: percentValue(data.week),
                     x: contentX, right: right, y: 0,
                     valueColor: displayColor(data.week))
            text("5h " + percentValue(data.fiveHour),
                 x: contentX, y: 18, size: 10, weight: .medium,
                 color: data.stale ? secondary.withAlphaComponent(0.62) : secondary)
        case .magpie, .qwen, .qianfan, .deepseek:
            focusRow(primaryLabel, value: planDisplayValue,
                     x: contentX, right: right, y: 0,
                     valueColor: displayColor(data.tokenPlan))
            text("今日 " + tokenValue(data.todayTokens),
                 x: contentX, y: 18, size: 10, weight: .medium,
                 color: data.stale ? secondary.withAlphaComponent(0.62) : secondary)
        }
    }

    private func drawSplitRule(contentX: CGFloat) {
        text(splitRuleCaption, x: contentX, y: 0,
             size: 9.5, weight: .semibold, color: tertiary)
        let right = bounds.width - 6
        if let status = statusText {
            rightText(status.0, right: right, y: 0,
                      size: 9.2, weight: .medium, color: status.1)
        }

        let firstLabel: String
        let firstValue: String
        let firstColor: NSColor
        let secondLabel: String
        let secondValue: String
        let secondColor: NSColor
        switch provider {
        case .codex:
            firstLabel = "5h"
            firstValue = percentValue(data.fiveHour)
            firstColor = displayColor(data.fiveHour)
            secondLabel = "7d"
            secondValue = percentValue(data.week)
            secondColor = displayColor(data.week)
        case .kimi:
            firstLabel = "5h"
            firstValue = percentValue(data.fiveHour)
            firstColor = displayColor(data.fiveHour)
            secondLabel = "7d"
            secondValue = percentValue(data.week)
            secondColor = displayColor(data.week)
        case .magpie, .qwen, .qianfan, .deepseek:
            firstLabel = primaryLabel
            firstValue = planDisplayValue
            firstColor = displayColor(data.tokenPlan)
            secondLabel = "今日"
            secondValue = tokenValue(data.todayTokens)
            secondColor = data.stale ? white.withAlphaComponent(0.62) : white
        }

        let secondX = contentX + 92
        text(firstLabel, x: contentX, y: 15.2,
             size: 9.5, weight: .semibold, color: tertiary)
        text(firstValue, x: contentX + 22, y: 12.1,
             size: 13.5, weight: .bold, color: firstColor)
        text(secondLabel, x: secondX, y: 15.2,
             size: 9.5, weight: .semibold, color: tertiary)
        text(secondValue, x: secondX + 22, y: 12.1,
             size: 13.5, weight: .bold, color: secondColor)

        hairline.setFill()
        NSRect(x: contentX, y: 28, width: right - contentX, height: 0.7).fill()
    }

    private func drawDualWindows(contentX: CGFloat) {
        let right = bounds.width - 9
        let accent = providerAccent
        drawProviderAccent(accent)

        let topLabel: String
        let topValue: String
        let topColor: NSColor
        let topReset: Date?
        let bottomLabel: String
        let bottomValue: String
        let bottomColor: NSColor
        let bottomReset: Date?
        switch provider {
        case .codex, .kimi:
            topLabel = "5H"
            topValue = percentValue(data.fiveHour)
            topColor = displayColor(data.fiveHour)
            topReset = data.fiveHourReset
            bottomLabel = "7D"
            bottomValue = percentValue(data.week)
            bottomColor = displayColor(data.week)
            bottomReset = data.weekReset
        case .magpie, .qwen, .qianfan, .deepseek:
            topLabel = primaryLabel
            topValue = planDisplayValue
            topColor = displayColor(data.tokenPlan)
            topReset = nil
            bottomLabel = "今日"
            bottomValue = tokenValue(data.todayTokens)
            bottomColor = data.stale ? white.withAlphaComponent(0.62) : white
            bottomReset = nil
        }

        drawEqualWindowRow(label: topLabel, value: topValue, color: topColor,
                           reset: topReset, x: contentX, right: right, y: 0.9)
        drawEqualWindowRow(label: bottomLabel, value: bottomValue, color: bottomColor,
                           reset: bottomReset, x: contentX, right: right, y: 16.0)
        drawStateBadge()
    }

    private func drawDualColumns(contentX: CGFloat) {
        let right = bounds.width - 9
        let accent = providerAccent
        drawProviderAccent(accent)
        text(providerCaption, x: contentX, y: 0.5,
             size: 7.4, weight: .semibold, color: statusColorForCaption)

        let columnGap: CGFloat = 76
        let firstX = contentX
        let secondX = min(right - 70, contentX + columnGap)

        switch provider {
        case .codex, .kimi:
            drawEqualWindowColumn(label: "5H", value: percentValue(data.fiveHour),
                                  color: displayColor(data.fiveHour), reset: data.fiveHourReset,
                                  x: firstX, accent: accent)
            drawEqualWindowColumn(label: "7D", value: percentValue(data.week),
                                  color: displayColor(data.week), reset: data.weekReset,
                                  x: secondX, accent: accent)
        case .magpie, .qwen, .qianfan, .deepseek:
            drawEqualWindowColumn(label: primaryLabel, value: planDisplayValue,
                                  color: displayColor(data.tokenPlan), reset: nil,
                                  x: firstX, accent: accent)
            drawEqualWindowColumn(label: "今日", value: tokenValue(data.todayTokens),
                                  color: data.stale ? white.withAlphaComponent(0.62) : white,
                                  reset: nil, x: secondX, accent: accent)
        }
        drawStateBadge()
    }

    /// 7D remains the typographic headline, while 5H becomes a separate
    /// secondary metric with its own value and reset time instead of caption text.
    private func drawFocusSidecar(contentX: CGFloat) {
        let secondaryRight = bounds.width - 14
        let accent = providerAccent
        drawProviderAccent(accent)
        text(providerCaption, x: contentX, y: 0.3,
             size: 7.4, weight: .semibold, color: statusColorForCaption)

        let primaryLabel: String
        let primaryValue: String
        let primaryColor: NSColor
        let primaryReset: Date?
        let secondaryLabel: String
        let secondaryValue: String
        let secondaryColor: NSColor
        let secondaryReset: Date?
        switch provider {
        case .codex, .kimi:
            primaryLabel = "7D"
            primaryValue = percentValue(data.week)
            primaryColor = displayColor(data.week)
            primaryReset = data.weekReset
            secondaryLabel = "5H"
            secondaryValue = percentValue(data.fiveHour)
            secondaryColor = displayColor(data.fiveHour)
            secondaryReset = data.fiveHourReset
        case .magpie, .qwen, .qianfan, .deepseek:
            primaryLabel = self.primaryLabel
            primaryValue = planDisplayValue
            primaryColor = displayColor(data.tokenPlan)
            primaryReset = nil
            secondaryLabel = "今日"
            secondaryValue = tokenValue(data.todayTokens)
            secondaryColor = data.stale ? white.withAlphaComponent(0.62) : white
            secondaryReset = nil
        }

        text(primaryLabel, x: contentX, y: 9.0,
             size: 7.5, weight: .semibold, color: accent.withAlphaComponent(0.90))
        text(primaryValue, x: contentX + 20, y: 2.2 - heroTransitionLift(),
             size: 17.0, weight: .semibold, color: primaryColor)
        if let reset = primaryReset {
            let countdown = Self.compactResetText(reset)
            text(countdown.0, x: contentX, y: 21.0,
                 size: 7.5, weight: .medium, color: countdown.1)
        }

        text(secondaryLabel, x: secondaryRight - 18, y: 4.0,
             size: 7.8, weight: .semibold, color: accent.withAlphaComponent(0.94))
        rightText(secondaryValue, right: secondaryRight, y: 9.2,
                  size: 12.8, weight: .semibold, color: secondaryColor)
        if let reset = secondaryReset {
            let countdown = Self.compactResetText(reset)
            rightText(countdown.0, right: secondaryRight, y: 21.2,
                      size: 7.5, weight: .medium, color: countdown.1)
        }
        drawStateBadge()
    }

    /// The current Focus Complication hierarchy is retained. The secondary 5H
    /// row is promoted to a full-width rail with a dedicated value and progress.
    private func drawFocusRail(contentX: CGFloat) {
        let right = bounds.width - 9
        let accent = providerAccent
        drawProviderAccent(accent)
        text(providerCaption, x: contentX, y: 0.3,
             size: 7.4, weight: .semibold, color: statusColorForCaption)

        let primaryLabel: String
        let primaryValue: String
        let primaryColor: NSColor
        let primaryReset: Date?
        let secondaryLabel: String
        let secondaryValue: String
        let secondaryColor: NSColor
        let secondaryPercent: Double?
        let secondaryReset: Date?
        switch provider {
        case .codex, .kimi:
            primaryLabel = "7D"
            primaryValue = percentValue(data.week)
            primaryColor = displayColor(data.week)
            primaryReset = data.weekReset
            secondaryLabel = "5H"
            secondaryValue = percentValue(data.fiveHour)
            secondaryColor = displayColor(data.fiveHour)
            secondaryPercent = data.fiveHour
            secondaryReset = data.fiveHourReset
        case .magpie, .qwen, .qianfan, .deepseek:
            primaryLabel = self.primaryLabel
            primaryValue = planDisplayValue
            primaryColor = displayColor(data.tokenPlan)
            primaryReset = nil
            secondaryLabel = "今日"
            secondaryValue = tokenValue(data.todayTokens)
            secondaryColor = data.stale ? white.withAlphaComponent(0.62) : white
            secondaryPercent = nil
            secondaryReset = nil
        }

        if let reset = primaryReset {
            let countdown = Self.compactResetText(reset)
            text(countdown.0, x: contentX, y: 9.3,
                 size: 7.7, weight: .medium, color: countdown.1)
        }

        let heroFont = NSFont.monospacedDigitSystemFont(ofSize: 16.6, weight: .semibold)
        let heroWidth = (primaryValue as NSString).size(withAttributes: [.font: heroFont]).width
        text(primaryLabel, x: right - heroWidth - 17, y: 8.7,
             size: 7.4, weight: .semibold, color: accent.withAlphaComponent(0.90))
        rightText(primaryValue, right: right, y: 2.3 - heroTransitionLift(),
                  size: 16.6, weight: .semibold, color: primaryColor)

        text(secondaryLabel, x: contentX, y: 19.2,
             size: 7.4, weight: .semibold, color: accent.withAlphaComponent(0.92))
        text(secondaryValue, x: contentX + 19, y: 17.7,
             size: 9.7, weight: .semibold, color: secondaryColor)
        if let reset = secondaryReset {
            let countdown = Self.compactResetText(reset)
            rightText(countdown.0, right: right, y: 19.6,
                      size: 7.5, weight: .medium, color: countdown.1)
        }

        if let percent = secondaryPercent {
            let railY: CGFloat = 28.2
            let track = NSBezierPath()
            track.lineWidth = 1.0
            track.lineCapStyle = .round
            track.move(to: NSPoint(x: contentX, y: railY))
            track.line(to: NSPoint(x: right, y: railY))
            tertiary.withAlphaComponent(data.stale ? 0.10 : 0.16).setStroke()
            track.stroke()

            let clamped = min(100, max(0, percent))
            if clamped > 0.1 {
                let fill = NSBezierPath()
                fill.lineWidth = 1.15
                fill.lineCapStyle = .round
                fill.move(to: NSPoint(x: contentX, y: railY))
                fill.line(to: NSPoint(
                    x: contentX + (right - contentX) * CGFloat(clamped / 100),
                    y: railY
                ))
                displayColor(percent).withAlphaComponent(0.78).setStroke()
                fill.stroke()
            }
        }
        drawStateBadge()
    }

    /// The hero window is the one with less remaining quota. This keeps the
    /// established Focus layout while letting 5H occupy the exact same hero slot
    /// whenever it becomes the real bottleneck.
    private func drawSmartFocus(contentX: CGFloat) {
        let right = bounds.width - 9
        let accent = providerAccent
        drawProviderAccent(accent)
        text(providerCaption, x: contentX, y: 0.3,
             size: 7.4, weight: .semibold, color: statusColorForCaption)

        let primaryLabel: String
        let primaryValue: String
        let primaryColor: NSColor
        let primaryReset: Date?
        let secondaryLabel: String
        let secondaryValue: String
        let secondaryColor: NSColor
        let secondaryReset: Date?
        if provider == .magpie {
            primaryLabel = self.primaryLabel
            primaryValue = planDisplayValue
            primaryColor = displayColor(data.tokenPlan)
            primaryReset = nil
            secondaryLabel = "今日"
            secondaryValue = tokenValue(data.todayTokens)
            secondaryColor = data.stale ? white.withAlphaComponent(0.62) : white
            secondaryReset = nil
        } else {
            let five = data.fiveHour
            let week = data.week
            let fiveIsPrimary: Bool
            if let five, five.isFinite, let week, week.isFinite {
                fiveIsPrimary = five < week
            } else {
                fiveIsPrimary = five != nil && week == nil
            }
            primaryLabel = fiveIsPrimary ? "5H" : "7D"
            primaryValue = percentValue(fiveIsPrimary ? five : week)
            primaryColor = displayColor(fiveIsPrimary ? five : week)
            primaryReset = fiveIsPrimary ? data.fiveHourReset : data.weekReset
            secondaryLabel = fiveIsPrimary ? "7D" : "5H"
            secondaryValue = percentValue(fiveIsPrimary ? week : five)
            secondaryColor = displayColor(fiveIsPrimary ? week : five)
            secondaryReset = fiveIsPrimary ? data.weekReset : data.fiveHourReset
        }

        if let reset = primaryReset {
            let countdown = Self.compactResetText(reset)
            text(countdown.0, x: contentX, y: 9.4,
                 size: 7.8, weight: .medium, color: countdown.1)
        }

        let heroFont = NSFont.monospacedDigitSystemFont(ofSize: 17.0, weight: .semibold)
        let heroWidth = (primaryValue as NSString).size(withAttributes: [.font: heroFont]).width
        text(primaryLabel, x: right - heroWidth - 18, y: 9.3,
             size: 7.5, weight: .semibold, color: accent.withAlphaComponent(0.88))
        rightText(primaryValue, right: right, y: 3.0 - heroTransitionLift(),
                  size: 17.0, weight: .semibold, color: primaryColor)

        text(secondaryLabel, x: contentX, y: 20.2,
             size: 7.6, weight: .semibold, color: accent.withAlphaComponent(0.92))
        text(secondaryValue, x: contentX + 20, y: 18.7,
             size: 9.5, weight: .semibold, color: secondaryColor)
        if let reset = secondaryReset {
            let countdown = Self.compactResetText(reset)
            rightText(countdown.0, right: right, y: 20.1,
                      size: 7.6, weight: .medium, color: countdown.1)
        }
        drawStateBadge()
    }

    /// Equal weighting without the extra provider caption line: the logo and
    /// accent rule establish identity, then the paired quota values start higher.
    private func drawTwinInset(contentX: CGFloat) {
        if bounds.width < 175 {
            drawCondensedTouchLens(contentX: contentX)
            return
        }
        let accent = providerAccent
        drawProviderAccent(accent)
        drawLensColumns(x: contentX, expanded: false)
        drawStateBadge()
    }

    /// A symmetric composition instead of a left-to-right table: each quota
    /// window gets half a lane around the provider mark, with equal value and
    /// reset typography. It keeps 5H and 7D legible without a provider caption.
    private func drawCenterpiece() {
        let accent = providerAccent
        let leftEdge = bounds.midX - 17
        let rightEdge = bounds.midX + 17

        switch provider {
        case .codex, .kimi:
            drawMirroredMetric(label: "5H", value: percentValue(data.fiveHour),
                               color: displayColor(data.fiveHour),
                               reset: data.fiveHourReset,
                               edge: leftEdge, side: .left, accent: accent)
            drawMirroredMetric(label: "7D", value: percentValue(data.week),
                               color: displayColor(data.week),
                               reset: data.weekReset,
                               edge: rightEdge, side: .right, accent: accent)
        case .magpie, .qwen, .qianfan, .deepseek:
            drawMirroredMetric(label: primaryLabel, value: planDisplayValue,
                               color: displayColor(data.tokenPlan),
                               reset: nil, edge: leftEdge, side: .left, accent: accent)
            drawMirroredMetric(label: "今日", value: tokenValue(data.todayTokens),
                               color: data.stale ? white.withAlphaComponent(0.62) : white,
                               reset: nil, edge: rightEdge, side: .right, accent: accent)
        }
        drawStateBadge()
    }

    private func drawTouchLens(contentX: CGFloat) {
        if bounds.width >= 240 {
            drawExpandedTouchLens(contentX: contentX)
        } else {
            drawTwinInset(contentX: contentX)
        }
    }

    private func drawExpandedTouchLens(contentX: CGFloat) {
        let accent = providerAccent
        drawProviderAccent(accent)
        let captionSize: CGFloat = 8
        text(providerCaption, x: contentX, y: 0.4,
             size: captionSize, weight: .semibold, color: statusColorForCaption)
        let captionWidth = ceil(textWidth(providerCaption, size: captionSize, weight: .semibold))
        drawLensColumns(x: contentX + max(44, captionWidth + 6), expanded: true)
        drawStateBadge()
    }

    private struct LensMetric {
        let label: String
        let value: String
        let color: NSColor
        var reset: Date? = nil
    }

    private var lensMetrics: [LensMetric] {
        if dataShape == .windows {
            return [
                LensMetric(label: "5H", value: percentValue(data.fiveHour),
                           color: displayColor(data.fiveHour), reset: data.fiveHourReset),
                LensMetric(label: "7D", value: percentValue(data.week),
                           color: displayColor(data.week), reset: data.weekReset),
            ]
        }
        let today = LensMetric(label: "今日", value: tokenValue(data.todayTokens),
                               color: data.stale ? white.withAlphaComponent(0.62) : white)
        if dataShape == .aggregate { return [today] }
        return [LensMetric(label: primaryLabel, value: planDisplayValue, color: planDisplayColor), today]
    }

    private func drawLensColumns(x: CGFloat, expanded: Bool) {
        let right = bounds.width - 8
        let secondX = x + floor((right - x) * (expanded ? 0.52 : 0.50))
        let metrics = lensMetrics
        for (index, metric) in metrics.enumerated() {
            let start = index == 0 ? x : secondX
            let end = index == 0 && metrics.count > 1 ? secondX - 6 : right
            drawLensMetric(metric, x: start, right: end, y: 3.5,
                           labelSize: expanded ? 8.2 : 7.8, valueSize: expanded ? 15.4 : 14.6,
                           minimumOffset: expanded ? 22 : 19, resetY: 20.6)
        }
    }

    private func drawCondensedTouchLens(contentX: CGFloat) {
        drawProviderAccent(providerAccent)
        let metrics = lensMetrics
        for (index, metric) in metrics.enumerated() {
            let y: CGFloat = metrics.count == 1 ? 7.5 : (index == 0 ? 0.5 : 14.5)
            drawLensMetric(metric, x: contentX, right: bounds.width - 8,
                           y: y, labelSize: 7.6, valueSize: 11.2,
                           minimumOffset: 0, alignRight: true)
        }
        drawStateBadge()
    }

    private func drawLensMetric(_ metric: LensMetric, x: CGFloat, right: CGFloat, y: CGFloat,
                                labelSize: CGFloat, valueSize: CGFloat, minimumOffset: CGFloat,
                                alignRight: Bool = false, resetY: CGFloat? = nil) {
        let line = TouchBarMetricLine(label: metric.label, value: metric.value, x: x, right: right,
                                     labelSize: labelSize, valueSize: valueSize, minimumOffset: minimumOffset)
        text(metric.label, x: x, y: y + (valueSize - labelSize) * 0.72,
             size: labelSize, weight: .semibold, color: providerAccent.withAlphaComponent(0.96))
        guard line.valueWidth > 0 else { return }
        let valueX = alignRight ? right - line.textWidth : line.valueStart
        let valueY = y + (valueSize - line.valueSize) * 0.72
        if line.valueScale < 1 {
            NSGraphicsContext.saveGraphicsState()
            let transform = NSAffineTransform()
            transform.translateX(by: valueX, yBy: valueY)
            transform.scaleX(by: line.valueScale, yBy: 1)
            transform.concat()
            text(metric.value, x: 0, y: 0, size: line.valueSize, weight: .semibold, color: metric.color)
            NSGraphicsContext.restoreGraphicsState()
        } else {
            text(metric.value, x: valueX, y: valueY, size: line.valueSize,
                 weight: .semibold, color: metric.color)
        }
        if let resetY, let reset = metric.reset {
            let countdown = Self.compactResetText(reset)
            text(countdown.0, x: line.valueStart, y: resetY,
                 size: 7.6, weight: .medium, color: countdown.1)
        }
    }

    // MARK: Dot Matrix（Nothing 点阵语言，真实生产视图）

    /// 当前首屏主题：统一点阵语言，但按计费模型重新编排信息。
    /// - Codex / Kimi：5H、7D 各占一行，数值与重置时刻同一视线。
    /// - Qwen / QianFan：套餐剩余量做主读数，今日用量退到第二层。
    /// - Magpie：只呈现全局今日用量，不伪造不存在的套餐百分比。
    /// - DeepSeek：币种余额是主读数，今日 token 单独成行。
    private func drawSemanticDotMatrix(contentX: CGFloat) {
        if isFocused && bounds.width >= 240 {
            drawSemanticDotFocus(contentX: contentX)
            return
        }
        if bounds.width < 165 {
            drawCompactPixelHUD(contentX: contentX)
            return
        }
        drawStandardPixelHUD(contentX: contentX)
    }

    private func drawStandardPixelHUD(contentX: CGFloat) {
        let right = bounds.width - 9
        switch dataShape {
        case .windows:
            if !showsWindowRemaining && !showsResetCountdown && showsTodayTokens {
                drawPixelSingleHero(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: contentX, right: right)
            } else {
                let gap: CGFloat = 9
                let colWidth = floor((right - contentX - gap) / 2)
                drawPixelWindowColumn(label: "5H", value: data.fiveHour,
                                      reset: data.fiveHourReset, x: contentX,
                                      right: contentX + colWidth,
                                      pitch: 2.5, barSegments: 8)
                drawPixelWindowColumn(label: "7D", value: data.week,
                                      reset: data.weekReset, x: contentX + colWidth + gap,
                                      right: right, pitch: 2.5, barSegments: 8)
            }
        case .tokenPlan:
            if showsWindowRemaining && showsTodayTokens {
                let leftRight = contentX + floor((right - contentX) * 0.57)
                drawPixelPlanColumn(label: primaryLabel, value: planValue, reset: nil,
                                    x: contentX, right: leftRight,
                                    pitch: 2.5, barSegments: 8)
                drawPixelDividerTicks(x: leftRight + 4, yTop: 6, count: 3)
                drawPixelStatColumn(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: leftRight + 8, right: right, preferredSize: 12.5)
            } else if showsWindowRemaining {
                drawPixelPlanColumn(label: primaryLabel, value: planValue, reset: nil,
                                    x: contentX, right: right,
                                    pitch: 2.35, barSegments: 12)
            } else if showsTodayTokens {
                drawPixelSingleHero(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: contentX, right: right)
            }
        case .balance:
            if showsWindowRemaining && showsTodayTokens {
                let leftRight = contentX + floor((right - contentX) * 0.56)
                drawPixelStatColumn(label: primaryLabel, value: planDisplayValue,
                                    color: planDisplayColor, x: contentX, right: leftRight,
                                    preferredSize: 13.8, alignLeft: true)
                drawPixelDividerTicks(x: leftRight + 4, yTop: 6, count: 3)
                drawPixelStatColumn(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: leftRight + 8, right: right, preferredSize: 13.5)
            } else if showsWindowRemaining {
                drawPixelSingleHero(label: primaryLabel, value: planDisplayValue,
                                    color: planDisplayColor, x: contentX, right: right)
            } else if showsTodayTokens {
                drawPixelSingleHero(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: contentX, right: right)
            }
        case .aggregate:
            if showsTodayTokens {
                drawPixelSingleHero(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: contentX, right: right)
            }
        }
        drawStateBadge()
    }

    private func drawCompactPixelHUD(contentX: CGFloat) {
        let right = bounds.width - 5
        let labelSize: CGFloat = 7.0
        let countdownSize: CGFloat = bounds.width >= 140 ? 8.4 : 7.4
        let rows: [(String, String, NSColor, Date?, Bool)]
        switch dataShape {
        case .windows:
            if !showsWindowRemaining && !showsResetCountdown && showsTodayTokens {
                rows = [("今日", tokenValue(data.todayTokens), data.stale ? secondary : white, nil, false)]
            } else if showsWindowRemaining || showsResetCountdown {
                rows = [
                    ("5H", percentValue(data.fiveHour), displayColor(data.fiveHour), data.fiveHourReset, showsWindowRemaining),
                    ("7D", percentValue(data.week), displayColor(data.week), data.weekReset, showsWindowRemaining),
                ]
            } else {
                rows = []
            }
        case .tokenPlan, .balance:
            var planRows: [(String, String, NSColor, Date?, Bool)] = []
            if showsWindowRemaining {
                let compactLabel = provider == .qianfan ? "套餐" : primaryLabel
                planRows.append((compactLabel, planDisplayValue, planDisplayColor, nil, dataShape == .tokenPlan))
            }
            if showsTodayTokens {
                planRows.append(("今日", tokenValue(data.todayTokens), data.stale ? secondary : white, nil, false))
            }
            rows = planRows
        case .aggregate:
            rows = showsTodayTokens ? [("今日", tokenValue(data.todayTokens), data.stale ? secondary : white, nil, false)] : []
        }
        for (index, row) in rows.enumerated() {
            let y: CGFloat = rows.count == 1 ? 9.5 : (index == 0 ? 2.5 : 16.5)
            text(row.0, x: contentX, y: y + 1.5, size: labelSize,
                 weight: .semibold, color: providerAccent)
            let labelWidth = ceil(textWidth(row.0, size: labelSize, weight: .semibold))
            let start = contentX + labelWidth + 3
            let countdown = dataShape == .windows && showsResetCountdown
                ? Self.compactResetText(row.3) : nil
            let countdownWidth = countdown.map { ceil(textWidth($0.0, size: countdownSize, weight: .medium)) + 4 } ?? 0
            let valueRight = right - countdownWidth
            if let countdown {
                rightText(countdown.0, right: right, y: y + 1.0, size: countdownSize,
                          weight: .medium, color: countdown.1)
            }
            guard row.4 || dataShape != .windows || row.0 == "今日" else { continue }
            let available = max(0, valueRight - start)
            if row.1 != "—", row.1.hasSuffix("%") {
                let digits = row.1.hasSuffix("%") ? String(row.1.dropLast()) : row.1
                let suffix = row.1.hasSuffix("%") ? "%" : ""
                let suffixSize: CGFloat = 7.2
                let suffixWidth = suffix.isEmpty ? 0 : ceil(textWidth(suffix, size: suffixSize, weight: .semibold)) + 1.0
                let units = max(1, dotValueUnits(digits))
                let maximumPitch: CGFloat = rows.count == 1 ? 3.0 : 2.1
                let pitch = min(maximumPitch, max(0, available - suffixWidth) / units)
                if pitch >= 1.15 {
                    drawDotPercentRight(digits, suffix: suffix, right: valueRight,
                                        y: y + (10 - 4.84 * pitch) / 2,
                                        pitch: pitch, suffixSize: suffixSize, color: row.2)
                }
            } else if available > 0, row.1 != "—" {
                drawDotFormattedValue(
                    row.1,
                    x: start,
                    right: valueRight,
                    y: y + 1.0,
                    preferredPitch: rows.count == 1 ? 2.8 : 1.75,
                    color: row.2,
                    alignRight: true
                )
            } else if available > 0 {
                text(row.1, x: start, y: y + 1.0, size: rows.count == 1 ? 13.5 : 10.5,
                     weight: .semibold, color: row.2)
            }
        }
        drawStateBadge()
    }

    /// 获得触控焦点后，不是简单放大几个像素：同一供应商会给主指标更大
    /// 字面面积、把重置时刻拉成独立基线，并恢复今日用量的第二列。
    private func drawSemanticDotFocus(contentX: CGFloat) {
        let right = bounds.width - 10
        let hasStatus = data.attention || data.unavailable || data.stale
        text(providerCaption, x: contentX, y: hasStatus ? 2.2 : 9.4,
             size: 8.0, weight: .bold, color: providerAccent)
        if hasStatus { drawPixelStatusTag(x: contentX, y: 14.8) }
        let metricsX = contentX + ceil(textWidth(providerCaption, size: 8, weight: .bold)) + 12
        let secondX = metricsX + floor((right - metricsX) * 0.53)

        switch dataShape {
        case .windows:
            if !showsWindowRemaining && !showsResetCountdown && showsTodayTokens {
                drawPixelSingleHero(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: metricsX, right: right)
            } else if showsTodayTokens && right - metricsX >= 175 {
                let w = right - metricsX
                let winWidth = floor((w - 56) / 2)
                drawPixelWindowColumn(label: "5H", value: data.fiveHour, reset: data.fiveHourReset,
                                      x: metricsX, right: metricsX + winWidth,
                                      pitch: 2.25, barSegments: 8)
                drawPixelWindowColumn(label: "7D", value: data.week, reset: data.weekReset,
                                      x: metricsX + winWidth + 8,
                                      right: metricsX + winWidth * 2 + 8,
                                      pitch: 2.25, barSegments: 8)
                drawPixelDividerTicks(x: right - 44, yTop: 6, count: 3)
                drawPixelStatColumn(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: right - 40, right: right, preferredSize: 12.8)
            } else {
                let gap: CGFloat = 12
                let colWidth = floor((right - metricsX - gap) / 2)
                drawPixelWindowColumn(label: "5H", value: data.fiveHour, reset: data.fiveHourReset,
                                      x: metricsX, right: metricsX + colWidth,
                                      pitch: 2.35, barSegments: 10)
                drawPixelWindowColumn(label: "7D", value: data.week, reset: data.weekReset,
                                      x: metricsX + colWidth + gap, right: right,
                                      pitch: 2.35, barSegments: 10)
            }

        case .tokenPlan:
            if showsWindowRemaining && showsTodayTokens {
                drawPixelPlanColumn(label: primaryLabel, value: planValue,
                                    reset: showsResetCountdown ? data.weekReset : nil,
                                    x: metricsX, right: secondX - 8,
                                    pitch: 2.35, barSegments: 10)
                drawPixelDividerTicks(x: secondX - 4, yTop: 6, count: 3)
                drawPixelStatColumn(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: secondX, right: right, preferredSize: 15.0)
            } else if showsWindowRemaining {
                drawPixelPlanColumn(label: primaryLabel, value: planValue,
                                    reset: showsResetCountdown ? data.weekReset : nil,
                                    x: metricsX, right: right,
                                    pitch: 2.45, barSegments: 14)
            } else if showsTodayTokens {
                drawPixelSingleHero(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: metricsX, right: right)
            }

        case .aggregate:
            if showsTodayTokens {
                drawPixelSingleHero(label: "今日 · 全部供应商", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: metricsX, right: right)
            }

        case .balance:
            if showsWindowRemaining && showsTodayTokens {
                drawPixelStatColumn(label: "余额", value: planDisplayValue,
                                    color: planDisplayColor, x: metricsX, right: secondX - 8,
                                    preferredSize: 15.5, alignLeft: true)
                drawPixelDividerTicks(x: secondX - 4, yTop: 6, count: 3)
                drawPixelStatColumn(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: secondX, right: right, preferredSize: 15.0)
            } else if showsWindowRemaining {
                drawPixelSingleHero(label: "余额", value: planDisplayValue,
                                    color: planDisplayColor, x: metricsX, right: right)
            } else if showsTodayTokens {
                drawPixelSingleHero(label: "今日", value: tokenValue(data.todayTokens),
                                    color: data.stale ? secondary : white,
                                    x: metricsX, right: right)
            }
        }
        drawStateBadge()
    }

    private func drawPixelWindowColumn(label: String, value: Double?, reset: Date?,
                                       x: CGFloat, right: CGFloat,
                                       pitch: CGFloat, barSegments: Int) {
        let width = right - x
        let labelSize: CGFloat = 8
        text(label, x: x, y: 0.6, size: labelSize, weight: .bold, color: providerAccent)
        if showsResetCountdown && showsWindowRemaining {
            let countdown = Self.compactResetText(reset)
            let minimumX = x + ceil(textWidth(label, size: labelSize, weight: .bold)) + 4
            let resetSize: CGFloat = textWidth(countdown.0, size: 8.4, weight: .semibold) <= right - minimumX ? 8.4 : 7
            if textWidth(countdown.0, size: resetSize, weight: .semibold) <= right - minimumX {
                rightText(countdown.0, right: right, y: 0.6, size: resetSize,
                          weight: .semibold, color: countdown.1)
            }
        }
        if showsWindowRemaining {
            drawPixelPercentageAndBar(value: value, x: x, y: 10.8, width: width,
                                      pitch: pitch, barSegments: barSegments)
        } else if showsResetCountdown {
            let countdown = Self.compactResetText(reset)
            text(countdown.0, x: x, y: 11.0, size: 12.8, weight: .semibold, color: countdown.1)
        }
    }

    private func drawPixelPlanColumn(label: String, value: Double?, reset: Date?,
                                     x: CGFloat, right: CGFloat,
                                     pitch: CGFloat, barSegments: Int) {
        let width = right - x
        text(label, x: x, y: 0.6, size: 8.0, weight: .bold, color: providerAccent)
        if let reset {
            let countdown = Self.compactResetText(reset)
            rightText(countdown.0, right: right, y: 0.6, size: 7.0, weight: .medium, color: countdown.1)
        }
        drawPixelPercentageAndBar(value: value, x: x, y: 10.8, width: width,
                                  pitch: pitch, barSegments: barSegments)
    }

    private func drawPixelPercentageAndBar(value: Double?, x: CGFloat, y: CGFloat,
                                           width: CGFloat, pitch: CGFloat, barSegments: Int) {
        let textVal = percentValue(value)
        let color = displayColor(value)
        if textVal == "—" {
            text("—", x: x, y: y - 0.5, size: 12.0, weight: .semibold, color: secondary)
        } else {
            let digits = textVal.hasSuffix("%") ? String(textVal.dropLast()) : textVal
            let suffix = textVal.hasSuffix("%") ? "%" : ""
            let suffixSize: CGFloat = max(7.5, min(9.0, pitch * 3.7))
            let suffixWidth = suffix.isEmpty ? 0 : ceil(textWidth(suffix, size: suffixSize, weight: .semibold)) + 1.2
            let units = max(1, dotValueUnits(digits))
            let fittedPitch = min(pitch, (width - suffixWidth) / units)
            guard fittedPitch > 0 else { return }
            drawDotPercentLeft(digits, suffix: suffix, x: x, y: y,
                               pitch: fittedPitch, suffixSize: suffixSize, color: color)
            if let value, value.isFinite {
                drawPixelEnergyBar(value: value, x: x, y: 24.5, width: width, segments: barSegments)
            }
        }
    }

    private func drawPixelStatColumn(label: String, value: String, color: NSColor,
                                     x: CGFloat, right: CGFloat,
                                     preferredSize: CGFloat, alignLeft: Bool = false) {
        if alignLeft {
            text(label, x: x, y: 0.6, size: 7.0, weight: .bold, color: providerAccent)
        } else {
            rightText(label, right: right, y: 0.6, size: 7.0, weight: .bold, color: providerAccent)
        }
        if value == "—" {
            let y = 10.6 + max(0, preferredSize - 13.5) * 0.5
            if alignLeft {
                text(value, x: x, y: y, size: 13.5, weight: .semibold, color: color)
            } else {
                rightText(value, right: right, y: y, size: 13.5, weight: .semibold, color: color)
            }
        } else {
            drawDotFormattedValue(
                value,
                x: x,
                right: right,
                y: 10.8,
                preferredPitch: min(3.0, max(0.95, preferredSize * 0.18)),
                color: color,
                alignRight: !alignLeft
            )
        }
    }

    private func drawPixelSingleHero(label: String, value: String, color: NSColor,
                                     x: CGFloat, right: CGFloat) {
        text(label, x: x, y: 9.8, size: 8.5, weight: .bold, color: providerAccent)
        let labelW = ceil(textWidth(label, size: 8.5, weight: .bold))
        let availableX = min(right, x + labelW + 8)
        if value == "—" {
            rightText(value, right: right, y: 6.4, size: 17.5,
                      weight: .semibold, color: color)
        } else {
            drawDotFormattedValue(
                value,
                x: availableX,
                right: right,
                y: 5.5,
                preferredPitch: 3.25,
                color: color,
                alignRight: true
            )
        }
    }

    private func drawPixelEnergyBar(value: Double, x: CGFloat, y: CGFloat,
                                    width: CGFloat, segments: Int) {
        let gap: CGFloat = width >= 95 ? 2.0 : 1.5
        let segWidth = floor((width - gap * CGFloat(segments - 1)) / CGFloat(segments) * 2) / 2
        guard segWidth >= 1 else { return }
        let clamped = min(100, max(0, value))
        let filled = clamped == 0 ? 0 : clamped == 100 ? segments
            : min(segments - 1, max(1, Int((clamped / 100 * Double(segments)).rounded())))
        let fillColor: NSColor
        if value <= 20 {
            fillColor = data.stale ? danger.withAlphaComponent(0.55) : danger
        } else if value <= 50 {
            fillColor = data.stale ? warning.withAlphaComponent(0.55) : warning
        } else {
            fillColor = data.stale ? providerAccent.withAlphaComponent(0.55) : providerAccent.withAlphaComponent(0.95)
        }
        let emptyColor = value <= 20
            ? danger.withAlphaComponent(0.18)
            : white.withAlphaComponent(0.14)
        let sweepIndex: Int? = heroTransitionStartedAt.map { started in
            let progress = min(1, max(0, (Date.timeIntervalSinceReferenceDate - started) / 0.24))
            return Int(progress * Double(max(1, filled)))
        }
        for segment in 0..<segments {
            let isFilled = segment < filled
            if isFilled && sweepIndex == segment {
                fillColor.blended(withFraction: 0.3, of: white)?.setFill()
            } else {
                (isFilled ? fillColor : emptyColor).setFill()
            }
            NSRect(x: x + CGFloat(segment) * (segWidth + gap), y: y,
                   width: segWidth, height: 2.5).fill()
        }
    }

    private func drawPixelFocusBrackets(accent: NSColor) {
        accent.setFill()
        let arm: CGFloat = 5.0
        let thick: CGFloat = 1.5
        let w = bounds.width
        let h = bounds.height
        NSRect(x: 1, y: 1, width: arm, height: thick).fill()
        NSRect(x: 1, y: 1, width: thick, height: arm).fill()
        NSRect(x: w - 1 - arm, y: 1, width: arm, height: thick).fill()
        NSRect(x: w - 1 - thick, y: 1, width: thick, height: arm).fill()
        NSRect(x: 1, y: h - 1 - thick, width: arm, height: thick).fill()
        NSRect(x: 1, y: h - 1 - arm, width: thick, height: arm).fill()
        NSRect(x: w - 1 - arm, y: h - 1 - thick, width: arm, height: thick).fill()
        NSRect(x: w - 1 - thick, y: h - 1 - arm, width: thick, height: arm).fill()
    }

    private func drawPixelAccentSpine(x: CGFloat, compact: Bool) {
        let color = data.unavailable ? tertiary.withAlphaComponent(0.55) : providerAccent.withAlphaComponent(0.72)
        color.setFill()
        let h: CGFloat = compact ? 3.0 : 4.0
        let gap: CGFloat = 1.5
        let yStart: CGFloat = compact ? 6.5 : 5.0
        for tick in 0..<4 {
            NSRect(x: x, y: yStart + CGFloat(tick) * (h + gap),
                   width: compact ? 1.0 : 1.5, height: h).fill()
        }
    }

    private func drawPixelDividerTicks(x: CGFloat, yTop: CGFloat, count: Int) {
        white.withAlphaComponent(0.11).setFill()
        for idx in 0..<count {
            NSRect(x: x, y: yTop + CGFloat(idx) * 5.0, width: 1.0, height: 2.0).fill()
        }
    }

    private func drawPixelStatusTag(x: CGFloat, y: CGFloat) {
        let label: String
        let dotColor: NSColor
        if data.attention {
            label = "ATTN"
            dotColor = danger
        } else if data.unavailable {
            label = "OFF"
            dotColor = tertiary
        } else {
            label = "STALE"
            dotColor = warning
        }
        dotColor.withAlphaComponent(0.95).setFill()
        NSRect(x: x, y: y + 2.5, width: 3.0, height: 3.0).fill()
        text(label, x: x + 5.0, y: y, size: 7.0, weight: .semibold,
             color: white.withAlphaComponent(0.72), mono: true)
    }

    private func drawFocusedWindow(label: String, value: Double?, reset: Date?,
                                   x: CGFloat, right: CGFloat) {
        text(label, x: x, y: 2.7, size: 8.0, weight: .bold, color: providerAccent)
        if let reset {
            let countdown = Self.compactResetText(reset)
            rightText(countdown.0, right: right, y: 3.0, size: 7.8,
                      weight: .semibold, color: countdown.1)
        }
        if showsWindowRemaining {
            drawDotValueRight(percentValue(value), right: right, y: 8.2,
                              pitch: 3.0, dot: 1.8, color: displayColor(value))
        }
        if showsWindowRemaining {
            drawDotRail(value, x: x, y: 26.1, count: 10,
                        spacing: min(4.8, (right - x) / 10), dot: 1.7)
        }
    }

    private func drawSemanticWindowRow(label: String, value: Double?, reset: Date?,
                                       x: CGFloat, right: CGFloat, y: CGFloat,
                                       showValue: Bool, showReset: Bool) {
        let labelSize: CGFloat = bounds.width < 165 ? 6.8 : 7.7
        text(label, x: x, y: y + 2.4, size: labelSize, weight: .bold,
             color: providerAccent)
        let countdown = showReset ? Self.compactResetText(reset) : nil
        if let countdown {
            rightText(countdown.0, right: right, y: y + 2.1,
                      size: bounds.width < 165 ? 6.3 : 7.3,
                      weight: .semibold, color: countdown.1)
        }
        guard showValue else { return }

        let percent = percentValue(value)
        let labelWidth = textWidth(label, size: labelSize, weight: .bold)
        let resetWidth = countdown.map {
            textWidth($0.0, size: bounds.width < 165 ? 6.3 : 7.3, weight: .semibold) + 5
        } ?? 0
        let valueRight = right - resetWidth
        let available = max(6, valueRight - x - labelWidth - 7)
        let rawWidth = CGFloat(percent.count) * 2.45 * 3.9
        let pitch = min(bounds.width < 165 ? 1.75 : 2.1,
                        max(1.15, 2.45 * available / max(rawWidth, 1)))
        drawDotValueRight(percent, right: valueRight, y: y,
                          pitch: pitch, dot: max(0.82, 0.66 * pitch),
                          color: displayColor(value))
    }

    private func fittedSize(_ value: String, maxWidth: CGFloat, sizes: [CGFloat]) -> CGFloat {
        for size in sizes {
            let width = textWidth(value, size: size, weight: .semibold)
            if width <= maxWidth { return size }
        }
        return sizes.last ?? 10
    }

    private static let dotFont: [Character: [Int]] = [
        "0": [0b111, 0b101, 0b101, 0b101, 0b111],
        "1": [0b010, 0b110, 0b010, 0b010, 0b111],
        "2": [0b111, 0b001, 0b111, 0b100, 0b111],
        "3": [0b111, 0b001, 0b111, 0b001, 0b111],
        "4": [0b101, 0b101, 0b111, 0b001, 0b001],
        "5": [0b111, 0b100, 0b111, 0b001, 0b111],
        "6": [0b111, 0b100, 0b111, 0b101, 0b111],
        "7": [0b111, 0b001, 0b010, 0b010, 0b010],
        "8": [0b111, 0b101, 0b111, 0b101, 0b111],
        "9": [0b111, 0b101, 0b111, 0b001, 0b111],
        "%": [0b101, 0b001, 0b010, 0b100, 0b101],
        ".": [0b000, 0b000, 0b000, 0b000, 0b100],
        "-": [0b000, 0b000, 0b111, 0b000, 0b000],
    ]

    private func dotValueUnits(_ value: String) -> CGFloat {
        guard !value.isEmpty else { return 0 }
        var units: CGFloat = 0
        for (idx, character) in value.enumerated() {
            let isLast = idx == value.count - 1
            if character == "." {
                units += isLast ? 1.0 : 2.0
            } else {
                units += isLast ? 3.0 : 3.9
            }
        }
        return units
    }

    private func drawDotValue(_ value: String, x: CGFloat, y: CGFloat,
                              pitch: CGFloat, dot: CGFloat, color: NSColor) {
        color.setFill()
        var cursor = x
        for character in value {
            guard let rows = Self.dotFont[character] else {
                cursor += pitch * 2
                continue
            }
            for (row, bits) in rows.enumerated() {
                for column in 0..<3 where bits & (1 << (2 - column)) != 0 {
                    NSBezierPath(rect: NSRect(
                        x: cursor + CGFloat(column) * pitch,
                        y: y + CGFloat(row) * pitch,
                        width: dot, height: dot)).fill()
                }
            }
            cursor += pitch * (character == "." ? 2.0 : 3.9)
        }
    }

    private func drawDotValueRight(_ value: String, right: CGFloat, y: CGFloat,
                                   pitch: CGFloat, dot: CGFloat, color: NSColor) {
        let width = dotValueUnits(value) * pitch
        drawDotValue(value, x: right - width, y: y, pitch: pitch, dot: dot, color: color)
    }

    /// 将普通数值拆成「非点阵前缀 + 点阵数字 + 非点阵单位」。
    /// 这样 `¥10.75`、`6.1亿`、`1235万` 与额度的点阵数字保持同一套
    /// 数字节奏，同时保留货币符号和中文单位的真实语义。
    private func drawDotFormattedValue(_ value: String, x: CGFloat, right: CGFloat,
                                       y: CGFloat, preferredPitch: CGFloat,
                                       color: NSColor, alignRight: Bool) {
        struct Run {
            let text: String
            let isPixel: Bool
        }
        var runs: [Run] = []
        for character in value {
            let isPixel = Self.dotFont[character] != nil
            if let last = runs.last, last.isPixel == isPixel {
                runs[runs.count - 1] = Run(text: last.text + String(character),
                                            isPixel: isPixel)
            } else {
                runs.append(Run(text: String(character), isPixel: isPixel))
            }
        }
        guard runs.contains(where: \.isPixel) else {
            if alignRight {
                rightText(value, right: right, y: y, size: 12.5,
                          weight: .semibold, color: color)
            } else {
                text(value, x: x, y: y, size: 12.5, weight: .semibold, color: color)
            }
            return
        }

        let suffixSize = max(6.8, min(9.2, preferredPitch * 3.15))
        let gap: CGFloat = 1.0
        let pixelUnits = runs.filter(\.isPixel)
            .reduce(CGFloat(0)) { $0 + dotValueUnits($1.text) }
        let fixedWidth = runs.filter { !$0.isPixel }
            .reduce(CGFloat(0)) {
                $0 + ceil(textWidth($1.text, size: suffixSize, weight: .semibold))
            }
            + gap * CGFloat(max(0, runs.count - 1))
        let available = max(0, right - x)
        if available < fixedWidth + pixelUnits * 0.95 {
            let line = TouchBarMetricLine(
                label: "", value: value, x: x, right: right,
                labelSize: 8.0, valueSize: max(9.0, preferredPitch * 4.4),
                minimumOffset: 0
            )
            let drawX = alignRight ? right - line.textWidth : x
            NSGraphicsContext.saveGraphicsState()
            let transform = NSAffineTransform()
            transform.translateX(by: drawX, yBy: y)
            transform.scaleX(by: line.valueScale, yBy: 1)
            transform.concat()
            text(value, x: 0, y: 0, size: line.valueSize,
                 weight: .semibold, color: color, mono: true)
            NSGraphicsContext.restoreGraphicsState()
            return
        }
        let fittedPitch = min(
            preferredPitch,
            max(0.95, (available - fixedWidth) / max(1, pixelUnits))
        )
        let dot = max(0.9, fittedPitch * 0.84)
        let totalWidth = fixedWidth + pixelUnits * fittedPitch
        let start = alignRight ? right - totalWidth : x
        let unitFont = NSFont.monospacedSystemFont(ofSize: suffixSize, weight: .semibold)
        let digitBottom = y + 4 * fittedPitch + dot
        let unitY = digitBottom - unitFont.ascender + 0.5
        var cursor = start

        for (index, run) in runs.enumerated() {
            if run.isPixel {
                drawDotValue(run.text, x: cursor, y: y,
                             pitch: fittedPitch, dot: dot, color: color)
                cursor += dotValueUnits(run.text) * fittedPitch
            } else {
                run.text.draw(at: NSPoint(x: cursor, y: unitY), withAttributes: [
                    .font: unitFont,
                    .foregroundColor: color.withAlphaComponent(0.84),
                ])
                cursor += ceil(textWidth(run.text, size: suffixSize, weight: .semibold))
            }
            if index < runs.count - 1 { cursor += gap }
        }
    }

    private func drawDotPercentLeft(_ digits: String, suffix: String, x: CGFloat, y: CGFloat,
                                    pitch: CGFloat, suffixSize: CGFloat, color: NSColor) {
        let dot = max(0.95, pitch * 0.84)
        drawDotValue(digits, x: x, y: y, pitch: pitch, dot: dot, color: color)
        guard !suffix.isEmpty else { return }
        let digitsWidth = dotValueUnits(digits) * pitch
        let font = NSFont.monospacedDigitSystemFont(ofSize: suffixSize, weight: .semibold)
        let digitBottom = y + 4 * pitch + dot
        let suffixY = digitBottom - font.ascender + 0.5
        text(suffix, x: x + digitsWidth + 1.2, y: suffixY, size: suffixSize,
             weight: .semibold, color: color.withAlphaComponent(0.78))
    }

    private func drawDotPercentRight(_ digits: String, suffix: String, right: CGFloat, y: CGFloat,
                                     pitch: CGFloat, suffixSize: CGFloat, color: NSColor) {
        let suffixWidth = suffix.isEmpty ? 0 : ceil(textWidth(suffix, size: suffixSize, weight: .semibold)) + 1.2
        let digitsWidth = dotValueUnits(digits) * pitch
        drawDotPercentLeft(digits, suffix: suffix, x: right - suffixWidth - digitsWidth,
                           y: y, pitch: pitch, suffixSize: suffixSize, color: color)
    }

    private func drawDotRail(_ value: Double?, x: CGFloat, y: CGFloat,
                             count: Int, spacing: CGFloat, dot: CGFloat) {
        let filled = Int(((value ?? 0) / 100 * Double(count)).rounded())
        for index in 0..<count {
            let on = value != nil && index < filled
            (on ? white.withAlphaComponent(0.85) : hairline).setFill()
            NSBezierPath(ovalIn: NSRect(x: x + CGFloat(index) * spacing,
                                        y: y, width: dot, height: dot)).fill()
        }
    }

    private func drawDotMatrix(contentX: CGFloat) {
        if bounds.width >= 240 {
            drawExpandedDotMatrix(contentX: contentX)
            return
        }
        let right = bounds.width - 8
        let narrow = bounds.width < 165
        drawDotHeader(x: 6, right: right)
        if dataShape != .windows {
            if !showsWindowRemaining && showsTodayTokens {
                // 单指标栏不再保留空的 TP 槽：今日就是主角，而不是套餐的第二行。
                text(L("TODAY", "今日"), x: contentX, y: narrow ? 12.0 : 12.5,
                     size: narrow ? 7.2 : 8.0, weight: .semibold, color: providerAccent)
                rightText(tokenValue(data.todayTokens), right: right,
                          y: narrow ? 7.2 : 6.2, size: narrow ? 13.0 : 17.0,
                          weight: .semibold,
                          color: data.stale ? white.withAlphaComponent(0.62) : white)
                drawStateBadge()
                return
            }
            let valueX = narrow ? contentX + textWidth(providerCaption, size: 7.2, weight: .semibold) + 8 : right
            text(primaryLabel, x: contentX, y: narrow ? 8.6 : 11.7,
                 size: narrow ? 6.8 : 7.8, weight: .semibold,
                 color: providerAccent.withAlphaComponent(0.94))
            if !showsWindowRemaining {
                // 隐藏的指标不绘制，也不偷偷用默认值回退。
            } else if let display = data.planDisplay {
                // 余额是货币量，没有点阵字形也不伪造：直接排中性白文本。
                rightText(display, right: narrow ? right : valueX, y: narrow ? 6.7 : 9.4,
                          size: narrow ? 10.0 : 13.0,
                          weight: .semibold, color: planDisplayColor, mono: true)
            } else {
                drawDotValueRight(percentValue(planValue), right: valueX, y: narrow ? 6.5 : 9.7,
                                  pitch: narrow ? 2.15 : 2.6, dot: narrow ? 1.4 : 1.75,
                                  color: displayColor(planValue))
            }
            if showsTodayTokens {
                text(L("Today", "今日"), x: contentX, y: narrow ? 21.0 : 22.0,
                     size: narrow ? 6.8 : 7.4, weight: .semibold,
                     color: providerAccent.withAlphaComponent(0.9))
                rightText(tokenValue(data.todayTokens), right: right, y: narrow ? 19.6 : 20.6,
                          size: narrow ? 8.6 : 9.4, weight: .semibold,
                          color: data.stale ? white.withAlphaComponent(0.62) : white)
            }
        } else {
            drawDotWindowLine(label: "5H", value: data.fiveHour, reset: data.fiveHourReset,
                              x: contentX, right: right, y: 7.2,
                              showValue: showsWindowRemaining, showReset: showsResetCountdown)
            drawDotWindowLine(label: "7D", value: data.week, reset: data.weekReset,
                              x: contentX, right: right, y: 19.4,
                              showValue: showsWindowRemaining, showReset: showsResetCountdown)
        }
        drawStateBadge()
    }

    private func drawDotHeader(x: CGFloat, right: CGFloat) {
            text(providerCaption, x: x + 19, y: bounds.width < 165 ? 0.8 : 2.2,
                 size: bounds.width < 165 ? 6.6 : 7.4, weight: .semibold,
             color: data.stale || data.unavailable || data.attention
                ? statusColorForCaption : white.withAlphaComponent(0.82))
    }

    private func drawDotWindow(label: String, value: Double?, reset: Date?,
                               x: CGFloat, right: CGFloat, y: CGFloat,
                               pitch: CGFloat, dot: CGFloat,
                               showValue: Bool = true, showReset: Bool = true) {
        text(label, x: x, y: y + pitch * 1.2, size: 7.4, weight: .semibold,
             color: providerAccent.withAlphaComponent(0.98))
        let countdown = reset.map { Self.compactResetText($0) }
        let countdownRight = right - 2
        if showReset, let countdown {
            rightText(countdown.0, right: countdownRight, y: y + pitch * 1.05,
                      size: bounds.width < 165 ? 6.8 : 7.6, weight: .medium, color: countdown.1)
        }
        if showValue {
            let resetSize: CGFloat = bounds.width < 165 ? 6.8 : 7.6
            let countdownWidth = showReset
                ? countdown.map { textWidth($0.0, size: resetSize, weight: .medium) } ?? 0 : 0
            let labelWidth = textWidth(label, size: 7.4, weight: .semibold)
            let available = max(0, right - x - labelWidth - countdownWidth - 9)
            let percent = percentValue(value)
            let rawWidth = CGFloat(percent.count) * pitch * 3.9 - pitch * 0.9
            // 空间不足时优先保住「额度 + 重置」两项真实信息，等比缩点阵，
            // 而不是把数值画到标签或倒计时上。展开栏会恢复大数字。
            let fittedPitch = rawWidth > available
                ? max(1.55, pitch * available / max(rawWidth, 1)) : pitch
            let fittedDot = max(0.9, dot * fittedPitch / pitch)
            drawDotValueRight(percent, right: countdownRight - countdownWidth - 4,
                              y: y, pitch: fittedPitch, dot: fittedDot, color: displayColor(value))
        }
    }

    /// 正常/窄栏：一行只承载一个窗口，点阵额度与倒计时按实际宽度分配。
    /// 不再把 5H/7D 两个窗口挤成两组看不清的小数字。
    private func drawDotWindowLine(label: String, value: Double?, reset: Date?,
                                   x: CGFloat, right: CGFloat, y: CGFloat,
                                   showValue: Bool, showReset: Bool) {
        let narrow = bounds.width < 165
        text(label, x: x, y: y + 0.5, size: narrow ? 6.8 : 7.6, weight: .semibold,
             color: providerAccent)
        let countdown = showReset ? Self.compactResetText(reset) : nil
        if let countdown {
            rightText(countdown.0, right: right, y: y + 0.5,
                      size: narrow ? 6.4 : 7.4, weight: .medium, color: countdown.1)
        }
        guard showValue else { return }
        let valueText = percentValue(value)
        let countdownWidth = countdown.map {
            textWidth($0.0, size: narrow ? 6.4 : 7.4, weight: .medium) + 6
        } ?? 0
        let valueRight = right - countdownWidth
        let pitch: CGFloat = narrow ? 1.45 : 1.8
        drawDotValueRight(valueText, right: valueRight, y: y,
                          pitch: pitch, dot: narrow ? 0.95 : 1.2,
                          color: displayColor(value))
    }

    private func textWidth(_ value: String, size: CGFloat, weight: NSFont.Weight) -> CGFloat {
        (value as NSString).size(withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        ]).width
    }

    private func drawExpandedDotMatrix(contentX: CGFloat) {
        let right = bounds.width - 10
        let accent = providerAccent
        // 名称独占 logo 右侧的窄列，指标从其后开始，避免标签压住 CODEX/QWEN。
        text(providerCaption, x: contentX, y: 0.4,
             size: 8.0, weight: .semibold, color: statusColorForCaption)
        let metricsX = contentX + 44
        let secondX = metricsX + (right - metricsX) * 0.52
        let right1 = secondX - 10
        if dataShape == .windows {
            drawExpandedDotWindow(label: "5H", value: data.fiveHour,
                                  reset: data.fiveHourReset, x: metricsX,
                                  right: right1, accent: accent)
            drawExpandedDotWindow(label: "7D", value: data.week,
                                  reset: data.weekReset, x: secondX,
                                  right: right, accent: accent)
        } else {
            text(primaryLabel, x: metricsX, y: 1.4, size: 7.0, weight: .semibold,
                 color: accent.withAlphaComponent(0.94))
            if showsWindowRemaining, let display = data.planDisplay {
                text(display, x: metricsX, y: 8.4, size: 15.0, weight: .semibold,
                     color: planDisplayColor, mono: true)
            } else if showsWindowRemaining {
                drawDotValueRight(percentValue(planValue), right: right1, y: 7.6,
                                  pitch: 3.2, dot: 2.0, color: displayColor(planValue))
                drawDotRail(planValue, x: metricsX, y: 25.6, count: 12, spacing: 4.8, dot: 1.8)
            }
            if showsTodayTokens {
                text(L("Today", "今日"), x: secondX, y: 1.4, size: 7.0, weight: .semibold,
                     color: accent.withAlphaComponent(0.94))
                text(tokenValue(data.todayTokens), x: secondX, y: 8.0, size: 15.0,
                     weight: .semibold,
                     color: data.stale ? white.withAlphaComponent(0.62) : white, mono: true)
            }
            if showsResetCountdown, let reset = data.weekReset {
                let countdown = Self.compactResetText(reset)
                rightText(countdown.0, right: right, y: 22.0, size: 7.4,
                          weight: .medium, color: countdown.1)
            }
        }
        drawStateBadge()
    }

    // 展开点阵的单窗指标：标签在左、点阵数值右对齐、倒计时与点阵轨在下方。
    private func drawExpandedDotWindow(label: String, value: Double?, reset: Date?,
                                       x: CGFloat, right: CGFloat, accent: NSColor) {
        text(label, x: x, y: 1.4, size: 7.0, weight: .semibold,
             color: accent.withAlphaComponent(0.94))
        if showsWindowRemaining {
            drawDotValueRight(percentValue(value), right: right, y: 7.6,
                              pitch: 3.2, dot: 2.0, color: displayColor(value))
            drawDotRail(value, x: x, y: 25.6, count: 12, spacing: 4.8, dot: 1.8)
        }
        if showsResetCountdown, let reset {
            let countdown = Self.compactResetText(reset)
            rightText(countdown.0, right: right, y: 22.6, size: 7.0,
                      weight: .medium, color: countdown.1)
        }
    }

    private enum MirroredSide {
        case left
        case right
    }

    private func drawMirroredMetric(label: String, value: String, color: NSColor,
                                    reset: Date?, edge: CGFloat, side: MirroredSide,
                                    accent: NSColor) {
        let countdown = reset.map { Self.compactResetText($0) }
        switch side {
        case .left:
            rightText(label, right: edge, y: 2.2,
                      size: 7.6, weight: .semibold,
                      color: accent.withAlphaComponent(0.94))
            rightText(value, right: edge, y: 8.1,
                      size: 13.8, weight: .semibold, color: color)
            if let countdown {
                rightText(countdown.0, right: edge, y: 21.8,
                          size: 7.3, weight: .medium, color: countdown.1)
            }
        case .right:
            text(label, x: edge, y: 2.2,
                 size: 7.6, weight: .semibold,
                 color: accent.withAlphaComponent(0.94))
            text(value, x: edge, y: 8.1,
                 size: 13.8, weight: .semibold, color: color)
            if let countdown {
                text(countdown.0, x: edge, y: 21.8,
                     size: 7.3, weight: .medium, color: countdown.1)
            }
        }
    }

    private func focusRow(_ label: String, value: String, x: CGFloat, right: CGFloat,
                          y: CGFloat, valueColor: NSColor) {
        text(label, x: x, y: y + 3.5, size: 9.5, weight: .semibold, color: tertiary)
        text(value, x: x + 23, y: y - 1.5, size: 15, weight: .bold, color: valueColor)
        if let status = statusText {
            rightText(status.0, right: right, y: y + 3,
                      size: 9.5, weight: .medium, color: status.1)
        }
    }

    private func metricRow(_ label: String, value: String, x: CGFloat, right: CGFloat,
                           y: CGFloat, valueColor: NSColor, reset: Date? = nil,
                           showStatus: Bool = false) {
        text(label, x: x, y: y + 2.8, size: 9.2, weight: .semibold, color: tertiary)
        text(value, x: x + 20, y: y - 1.2, size: 13.2, weight: .bold, color: valueColor)
        if showStatus, let status = statusText {
            rightText(status.0, right: right, y: y + 2.2,
                      size: 9, weight: .medium, color: status.1)
        } else if let reset = reset, statusText == nil {
            let countdown = TouchBarProviderCell.resetText(reset)
            let font = NSFont.monospacedDigitSystemFont(ofSize: 13.2, weight: .bold)
            let valueWidth = (value as NSString).size(withAttributes: [.font: font]).width
            text(countdown.0, x: x + 20 + valueWidth + 8, y: y + 2.5,
                 size: 9.8, weight: .medium, color: countdown.1)
        }
    }

    private var providerAccent: NSColor {
        switch provider {
        case .codex:
            return NSColor(calibratedRed: 0.45, green: 0.68, blue: 1.0, alpha: 1)
        case .kimi:
            return NSColor(calibratedRed: 0.23, green: 0.78, blue: 0.96, alpha: 1)
        case .magpie, .qwen:
            return NSColor(calibratedRed: 0.68, green: 0.52, blue: 1.0, alpha: 1)
        case .qianfan:
            return NSColor(calibratedRed: 0.36, green: 0.62, blue: 0.98, alpha: 1)
        case .deepseek:
            return NSColor(calibratedRed: 0.29, green: 0.56, blue: 0.89, alpha: 1)
        }
    }

    private func drawProviderAccent(_ color: NSColor) {
        color.withAlphaComponent(0.64).setFill()
        NSRect(x: 29, y: 5, width: 0.8, height: 20).fill()
    }

    /// Equal-weight rows keep 5H and 7D at the same visual level. Reset times
    /// stay right-aligned so they form a stable scan column as values change.
    private func drawEqualWindowRow(label: String, value: String, color: NSColor,
                                    reset: Date?, x: CGFloat, right: CGFloat, y: CGFloat) {
        text(label, x: x, y: y + 3.2,
             size: 7.6, weight: .semibold, color: providerAccent.withAlphaComponent(0.90))
        text(value, x: x + 21, y: y - 1.7,
             size: 14.4, weight: .semibold, color: color)
        if let reset {
            let countdown = Self.compactResetText(reset)
            rightText(countdown.0, right: right, y: y + 3.2,
                      size: 7.7, weight: .medium, color: countdown.1)
        }
    }

    /// Side-by-side comparison layout. The value remains next to its window
    /// label so the two quota periods read as a pair instead of a mini table.
    private func drawEqualWindowColumn(label: String, value: String, color: NSColor,
                                       reset: Date?, x: CGFloat, accent: NSColor) {
        text(label, x: x, y: 9.2,
             size: 7.6, weight: .semibold, color: accent.withAlphaComponent(0.90))
        text(value, x: x + 19, y: 5.9,
             size: 13.2, weight: .semibold, color: color)
        if let reset {
            let countdown = Self.compactResetText(reset)
            text(countdown.0, x: x + 19, y: 21.0,
                 size: 7.5, weight: .medium, color: countdown.1)
        }
    }

    private func drawStateBadge() {
        let color: NSColor
        if data.attention {
            color = danger
        } else if data.stale {
            color = warning
        } else if data.unavailable {
            color = tertiary
        } else {
            return
        }
        color.withAlphaComponent(0.92).setFill()
        let badgeX = style == .centerpiece ? bounds.midX - 1.2 : bounds.width - 4.5
        let badgeY: CGFloat = style == .centerpiece ? 26.0 : 2.5
        NSBezierPath(ovalIn: NSRect(x: badgeX, y: badgeY,
                                    width: 2.4, height: 2.4)).fill()
    }

    private func logoRect(for provider: TouchBarProviderKind, x: CGFloat) -> NSRect {
        if style == .dotMatrix {
            if bounds.width < 165 {
                return NSRect(x: x, y: 7, width: 16, height: 16)
            }
            return NSRect(x: x, y: 5.5, width: 19, height: 19)
        }
        if style == .focusComplication || style == .dualWindows || style == .dualColumns
            || style == .focusSidecar || style == .focusRail
            || style == .smartFocus || style == .twinInset || style == .touchLens {
            return NSRect(x: x, y: 6, width: 18, height: 18)
        }
        if style == .centerpiece {
            return NSRect(x: bounds.midX - 9, y: 6, width: 18, height: 18)
        }
        // Kimi's supplied mark is a dark circle inside its bitmap. A slightly larger
        // optical box keeps it from looking smaller than Codex and Magpie.
        if provider == .kimi {
            return NSRect(x: x - 1, y: 1, width: 28, height: 28)
        }
        return NSRect(x: x, y: 2, width: 26, height: 26)
    }

    static func resetText(_ reset: Date?, now: Date = Date()) -> (String, NSColor) {
        guard let reset else { return ("—", NSColor(calibratedWhite: 0.57, alpha: 1)) }
        let seconds = Int(reset.timeIntervalSince(now))
        guard seconds > 0 else {
            return (L("resetting", "重置中"), NSColor.systemYellow)
        }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        let value: String
        if days > 0 {
            value = L("\(days)d \(hours)h", "\(days)天\(hours)时")
        } else if hours > 0 {
            value = L("\(hours)h \(minutes)m", "\(hours)时\(minutes)分")
        } else {
            value = L("\(minutes)m", "\(minutes)分")
        }
        let color = seconds < 1_800 ? NSColor.systemYellow : NSColor(calibratedWhite: 0.68, alpha: 1)
        return (value, color)
    }

    /// Touch Bar's two-line layout uses a compact duration so worst-case values
    /// (`99.9%` plus a week of reset time) remain visually separated at 120pt.
    static func compactResetText(_ reset: Date?, now: Date = Date()) -> (String, NSColor) {
        guard let reset else { return ("—", NSColor(calibratedWhite: 0.57, alpha: 1)) }
        let seconds = Int(reset.timeIntervalSince(now))
        guard seconds > 0 else {
            return ("0m", NSColor.systemYellow)
        }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        let value: String
        if days > 0 {
            value = "\(days)d\(hours)h"
        } else if hours > 0 {
            value = "\(hours)h\(minutes)m"
        } else {
            value = "\(minutes)m"
        }
        let color = seconds < 1_800 ? NSColor.systemYellow : NSColor(calibratedWhite: 0.68, alpha: 1)
        return (value, color)
    }

    private var splitRuleCaption: String {
        switch provider {
        case .codex: return "CODEX"
        case .kimi: return "KIMI CODE"
        case .magpie, .qwen: return "QWEN · TP"
        case .qianfan: return "QIANFAN · TP"
        case .deepseek: return "DEEPSEEK"
        }
    }

    private var focusCaption: String {
        let name = providerCaption
        if data.unavailable { return name + " ×" }
        if data.stale { return name + " · 旧" }
        if data.attention { return name + " ·!" }
        return name
    }

    private var providerCaption: String {
        switch provider {
        case .codex: return "CODEX"
        case .kimi: return "KIMI"
        case .magpie: return "MAGPIE"
        case .qwen: return "QWEN"
        case .qianfan: return "QIANFAN"
        case .deepseek: return "DEEPSEEK"
        }
    }

    private var statusColorForCaption: NSColor {
        if data.attention { return danger }
        if data.stale { return warning.withAlphaComponent(0.88) }
        if data.unavailable { return tertiary }
        return tertiary
    }

    private func displayColor(_ value: Double?) -> NSColor {
        let color = statusColor(value)
        return data.stale ? color.withAlphaComponent(0.62) : color
    }

    private func statusColor(_ value: Double?) -> NSColor {
        guard let value, value.isFinite else { return secondary }
        if value > 50 { return white }
        if value > 20 { return warning }
        return danger
    }

    private var statusText: (String, NSColor)? {
        if data.unavailable { return (L("No data", "无数据"), secondary) }
        if data.attention { return (L("Needs attention", "待处理"), danger) }
        if data.stale { return (L("Stale", "旧"), warning) }
        return nil
    }

    private func percentValue(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        let clamped = min(100, max(0, value))
        if abs(clamped.rounded() - clamped) < 0.05 {
            return "\(Int(clamped.rounded()))%"
        }
        return String(format: "%.1f%%", clamped)
    }

    private func tokenValue(_ value: Int64?) -> String {
        guard let value, value >= 0 else { return "—" }
        let amount = Double(value)
        if amount >= 99_995_000 {
            return String(format: "%.1f亿", amount / 100_000_000)
        }
        if amount >= 999_995 {
            return String(format: "%.0f万", amount / 10_000)
        }
        if amount >= 1_000 {
            return String(format: "%.1fK", amount / 1_000)
        }
        return String(value)
    }

    private func text(_ value: String, x: CGFloat, y: CGFloat, size: CGFloat,
                      weight: NSFont.Weight, color: NSColor, mono: Bool = false) {
        (value as NSString).draw(
            at: NSPoint(x: x, y: y),
            withAttributes: [
                .font: mono
                    ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
                    : NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight),
                .foregroundColor: color,
            ]
        )
    }

    private func rightText(_ value: String, right: CGFloat, y: CGFloat,
                           size: CGFloat, weight: NSFont.Weight, color: NSColor,
                           mono: Bool = false) {
        let font = mono
            ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
            : NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        let width = (value as NSString).size(withAttributes: [.font: font]).width
        text(value, x: max(0, right - width), y: y, size: size, weight: weight,
             color: color, mono: mono)
    }

    private func updateAccessibilityDescription() {
        let values: String
        switch provider {
        case .codex:
            values = windowAccessibilityValues()
        case .kimi:
            values = windowAccessibilityValues()
        case .magpie:
            values = L("All providers today \(tokenValue(data.todayTokens))",
                       "全部供应商今日\(tokenValue(data.todayTokens))")
        case .qwen:
            values = planAccessibilityValues(name: L("Qwen Token Plan", "千问 Token Plan"))
        case .qianfan:
            values = planAccessibilityValues(name: L("QianFan Token Plan", "千帆 Token Plan"))
        case .deepseek:
            values = planAccessibilityValues(name: L("DeepSeek balance", "DeepSeek 余额"))
        }
        let status = data.unavailable ? L(", unavailable", "，暂无数据")
            : data.stale ? L(", stale", "，数据已旧") : ""
        let attention = data.attention ? L(", needs attention", "，等待处理") : ""
        setAccessibilityValue(values + status + attention)
    }

    /// 辅助功能也遵守指标开关：隐藏的额度不能仍被 VoiceOver 读出来。
    private func windowAccessibilityValues() -> String {
        var parts: [String] = []
        if showsWindowRemaining {
            parts.append(L("5 hours \(percentValue(data.fiveHour)); 7 days \(percentValue(data.week))",
                           "5小时剩余\(percentValue(data.fiveHour))；7天剩余\(percentValue(data.week))"))
        }
        if showsTodayTokens {
            parts.append(L("today \(tokenValue(data.todayTokens))", "今日\(tokenValue(data.todayTokens))"))
        }
        if showsResetCountdown {
            parts.append(L("5 hours resets in \(Self.resetText(data.fiveHourReset).0); 7 days resets in \(Self.resetText(data.weekReset).0)",
                           "5小时\(Self.resetText(data.fiveHourReset).0)后重置；7天\(Self.resetText(data.weekReset).0)后重置"))
        }
        return parts.joined(separator: L("; ", "；"))
    }

    private func planAccessibilityValues(name: String) -> String {
        var parts: [String] = [name]
        if showsWindowRemaining { parts.append(planDisplayValue) }
        if showsTodayTokens {
            parts.append(L("today \(tokenValue(data.todayTokens))", "今日\(tokenValue(data.todayTokens))"))
        }
        if showsResetCountdown {
            parts.append(L("resets in \(Self.resetText(data.weekReset).0)",
                           "\(Self.resetText(data.weekReset).0)后重置"))
        }
        return parts.joined(separator: L("; ", "；"))
    }

    private static func primaryValue(provider: TouchBarProviderKind,
                                     data: TouchBarTrioProviderData) -> Double? {
        switch provider {
        case .codex, .kimi:
            return data.week
        case .magpie, .qwen, .qianfan, .deepseek:
            return data.tokenPlan
        }
    }

    private func beginHeroTransition() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        heroTransitionStartedAt = Date.timeIntervalSinceReferenceDate
        heroTransitionTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            let elapsed = Date.timeIntervalSinceReferenceDate
                - (self.heroTransitionStartedAt ?? 0)
            if elapsed >= 0.24 {
                self.heroTransitionStartedAt = nil
                self.heroTransitionTimer = nil
                timer.invalidate()
            }
            self.needsDisplay = true
        }
        heroTransitionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func heroTransitionLift() -> CGFloat {
        guard let started = heroTransitionStartedAt else { return 0 }
        let progress = min(1, max(0, (Date.timeIntervalSinceReferenceDate - started) / 0.24))
        return CGFloat(sin(progress * .pi) * 0.55)
    }

    private var accessibilityActionDescription: String {
        switch provider {
        case .codex:
            return L("Open Codex", "打开 Codex")
        case .kimi:
            return L("Refresh Kimi Code quota", "刷新 Kimi Code 额度")
        case .magpie, .qwen:
            return L("Refresh Magpie and Token Plan data", "刷新 Magpie 与 Token Plan 数据")
        case .qianfan:
            return L("Refresh QianFan quota", "刷新千帆额度")
        case .deepseek:
            return L("Refresh DeepSeek balance", "刷新 DeepSeek 余额")
        }
    }
}
