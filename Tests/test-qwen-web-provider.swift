import Foundation

func L(_ en: String, _ zh: String) -> String { zh }

/// Synthetic tests for the official-console Cookie parser. No Cookie, Keychain
/// item, Safari data or network endpoint is touched.
@main
struct QwenWebCookieParserTests {
    static var checks = 0

    static func expect(_ condition: @autoclosure () -> Bool, _ name: String) {
        checks += 1
        if !condition() { fatalError("FAIL: \(name)") }
    }

    static func rejected(_ body: Data,
                         subscription: Data? = nil,
                         quota: Data? = nil,
                         _ name: String) {
        do {
            _ = try QwenWebPlanParser.parsePlan(usage: body,
                                                subscription: subscription,
                                                quota: quota)
            fatalError("FAIL: \(name) (unexpectedly accepted)")
        } catch {
            checks += 1
        }
    }

    static func envelope(_ data: String) -> Data {
        Data("""
        {"code":"200","successResponse":true,
         "data":{"success":true,
           "DataV2":{"ret":["SUCCESS::ok"],
             "data":{"success":true,"code":"SUCCESS","data":\(data)}}}}
        """.utf8)
    }

    static let usage = envelope("""
    {
      "per5HourPercentage":0.0,
      "per5HourResetTime":1798790400000,
      "per1WeekPercentage":0.25,
      "per1WeekResetTime":1799318400000,
      "per1MonthPercentage":0.971,
      "per1MonthResetTime":1797350400000
    }
    """)

    static let subscription = envelope("""
    {"specCode":"standard","status":"VALID",
     "startTime":1760485497000,"endTime":1792022400000}
    """)

    static let quota = envelope("""
    {"standard":{"five_hour":3000,"weekly":12000,"monthly":54000}}
    """)

    static func main() throws {
        let cookie = try QwenWebPlanParser.normalizeCookie(
            "  Cookie: cna=abc; login_ticket=xyz  "
        )
        expect(cookie == "cna=abc; login_ticket=xyz", "Cookie prefix and outer whitespace removed")
        do {
            _ = try QwenWebPlanParser.normalizeCookie("a=1\r\nX-Evil: 1")
            fatalError("FAIL: newline-bearing Cookie accepted")
        } catch { checks += 1 }
        do {
            _ = try QwenWebPlanParser.normalizeCookie("a=中文")
            fatalError("FAIL: non-ASCII Cookie accepted")
        } catch { checks += 1 }
        do {
            _ = try QwenWebPlanParser.normalizeCookie(
                String(repeating: "a", count: QwenWebPlanParser.maxCookieBytes + 1)
            )
            fatalError("FAIL: oversized Cookie accepted")
        } catch { checks += 1 }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let plan = try QwenWebPlanParser.parsePlan(usage: usage,
                                                   subscription: subscription,
                                                   quota: quota,
                                                   now: now)
        expect(plan.plan == "Standard", "subscription spec title")
        expect(plan.status == "VALID", "subscription status")
        expect(plan.source == "官网 Cookie", "normalized source label")
        expect(plan.observedAt == now && plan.maxAge == 900, "observation timestamp and TTL")
        expect(plan.windows.count == 3, "monthly, weekly and 5h windows preserved")
        let monthly = plan.monthlyWindow
        expect(monthly?.key == "monthly", "monthly is the primary panel window")
        expect(abs((monthly?.remainingPercent ?? 0) - 2.9) < 1e-9, "monthly remaining is 2.9%")
        expect(monthly?.limit == 54000, "monthly quota-config limit")
        expect(abs((monthly?.usedCredits ?? -1) - 52434) < 1e-9,
               "monthly used credits derive from quota-config")
        expect(abs((monthly?.remainingCredits ?? -1) - 1566) < 1e-9,
               "monthly remaining credits derive from quota-config")
        expect(monthly?.resetAt == Date(timeIntervalSince1970: 1_797_350_400),
               "monthly reset is milliseconds")
        expect(plan.windows.first(where: { $0.key == "weekly" })?.remainingPercent == 75,
               "weekly remaining")
        expect(plan.windows.first(where: { $0.key == "weekly" })?.limit == 12000,
               "weekly quota limit")
        expect(plan.windows.first(where: { $0.key == "five_hour" })?.remainingPercent == 100,
               "5h remaining")
        expect(plan.windows.first(where: { $0.key == "five_hour" })?.limit == 3000,
               "5h quota limit")

        let roundTrip = try JSONDecoder().decode(
            QwenPlan.self,
            from: JSONEncoder().encode(plan)
        )
        expect(roundTrip == plan, "normalized plan survives Keychain-adjacent UserDefaults cache")

        let weeklyOnly = try QwenWebPlanParser.parsePlan(
            usage: envelope(#"{"per1WeekPercentage":0.4,"per1WeekResetTime":1799318400000}"#)
        )
        expect(weeklyOnly.windows.count == 1
               && weeklyOnly.monthlyWindow?.key == "weekly"
               && abs((weeklyOnly.monthlyWindow?.remainingPercent ?? 0) - 60) < 1e-9,
               "weekly-only account uses weekly window")
        expect(weeklyOnly.plan == "Token Plan", "missing subscription has neutral plan title")

        let zero = try QwenWebPlanParser.parsePlan(
            usage: envelope(#"{"per1MonthPercentage":0.0}"#)
        )
        let full = try QwenWebPlanParser.parsePlan(
            usage: envelope(#"{"per1MonthPercentage":1.0}"#)
        )
        expect(zero.monthlyWindow?.remainingPercent == 100, "used ratio 0 means 100% remaining")
        expect(full.monthlyWindow?.remainingPercent == 0, "used ratio 1 means 0% remaining")

        let tolerant = try QwenWebPlanParser.parsePlan(
            usage: usage,
            subscription: Data("not-json".utf8),
            quota: Data("not-json".utf8)
        )
        expect(tolerant.windows[0].limit == nil, "optional quota failure degrades to nil, not zero")
        expect(tolerant.plan == "Token Plan", "optional subscription failure degrades safely")

        rejected(Data(String(decoding: usage, as: UTF8.self)
            .replacingOccurrences(of: "0.971", with: "1.1").utf8),
                 "usage ratio above one")
        rejected(envelope(#"{"per1MonthPercentage":-0.1}"#), "negative usage ratio")
        rejected(envelope(#"{"per1MonthPercentage":"not-a-number"}"#), "nonnumeric string ratio")
        rejected(envelope(#"{"per1MonthPercentage":true}"#), "boolean usage ratio")
        rejected(envelope(#"{"per1MonthPercentage":0.3,"per1MonthResetTime":-1}"#),
                 "negative reset timestamp")
        rejected(envelope(#"{"unrelated":true}"#), "no quota window")
        rejected(Data("not-json".utf8), "invalid usage envelope")
        rejected(Data("[]".utf8), "array is not a usage envelope")
        rejected(Data(repeating: 0x20, count: QwenWebPlanParser.maxBodyBytes + 1),
                 "oversized usage envelope")

        let sec = Data(#"{"data":{"secToken":"short-lived-token"}}"#.utf8)
        let secToken = try QwenWebPlanParser.secToken(from: sec)
        expect(secToken == "short-lived-token",
               "secToken extracted without exposing raw Cookie")
        let badSec = Data(#"{"data":{"secToken":""}}"#.utf8)
        do {
            _ = try QwenWebPlanParser.secToken(from: badSec)
            fatalError("FAIL: empty secToken accepted")
        } catch { checks += 1 }

        print("PASS: \(checks) Qwen web Cookie parser checks")
    }
}
