import Foundation

/// 云端 AI 解析（可选，默认关）：用户自带 API Key，走 OpenAI 兼容的 Chat Completions。
/// 任何失败（超时 / 网络 / 返回不是合法 JSON）都返回 nil，调用方静默回退本地解析。
/// Key 只从 Keychain 读，不打日志、不落文件。
enum CloudAIParser {
    private static let timeout: TimeInterval = 8

    /// 尝试云端解析；成功返回结果（isCloudParsed = true），失败返回 nil。
    static func parse(_ rawText: String) async -> ParsedReminder? {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let content = await chatCompletion(userText: text) else { return nil }
        return mapToParsedReminder(content: content, originalText: text)
    }

    /// 测试连接：发一条最小请求，成功返回 true。
    static func testConnection() async -> Bool {
        guard let request = makeRequest(messages: [
            ["role": "user", "content": "ping"],
        ], maxTokens: 1) else { return false }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return false }
            return extractContent(from: data) != nil
        } catch {
            return false
        }
    }

    // MARK: - Request

    private static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        return URLSession(configuration: configuration)
    }

    private static func makeRequest(messages: [[String: String]], maxTokens: Int? = nil) -> URLRequest? {
        guard let apiKey = KeychainHelper.loadAPIKey(), !apiKey.isEmpty else { return nil }
        let base = AppSettings.cloudAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return nil }
        let trimmedBase = base.hasSuffix("/") ? String(base.dropLast()) : base
        guard let url = URL(string: "\(trimmedBase)/chat/completions") else { return nil }

        var body: [String: Any] = [
            "model": AppSettings.cloudAIModel,
            "messages": messages,
            "temperature": 0,
        ]
        if let maxTokens {
            body["max_tokens"] = maxTokens
        }
        guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = bodyData
        request.timeoutInterval = timeout
        return request
    }

    private static func chatCompletion(userText: String) async -> String? {
        let now = Date()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let nowText = formatter.string(from: now)
        let timeZone = TimeZone.current.identifier
        let weekday = ReminderItem.weekdayName(Calendar.current.component(.weekday, from: now))

        let systemPrompt = """
        你是一个中文提醒解析器。当前时间是 \(nowText)（\(weekday)，时区 \(timeZone)）。
        把用户的一句话解析成严格 JSON，只输出 JSON 本身，不要输出任何其他文字、解释或代码块标记。
        JSON 字段：
        - title: string，去掉时间词后的简短标题
        - category: 只能是 "待办"、"日程"、"取件"、"票务"、"记账"、"笔记" 之一
        - dateISO: 提醒时间的 ISO8601 字符串（带时区，如 2026-12-01T15:00:00+08:00）；没提到具体日期时间时为 null
        - repeat: 只能是 "none"、"daily"、"weekdays"、"weekends"、"weekly" 之一
        - advanceMinutes: 提前提醒分钟数（整数），没提到时为 null
        - pickupCode: 取件码/取餐码字符串，没有时为 null
        - amount: 金额数字（元），没有时为 null
        - expenseCategory: 记账子分类，只能是 "餐饮"、"交通"、"购物"、"娱乐"、"医疗"、"其他" 之一；非记账时为 null
        - priority: 只能是 "urgent"、"normal"、"low" 之一
        - note: 备注字符串（如车次、座位、柜号），没有时为 null
        """

        let customInstruction = AppSettings.customAIInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullSystemPrompt = customInstruction.isEmpty
            ? systemPrompt
            : systemPrompt + "\n\n用户自定义偏好（优先遵循）：\n" + customInstruction

        guard let request = makeRequest(messages: [
            ["role": "system", "content": fullSystemPrompt],
            ["role": "user", "content": userText],
        ]) else { return nil }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return extractContent(from: data)
        } catch {
            return nil
        }
    }

    private static func extractContent(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String,
              !content.isEmpty else { return nil }
        return content
    }

    // MARK: - Mapping

    /// 防御性映射：先用本地解析兜底，再用云端字段覆盖有效值。
    private static func mapToParsedReminder(content: String, originalText: String) -> ParsedReminder? {
        let cleaned = stripCodeFences(content)
        guard let data = cleaned.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        var result = NaturalLanguageParser.parse(originalText)
        result.isCloudParsed = true

        if let title = object["title"] as? String {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                result.title = trimmed
            }
        }
        if let categoryText = object["category"] as? String,
           let category = category(from: categoryText) {
            result.category = category
        }
        if let dateText = object["dateISO"] as? String,
           let date = parseISODate(dateText) {
            result.targetDate = date
            let components = Calendar.current.dateComponents([.hour, .minute, .weekday], from: date)
            result.hour = components.hour ?? result.hour
            result.minute = components.minute ?? result.minute
            result.weekday = components.weekday ?? result.weekday
        }
        if let repeatText = object["repeat"] as? String,
           let rule = repeatRule(from: repeatText) {
            result.repeatRule = rule
            if rule != .once {
                result.targetDate = nil
            }
        }
        if let advance = object["advanceMinutes"] as? NSNumber {
            result.advanceMinutes = max(0, advance.intValue)
        }
        if let code = object["pickupCode"] as? String {
            let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                result.pickupCode = trimmed
            }
        }
        if let amount = object["amount"] as? NSNumber {
            result.amountText = String(format: "¥%.2f", amount.doubleValue)
        }
        if let expense = object["expenseCategory"] as? String,
           ReminderItem.expenseCategories.contains(expense) {
            result.expenseCategory = expense
        }
        if let priorityText = object["priority"] as? String,
           let priority = ReminderPriority(rawValue: priorityText) {
            result.priority = priority
        }
        if let note = object["note"] as? String {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                result.notes = result.notes.isEmpty ? trimmed : "\(result.notes)（\(trimmed)）"
            }
        }
        return result
    }

    private static func stripCodeFences(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```") {
            if let firstNewline = result.firstIndex(of: "\n") {
                result = String(result[result.index(after: firstNewline)...])
            }
            if result.hasSuffix("```") {
                result = String(result.dropLast(3))
            }
        }
        // 兜底：截取第一个 { 到最后一个 } 之间的内容。
        if let start = result.firstIndex(of: "{"), let end = result.lastIndex(of: "}"), start < end {
            result = String(result[start...end])
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseISODate(_ text: String) -> Date? {
        let withTimeZone = ISO8601DateFormatter()
        withTimeZone.formatOptions = [.withInternetDateTime]
        if let date = withTimeZone.date(from: text) {
            return date
        }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) {
            return date
        }
        let plain = DateFormatter()
        plain.locale = Locale(identifier: "en_US_POSIX")
        plain.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return plain.date(from: text)
    }

    private static func category(from text: String) -> ReminderCategory? {
        switch text {
        case "待办", "todo": return .todo
        case "日程", "schedule": return .schedule
        case "取件", "pickup": return .pickup
        case "票务", "ticket": return .ticket
        case "记账", "expense": return .expense
        case "笔记", "note": return .note
        default: return nil
        }
    }

    private static func repeatRule(from text: String) -> RepeatRule? {
        switch text {
        case "none", "once": return .once
        case "daily": return .daily
        case "weekdays": return .weekdays
        case "weekends": return .weekends
        case "weekly": return .weekly
        default: return nil
        }
    }
}
