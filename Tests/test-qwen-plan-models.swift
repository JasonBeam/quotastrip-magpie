import Foundation

func L(_ en: String, _ zh: String) -> String { zh }

/// Shared Qwen plan model tests. These only exercise in-memory values.
@main
struct QwenPlanModelTests {
    static var checks = 0

    static func expect(_ condition: @autoclosure () -> Bool, _ name: String) {
        checks += 1
        if !condition() { fatalError("FAIL: \(name)") }
    }

    static func main() {
        let zero = QwenPlanWindow(
            key: "monthly", label: "", limit: nil,
            usedPercent: 0, resetAt: nil, unit: "")
        let full = QwenPlanWindow(
            key: "monthly", label: "", limit: nil,
            usedPercent: 100, resetAt: nil, unit: "")
        expect(zero.remainingPercent == 100, "used 0 means 100% remaining")
        expect(full.remainingPercent == 0, "used 100 means 0% remaining")

        let zeroWithLimit = QwenPlanWindow(
            key: "monthly", label: "", limit: 80_000,
            usedPercent: 0, resetAt: nil, unit: "Credits")
        let fullWithLimit = QwenPlanWindow(
            key: "monthly", label: "", limit: 80_000,
            usedPercent: 100, resetAt: nil, unit: "Credits")
        expect(zeroWithLimit.usedCredits == 0
               && zeroWithLimit.remainingCredits == 80_000,
               "0% derives zero used and full remaining credits")
        expect(fullWithLimit.usedCredits == 80_000
               && fullWithLimit.remainingCredits == 0,
               "100% derives full used and zero remaining credits")
        expect(zero.usedCredits == nil && zero.remainingCredits == nil,
               "missing limit keeps absolute credits nil")

        let now = Date()
        let fresh = QwenPlan(
            plan: "Standard", status: "VALID", source: "官网 Cookie", note: "",
            observedAt: now.addingTimeInterval(-899), maxAge: 900,
            windows: [zero])
        let aged = QwenPlan(
            plan: "Standard", status: "VALID", source: "官网 Cookie", note: "",
            observedAt: now.addingTimeInterval(-901), maxAge: 900,
            windows: [zero])
        let unknown = QwenPlan(
            plan: "Standard", status: "VALID", source: "官网 Cookie", note: "",
            observedAt: nil, maxAge: 900, windows: [zero])
        expect(!fresh.isStale(at: now), "fresh plan stays valid")
        expect(aged.isStale(at: now), "aged plan becomes stale")
        expect(unknown.isStale(at: now), "missing observation time is stale")

        let second = QwenPlanWindow(
            key: "weekly", label: "每周 Credits", limit: 12_000,
            usedPercent: 25, resetAt: nil, unit: "Credits")
        let monthlyFallback = QwenPlan(
            plan: "Token Plan", status: "", source: "官网 Cookie", note: "",
            observedAt: now, maxAge: 900, windows: [second, zero])
        expect(monthlyFallback.monthlyWindow?.key == "monthly",
               "monthly window is preferred")

        let weeklyOnly = QwenPlan(
            plan: "Token Plan", status: "", source: "官网 Cookie", note: "",
            observedAt: now, maxAge: 900, windows: [second])
        expect(weeklyOnly.monthlyWindow?.key == "weekly",
               "the first available window is the fallback")

        let roundTrip = try! JSONDecoder().decode(
            QwenPlan.self,
            from: JSONEncoder().encode(fresh))
        expect(roundTrip == fresh, "plan survives UserDefaults cache coding")

        print("PASS: \(checks) Qwen plan model checks")
    }
}
