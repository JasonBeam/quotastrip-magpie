import Foundation
import Combine

/// 配置变化的 SwiftUI 观察口：面板卡片靠它即时重绘。
/// DisplayConfig 自己只发回调，不依赖 SwiftUI。
final class DisplayConfigPublisher: ObservableObject {
    static let shared = DisplayConfigPublisher()
    @Published var version = 0
    func bump() {
        version += 1
    }
}

/// 三个显示区域：状态栏文字、Touch Bar 栏位、弹出面板卡片。
/// 每个区域的供应商清单相互独立，配置持久化在 UserDefaults。
enum DisplaySurface: String, CaseIterable, Codable {
    case menuBar
    case touchBar
    case panel

    var title: String {
        switch self {
        case .menuBar: return L("Menu Bar", "菜单栏")
        case .touchBar: return L("Touch Bar", "Touch Bar")
        case .panel: return L("Panel", "面板")
        }
    }
}

/// 一个供应商在一个区域里展示的指标。不同数据类型用不同视觉表达，
/// 不把所有指标强行换算成百分比。
enum ProviderMetric: String, CaseIterable, Codable {
    /// 订阅窗口剩余额度（5h / 7d / 月套餐），Touch Bar 画百分比数字。
    case windowRemaining
    /// 账户余额（DeepSeek 按量付费）。
    case balance
    /// 今日 token 消耗。
    case todayTokens
    /// 额度窗口重置倒计时。
    case resetCountdown

    var title: String {
        switch self {
        case .windowRemaining: return L("Remaining quota", "剩余额度")
        case .balance: return L("Balance", "余额")
        case .todayTokens: return L("Today's tokens", "今日 Token")
        case .resetCountdown: return L("Reset countdown", "重置倒计时")
        }
    }

    /// 面板胶囊按钮上的短标签：空间有限，只写最少的字。
    var shortTitle: String {
        switch self {
        case .windowRemaining: return L("Quota", "额度")
        case .balance: return L("Bal", "余额")
        case .todayTokens: return L("Today", "今日")
        case .resetCountdown: return L("Reset", "重置")
        }
    }
}

/// 一个供应商在一个区域里的显示条目：是否显示、排序权重、展示指标。
struct SurfaceEntry: Codable, Equatable {
    var enabled: Bool
    var order: Int
    var metrics: [ProviderMetric]
}

/// 全部可显示供应商的目录。Magpie 在运行时提供「已配置且受支持」的清单，
/// 这里的静态表只负责身份（名称、图标、默认指标）与兜底顺序。
enum ProviderCatalog {
    struct Info {
        let id: String
        let title: String
        let logoFile: String
        let defaultMetrics: [ProviderMetric]
        /// Magpie 的 provider id；nil 表示该供应商不来自 Magpie（Codex 走本地配额读取）。
        let magpieID: String?
    }

    static let all: [Info] = [
        Info(id: "codex", title: "Codex", logoFile: "codex-logo",
             defaultMetrics: [.windowRemaining, .resetCountdown], magpieID: "codex"),
        Info(id: "kimi", title: "Kimi Code", logoFile: "kimi-logo-mark",
             defaultMetrics: [.windowRemaining, .resetCountdown], magpieID: "kimi"),
        Info(id: "magpie", title: "Magpie", logoFile: "magpie-logo",
             defaultMetrics: [.todayTokens], magpieID: nil),
        Info(id: "qwen", title: "Qwen", logoFile: "qwen-logo",
             defaultMetrics: [.windowRemaining, .todayTokens], magpieID: "qwen"),
        Info(id: "qianfan", title: "QianFan", logoFile: "qianfan-logo",
             defaultMetrics: [.windowRemaining, .todayTokens], magpieID: "qianfan"),
        Info(id: "deepseek", title: "DeepSeek", logoFile: "deepseek-logo",
             defaultMetrics: [.balance, .todayTokens], magpieID: "deepseek"),
    ]

    static func info(_ id: String) -> Info? { all.first { $0.id == id } }
}

private let providerSupportedMetrics: [String: Set<ProviderMetric>] = [
    "codex": [.windowRemaining, .resetCountdown],
    "kimi": [.windowRemaining, .todayTokens, .resetCountdown],
    "magpie": [.todayTokens],
    "qwen": [.windowRemaining, .todayTokens],
    "qianfan": [.windowRemaining, .todayTokens],
    "deepseek": [.balance, .todayTokens],
]

/// 三区域独立显示配置。只读 Magpie、只写自己的 UserDefaults，
/// 隐藏供应商不删除其数据，也不改动 Magpie 的原始配置。
final class DisplayConfig {
    static let shared = DisplayConfig()

    private static let storeKey = "displayConfig.v1"
    private let defaults: UserDefaults

    /// 配置变化回调：面板改配置后 Touch Bar / 菜单栏即时重建，无需重启。
    var onChange: (() -> Void)?

    /// provider id -> surface -> entry。未写入的 surface 用默认值。
    private(set) var entries: [String: [DisplaySurface: SurfaceEntry]] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    // MARK: 读取

    /// 某区域当前显示且已排序的供应商 id。
    func visibleProviders(_ surface: DisplaySurface) -> [String] {
        ProviderCatalog.all
            .map(\.id)
            .filter { entry($0, surface).enabled }
            .sorted { order($0, surface) < order($1, surface) }
    }

    func metrics(_ providerID: String, _ surface: DisplaySurface) -> [ProviderMetric] {
        entry(providerID, surface).metrics
    }

    func entry(_ providerID: String, _ surface: DisplaySurface) -> SurfaceEntry {
        if var stored = entries[providerID]?[surface] {
            let supported = providerSupportedMetrics[providerID] ?? [.windowRemaining]
            let valid = stored.metrics.filter { supported.contains($0) }
            stored.metrics = valid.isEmpty ? Self.defaultMetrics(providerID) : valid
            return stored
        }
        return Self.defaultEntry(providerID: providerID, surface: surface)
    }

    // MARK: 写入（即时生效 + 持久化）

    func setEnabled(_ providerID: String, _ surface: DisplaySurface, _ enabled: Bool) {
        var entry = self.entry(providerID, surface)
        guard entry.enabled != enabled else { return }
        entry.enabled = enabled
        // 隐藏只是移除显示，不重排；重新开启时回到用户原来的位置。
        write(providerID, surface, entry)
    }

    func setMetrics(_ providerID: String, _ surface: DisplaySurface, _ metrics: [ProviderMetric]) {
        var entry = self.entry(providerID, surface)
        guard entry.metrics != metrics else { return }
        let supported = providerSupportedMetrics[providerID] ?? [.windowRemaining]
        let valid = metrics.filter { supported.contains($0) }
        // 至少保留一个有意义的指标，否则空白栏位既没有信息也仍可点击。
        entry.metrics = valid.isEmpty ? Self.defaultMetrics(providerID) : valid
        write(providerID, surface, entry)
    }

    /// 把 providerID 移动到 surface 清单里的第 index 位（0 起）。
    func move(_ providerID: String, _ surface: DisplaySurface, to index: Int) {
        var ids = visibleProviders(surface)
        guard let from = ids.firstIndex(of: providerID) else { return }
        let target = min(max(index, 0), ids.count - 1)
        guard from != target else { return }
        ids.remove(at: from)
        ids.insert(providerID, at: target)
        // 给未显示的供应商也分配稳定位置：重新显示时回到这次排序后的相对位置，
        // 而不是因为隐藏期间没有 order 更新而突然跳到别处。
        let hidden = ProviderCatalog.all.map(\.id)
            .filter { !ids.contains($0) }
            .sorted { order($0, surface) < order($1, surface) }
        ids.append(contentsOf: hidden)
        for (position, id) in ids.enumerated() {
            var entry = self.entry(id, surface)
            entry.order = position
            write(id, surface, entry)
        }
    }

    // MARK: Magpie 联动

    /// Magpie 当前配置的供应商 id。Quoton 只消费这份清单做「可用」标注，
    /// 不因为某供应商不在 Magpie 里就删除本地配置。
    func magpieConfiguredIDs(_ snapshot: MagpieProvider.Snapshot) -> Set<String> {
        Set(snapshot.quotas.compactMap { quota in
            ProviderCatalog.all.first { $0.magpieID == quota.provider }?.id
        })
    }

    // MARK: 默认值与持久化

    private static func defaultEntry(providerID: String, surface: DisplaySurface) -> SurfaceEntry {
        let metrics = ProviderCatalog.info(providerID)?.defaultMetrics ?? [.windowRemaining]
        switch surface {
        case .touchBar:
            // 生产 Touch Bar 目前固定三家；新增供应商默认不进 Touch Bar，
            // 由用户在面板里显式开启，避免未经确认就改动线上栏位。
            let on = ["codex", "kimi", "magpie"].contains(providerID)
            return SurfaceEntry(enabled: on, order: defaultOrder(providerID), metrics: metrics)
        case .menuBar:
            // 线上状态栏目前只有图标；默认不往上面加文字，
            // 由用户在面板里显式选择要显示哪些供应商，避免擅自改变现有外观。
            return SurfaceEntry(enabled: false, order: defaultOrder(providerID),
                                metrics: metrics)
        case .panel:
            return SurfaceEntry(enabled: true, order: defaultOrder(providerID), metrics: metrics)
        }
    }

    private static func defaultOrder(_ providerID: String) -> Int {
        ProviderCatalog.all.firstIndex { $0.id == providerID } ?? 99
    }

    private static func defaultMetrics(_ providerID: String) -> [ProviderMetric] {
        ProviderCatalog.info(providerID)?.defaultMetrics ?? [.windowRemaining]
    }

    private func order(_ providerID: String, _ surface: DisplaySurface) -> Int {
        entry(providerID, surface).order
    }

    private func persistOrder(_ providerID: String, _ surface: DisplaySurface, _ order: Int) {
        var bySurface = entries[providerID] ?? [:]
        var stored = bySurface[surface] ?? Self.defaultEntry(providerID: providerID, surface: surface)
        stored.order = order
        bySurface[surface] = stored
        entries[providerID] = bySurface
    }

    private func write(_ providerID: String, _ surface: DisplaySurface, _ entry: SurfaceEntry) {
        var bySurface = entries[providerID] ?? [:]
        bySurface[surface] = entry
        entries[providerID] = bySurface
        persist()
        onChange?()
        DisplayConfigPublisher.shared.bump()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: Self.storeKey)
    }

    private func load() {
        guard let data = defaults.data(forKey: Self.storeKey),
              let decoded = try? JSONDecoder().decode([String: [DisplaySurface: SurfaceEntry]].self,
                                                      from: data) else { return }
        entries = decoded
        normalizeOrder()
        persist()
    }

    /// 早期拖拽版本只给可见项重排，可能留下重复 order 和隐藏项的大空洞。
    /// 启动时仅整理排序权重：保持各区域当前的可见顺序与隐藏相对顺序，不改开关和指标。
    private func normalizeOrder() {
        for surface in DisplaySurface.allCases {
            let visible = ProviderCatalog.all.map(\.id)
                .filter { entry($0, surface).enabled }
                .sorted { order($0, surface) < order($1, surface) }
            let hidden = ProviderCatalog.all.map(\.id)
                .filter { !entry($0, surface).enabled }
                .sorted { order($0, surface) < order($1, surface) }
            for (position, id) in (visible + hidden).enumerated() {
                persistOrder(id, surface, position)
            }
        }
    }
}
