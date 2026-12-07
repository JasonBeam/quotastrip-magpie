import AppKit

// 配置驱动 Touch Bar 栏位（TouchBarStripView + StripFeed）的夹具测试与渲染入口。
// 数据全部是固定夹具：不触网、不读钥匙串，与真实运行数据明确区分。

let app = NSApplication.shared
app.appearance = NSAppearance(named: .darkAqua)

var checks = 0
func expect(_ condition: @autoclosure () -> Bool, _ name: String) {
    checks += 1
    if !condition() {
        print("FAIL: \(name)")
        exit(1)
    }
}

func windows(_ five: Double?, _ week: Double?,
             fiveReset: TimeInterval = 4_960, weekReset: TimeInterval = 266_400,
             stale: Bool = false, unavailable: Bool = false) -> MagpieQuota {
    var quotaWindows: [MagpieWindow] = []
    if let five {
        quotaWindows.append(MagpieWindow(
            name: "5 hours", used: 100 - five, remaining: five,
            resetsAt: Date().addingTimeInterval(fiveReset), display: nil, lane: nil))
    }
    if let week {
        quotaWindows.append(MagpieWindow(
            name: "7 days", used: 100 - week, remaining: week,
            resetsAt: Date().addingTimeInterval(weekReset), display: nil, lane: nil))
    }
    return MagpieQuota(provider: "fixture", name: "Fixture", kind: "plan", plan: "", user: "",
                       windows: quotaWindows, balance: nil, readAt: Date(),
                       resetsCount: 0, error: unavailable ? "fixture offline" : nil,
                       lastServedAt: nil)
}

func codexLane(_ five: Double?, _ week: Double?, stale: Bool = false) -> CodexLaneData? {
    guard let five, let week else { return nil }
    return CodexLaneData(
        fiveHour: five, week: week,
        fiveHourReset: Date().addingTimeInterval(4_960),
        weekReset: Date().addingTimeInterval(266_400),
        stale: stale, unavailable: false, attention: false)
}

func magpieData(_ percent: Double?, _ today: Int64?, stale: Bool = false) -> MagpieLiveTouchBarView.Data {
    var value = MagpieLiveTouchBarView.Data()
    value.remainingPercent = percent
    value.todayTokens = today
    value.stale = stale
    return value
}

func qianfanQuota(_ remaining: Double?) -> MagpieQuota? {
    guard let remaining else { return nil }
    return MagpieQuota(provider: "qianfan", name: "QianFan", kind: "plan", plan: "Token Plan",
                       user: "", windows: [
                        MagpieWindow(name: "Month", used: 100 - remaining, remaining: remaining,
                                     resetsAt: Date().addingTimeInterval(1_987_200),
                                     display: nil, lane: nil)
                       ], balance: nil, readAt: Date(), resetsCount: 0, error: nil, lastServedAt: nil)
}

enum Scene {
    case normal
    case low
    case depleted
    case offline
    case loading
    case extreme

    var title: String {
        switch self {
        case .normal: return "Normal"
        case .low: return "Low / warning"
        case .depleted: return "Depleted / 0%"
        case .offline: return "Offline / stale"
        case .loading: return "Loading / unavailable"
        case .extreme: return "Extreme digits"
        }
    }

    var slug: String {
        title.lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "/", with: "")
    }

    func feed(_ kinds: [TouchBarProviderKind]) -> StripFeed {
        var feed = StripFeed()
        switch self {
        case .normal:
            feed.codex = codexLane(64, 29)
            feed.kimi = windows(100, 88)
            feed.kimiTodayTokens = 38_240_000
            feed.magpie = magpieData(70.6, 610_000_000)
            feed.qwen = QwenRemainingChoice(percent: 82.5, stale: false, source: .magpie)
            feed.qwenTodayTokens = 37_625_909
            feed.qianfan = qianfanQuota(70.6)
            feed.qianfanTodayTokens = 12_345_678
            feed.deepSeekBalance = "¥10.74"
            feed.deepSeekTodayTokens = 4_567_890
        case .low:
            feed.codex = codexLane(9, 4)
            feed.kimi = windows(17, 5)
            feed.magpie = magpieData(6, 812_000_000)
            feed.qwen = QwenRemainingChoice(percent: 3, stale: false, source: .magpie)
            feed.qwenTodayTokens = 998_000_000
            feed.qianfan = qianfanQuota(2)
            feed.qianfanTodayTokens = 999_999_999
            feed.deepSeekBalance = "¥0.41"
            feed.deepSeekTodayTokens = 99_999_999
        case .depleted:
            feed.codex = codexLane(0, 0)
            feed.kimi = windows(0, 0)
            feed.kimiTodayTokens = 0
            feed.magpie = magpieData(0, 1_234_000_000)
            feed.qwen = QwenRemainingChoice(percent: 0, stale: false, source: .magpie)
            feed.qwenTodayTokens = 2_000_000_000
            feed.qianfan = qianfanQuota(0)
            feed.qianfanTodayTokens = 0
            feed.deepSeekBalance = "¥0.00"
            feed.deepSeekTodayTokens = 0
        case .offline:
            feed.codex = codexLane(22, 61, stale: true)
            feed.kimi = windows(45, 70, stale: true)
            feed.magpie = magpieData(38, nil, stale: true)
            feed.qwen = QwenRemainingChoice(percent: 55, stale: true, source: .cookie)
            feed.qianfan = qianfanQuota(44)
            feed.magpieStale = true
            feed.deepSeekBalance = "¥7.30"
            feed.deepSeekStale = true
        case .loading:
            feed.codex = nil
            feed.kimi = windows(nil, nil, unavailable: true)
            feed.magpie = magpieData(nil, nil)
            feed.qwen = QwenRemainingChoice(percent: nil, stale: false, source: .none)
            feed.qianfan = nil
            feed.deepSeekBalance = nil
        case .extreme:
            feed.codex = codexLane(99.9, 99.9)
            feed.kimi = windows(99.9, 99.9, fiveReset: 7 * 86_400 + 23 * 3_600,
                                weekReset: 7 * 86_400 + 23 * 3_600)
            feed.magpie = magpieData(99.9, 999_999_999)
            feed.qwen = QwenRemainingChoice(percent: 99.9, stale: false, source: .magpie)
            feed.qwenTodayTokens = 12_345_678_900
            feed.qianfan = qianfanQuota(99.9)
            feed.qianfanTodayTokens = 1_234_567_890
            feed.deepSeekBalance = "¥123456.78"
            feed.deepSeekTodayTokens = 999_999_999_999
        }
        return feed
    }
}

let allKinds: [TouchBarProviderKind] = [.codex, .kimi, .magpie, .qwen, .qianfan, .deepseek]
let layouts: [(String, [TouchBarProviderKind])] = [
    ("1-codex", [.codex]),
    ("2-codex-kimi", [.codex, .kimi]),
    ("3-shipping", [.codex, .kimi, .magpie]),
    ("3-current", [.codex, .qianfan, .qwen]),
    ("3-hardware-order", [.codex, .qianfan, .kimi]),
    ("3-unit-types", [.magpie, .qwen, .deepseek]),
    ("5-multi", [.codex, .kimi, .magpie, .qianfan, .deepseek]),
    ("6-all", allKinds),
]

func blank(_ size: NSSize, scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
        pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.black.setFill()
    NSRect(origin: .zero, size: size).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func render(_ view: NSView, scale: CGFloat) -> NSBitmapImageRep {
    let rep = blank(view.bounds.size, scale: scale)
    guard let piece = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return rep }
    view.cacheDisplay(in: view.bounds, to: piece)
    let source = NSImage(size: view.bounds.size)
    source.addRepresentation(piece)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    source.draw(in: view.bounds, from: .zero, operation: .sourceOver, fraction: 1,
                respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func image(_ rep: NSBitmapImageRep) -> NSImage {
    let result = NSImage(size: rep.size)
    result.addRepresentation(rep)
    return result
}

func makeStrip(_ kinds: [TouchBarProviderKind], _ scene: Scene) -> TouchBarStripView {
    let view = TouchBarStripView(providers: kinds, style: .dotMatrix)
    view.frame = NSRect(x: 0, y: 0, width: view.preferredWidth,
                        height: TouchBarStripView.viewHeight)
    view.update(scene.feed(kinds))
    view.layoutSubtreeIfNeeded()
    return view
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

// ---- 行为断言 ----
let trio = makeStrip([.codex, .kimi, .magpie], .normal)
expect(abs(trio.preferredWidth - 600) < 0.01, "三家栏位宽度与线上完全一致（600pt）")
expect(trio.cells.count == 3, "三家栏位有三个 cell")
expect(abs(trio.cells[0].frame.width - 200) < 0.01, "每家 200pt 等宽")
expect(TouchBarStripView.stripWidth(for: 0) == 0, "全部隐藏时不保留空白 Touch Bar item")

let single = makeStrip([.codex], .normal)
expect(abs(single.preferredWidth - 200) < 0.01, "单家栏位 200pt")

let two = makeStrip([.codex, .kimi], .normal)
two.setFocusedProvider(.codex, animated: false)
two.frame = NSRect(x: 0, y: 0, width: two.preferredWidth,
                   height: TouchBarStripView.viewHeight)
two.layoutSubtreeIfNeeded()
expect(abs(two.cells[0].frame.width - 240) < 0.01
       && abs(two.cells[1].frame.width - 160) < 0.01,
       "两家专注时仍给未选中供应商 160pt 可辨认宽度")

let six = makeStrip(allKinds, .normal)
expect(six.preferredWidth <= TouchBarStripView.hardMaxWidth + 0.01, "六家不超过硬件可用上限")
expect(six.cells.allSatisfy { $0.frame.width >= TouchBarStripView.minLaneWidth - 0.01 },
       "每家不低于最小可读宽度")
expect(abs(six.cells.reduce(0) { $0 + $1.frame.width } - six.preferredWidth) < 0.01,
       "栏位宽度之和等于整条宽度（无空隙、无重叠）")

let hidden = makeStrip([.codex, .kimi, .magpie, .qianfan], .normal)
hidden.setProviders([.codex, .magpie, .qianfan], animated: false)
hidden.frame = NSRect(x: 0, y: 0, width: hidden.preferredWidth,
                      height: TouchBarStripView.viewHeight)
hidden.layoutSubtreeIfNeeded()
expect(hidden.preferredWidth == 600, "隐藏一家后宽度回到 600pt，不留下空槽")
expect(hidden.cells.count == 3 && hidden.cells.allSatisfy { abs($0.frame.width - 200) < 0.01 },
       "隐藏后剩余三家均分 Touch Bar")

var tappedProvider: TouchBarProviderKind?
hidden.setProviders([.codex, .qianfan], animated: false)
hidden.onTapProvider = { tappedProvider = $0 }
hidden.cell(for: .codex)?.accessibilityPerformPress()
expect(hidden.pinnedProvider == .codex && tappedProvider == .codex,
       "重建栏位后第一次点击展开并执行供应商动作")
hidden.cell(for: .codex)?.accessibilityPerformPress()
expect(hidden.pinnedProvider == nil && tappedProvider == .codex,
       "再次点击同一供应商收起且不重复执行动作")

let lens = TouchBarStripView(providers: [.codex, .kimi, .magpie], style: .touchLens)
lens.frame = NSRect(x: 0, y: 0, width: lens.preferredWidth,
                    height: TouchBarStripView.viewHeight)
lens.layoutSubtreeIfNeeded()
lens.cell(for: .codex)?.accessibilityPerformPress()
lens.layoutSubtreeIfNeeded()
expect(lens.focusedProvider == .codex && lens.pinnedProvider == .codex,
       "生产 Touch Lens 点击同时提交焦点和固定状态")
expect(abs(lens.cell(for: .codex)!.frame.width - 300) < 0.01,
       "生产 Touch Lens 焦点栏实际扩到 300pt")
expect(lens.cell(for: .codex)!.isFocused, "生产 Touch Lens 子视图同步焦点用于绘制")
lens.style = .dotMatrix
lens.layoutSubtreeIfNeeded()
expect(lens.cell(for: .codex)!.isFocused && lens.focusedProvider == .codex,
       "主题切换保留并重新应用当前焦点")
lens.cell(for: .kimi)?.accessibilityPerformPress()
lens.layoutSubtreeIfNeeded()
expect(lens.focusedProvider == .kimi && lens.pinnedProvider == .kimi,
       "生产栏位切换另一家时焦点跟着移动")
expect(abs(lens.cell(for: .kimi)!.frame.width - 300) < 0.01,
       "生产栏位新的焦点实际扩到 300pt")
lens.cell(for: .kimi)?.accessibilityPerformPress()
lens.layoutSubtreeIfNeeded()
expect(lens.focusedProvider == nil && lens.pinnedProvider == nil,
       "生产栏位再次点击收起")
expect(lens.cells.allSatisfy { abs($0.frame.width - 200) < 0.01 },
       "生产栏位收起后恢复三等分")

let rebuilt = makeStrip([.codex, .kimi, .magpie], .normal)
rebuilt.setProviders([.kimi, .magpie, .codex], animated: false)
rebuilt.frame = NSRect(x: 0, y: 0, width: rebuilt.preferredWidth,
                       height: TouchBarStripView.viewHeight)
rebuilt.layoutSubtreeIfNeeded()
expect(rebuilt.cells.map(\.provider) == [.kimi, .magpie, .codex], "重新排序生效")
expect(rebuilt.cell(for: .codex)?.data.fiveHour == 64, "重排后 Codex 读数保留")
expect(rebuilt.cell(for: .magpie)?.data.todayTokens == 610_000_000, "重排后 Magpie 今日 token 保留")

six.setFocusedProvider(.codex, animated: false)
six.frame = NSRect(x: 0, y: 0, width: six.preferredWidth, height: TouchBarStripView.viewHeight)
six.layoutSubtreeIfNeeded()
expect(six.cells[0].frame.width >= TouchBarStripView.minLaneWidth - 0.01,
       "六家专注栏不会压到不可读宽度")
expect(six.cells.dropFirst().allSatisfy {
    abs($0.frame.width - TouchBarStripView.minLaneWidth) < 0.01
}, "六家非焦点栏位不低于 104pt 可读下限")
expect(six.cells[0].frame.maxX <= six.cells[1].frame.minX + 0.01, "专注栏与下一栏不重叠")

// 余额类绝不伪造百分比；套餐类只用上游真实 remaining。
let normalFeed = Scene.normal.feed([.deepseek])
expect(normalFeed.data(for: .deepseek).planDisplay == "¥10.74", "DeepSeek 主指标是货币额")
expect(normalFeed.data(for: .deepseek).tokenPlan == nil, "DeepSeek 不换算百分比")
expect(normalFeed.data(for: .qianfan).tokenPlan != nil, "千帆用真实月套餐 remaining")
expect(normalFeed.data(for: .kimi).weekReset != nil, "Kimi 7D 带重置时刻")
expect(normalFeed.data(for: .kimi).todayTokens == 38_240_000, "Kimi 使用同一份今日 Token 数据")
expect(Scene.depleted.feed([]).data(for: .kimi).todayTokens == 0
       && Scene.loading.feed([]).data(for: .kimi).todayTokens == nil,
       "Kimi 今日 Token 保留真实零值并区分暂无数据")
expect(normalFeed.data(for: .qwen).tokenPlan == 82.5, "千问栏位用 Magpie 为主源的选择结果")
expect(normalFeed.data(for: .qwen).todayTokens == 37_625_909, "千问栏位今日 token 走 provider=qwen 口径")
expect(normalFeed.data(for: .qianfan).todayTokens == 12_345_678, "千帆栏位今日 token 走 provider=qianfan 口径")
expect(six.cell(for: .codex)?.dataShape == .windows
       && six.cell(for: .kimi)?.dataShape == .windows,
       "Codex/Kimi 使用双窗口数据形态")
expect(six.cell(for: .qwen)?.dataShape == .tokenPlan
       && six.cell(for: .qianfan)?.dataShape == .tokenPlan,
       "千问/千帆使用套餐主读数形态")
expect(six.cell(for: .magpie)?.dataShape == .aggregate,
       "Magpie 使用全局今日用量形态")
expect(six.cell(for: .deepseek)?.dataShape == .balance,
       "DeepSeek 使用货币余额形态")
expect(Scene.loading.feed([]).data(for: .codex).unavailable, "Codex 无服务时标不可用")
expect(Scene.loading.feed([]).data(for: .deepseek).planDisplay == nil, "DeepSeek 无余额时不编数字")

// ---- 渲染：每家布局 × 每个状态（1x + 2x）----
var layoutRows: [(String, NSBitmapImageRep)] = []
for (layoutName, kinds) in layouts {
    for scene in [Scene.normal, Scene.low, Scene.depleted, Scene.offline, Scene.loading, Scene.extreme] {
        let view = makeStrip(kinds, scene)
        let slug = "\(layoutName)-\(scene.slug)"
        try! render(view, scale: 2).representation(using: .png, properties: [:])!
            .write(to: folder.appendingPathComponent("\(slug)-2x.png"))
        try! render(view, scale: 1).representation(using: .png, properties: [:])!
            .write(to: folder.appendingPathComponent("\(slug)-1x.png"))
        if scene == .normal {
            layoutRows.append((layoutName + "  ·  " + String(format: "%.0fpt", view.preferredWidth),
                               render(view, scale: 2)))
        }
    }
}

// 自定义指标必须真正改变绘制路径，不能由主题偷偷补回。
let metricCases: [(String, TouchBarProviderKind, Set<ProviderMetric>)] = [
    ("quota-only", .codex, [.windowRemaining]),
    ("reset-only", .codex, [.resetCountdown]),
    ("today-only", .kimi, [.todayTokens]),
    ("plan-only", .qwen, [.windowRemaining]),
    ("magpie-today", .magpie, [.todayTokens]),
    ("balance-only", .deepseek, [.balance]),
]
for (name, kind, metrics) in metricCases {
    let view = makeStrip([kind], .normal)
    view.cell(for: kind)?.visibleMetrics = metrics
    try! render(view, scale: 2).representation(using: .png, properties: [:])!
        .write(to: folder.appendingPathComponent("metric-\(name)-2x.png"))
    expect(view.cell(for: kind)?.usesCustomMetricLayout == (kind == .magpie || metrics != Set(kind.availableMetrics)),
           "\(name) 使用与指标开关一致的绘制路径")
}
let resetCell = TouchBarProviderCell(provider: .codex, style: .dotMatrix)
resetCell.visibleMetrics = [.resetCountdown]
expect(!(resetCell.accessibilityValue as? String ?? "").contains("64%"),
       "辅助功能不会读出已经隐藏的额度指标")

func sheet(rows: [(String, NSBitmapImageRep)], name: String, rowHeight: CGFloat,
           width: CGFloat, drawWidth: (NSBitmapImageRep) -> CGFloat) {
    let pad: CGFloat = 14
    let height = pad * 2 + CGFloat(rows.count) * rowHeight
    let canvas = blank(NSSize(width: width, height: height), scale: 1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: canvas)
    NSColor(calibratedWhite: 0.055, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    for (index, row) in rows.enumerated() {
        let y = pad + CGFloat(rows.count - index - 1) * rowHeight
        (row.0 as NSString).draw(at: NSPoint(x: pad + 4, y: y + rowHeight - 26), withAttributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.78)
        ])
        image(row.1).draw(in: NSRect(x: 0, y: y, width: drawWidth(row.1), height: 30),
                          from: .zero, operation: .sourceOver, fraction: 1,
                          respectFlipped: true, hints: nil)
    }
    NSGraphicsContext.restoreGraphicsState()
    try! canvas.representation(using: .png, properties: [:])!
        .write(to: folder.appendingPathComponent(name))
}

let scenes: [Scene] = [.normal, .low, .depleted, .offline, .loading, .extreme]
sheet(rows: scenes.map { ($0.title, render(makeStrip([.codex, .kimi, .magpie], $0), scale: 2)) },
      name: "strip-states-sheet.png", rowHeight: 64, width: 1240) { $0.size.width / 2 }
sheet(rows: layoutRows, name: "strip-layouts-sheet.png", rowHeight: 56, width: 1400) { $0.size.width / 2 }

for (name, kinds, provider) in [
    ("focus-2-codex", [.codex, .kimi], TouchBarProviderKind.codex),
    ("focus-3-kimi", [.codex, .kimi, .magpie], .kimi),
    ("focus-3-hardware-order", [.codex, .qianfan, .kimi], .kimi),
    ("focus-5-qianfan", [.codex, .kimi, .magpie, .qianfan, .deepseek], .qianfan),
    ("focus-6-deepseek", allKinds, .deepseek),
] {
    let view = makeStrip(kinds, .normal)
    view.setFocusedProvider(provider, animated: false)
    if provider == .kimi {
        view.setVisibleMetrics(.kimi, [.windowRemaining, .resetCountdown, .todayTokens])
    }
    view.frame = NSRect(x: 0, y: 0, width: view.preferredWidth,
                        height: TouchBarStripView.viewHeight)
    view.layoutSubtreeIfNeeded()
    for scale in [1, 2] {
        try! render(view, scale: CGFloat(scale)).representation(using: .png, properties: [:])!
            .write(to: folder.appendingPathComponent("\(name)-\(scale)x.png"))
    }
    if provider == .kimi {
        let withToday = render(view, scale: 2).tiffRepresentation
        view.setVisibleMetrics(.kimi, [.windowRemaining, .resetCountdown])
        expect(render(view, scale: 2).tiffRepresentation != withToday,
               "展开的 Kimi 栏切换今日 Token 时，实际画面改变")
        expect(!(view.cell(for: .kimi)?.accessibilityValue as? String ?? "").contains("3824"),
               "关闭今日 Token 后，辅助功能也隐藏该值")
    }
}

let lensProviders: [TouchBarProviderKind] = [.codex, .qianfan, .qwen]
for (name, width, labelSize, valueSize, offset) in [
    ("compact", 104.0, 7.6, 11.2, 0.0),
    ("standard", 200.0, 7.8, 14.6, 19.0),
    ("expanded", 240.0, 8.2, 15.4, 22.0),
] as [(String, CGFloat, CGFloat, CGFloat, CGFloat)] {
    let x: CGFloat = name == "expanded" ? 78 : 34
    let right = width - 8
    let quotaRight = name == "compact" ? right
        : x + floor((right - x) * (name == "expanded" ? 0.52 : 0.50)) - 6
    for value in ["0%", "64.6%", "99.9%", "100%", "—"] {
        let line = TouchBarMetricLine(label: "月套餐", value: value, x: x, right: quotaRight,
                                     labelSize: labelSize, valueSize: valueSize, minimumOffset: offset)
        let valueFont = NSFont.monospacedDigitSystemFont(ofSize: line.valueSize, weight: .semibold)
        let valueWidth = ceil((value as NSString).size(withAttributes: [.font: valueFont]).width)
        expect(line.valueStart >= x + line.labelWidth + 5 && valueWidth <= line.valueWidth && line.valueScale == 1,
               "\(name)：月套餐和 \(value) 留够间距并完整显示")
    }
}

for (name, scene, focus, compact) in [
    ("standard", Scene.normal, nil, false),
    ("expanded", .extreme, TouchBarProviderKind.qianfan, false),
    ("compact", .extreme, TouchBarProviderKind.codex, true),
] {
    let view = makeStrip(compact ? allKinds : lensProviders, scene)
    view.style = .touchLens
    view.setFocusedProvider(focus, animated: false)
    view.layoutSubtreeIfNeeded()
    for scale in [1, 2] {
        try! render(view, scale: CGFloat(scale)).representation(using: .png, properties: [:])!
            .write(to: folder.appendingPathComponent("touch-lens-qianfan-\(name)-\(scale)x.png"))
    }
}

for (label, value) in [("余额", "¥123456.78"), ("今日", "10000.0亿")] {
    let line = TouchBarMetricLine(label: label, value: value, x: 34, right: 96,
                                 labelSize: 7.6, valueSize: 11.2, minimumOffset: 0)
    expect(line.valueStart >= 34 + line.labelWidth + 5
           && line.textWidth <= line.valueWidth + 0.01 && line.valueSize >= 8,
           "六家紧凑栏完整容纳 \(value)")
}

print("PASS: \(checks) config-driven strip checks")
print("rendered \(layouts.count) layouts x \(scenes.count) states (1x + 2x) + focused states + 2 sheets")
