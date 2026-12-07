import Foundation
import Security

enum QwenWebCookieError: LocalizedError {
    case empty
    case invalid
    case oversized
    case keychain(OSStatus)
    case invalidEnvelope
    case invalidUsage
    case invalidWindow
    case invalidReset
    case missingWindow

    var errorDescription: String? {
        switch self {
        case .empty:
            return L("Paste the Cookie header from the signed-in Qwen console.",
                     "请粘贴已登录千问控制台的 Cookie 请求头。")
        case .invalid:
            return L("The Cookie header must be one printable ASCII line.",
                     "Cookie 必须是单行可打印 ASCII，不能包含换行或控制字符。")
        case .oversized:
            return L("The Cookie header is too large.", "Cookie 内容过大。")
        case .keychain:
            return L("Could not access macOS Keychain.", "无法访问 macOS 钥匙串。")
        case .invalidEnvelope:
            return L("Qwen returned an unexpected response.",
                     "千问返回了无法识别的响应。")
        case .invalidUsage:
            return L("Qwen returned no valid Token Plan usage window.",
                     "千问没有返回有效的 Token Plan 用量窗口。")
        case .invalidWindow:
            return L("Qwen returned an invalid usage ratio.",
                     "千问返回的用量比例无效。")
        case .invalidReset:
            return L("Qwen returned an invalid reset time.",
                     "千问返回的重置时间无效。")
        case .missingWindow:
            return L("Qwen returned no usable quota window.",
                     "千问没有返回可用的额度窗口。")
        }
    }
}

/// Parses only the normalized, read-only values needed by Quoton.
/// Raw Cookie headers, secToken values and upstream bodies never leave this layer.
enum QwenWebPlanParser {
    static let maxBodyBytes = 1024 * 1024
    static let maxCookieBytes = 64 * 1024

    static func normalizeCookie(_ raw: String) throws -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("cookie:") {
            value = String(value.dropFirst("cookie:".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !value.isEmpty else { throw QwenWebCookieError.empty }
        guard value.utf8.count <= maxCookieBytes else { throw QwenWebCookieError.oversized }
        guard value.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value <= 0x7e }) else {
            throw QwenWebCookieError.invalid
        }
        return value
    }

    static func secToken(from data: Data) throws -> String {
        let root = try object(data)
        guard let payload = root["data"] as? [String: Any],
              let token = payload["secToken"] as? String else {
            throw QwenWebCookieError.invalidEnvelope
        }
        let value = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw QwenWebCookieError.invalidEnvelope }
        return value
    }

    static func parsePlan(usage: Data,
                          subscription: Data? = nil,
                          quota: Data? = nil,
                          now: Date = Date()) throws -> QwenPlan {
        let usageData = try businessPayload(usage)
        let subscriptionData = subscription.flatMap { try? businessPayload($0) }
        let quotaData = quota.flatMap { try? businessPayload($0) }
        let spec = (subscriptionData?["specCode"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let status = (subscriptionData?["status"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var windows: [QwenPlanWindow] = []
        let definitions: [(field: String, reset: String, key: String, quotaKey: String, label: String)] = [
            ("per1MonthPercentage", "per1MonthResetTime", "monthly", "monthly", "月度 Credits"),
            ("per1WeekPercentage", "per1WeekResetTime", "weekly", "weekly", "每周 Credits"),
            ("per5HourPercentage", "per5HourResetTime", "five_hour", "five_hour", "5 小时 Credits"),
        ]
        for definition in definitions {
            guard let rawRatio = usageData[definition.field] else { continue }
            guard let ratio = number(rawRatio), ratio.isFinite, (0...1).contains(ratio) else {
                throw QwenWebCookieError.invalidWindow
            }
            let resetAt = try resetDate(usageData[definition.reset])
            let limit = quotaLimit(quotaData, spec: spec, key: definition.quotaKey)
            windows.append(QwenPlanWindow(
                key: definition.key,
                label: definition.label,
                limit: limit,
                usedPercent: ratio * 100,
                resetAt: resetAt,
                unit: "Credits"
            ))
        }
        guard !windows.isEmpty else { throw QwenWebCookieError.missingWindow }

        let plan = spec.isEmpty ? "Token Plan" : planTitle(spec)
        return QwenPlan(
            plan: plan,
            status: status,
            source: "官网 Cookie",
            note: "TokenPlan 个人版",
            observedAt: now,
            maxAge: 900,
            windows: windows
        )
    }

    private static func planTitle(_ spec: String) -> String {
        switch spec.lowercased() {
        case "lite": return "Lite"
        case "essential": return "Essential"
        case "standard": return "Standard"
        case "pro": return "Pro"
        default: return spec
        }
    }

    private static func quotaLimit(_ root: [String: Any]?,
                                   spec: String,
                                   key: String) -> Double? {
        guard !spec.isEmpty,
              let specData = root?[spec] as? [String: Any],
              let raw = specData[key],
              let value = number(raw),
              value.isFinite,
              value > 0 else { return nil }
        return value
    }

    private static func resetDate(_ raw: Any?) throws -> Date? {
        guard let raw else { return nil }
        guard let milliseconds = number(raw),
              milliseconds.isFinite,
              milliseconds >= 0,
              milliseconds <= 8_640_000_000_000_000 else {
            throw QwenWebCookieError.invalidReset
        }
        return Date(timeIntervalSince1970: milliseconds / 1000)
    }

    private static func number(_ raw: Any) -> Double? {
        if let number = raw as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            let value = number.doubleValue
            return value.isFinite ? value : nil
        }
        if let text = raw as? String,
           let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
           value.isFinite {
            return value
        }
        return nil
    }

    private static func object(_ data: Data) throws -> [String: Any] {
        guard data.count <= maxBodyBytes else { throw QwenWebCookieError.invalidEnvelope }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw QwenWebCookieError.invalidEnvelope
        }
        return root
    }

    private static func businessPayload(_ data: Data) throws -> [String: Any] {
        let root = try object(data)
        if let code = root["code"], String(describing: code) != "200" {
            throw QwenWebCookieError.invalidEnvelope
        }
        guard let outer = root["data"] as? [String: Any],
              let dataV2 = outer["DataV2"] as? [String: Any],
              let ret = dataV2["ret"] as? [Any],
              let first = ret.first as? String,
              first.hasPrefix("SUCCESS::"),
              let result = dataV2["data"] as? [String: Any] else {
            throw QwenWebCookieError.invalidEnvelope
        }
        if let success = result["success"] as? Bool, !success {
            throw QwenWebCookieError.invalidEnvelope
        }
        if let code = result["code"] as? String, code != "SUCCESS" {
            throw QwenWebCookieError.invalidEnvelope
        }
        guard let payload = result["data"] as? [String: Any] else {
            throw QwenWebCookieError.invalidEnvelope
        }
        return payload
    }
}

private final class QwenNoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// User-authorized Console Cookie provider. The user pastes the official page
/// Cookie once; Quoton stores it in Keychain and sends it only to the two
/// fixed Qwen console hosts needed for the read-only Token Plan endpoint.
final class QwenWebCookieProvider {
    typealias Completion = (QwenPlan?, String?, Bool) -> Void

    private enum RequestFailure {
        case unauthorized
        case rateLimited
        case network
        case timedOut
        case redirect
        case invalidResponse
        case http(Int)

        var message: String {
            switch self {
            case .unauthorized:
                return L("The Qwen console Cookie expired. Sign in to Safari again and paste a fresh Cookie.",
                         "千问官网 Cookie 已失效。请重新登录 Safari 后粘贴新的 Cookie。")
            case .rateLimited:
                return L("Qwen temporarily rate-limited usage queries.",
                         "千问暂时限制了额度查询请求。")
            case .network:
                return L("Could not reach the Qwen console.",
                         "无法连接千问控制台。")
            case .timedOut:
                return L("The Qwen console request timed out.",
                         "千问控制台请求超时。")
            case .redirect:
                return L("Qwen redirected the request; it was blocked for safety.",
                         "千问返回了重定向；为安全起见已阻止。")
            case .invalidResponse:
                return L("The Qwen console returned invalid or unrecognized data.",
                         "千问控制台返回了无效或无法识别的数据。")
            case .http(let status):
                return L("Qwen console HTTP \(status).", "千问控制台 HTTP \(status)。")
            }
        }

        var retryAfter: TimeInterval {
            switch self {
            case .unauthorized: return 300
            case .rateLimited: return 900
            default: return 60
            }
        }
    }

    private enum Outcome {
        case plan(QwenPlan)
        case failed(RequestFailure)
    }

    private static let keychainService = "app.quotastrip.qwen-web-cookie"
    private static let keychainAccount = "cookie-header"
    private static let cacheKey = "app.quotastrip.qwen-web-cookie.plan.v1"
    private static let cacheDateKey = "app.quotastrip.qwen-web-cookie.planAt.v1"
    private static let userInfoURL =
        URL(string: "https://platform-home.qianwenai.com/tool/user/info.json")!
    private static let gatewayURL =
        URL(string: "https://cs-data.qianwenai.com/data/api.json")!
    private static let consoleURL =
        "https://platform.qianwenai.com/home/analytics/token-plan/individual"
    private static let apiPrefix =
        "zeldaHttp.apikeyMgr./tokenplan/personal/api/v2/"
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 45
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        return URLSession(configuration: configuration,
                          delegate: QwenNoRedirectDelegate(),
                          delegateQueue: nil)
    }()

    private var lastGood: QwenPlan?
    private var cachedAt: Date?
    private var cooldownUntil: Date?
    private var lastError: String?
    private var inFlight = false
    private var completions: [Completion] = []
    private(set) var configured: Bool
    private let fetchQueue = DispatchQueue(label: "app.quotastrip.qwen-web-cookie",
                                           qos: .utility)

    init() {
        configured = ProcessInfo.processInfo.environment["QS_DISABLE_REFRESH"] == "1"
            ? false
            : Self.readCookie() != nil
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey),
           let plan = try? JSONDecoder().decode(QwenPlan.self, from: data) {
            lastGood = plan
            cachedAt = UserDefaults.standard.object(forKey: Self.cacheDateKey) as? Date
        }
    }

    var lastKnownError: String? { lastError }

    func saveCookie(_ raw: String) throws {
        let cookie = try QwenWebPlanParser.normalizeCookie(raw)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: Data(cookie.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecItemNotFound {
            var item = query
            attributes.forEach { item[$0.key] = $0.value }
            let status = SecItemAdd(item as CFDictionary, nil)
            guard status == errSecSuccess else { throw QwenWebCookieError.keychain(status) }
        } else if update != errSecSuccess {
            throw QwenWebCookieError.keychain(update)
        }
        configured = true
    }

    func removeCookie() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
        ]
        SecItemDelete(query as CFDictionary)
        lastGood = nil
        cachedAt = nil
        cooldownUntil = nil
        lastError = nil
        UserDefaults.standard.removeObject(forKey: Self.cacheKey)
        UserDefaults.standard.removeObject(forKey: Self.cacheDateKey)
        configured = false
    }

    func fetch(force: Bool = false, completion: @escaping Completion) {
        precondition(Thread.isMainThread)
        if inFlight {
            completions.append(completion)
            return
        }
        let now = Date()
        if let until = cooldownUntil, until > now {
            completion(lastGood, lastError, true)
            return
        }
        if !force, let plan = lastGood, let at = cachedAt,
           now.timeIntervalSince(at) < 60 {
            completion(plan, nil, plan.isStale(at: now))
            return
        }
        completions.append(completion)
        inFlight = true
        fetchQueue.async { [weak self] in
            guard let self else { return }
            let outcome = self.readPlan()
            DispatchQueue.main.async {
                self.inFlight = false
                let callbacks = self.completions
                self.completions.removeAll()
                switch outcome {
                case .plan(var plan):
                    plan = QwenPlan(
                        plan: plan.plan,
                        status: plan.status,
                        source: plan.source,
                        note: plan.note,
                        observedAt: Date(),
                        maxAge: plan.maxAge,
                        windows: plan.windows
                    )
                    self.lastGood = plan
                    self.cachedAt = Date()
                    self.cooldownUntil = nil
                    self.lastError = nil
                    if let data = try? JSONEncoder().encode(plan) {
                        UserDefaults.standard.set(data, forKey: Self.cacheKey)
                        UserDefaults.standard.set(self.cachedAt, forKey: Self.cacheDateKey)
                    }
                    callbacks.forEach { $0(plan, nil, plan.isStale()) }
                case .failed(let failure):
                    self.lastError = failure.message
                    self.cooldownUntil = Date().addingTimeInterval(failure.retryAfter)
                    callbacks.forEach { $0(self.lastGood, failure.message, true) }
                }
            }
        }
    }

    private func readPlan() -> Outcome {
        guard let rawCookie = Self.readCookie(),
              let cookie = try? QwenWebPlanParser.normalizeCookie(rawCookie) else {
            return .failed(.unauthorized)
        }
        let secToken: String
        switch request(url: Self.userInfoURL,
                       method: "GET",
                       cookie: cookie,
                       referer: Self.consoleURL) {
        case .data(let data):
            guard let token = try? QwenWebPlanParser.secToken(from: data) else {
                return .failed(.invalidResponse)
            }
            secToken = token
        case .failed(let failure):
            return .failed(failure)
        }

        guard case .data(let usage) = gateway(action: "usage",
                                              cookie: cookie,
                                              secToken: secToken) else {
            return .failed(.invalidResponse)
        }
        let subscription: Data?
        if case .data(let data) = gateway(action: "subscription",
                                          cookie: cookie,
                                          secToken: secToken,
                                          data: ["commodityCode": "sfm_tokenplansolo_public_cn"]) {
            subscription = data
        } else {
            subscription = nil
        }
        let quota: Data?
        if case .data(let data) = gateway(action: "quota-config",
                                          cookie: cookie,
                                          secToken: secToken) {
            quota = data
        } else {
            quota = nil
        }
        do {
            return .plan(try QwenWebPlanParser.parsePlan(
                usage: usage,
                subscription: subscription,
                quota: quota
            ))
        } catch {
            return .failed(.invalidResponse)
        }
    }

    private enum ResponseOutcome {
        case data(Data)
        case failed(RequestFailure)
    }

    private func gateway(action: String,
                         cookie: String,
                         secToken: String,
                         data extra: [String: Any] = [:]) -> ResponseOutcome {
        let api = Self.apiPrefix + action
        var components = URLComponents(url: Self.gatewayURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "product", value: "sfm_bailian"),
            URLQueryItem(name: "action", value: "BroadScopeAspnGateway"),
            URLQueryItem(name: "api", value: api),
            URLQueryItem(name: "_t", value: Self.milliseconds(Date())),
        ]
        var data: [String: Any] = [
            "cornerstoneParam": [
                "domain": "platform.qianwenai.com",
                "consoleSite": "QIANWENAI",
                "console": "ONE_CONSOLE",
                "xsp_lang": "zh-CN",
                "protocol": "V2",
                "productCode": "p_efm",
            ],
        ]
        extra.forEach { data[$0.key] = $0.value }
        let params: [String: Any] = ["Api": api, "Data": data, "V": "1.0"]
        guard let paramsData = try? JSONSerialization.data(withJSONObject: params,
                                                           options: [.sortedKeys]),
              let paramsJSON = String(data: paramsData, encoding: .utf8) else {
            return .failed(.invalidResponse)
        }
        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "product", value: "sfm_bailian"),
            URLQueryItem(name: "action", value: "BroadScopeAspnGateway"),
            URLQueryItem(name: "sec_token", value: secToken),
            URLQueryItem(name: "region", value: "cn-beijing"),
            URLQueryItem(name: "params", value: paramsJSON),
            URLQueryItem(name: "api", value: api),
        ]
        guard let url = components.url,
              let body = form.percentEncodedQuery?.data(using: .utf8) else {
            return .failed(.invalidResponse)
        }
        return request(
            url: url,
            method: "POST",
            cookie: cookie,
            referer: Self.consoleURL,
            contentType: "application/x-www-form-urlencoded",
            body: body
        )
    }

    private func request(url: URL,
                         method: String,
                         cookie: String,
                         referer: String,
                         contentType: String? = nil,
                         body: Data? = nil) -> ResponseOutcome {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.httpBody = body
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")
        request.setValue(referer, forHTTPHeaderField: "Referer")
        request.setValue("https://platform.qianwenai.com", forHTTPHeaderField: "Origin")
        if let contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }

        let semaphore = DispatchSemaphore(value: 0)
        let lock = NSLock()
        var finished = false
        var outcome: ResponseOutcome = .failed(.network)
        let task = Self.session.dataTask(with: request) { data, response, error in
            lock.lock()
            defer {
                finished = true
                lock.unlock()
                semaphore.signal()
            }
            if error != nil {
                outcome = .failed((error as NSError?)?.code == NSURLErrorTimedOut
                                  ? .timedOut : .network)
                return
            }
            guard let http = response as? HTTPURLResponse else {
                outcome = .failed(.invalidResponse)
                return
            }
            switch http.statusCode {
            case 200:
                guard let data, !data.isEmpty, data.count <= QwenWebPlanParser.maxBodyBytes else {
                    outcome = .failed(.invalidResponse)
                    return
                }
                outcome = .data(data)
            case 301, 302, 303, 307, 308:
                outcome = .failed(.redirect)
            case 401, 403:
                outcome = .failed(.unauthorized)
            case 429:
                outcome = .failed(.rateLimited)
            default:
                outcome = .failed(.http(http.statusCode))
            }
        }
        task.resume()
        let wait = semaphore.wait(timeout: .now() + 20)
        lock.lock()
        if wait == .timedOut && !finished {
            finished = true
            task.cancel()
            outcome = .failed(.timedOut)
        }
        let result = outcome
        lock.unlock()
        return result
    }

    private static func milliseconds(_ date: Date) -> String {
        String(Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    private static func readCookie() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { return nil }
        return try? QwenWebPlanParser.normalizeCookie(value)
    }
}
