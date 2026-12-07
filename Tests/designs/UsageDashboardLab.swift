import AppKit
import SwiftUI

// This harness uses deterministic, clearly synthetic data. It never reads
// credentials, calls a provider, writes DisplayConfig, or represents the
// figures as the user's real usage.

func L(_ en: String, _ zh: String) -> String { zh }

let labModel = UsagePanelModel()
let labNow = Date()

var longResetComponents = DateComponents()
longResetComponents.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
longResetComponents.year = 2026
longResetComponents.month = 12
longResetComponents.day = 9
longResetComponents.hour = 14
longResetComponents.minute = 25
let longReset = Calendar(identifier: .gregorian).date(from: longResetComponents)!

var creditResetComponents = DateComponents()
creditResetComponents.timeZone = TimeZone(secondsFromGMT: 8 * 3600)
creditResetComponents.year = 2026
creditResetComponents.month = 12
creditResetComponents.day = 16
let creditReset = Calendar(identifier: .gregorian).date(from: creditResetComponents)!

let syntheticQwenWindow = QwenPlanWindow(
    key: "monthly",
    label: "月度 Credits",
    limit: 80_000,
    usedPercent: 87.2,
    resetAt: creditReset,
    unit: "Credits"
)
let syntheticQwenPlan = QwenPlan(
    plan: "Standard",
    status: "live",
    source: "synthetic fixture",
    note: "",
    observedAt: labNow,
    maxAge: 5_400,
    windows: [syntheticQwenWindow]
)

let syntheticQwenUsage = MagpieDecode.QwenUsage(
    calls: 428,
    tokens: 56_720_000,
    cost: 1.18,
    models: [
        MagpieDecode.QwenModelUsage(name: "qwen3.8-max", calls: 220,
                                    tokens: 31_840_000, cost: 0.61),
        MagpieDecode.QwenModelUsage(name: "qwen4-max", calls: 93,
                                    tokens: 18_520_000, cost: 0.38),
        MagpieDecode.QwenModelUsage(name: "deepseek-v4.1-flash-1017", calls: 115,
                                    tokens: 6_360_000, cost: 0.19),
    ]
)

let syntheticKimiUsage = MagpieDecode.QwenUsage(
    calls: 201,
    tokens: 37_660_000,
    cost: 0.88,
    models: [
        MagpieDecode.QwenModelUsage(name: "k3.1-pro", calls: 201,
                                    tokens: 37_660_000, cost: 0.88),
    ]
)

let syntheticQianfanUsage = MagpieDecode.QwenUsage(
    calls: 126,
    tokens: 12_830_000,
    cost: 0.39,
    models: [
        MagpieDecode.QwenModelUsage(name: "deepseek-v4.1-flash-1017", calls: 62,
                                    tokens: 8_680_000, cost: 0.27),
        MagpieDecode.QwenModelUsage(name: "glm-5.3", calls: 24,
                                    tokens: 1_160_000, cost: 0.04),
        MagpieDecode.QwenModelUsage(name: "deepseek-v4.1-flash", calls: 11,
                                    tokens: 520_000, cost: 0.02),
        MagpieDecode.QwenModelUsage(name: "deepseek-v4-pro", calls: 9,
                                    tokens: 410_000, cost: 0.02),
        MagpieDecode.QwenModelUsage(name: "deepseek-v4-pro-0813", calls: 7,
                                    tokens: 360_000, cost: 0.01),
        MagpieDecode.QwenModelUsage(name: "glm-5.2", calls: 6,
                                    tokens: 280_000, cost: 0.01),
        MagpieDecode.QwenModelUsage(name: "deepseek-v4-flash-0731", calls: 5,
                                    tokens: 240_000, cost: 0.01),
        MagpieDecode.QwenModelUsage(name: "glm-4.7-flash", calls: 2,
                                    tokens: 180_000, cost: 0.01),
    ]
)

let syntheticHeat: [MagpieDecode.HeatDay] = (0..<161).compactMap { index in
    guard let date = Calendar.current.date(byAdding: .day, value: index - 160,
                                           to: Calendar.current.startOfDay(for: labNow)) else {
        return nil
    }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    let wave = sin(Double(index) * 0.51) + cos(Double(index) * 0.17)
    let tokens = Int64(max(0, 24_000_000 + wave * 18_000_000
        + (index % 19 == 0 ? 86_000_000 : 0)))
    return MagpieDecode.HeatDay(label: formatter.string(from: date),
                                tokens: tokens,
                                calls: tokens > 0 ? Int(tokens / 170_000) : 0,
                                cost: nil)
}

func syntheticSnapshot(state: String = "live") -> UsageSnapshot {
    var snapshot = UsageSnapshot()
    snapshot.codexRows = [
        UsageQuotaRow(label: "5h", remainingPercent: 18,
                      resetText: "", resetAt: labNow.addingTimeInterval(2.5 * 3600),
                      windowSeconds: 5 * 3600),
        UsageQuotaRow(label: "7d", remainingPercent: 42,
                      resetText: "", resetAt: longReset,
                      windowSeconds: 7 * 86400),
    ]
    snapshot.codexStale = false
    snapshot.todayOutputTokens = 1_840_000
    snapshot.cacheHitPercent = 75.7
    snapshot.creditsText = "1330.57"
    snapshot.codexModelRows = [
        UsageModelRow(name: "openai/gpt-6.1-sol", tokens: 1_410_000),
        UsageModelRow(name: "openai/gpt-6.2-astra", tokens: 430_000),
    ]

    snapshot.kimiQuotaRows = [
        UsageQuotaRow(label: "5h", remainingPercent: 78,
                      resetText: "", resetAt: labNow.addingTimeInterval(4.6 * 3600),
                      windowSeconds: 5 * 3600),
        UsageQuotaRow(label: "7d", remainingPercent: 51,
                      resetText: "", resetAt: labNow.addingTimeInterval(4.2 * 86400),
                      windowSeconds: 7 * 86400),
    ]
    snapshot.magpieKimiToday = syntheticKimiUsage

    snapshot.qwenPlan = syntheticQwenPlan
    snapshot.magpieQwenToday = syntheticQwenUsage

    snapshot.qianfanQuotaRows = [
        UsageQuotaRow(label: "月度 Credits", remainingPercent: 69,
                      resetText: "", resetAt: creditReset,
                      windowSeconds: 30 * 86400),
    ]
    snapshot.magpieQianfanToday = syntheticQianfanUsage

    snapshot.balanceText = "¥10.75"
    snapshot.deepSeekSpentText = "¥60.36"
    snapshot.deepSeekTodayTokens = 4_680_000
    snapshot.deepSeekCacheHitPercent = 98.2
    snapshot.deepSeekModelRows = [
        UsageModelRow(name: "deepseek-account/deepseek-flash", tokens: 3_980_000),
        UsageModelRow(name: "deepseek-account/deepseek-v4-flash", tokens: 700_000),
    ]

    snapshot.todayAllTokens = 110_740_000
    snapshot.weekAllTokens = 318_560_000
    snapshot.recentDayLabels = [
        "11-27", "11-28", "11-29", "11-30", "12-01", "12-02", "12-03",
    ]
    snapshot.recentDayTokens = [
        34_000_000, 51_000_000, 29_000_000, 63_000_000,
        42_000_000, 78_000_000, 110_740_000,
    ]
    snapshot.magpieHeatDays = syntheticHeat
    snapshot.magpieTodaySessions = 13
    snapshot.magpieRequestAt = labNow.addingTimeInterval(-45)
    snapshot.magpieRunning = true
    snapshot.updatedAt = labNow.addingTimeInterval(-24)

    if state == "stale" {
        snapshot.codexStale = true
        snapshot.qwenPlanStale = true
        snapshot.deepSeekStale = true
        snapshot.kimiQuotaStale = true
        snapshot.qianfanQuotaStale = true
        snapshot.deepSeekMessage = "网络连接已中断，保留上一份数据"
    } else if state == "offline" {
        snapshot.magpieRunning = false
        snapshot.magpieError = "Magpie 网关未运行"
        snapshot.magpieTodaySessions = nil
        snapshot.magpieRequestAt = nil
        snapshot.codexMessage = "Codex 配额暂时读不到"
    }
    return snapshot
}

func syntheticStripFeed() -> StripFeed {
    var feed = StripFeed()
    feed.codex = CodexLaneData(
        fiveHour: 18,
        week: 42,
        fiveHourReset: labNow.addingTimeInterval(2.5 * 3600),
        weekReset: longReset,
        stale: false,
        unavailable: false,
        attention: true
    )
    feed.kimi = MagpieQuota(
        provider: "kimi",
        name: "Kimi Code",
        kind: "subscription",
        plan: "5h + weekly",
        user: "",
        windows: [
            MagpieWindow(name: "5 hours", used: nil, remaining: 78,
                         resetsAt: labNow.addingTimeInterval(4.6 * 3600),
                         display: nil, lane: "primary"),
            MagpieWindow(name: "7 days", used: nil, remaining: 51,
                         resetsAt: labNow.addingTimeInterval(4.2 * 86400),
                         display: nil, lane: "primary"),
        ],
        balance: nil,
        readAt: labNow,
        resetsCount: 0,
        error: nil,
        lastServedAt: labNow
    )
    feed.qwen = QwenRemainingChoice(percent: 12.8, stale: false, source: .magpie)
    feed.qwenTodayTokens = 56_720_000
    feed.magpie.remainingPercent = nil
    feed.magpie.todayTokens = 110_740_000
    feed.magpie.stale = false
    feed.qianfan = MagpieQuota(
        provider: "qianfan",
        name: "Qianfan Token Plan",
        kind: "token-plan",
        plan: "Personal",
        user: "",
        windows: [
            MagpieWindow(name: "Month", used: nil, remaining: 69,
                         resetsAt: creditReset, display: nil, lane: "primary"),
        ],
        balance: nil,
        readAt: labNow,
        resetsCount: 0,
        error: nil,
        lastServedAt: labNow
    )
    feed.qianfanTodayTokens = 9_840_000
    feed.deepSeekBalance = "¥10.75"
    feed.deepSeekTodayTokens = 4_680_000
    return feed
}

func expandedPresentation(_ base: DashboardSnapshotPresentation, count: Int)
    -> DashboardSnapshotPresentation {
    guard !base.providers.isEmpty else { return base }
    let names = [
        "Qwen Production", "Qwen Backup", "Kimi Long Context", "Kimi Review",
        "Qianfan Daytime", "Qianfan Night", "DeepSeek Official", "DeepSeek Relay",
        "Codex Personal", "Codex Team", "Magpie Local", "Gateway Archive",
        "Claude Preview", "Gemini Preview", "Research Pool", "Emergency Fallback",
    ]
    let providers = (0..<count).map { index -> DashboardProvider in
        let seed = base.providers[index % base.providers.count]
        return DashboardProvider(
            id: "\(seed.id)-stress-\(index)",
            name: names[index % names.count],
            subtitle: seed.subtitle,
            logoAsset: seed.logoAsset,
            fallbackSymbol: seed.fallbackSymbol,
            tone: seed.tone,
            kind: seed.kind,
            quotas: seed.quotas,
            todayTokens: seed.todayTokens,
            usageLabel: seed.usageLabel,
            balanceText: seed.balanceText,
            secondaryBalanceText: seed.secondaryBalanceText,
            models: seed.models,
            availability: seed.availability,
            note: seed.note,
            isPrimary: index == 0
        )
    }
    return DashboardSnapshotPresentation(
        todayTokens: base.todayTokens,
        weekTokens: base.weekTokens,
        todaySessions: base.todaySessions,
        activeSessions: base.activeSessions,
        recentTokens: base.recentTokens,
        recentLabels: base.recentLabels,
        heatDays: base.heatDays,
        providers: providers,
        updatedAt: base.updatedAt,
        gatewayAvailable: base.gatewayAvailable,
        gatewayNote: base.gatewayNote
    )
}

func previewContent(design: DashboardDesign, page: DashboardPage,
                    presentation: DashboardSnapshotPresentation?,
                    width: CGFloat?, dark: Bool) -> some View {
    let dashboard = UsageDashboardView(
        model: labModel,
        design: design,
        initialPage: page,
        presentation: presentation,
        forcedWidth: width,
        forcedDarkAppearance: dark,
        previewMaterial: true
    )
    return ZStack {
        LinearGradient(colors: dark ? [
            Color(red: 0.07, green: 0.12, blue: 0.22),
            Color(red: 0.22, green: 0.12, blue: 0.30),
            Color(red: 0.05, green: 0.18, blue: 0.20),
        ] : [
            Color(red: 0.78, green: 0.88, blue: 0.96),
            Color(red: 0.92, green: 0.82, blue: 0.94),
            Color(red: 0.80, green: 0.94, blue: 0.91),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        dashboard
            .padding(18)
            .background(Color.clear)
    }
}

func previewCockpitContent(layout: CockpitLayout, page: CockpitPage,
                           presentation: DashboardSnapshotPresentation?,
                           width: CGFloat?, dark: Bool) -> some View {
    let cockpit = UsageCockpitView(
        model: labModel,
        layout: layout,
        presentation: presentation,
        initialPage: page,
        forcedWidth: width,
        forcedDarkAppearance: dark,
        previewMaterial: true
    )
    return ZStack {
        LinearGradient(colors: dark ? [
            Color(red: 0.04, green: 0.08, blue: 0.14),
            Color(red: 0.08, green: 0.15, blue: 0.18),
            Color(red: 0.18, green: 0.10, blue: 0.13),
        ] : [
            Color(red: 0.82, green: 0.88, blue: 0.91),
            Color(red: 0.94, green: 0.91, blue: 0.84),
            Color(red: 0.87, green: 0.94, blue: 0.91),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        cockpit
            .padding(18)
    }
}

func previewArcadeContent(page: ArcadePage,
                          presentation: DashboardSnapshotPresentation?,
                          width: CGFloat?,
                          dark: Bool,
                          selectedID: String? = nil) -> some View {
    let arcade = UsageArcadeView(
        model: labModel,
        layout: .arcade,
        presentation: presentation,
        initialPage: page,
        initialSelectedID: selectedID,
        forcedWidth: width,
        forcedDarkAppearance: dark,
        previewMaterial: true
    )
    return ZStack {
        LinearGradient(colors: dark ? [
            Color(red: 0.035, green: 0.045, blue: 0.060),
            Color(red: 0.080, green: 0.068, blue: 0.072),
            Color(red: 0.030, green: 0.060, blue: 0.074),
        ] : [
            Color(red: 0.88, green: 0.86, blue: 0.79),
            Color(red: 0.96, green: 0.92, blue: 0.82),
            Color(red: 0.84, green: 0.91, blue: 0.88),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        arcade
            .padding(18)
    }
}

func previewHorizonContent(page: ArcadePage,
                           presentation: DashboardSnapshotPresentation?,
                           width: CGFloat?,
                           dark: Bool,
                           selectedID: String? = nil,
                           hoveredHeatLabel: String? = nil,
                           syncing: Bool = false,
                           allowsPointerHover: Bool = true) -> some View {
    let horizon = UsageHorizonView(
        model: labModel,
        presentation: presentation,
        initialPage: page,
        initialSelectedID: selectedID,
        forcedWidth: width,
        forcedDarkAppearance: dark,
        previewMaterial: true,
        previewHoveredHeatLabel: hoveredHeatLabel,
        previewSyncing: syncing,
        allowsPointerHover: allowsPointerHover
    )
    return ZStack {
        LinearGradient(colors: dark ? [
            Color(red: 0.030, green: 0.034, blue: 0.037),
            Color(red: 0.056, green: 0.050, blue: 0.046),
            Color(red: 0.027, green: 0.039, blue: 0.041),
        ] : [
            Color(red: 0.900, green: 0.875, blue: 0.820),
            Color(red: 0.972, green: 0.950, blue: 0.900),
            Color(red: 0.872, green: 0.900, blue: 0.884),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        horizon
            .padding(18)
    }
}

func writeImage(_ image: NSImage, pointSize: CGSize, scale: CGFloat, url: URL) {
    let pixelsWide = Int(ceil(pointSize.width * scale))
    let pixelsHigh = Int(ceil(pointSize.height * scale))
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: pixelsWide, pixelsHigh: pixelsHigh,
                                     bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return }
    rep.size = pointSize
    NSGraphicsContext.saveGraphicsState()
    if let context = NSGraphicsContext(bitmapImageRep: rep) {
        NSGraphicsContext.current = context
        image.draw(in: NSRect(origin: .zero, size: pointSize),
                   from: .zero, operation: .copy, fraction: 1)
    }
    NSGraphicsContext.restoreGraphicsState()
    if let data = rep.representation(using: .png, properties: [:]) {
        try? data.write(to: url)
    }
}

func render(design: DashboardDesign, page: DashboardPage = .overview,
            presentation: DashboardSnapshotPresentation? = nil,
            width: CGFloat? = nil,
            appearance: NSAppearance.Name,
            filename: String, folder: URL) {
    let root = previewContent(design: design, page: page,
                              presentation: presentation, width: width,
                              dark: appearance == .darkAqua)
        .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light)
    let expectedWidth = (width ?? design.wideWidth) + 36
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(x: 0, y: 0, width: expectedWidth, height: 720)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: appearance)
    window.contentView = hosting
    hosting.appearance = NSAppearance(named: appearance)
    window.orderFront(nil)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.55))
    hosting.layoutSubtreeIfNeeded()
    let fit = hosting.fittingSize
    hosting.frame = NSRect(x: 0, y: 0,
                           width: max(expectedWidth, fit.width),
                           height: max(420, fit.height))
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.25))

    guard let source = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
        exit(2)
    }
    hosting.cacheDisplay(in: hosting.bounds, to: source)
    let image = NSImage(size: hosting.bounds.size)
    image.addRepresentation(source)
    writeImage(image, pointSize: hosting.bounds.size, scale: 2,
               url: folder.appendingPathComponent("\(filename)-2x.png"))
    writeImage(image, pointSize: hosting.bounds.size, scale: 1,
               url: folder.appendingPathComponent("\(filename)-1x.png"))
    print(filename, Int(hosting.bounds.width), "x", Int(hosting.bounds.height))
    window.orderOut(nil)
}

func renderCockpit(layout: CockpitLayout, page: CockpitPage = .overview,
                   presentation: DashboardSnapshotPresentation? = nil,
                   width: CGFloat? = nil,
                   appearance: NSAppearance.Name,
                   filename: String, folder: URL) {
    let root = previewCockpitContent(layout: layout, page: page,
                                     presentation: presentation, width: width,
                                     dark: appearance == .darkAqua)
        .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light)
    let expectedWidth = (width ?? layout.surfaceWidth) + 36
    let initialHeight: CGFloat = (width ?? layout.surfaceWidth) < 500 ? 1_500 : 900
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(x: 0, y: 0, width: expectedWidth, height: initialHeight)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: appearance)
    window.contentView = hosting
    hosting.appearance = NSAppearance(named: appearance)
    window.orderFront(nil)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.7))
    hosting.layoutSubtreeIfNeeded()
    let fit = hosting.fittingSize
    let finalSize = NSSize(width: max(expectedWidth, fit.width),
                           height: max(620, fit.height))
    window.setContentSize(finalSize)
    hosting.frame = NSRect(origin: .zero, size: finalSize)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    guard let source = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
        exit(2)
    }
    hosting.cacheDisplay(in: hosting.bounds, to: source)
    let image = NSImage(size: hosting.bounds.size)
    image.addRepresentation(source)
    writeImage(image, pointSize: hosting.bounds.size, scale: 2,
               url: folder.appendingPathComponent("\(filename)-2x.png"))
    writeImage(image, pointSize: hosting.bounds.size, scale: 1,
               url: folder.appendingPathComponent("\(filename)-1x.png"))
    print(filename, Int(hosting.bounds.width), "x", Int(hosting.bounds.height))
    window.orderOut(nil)
}

func renderArcade(page: ArcadePage = .overview,
                  presentation: DashboardSnapshotPresentation? = nil,
                  width: CGFloat? = nil,
                  appearance: NSAppearance.Name,
                  filename: String, folder: URL,
                  selectedID: String? = nil) {
    let root = previewArcadeContent(
        page: page,
        presentation: presentation,
        width: width,
        dark: appearance == .darkAqua,
        selectedID: selectedID
    )
    .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light)
    let expectedWidth = (width ?? ArcadeCockpitLayout.arcade.surfaceWidth) + 36
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(x: 0, y: 0, width: expectedWidth, height: 900)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: appearance)
    window.contentView = hosting
    hosting.appearance = NSAppearance(named: appearance)
    window.orderFront(nil)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.7))
    hosting.layoutSubtreeIfNeeded()
    let fit = hosting.fittingSize
    let finalSize = NSSize(width: max(expectedWidth, fit.width),
                           height: max(520, fit.height))
    window.setContentSize(finalSize)
    hosting.frame = NSRect(origin: .zero, size: finalSize)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    guard let source = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
        exit(2)
    }
    hosting.cacheDisplay(in: hosting.bounds, to: source)
    let image = NSImage(size: hosting.bounds.size)
    image.addRepresentation(source)
    writeImage(image, pointSize: hosting.bounds.size, scale: 2,
               url: folder.appendingPathComponent("\(filename)-2x.png"))
    writeImage(image, pointSize: hosting.bounds.size, scale: 1,
               url: folder.appendingPathComponent("\(filename)-1x.png"))
    print(filename, Int(hosting.bounds.width), "x", Int(hosting.bounds.height))
    window.orderOut(nil)
}

func renderHorizon(page: ArcadePage = .overview,
                   presentation: DashboardSnapshotPresentation? = nil,
                   width: CGFloat? = nil,
                   appearance: NSAppearance.Name,
                   filename: String,
                   folder: URL,
                   selectedID: String? = nil,
                   hoveredHeatLabel: String? = nil,
                   syncing: Bool = false,
                   allowsPointerHover: Bool = false) {
    let root = previewHorizonContent(
        page: page,
        presentation: presentation,
        width: width,
        dark: appearance == .darkAqua,
        selectedID: selectedID,
        hoveredHeatLabel: hoveredHeatLabel,
        syncing: syncing,
        allowsPointerHover: allowsPointerHover
    )
    .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light)
    let expectedWidth = (width ?? ArcadeCockpitLayout.horizon.surfaceWidth) + 36
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(x: 0, y: 0, width: expectedWidth, height: 760)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: appearance)
    window.contentView = hosting
    hosting.appearance = NSAppearance(named: appearance)
    window.orderFront(nil)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.7))
    hosting.layoutSubtreeIfNeeded()
    let fit = hosting.fittingSize
    let finalSize = NSSize(width: max(expectedWidth, fit.width),
                           height: max(520, fit.height))
    window.setContentSize(finalSize)
    hosting.frame = NSRect(origin: .zero, size: finalSize)
    hosting.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    guard let source = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
        exit(2)
    }
    hosting.cacheDisplay(in: hosting.bounds, to: source)
    let image = NSImage(size: hosting.bounds.size)
    image.addRepresentation(source)
    writeImage(image, pointSize: hosting.bounds.size, scale: 2,
               url: folder.appendingPathComponent("\(filename)-2x.png"))
    writeImage(image, pointSize: hosting.bounds.size, scale: 1,
               url: folder.appendingPathComponent("\(filename)-1x.png"))
    print(filename, Int(hosting.bounds.width), "x", Int(hosting.bounds.height))
    window.orderOut(nil)
}

labModel.icon = { name in
    let folder = ProcessInfo.processInfo.environment["QS_RES"] ?? ""
    return NSImage(contentsOfFile: folder + "/" + name + ".png")
}
labModel.snapshot = syntheticSnapshot()
labModel.displayFeed = syntheticStripFeed()

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let interactive = ProcessInfo.processInfo.environment["QS_DASHBOARD_INTERACTIVE"] == "1"

if ProcessInfo.processInfo.environment["QS_ARCADE_INTERACTIVE"] == "1" {
    let activity = NSApplication.shared
    activity.appearance = NSAppearance(named: .darkAqua)
    let initialPage: ArcadePage
    switch ProcessInfo.processInfo.environment["QS_ARCADE_INTERACTIVE_PAGE"] {
    case "settings": initialPage = .settings
    case "history": initialPage = .history
    case "codex": initialPage = .provider("codex")
    default: initialPage = .overview
    }
    let root = previewArcadeContent(page: initialPage, presentation: nil,
                                    width: nil, dark: true)
        .environment(\.colorScheme, .dark)
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(x: 0, y: 0, width: ArcadeCockpitLayout.arcade.surfaceWidth + 36,
                           height: 820)
    hosting.appearance = NSAppearance(named: .darkAqua)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.title = "QuotaStrip Signal Arcade Lab"
    window.contentView = hosting
    window.center()
    window.makeKeyAndOrderFront(nil)
    activity.activate(ignoringOtherApps: true)
    print("ARCADE INTERACTIVE READY")
    fflush(stdout)
    activity.run()
    exit(0)
}

if ProcessInfo.processInfo.environment["QS_HORIZON_INTERACTIVE"] == "1" {
    let activity = NSApplication.shared
    activity.appearance = NSAppearance(named: .darkAqua)
    let initialPage: ArcadePage
    switch ProcessInfo.processInfo.environment["QS_HORIZON_INTERACTIVE_PAGE"] {
    case "settings": initialPage = .settings
    case "history": initialPage = .history
    case "codex": initialPage = .provider("codex")
    default: initialPage = .overview
    }
    let root = previewHorizonContent(page: initialPage,
                                     presentation: nil,
                                     width: nil,
                                     dark: true)
        .environment(\.colorScheme, .dark)
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(
        x: 0,
        y: 0,
        width: ArcadeCockpitLayout.horizon.surfaceWidth + 36,
        height: 820
    )
    hosting.appearance = NSAppearance(named: .darkAqua)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.title = "QuotaStrip Quiet Horizon Lab"
    window.contentView = hosting
    window.center()
    window.makeKeyAndOrderFront(nil)
    activity.activate(ignoringOtherApps: true)

    print("QUIET HORIZON INTERACTIVE READY")
    fflush(stdout)
    activity.run()
    exit(0)
}

if ProcessInfo.processInfo.environment["QS_ARCADE_RENDER"] == "1" {
    let output = folder.appendingPathComponent("arcade")
    try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    for appearance in [NSAppearance.Name.darkAqua, .aqua] {
        let suffix = appearance == .darkAqua ? "dark" : "light"
        renderArcade(appearance: appearance,
                     filename: "arcade-overview-\(suffix)", folder: output)
    }
    renderArcade(page: .provider("codex"), appearance: .darkAqua,
                 filename: "arcade-codex-dark", folder: output)
    for providerID in ["codex", "kimi", "qwen", "qianfan", "deepseek"] {
        renderArcade(appearance: .darkAqua,
                     filename: "arcade-focus-\(providerID)-dark",
                     folder: output,
                     selectedID: providerID)
    }
    renderArcade(page: .history, appearance: .darkAqua,
                 filename: "arcade-history-dark", folder: output)
    renderArcade(page: .settings, appearance: .aqua,
                 filename: "arcade-settings-light", folder: output)
    renderArcade(width: 430, appearance: .darkAqua,
                 filename: "arcade-compact-430-dark", folder: output)

    labModel.snapshot = syntheticSnapshot(state: "stale")
    renderArcade(appearance: .darkAqua,
                 filename: "arcade-stale-synthetic-dark", folder: output)
    labModel.snapshot = syntheticSnapshot(state: "offline")
    renderArcade(appearance: .darkAqua,
                 filename: "arcade-offline-synthetic-dark", folder: output)
    labModel.snapshot = syntheticSnapshot()
    let base = DashboardPresentation.build(labModel.snapshot)
    renderArcade(presentation: expandedPresentation(base, count: 6),
                 appearance: .darkAqua,
                 filename: "arcade-6-synthetic-dark", folder: output)
    print("PASS: native Signal Arcade rendered with synthetic fixtures")
    exit(0)
}

if ProcessInfo.processInfo.environment["QS_HORIZON_RENDER"] == "1" {
    let output = folder.appendingPathComponent("horizon")
    try? FileManager.default.createDirectory(at: output,
                                             withIntermediateDirectories: true)
    for appearance in [NSAppearance.Name.darkAqua, .aqua] {
        let suffix = appearance == .darkAqua ? "dark" : "light"
        renderHorizon(appearance: appearance,
                      filename: "horizon-overview-\(suffix)",
                      folder: output)
    }
    renderHorizon(appearance: .darkAqua,
                  filename: "horizon-overview-syncing-dark",
                  folder: output,
                  syncing: true)
    for providerID in ["codex", "kimi", "qwen", "qianfan", "deepseek"] {
        renderHorizon(appearance: .darkAqua,
                      filename: "horizon-focus-\(providerID)-dark",
                      folder: output,
                      selectedID: providerID)
    }
    renderHorizon(page: .history,
                  appearance: .darkAqua,
                  filename: "horizon-history-dark",
                  folder: output)
    renderHorizon(page: .history,
                  appearance: .darkAqua,
                  filename: "horizon-history-scan-dark",
                  folder: output,
                  hoveredHeatLabel: "11-27")
    if let todayLabel = DashboardPresentation
        .build(labModel.snapshot).heatDays.last?.label {
        let previewLabel = String(todayLabel.suffix(5))
        renderHorizon(page: .history,
                      appearance: .darkAqua,
                      filename: "horizon-history-scan-today-dark",
                      folder: output,
                      hoveredHeatLabel: previewLabel)
    }
    renderHorizon(page: .settings,
                  appearance: .aqua,
                  filename: "horizon-settings-light",
                  folder: output)
    renderHorizon(width: 430,
                  appearance: .darkAqua,
                  filename: "horizon-compact-430-dark",
                  folder: output)

    labModel.snapshot = syntheticSnapshot(state: "stale")
    renderHorizon(appearance: .darkAqua,
                  filename: "horizon-stale-synthetic-dark",
                  folder: output)
    labModel.snapshot = syntheticSnapshot(state: "offline")
    renderHorizon(appearance: .darkAqua,
                  filename: "horizon-offline-synthetic-dark",
                  folder: output)
    labModel.snapshot = syntheticSnapshot()
    let base = DashboardPresentation.build(labModel.snapshot)
    renderHorizon(presentation: expandedPresentation(base, count: 6),
                  appearance: .darkAqua,
                  filename: "horizon-6-synthetic-dark",
                  folder: output)
    print("PASS: Quiet Horizon rendered with synthetic fixtures")
    exit(0)
}

if ProcessInfo.processInfo.environment["QS_COCKPIT_INTERACTIVE"] == "1" {
    let requested = ProcessInfo.processInfo.environment["QS_COCKPIT_INTERACTIVE_LAYOUT"]
    let layout = requested.flatMap(CockpitLayout.init(rawValue:)) ?? .signal
    let activity = NSApplication.shared
    activity.appearance = NSAppearance(named: .darkAqua)
    let root = previewCockpitContent(layout: layout, page: .overview,
                                     presentation: nil, width: nil, dark: true)
        .environment(\.colorScheme, .dark)
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(x: 0, y: 0, width: layout.surfaceWidth + 36, height: 920)
    hosting.appearance = NSAppearance(named: .darkAqua)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.title = "QuotaStrip AI Cockpit Lab · \(layout.title)"
    window.contentView = hosting
    window.center()
    window.makeKeyAndOrderFront(nil)
    activity.activate(ignoringOtherApps: true)
    print("INTERACTIVE READY \(layout.rawValue)")
    fflush(stdout)
    activity.run()
    exit(0)
}

if ProcessInfo.processInfo.environment["QS_COCKPIT_RENDER"] == "1" {
    for layout in CockpitLayout.allCases {
        for appearance in [NSAppearance.Name.darkAqua, .aqua] {
            let suffix = appearance == .darkAqua ? "dark" : "light"
            renderCockpit(layout: layout, appearance: appearance,
                          filename: "cockpit-\(layout.rawValue)-overview-\(suffix)",
                          folder: folder)
        }
    }
    renderCockpit(layout: .signal, page: .provider("codex"),
                  appearance: .darkAqua,
                  filename: "cockpit-signal-codex-dark", folder: folder)
    renderCockpit(layout: .signal, page: .history,
                  appearance: .darkAqua,
                  filename: "cockpit-signal-history-dark", folder: folder)
    renderCockpit(layout: .signal, page: .settings,
                  appearance: .aqua,
                  filename: "cockpit-signal-settings-light", folder: folder)

    labModel.snapshot = syntheticSnapshot(state: "stale")
    renderCockpit(layout: .signal, appearance: .darkAqua,
                  filename: "cockpit-signal-stale-synthetic-dark", folder: folder)
    labModel.snapshot = syntheticSnapshot(state: "offline")
    renderCockpit(layout: .focus, appearance: .darkAqua,
                  filename: "cockpit-focus-offline-synthetic-dark", folder: folder)
    labModel.snapshot = syntheticSnapshot()

    let base = DashboardPresentation.build(labModel.snapshot)
    renderCockpit(layout: .signal,
                  presentation: expandedPresentation(base, count: 6),
                  appearance: .darkAqua,
                  filename: "cockpit-signal-6-synthetic-dark", folder: folder)
    renderCockpit(layout: .receipt,
                  presentation: expandedPresentation(base, count: 12),
                  appearance: .aqua,
                  filename: "cockpit-receipt-12-synthetic-light", folder: folder)
    renderCockpit(layout: .signal, width: 430,
                  appearance: .darkAqua,
                  filename: "cockpit-signal-compact-430-synthetic-dark", folder: folder)
    print("PASS: three native AI cockpit prototypes rendered with synthetic fixtures")
    exit(0)
}

if !interactive {
    for design in DashboardDesign.allCases {
        for appearance in [NSAppearance.Name.darkAqua, .aqua] {
            let suffix = appearance == .darkAqua ? "dark" : "light"
            render(design: design, appearance: appearance,
                   filename: "dashboard-\(design.rawValue)-overview-\(suffix)",
                   folder: folder)
        }
    }

    // Detail, history and settings are rendered from the same production views.
    render(design: .spotlight, page: .provider("codex"),
           appearance: .darkAqua,
           filename: "dashboard-spotlight-codex-dark", folder: folder)
    render(design: .adaptive, page: .provider("qwen"),
           appearance: .aqua, filename: "dashboard-adaptive-qwen-light", folder: folder)
    render(design: .atlas, page: .history,
           appearance: .darkAqua, filename: "dashboard-atlas-history-dark", folder: folder)
    render(design: .matrix, page: .settings,
           appearance: .aqua, filename: "dashboard-matrix-settings-light", folder: folder)

    // Explicit edge cases. Their filenames say synthetic; no live value is used.
    labModel.snapshot = syntheticSnapshot(state: "stale")
    render(design: .atlas, appearance: .darkAqua,
           filename: "dashboard-atlas-stale-synthetic-dark", folder: folder)
    labModel.snapshot = syntheticSnapshot(state: "offline")
    render(design: .matrix, appearance: .aqua,
           filename: "dashboard-matrix-offline-synthetic-light", folder: folder)
    labModel.snapshot = syntheticSnapshot()

    let base = DashboardPresentation.build(labModel.snapshot)
    render(design: .adaptive, forcedPresentation: expandedPresentation(base, count: 16),
           width: 430, appearance: .darkAqua,
           filename: "dashboard-adaptive-16-synthetic-dark", folder: folder)
    render(design: .matrix, forcedPresentation: expandedPresentation(base, count: 12),
           appearance: .aqua, filename: "dashboard-matrix-12-synthetic-light", folder: folder)

    for count in [1, 2, 4, 6, 8] {
        render(design: .matrix, forcedPresentation: expandedPresentation(base, count: count),
               appearance: .darkAqua,
               filename: "dashboard-matrix-\(count)-synthetic-dark", folder: folder)
    }
    render(design: .atlas, width: 390, appearance: .darkAqua,
           filename: "dashboard-atlas-compact-synthetic-dark", folder: folder)
    render(design: .matrix, width: 390, appearance: .aqua,
           filename: "dashboard-matrix-compact-synthetic-light", folder: folder)

    print("PASS: four native dashboard prototypes rendered with synthetic fixtures")
}

if interactive {
    let design = DashboardDesign(
        rawValue: ProcessInfo.processInfo.environment["QS_DASHBOARD_INTERACTIVE_DESIGN"] ?? "atlas"
    ) ?? .atlas
    let page: DashboardPage
    switch ProcessInfo.processInfo.environment["QS_DASHBOARD_INTERACTIVE_PAGE"] {
    case "settings": page = .settings
    case "history": page = .history
    case "qwen": page = .provider("qwen")
    default: page = .overview
    }
    let root = previewContent(design: design, page: page,
                              presentation: nil, width: nil, dark: true)
        .environment(\.colorScheme, .dark)
    let hosting = NSHostingView(rootView: root)
    hosting.frame = NSRect(x: 0, y: 0, width: design.wideWidth + 36, height: 700)
    hosting.appearance = NSAppearance(named: .darkAqua)
    let window = NSWindow(contentRect: hosting.frame,
                          styleMask: [.titled, .closable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.title = "QuotaStrip Dashboard Interaction Lab"
    window.contentView = hosting
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    print("INTERACTIVE READY")
    fflush(stdout)
    NSApp.run()
}

private func render(design: DashboardDesign, forcedPresentation: DashboardSnapshotPresentation,
                    width: CGFloat? = nil, appearance: NSAppearance.Name,
                    filename: String, folder: URL) {
    render(design: design, page: .overview, presentation: forcedPresentation,
           width: width, appearance: appearance,
           filename: filename, folder: folder)
}
