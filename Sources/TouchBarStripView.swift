import AppKit

/// 生产 Touch Bar 只保留已经验收的 Dot Matrix。
enum TouchBarTheme {
    static let current: TouchBarTrioStyle = .dotMatrix
}

/// 一次刷新周期里所有区域的原始数据。AppDelegate 每次刷新只装配一次，
/// Touch Bar 与菜单栏共用同一份，避免各区域各算一遍导致口径漂移。
/// 这里只搬运已经解析好的读数：额度计算仍留在各自的 provider / resolver 里。
struct StripFeed {
    /// Codex 订阅窗口：装配好的读数，不依赖 main.swift 的 QuotaService，
    /// 面板预览与 Touch Bar 共用同一份，口径不会漂移。
    var codex: CodexLaneData?
    var kimi: MagpieQuota?
    var kimiTodayTokens: Int64?
    /// 千问 Token Plan：官网 Cookie 与 Magpie 的统一选择结果。
    var qwen: QwenRemainingChoice = QwenRemainingChoice(percent: nil, stale: false, source: .none)
    var qwenTodayTokens: Int64?
    var qianfan: MagpieQuota?
    var qianfanTodayTokens: Int64?
    /// Magpie 聚合栏只展示全部供应商今日用量；Token Plan 归属 Qwen 栏。
    var magpie = MagpieLiveTouchBarView.Data()
    /// DeepSeek 余额：已格式化的货币串（¥10.74）。余额不换算成百分比。
    var deepSeekBalance: String?
    var deepSeekTodayTokens: Int64?
    var deepSeekStale = false
    var magpieStale = false

    /// 各栏位的最终绘制数据。套餐/余额类走 plan 形态，订阅类走 5H/7D 双窗口。
    func data(for provider: TouchBarProviderKind) -> TouchBarTrioProviderData {
        switch provider {
        case .codex:
            return TouchBarTrioProviderData(
                fiveHour: codex?.fiveHour,
                week: codex?.week,
                fiveHourReset: codex?.fiveHourReset,
                weekReset: codex?.weekReset,
                stale: codex?.stale == true,
                unavailable: codex == nil || codex?.unavailable == true,
                attention: codex?.attention == true
            )
        case .kimi:
            return TouchBarTrioProviderData(
                fiveHour: TouchBarTrioView.percent("5 hours", from: kimi),
                week: TouchBarTrioView.percent("7 days", from: kimi),
                fiveHourReset: kimi?.window(named: "5 hours")?.resetsAt,
                weekReset: kimi?.window(named: "7 days")?.resetsAt,
                todayTokens: kimiTodayTokens,
                stale: kimi != nil && (magpieStale || kimi?.error != nil),
                unavailable: !(kimi?.hasQuotaWindows ?? false) && kimiTodayTokens == nil
            )
        case .magpie:
            return TouchBarTrioProviderData(
                tokenPlan: magpie.remainingPercent,
                todayTokens: magpie.todayTokens,
                stale: magpie.stale,
                unavailable: magpie.remainingPercent == nil && magpie.todayTokens == nil
            )
        case .qwen:
            return TouchBarTrioProviderData(
                tokenPlan: qwen.percent,
                todayTokens: qwenTodayTokens,
                stale: qwen.stale,
                unavailable: qwen.percent == nil && qwenTodayTokens == nil
            )
        case .qianfan:
            // 千帆主窗口是「月套餐 credits」，上游给的是真实 remaining，不猜。
            let month = qianfan?.window(named: "Month")
            let monthPercent: Double?
            if let remaining = month?.remaining, remaining.isFinite {
                monthPercent = min(100, max(0, remaining))
            } else {
                monthPercent = nil
            }
            return TouchBarTrioProviderData(
                weekReset: month?.resetsAt,
                tokenPlan: monthPercent,
                todayTokens: qianfanTodayTokens,
                stale: qianfan != nil && magpieStale,
                unavailable: !(qianfan?.isUsable ?? false) && qianfanTodayTokens == nil
            )
        case .deepseek:
            // 余额是货币量，直接作为主指标文本；没有阈值语义，也不画百分比。
            return TouchBarTrioProviderData(
                planDisplay: deepSeekBalance,
                todayTokens: deepSeekTodayTokens,
                stale: deepSeekStale,
                unavailable: deepSeekBalance == nil && deepSeekTodayTokens == nil
            )
        }
    }
}

/// 配置驱动的 Touch Bar 栏位容器：栏位数量、顺序由 DisplayConfig 决定。
/// 与固定三栏的 TouchBarTrioView 共用同一套 cell 绘制与 Touch Lens 交互，
/// 布局算法泛化为 N 栏：均分；专注时一栏放大、其余均分剩余宽度。
final class TouchBarStripView: NSView {
    /// 单栏参考宽度：三家以内与线上 Touch Lens 完全一致的 200pt 手感。
    static let laneWidth: CGFloat = 200
    /// 线上已验证的安全宽度：系统模态栏会为关闭按钮预留空间，600pt 时
    /// Magpie 的完整百分比仍然可见（与 TouchBarTrioView.viewWidth 同口径）。
    static let maxWidth: CGFloat = 600
    /// 不含关闭按钮时的硬件可用上限；只在栏位极多时作为绝对天花板。
    static let hardMaxWidth: CGFloat = 685
    /// 六家时硬件安全宽度内每栏 104pt；窄栏由 cell 改用紧凑排布。
    static let minLaneWidth: CGFloat = 104
    /// 专注态下，未选中的栏位仍需保留可辨认的最小宽度。两家时 160pt
    /// 能看出另一家仍在，但不会把重点栏位挤成和普通态一样宽。
    static let minCompactFocusWidth: CGFloat = 160
    static let viewHeight: CGFloat = 30

    private(set) var providers: [TouchBarProviderKind] = []
    private(set) var cells: [TouchBarProviderCell] = []

    var style: TouchBarTrioStyle = .dotMatrix {
        didSet {
            for (index, cell) in cells.enumerated() {
                cell.style = style
                cell.showsLeadingDivider = index > 0 && style == .dotMatrix
                cell.isFocused = cell.provider == focusedProvider
            }
            needsLayout = true
        }
    }

    private(set) var focusedProvider: TouchBarProviderKind? {
        didSet { needsLayout = true }
    }
    private(set) var pinnedProvider: TouchBarProviderKind?

    var onTapProvider: ((TouchBarProviderKind) -> Void)?

    init(providers: [TouchBarProviderKind], style: TouchBarTrioStyle = .dotMatrix) {
        self.style = style
        super.init(frame: .zero)
        setAccessibilityElement(false)
        setProviders(providers, animated: false)
        refreshMetricVisibility()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 栏位清单变化时重建 cell；数据与专注状态尽量保留。
    func setProviders(_ next: [TouchBarProviderKind], animated: Bool) {
        guard next != providers else { return }
        let previousData = Dictionary(uniqueKeysWithValues: zip(providers, cells).map { ($0, $1.data) })
        let previousMetrics = Dictionary(uniqueKeysWithValues: zip(providers, cells).map {
            ($0, $1.visibleMetrics)
        })
        let previousTap = onTapProvider
        for cell in cells { cell.removeFromSuperview() }
        providers = next
        cells = next.enumerated().map { index, provider in
            let cell = TouchBarProviderCell(provider: provider, style: style)
            cell.showsLeadingDivider = index > 0 && style == .dotMatrix
            if let data = previousData[provider] { cell.data = data }
            if let metrics = previousMetrics[provider] { cell.visibleMetrics = metrics }
            cell.onFocusChange = { [weak self] focused in
                guard let self, self.style.usesLensInteraction else { return }
                self.setFocusedProvider(focused ? provider : self.pinnedProvider, animated: true)
            }
            cell.onPersistentTap = { [weak self] in
                guard let self, self.style.usesLensInteraction else { return false }
                return self.togglePinnedProvider(provider, animated: true)
            }
            cell.onTap = { [weak self] in self?.onTapProvider?(provider) }
            addSubview(cell)
            return cell
        }
        // 某些 NSViewRepresentable / Touch Bar 生命周期会先重建 cells，
        // 再恢复外部 action；这里显式保活，避免重建后点击失效。
        onTapProvider = previousTap
        if let focusedProvider, !next.contains(focusedProvider) {
            self.focusedProvider = nil
            pinnedProvider = nil
        }
        invalidateIntrinsicContentSize()
        needsLayout = true
        refreshMetricVisibility()
    }

    /// 1–3 家保持 200pt/栏；4 家起按可读最小宽度铺开，最高 624pt。
    /// 隐藏供应商后剩余栏位自动铺满，不会在 Touch Bar 上留下空槽。
    var preferredWidth: CGFloat {
        Self.stripWidth(for: providers.count)
    }

    /// 配置决定可见内容；单栏设计夹具默认仍显示该供应商的全部真实指标。
    func refreshMetricVisibility() {
        for cell in cells {
            let configured = DisplayConfig.shared.metrics(cell.provider.configID, .touchBar)
            cell.visibleMetrics = configured.isEmpty
                ? Set(cell.provider.availableMetrics) : Set(configured)
        }
    }

    static func stripWidth(for count: Int) -> CGFloat {
        count <= 0 ? 0 : count <= 3
            ? CGFloat(max(count, 1)) * laneWidth
            : min(hardMaxWidth, max(maxWidth, CGFloat(count) * minLaneWidth))
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var intrinsicContentSize: NSSize {
        NSSize(width: preferredWidth, height: Self.viewHeight)
    }

    override func layout() {
        super.layout()
        let width = bounds.width > 0 ? bounds.width : preferredWidth
        let height = bounds.height > 0 ? bounds.height : Self.viewHeight
        for (cell, frame) in zip(cells, targetFrames(focused: focusedProvider,
                                                     width: width, height: height)) {
            cell.frame = frame
            cell.isFocused = cell.provider == focusedProvider
        }
    }

    func setFocusedProvider(_ provider: TouchBarProviderKind?, animated: Bool) {
        guard focusedProvider != provider else { return }
        focusedProvider = provider
        for cell in cells {
            cell.isFocused = cell.provider == provider
        }
        needsLayout = true
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        needsLayout = false
        let width = bounds.width > 0 ? bounds.width : preferredWidth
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

    func setPinnedProvider(_ provider: TouchBarProviderKind?, animated: Bool) {
        pinnedProvider = provider
        setFocusedProvider(provider, animated: animated)
    }

    @discardableResult
    func togglePinnedProvider(_ provider: TouchBarProviderKind, animated: Bool) -> Bool {
        if pinnedProvider == provider {
            setPinnedProvider(nil, animated: animated)
            return true
        }
        setPinnedProvider(provider, animated: animated)
        return false
    }

    func cell(for provider: TouchBarProviderKind) -> TouchBarProviderCell? {
        cells.first { $0.provider == provider }
    }

    func update(_ provider: TouchBarProviderKind, data: TouchBarTrioProviderData) {
        cell(for: provider)?.data = data
    }

    /// 一次性喂给全部栏位；数据里没有的栏位保持上一次读数（provider 内部标 stale）。
    func update(_ feed: StripFeed) {
        for cell in cells {
            cell.data = feed.data(for: cell.provider)
        }
    }

    /// 供显示预览/测试同步同一份配置；生产重建也会走这里。
    func setVisibleMetrics(_ provider: TouchBarProviderKind, _ metrics: Set<ProviderMetric>) {
        cell(for: provider)?.visibleMetrics = metrics
    }

    func cell(at point: NSPoint) -> TouchBarProviderCell? {
        cells.first { $0.frame.contains(point) }
    }

    @discardableResult
    func refreshCountdowns() -> Int {
        for cell in cells { cell.needsDisplay = true }
        return cells.count
    }

    private func targetFrames(focused: TouchBarProviderKind?, width: CGFloat,
                              height: CGFloat) -> [NSRect] {
        let count = max(cells.count, 1)
        if count == 1 {
            return [NSRect(x: 0, y: 0, width: width, height: height)]
        }
        guard let focused,
              let focusedIndex = cells.firstIndex(where: { $0.provider == focused }),
              count > 1
        else {
            let lane = width / CGFloat(count)
            return cells.indices.map {
                NSRect(x: CGFloat($0) * lane, y: 0, width: lane, height: height)
            }
        }

        // 不能只按 width/2 计算：六家时会留下 65pt 的不可读栏位。
        // 先给每个非焦点栏位留出可读宽度，再把剩余空间交给焦点栏位。
        let regularWidth = width / CGFloat(count)
        let compactMinimum = count == 2 ? Self.minCompactFocusWidth : Self.minLaneWidth
        let maximumFocusWidth = width - compactMinimum * CGFloat(count - 1)
        let focusWidth = min(300, max(regularWidth, maximumFocusWidth))
        let compactWidth = (width - focusWidth) / CGFloat(count - 1)
        var frames: [NSRect] = []
        var x: CGFloat = 0
        for index in cells.indices {
            let lane = index == focusedIndex ? focusWidth : compactWidth
            frames.append(NSRect(x: x, y: 0, width: lane, height: height))
            x += lane
        }
        return frames
    }
}

extension TouchBarProviderKind {
    init?(configID: String) {
        switch configID {
        case "codex": self = .codex
        case "kimi": self = .kimi
        case "magpie": self = .magpie
        case "qwen": self = .qwen
        case "qianfan": self = .qianfan
        case "deepseek": self = .deepseek
        default: return nil
        }
    }
}
