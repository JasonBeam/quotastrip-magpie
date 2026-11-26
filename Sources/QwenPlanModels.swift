import Foundation

/// 千问 Token Plan 的一个额度窗口。
/// `usedPercent` 是已用百分比；剩余百分比始终由已用值计算。
struct QwenPlanWindow: Equatable, Codable {
    let key: String
    let label: String
    let limit: Double?
    let usedPercent: Double
    let resetAt: Date?
    let unit: String

    var remainingPercent: Double { min(100, max(0, 100 - usedPercent)) }

    var usedCredits: Double? {
        guard let limit, limit.isFinite, limit > 0 else { return nil }
        return limit * min(100, max(0, usedPercent)) / 100
    }

    var remainingCredits: Double? {
        guard let limit, let usedCredits else { return nil }
        return max(0, limit - usedCredits)
    }
}

/// 面板与 Touch Bar 共用的千问 Token Plan 读数。
struct QwenPlan: Equatable, Codable {
    let plan: String
    let status: String
    let source: String
    let note: String
    let observedAt: Date?
    let maxAge: TimeInterval
    let windows: [QwenPlanWindow]

    /// 面板只关心月度窗口；没有 monthly 键时退回第一个窗口。
    var monthlyWindow: QwenPlanWindow? {
        windows.first { $0.key == "monthly" } ?? windows.first
    }

    func isStale(at now: Date = Date()) -> Bool {
        guard let observedAt else { return true }
        return now.timeIntervalSince(observedAt) > maxAge
    }
}
