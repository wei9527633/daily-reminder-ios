import Foundation

/// 一句中文快速记录的解析结果。全部在本地用规则解析，不联网、不调用任何 AI 服务。
struct ParsedReminder {
    var title: String
    var notes: String
    var category: ReminderCategory
    var priority: ReminderPriority
    var isPinned: Bool
    var hour: Int
    var minute: Int
    var repeatRule: RepeatRule
    var weekday: Int
    var targetDate: Date?
    var advanceMinutes: Int
    var pickupCode: String
    var amountText: String
    var expenseCategory: String
    /// true = 云端 AI 解析，false = 本地规则解析（界面角标用）。
    var isCloudParsed: Bool = false

    func makeItem() -> ReminderItem {
        ReminderItem(
            title: title,
            notes: notes,
            category: category,
            priority: priority,
            isPinned: isPinned,
            hour: hour,
            minute: minute,
            repeatRule: repeatRule,
            weekday: weekday,
            targetDate: targetDate,
            advanceMinutes: advanceMinutes,
            pickupCode: pickupCode,
            amountText: amountText,
            expenseCategory: expenseCategory
        )
    }

    var summaryText: String {
        var parts: [String] = [category.title]
        if priority != .normal {
            parts.append(priority.title)
        }
        if isPinned {
            parts.append("置顶")
        }
        if repeatRule == .once, let targetDate {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "M月d日 HH:mm"
            parts.append(formatter.string(from: targetDate))
        } else {
            parts.append(String(format: "%02d:%02d", hour, minute))
            switch repeatRule {
            case .daily: parts.append("每天")
            case .weekdays: parts.append("工作日")
            case .weekends: parts.append("周末")
            case .weekly: parts.append("每\(ReminderItem.weekdayName(weekday))")
            case .once: break
            }
        }
        if !pickupCode.isEmpty {
            parts.append("取件码 \(pickupCode)")
        }
        if !amountText.isEmpty {
            parts.append(amountText)
        }
        if !expenseCategory.isEmpty {
            parts.append(expenseCategory)
        }
        if advanceMinutes > 0 {
            if advanceMinutes % 1440 == 0 {
                parts.append("提前 \(advanceMinutes / 1440) 天")
            } else if advanceMinutes % 60 == 0 {
                parts.append("提前 \(advanceMinutes / 60) 小时")
            } else {
                parts.append("提前 \(advanceMinutes) 分钟")
            }
        }
        return parts.joined(separator: " · ")
    }
}

enum NaturalLanguageParser {
    static func parse(_ rawText: String) -> ParsedReminder {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let calendar = Calendar.current
        let now = Date()

        let pickupCode = extractPickupCode(from: text)
        let amountText = extractAmount(from: text)
        let ticketInfo = extractTicketInfo(from: text)
        let category = detectCategory(
            from: text,
            hasPickupCode: !pickupCode.isEmpty,
            hasAmount: !amountText.isEmpty,
            hasTicketInfo: !ticketInfo.isEmpty
        )
        let priority = detectPriority(from: text)
        let isPinned = text.contains("置顶")
        let advanceMinutes = extractAdvanceMinutes(from: text)
        let expenseCategory = category == .expense ? detectExpenseCategory(from: text) : ""
        let (repeatRule, weekdayFromRepeat) = detectRepeat(from: text)
        let parsedTime = parseTime(from: text)
        let fallbackTime = defaultTime(from: text)
        let hour = parsedTime?.hour ?? fallbackTime.hour
        let minute = parsedTime?.minute ?? fallbackTime.minute

        var targetDate: Date?
        var weekday = weekdayFromRepeat ?? calendar.component(.weekday, from: now)

        if repeatRule == .once {
            if let intervalDate = relativeIntervalDate(from: text, now: now) {
                targetDate = intervalDate
            } else {
                targetDate = resolveOnceDate(
                    from: text,
                    hour: hour,
                    minute: minute,
                    now: now,
                    calendar: calendar
                )
            }
            if let targetDate {
                weekday = calendar.component(.weekday, from: targetDate)
            }
        } else if repeatRule == .weekly, weekdayFromRepeat == nil {
            if let mentioned = mentionedWeekday(in: text) {
                weekday = mentioned
            }
        }

        let title = cleanTitle(from: text, category: category, pickupCode: pickupCode, amountText: amountText)
        var notes = (title == text) ? "" : text
        let extraInfo = [ticketInfo, extractPickupExtra(from: text)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        if !extraInfo.isEmpty {
            notes = notes.isEmpty ? extraInfo : "\(notes)（\(extraInfo)）"
        }

        return ParsedReminder(
            title: title,
            notes: notes,
            category: category,
            priority: priority,
            isPinned: isPinned,
            hour: hour,
            minute: minute,
            repeatRule: repeatRule,
            weekday: weekday,
            targetDate: targetDate,
            advanceMinutes: advanceMinutes,
            pickupCode: pickupCode,
            amountText: amountText,
            expenseCategory: expenseCategory
        )
    }

    // MARK: - Category

    private static func detectCategory(from text: String, hasPickupCode: Bool, hasAmount: Bool, hasTicketInfo: Bool) -> ReminderCategory {
        if hasPickupCode || containsAny(text, ["取件", "取货", "提货", "取餐", "快递", "包裹", "驿站"]) {
            return .pickup
        }
        if hasTicketInfo || containsAny(text, ["机票", "航班", "火车", "高铁", "动车", "电影票", "演唱会", "门票", "车票"]) {
            return .ticket
        }
        if hasAmount || containsAny(text, ["记账", "花了", "支出", "收入", "付款", "报销"]) {
            return .expense
        }
        if containsAny(text, ["会议", "开会", "面试", "上课", "课程", "日程", "约会", "聚餐", "体检", "看病"]) {
            return .schedule
        }
        if containsAny(text, ["笔记", "记录一下", "想法", "灵感"]) {
            return .note
        }
        return .todo
    }

    private static func detectPriority(from text: String) -> ReminderPriority {
        if containsAny(text, ["紧急", "重要", "马上", "尽快", "急"]) {
            return .urgent
        }
        if containsAny(text, ["不急", "低优先级", "有空再"]) {
            return .low
        }
        return .normal
    }

    private static func extractAmount(from text: String) -> String {
        if let match = firstMatch(in: text, pattern: #"[¥￥]\s*(\d+(?:\.\d{1,2})?)"#) {
            return "¥\(match[1])"
        }
        if containsAny(text, ["记账", "花了", "支出", "收入", "付款", "报销", "买了", "午饭", "晚饭", "早餐"]),
           let match = firstMatch(in: text, pattern: #"(\d+(?:\.\d{1,2})?)\s*(?:元|块)"#) {
            return "¥\(match[1])"
        }
        return ""
    }

    // MARK: - Advance / expense sub-category / ticket & pickup extras (v2)

    /// “提前X分钟/小时/天提醒” -> 提前分钟数。
    private static func extractAdvanceMinutes(from text: String) -> Int {
        guard let match = firstMatch(
            in: text,
            pattern: #"提前\s*(\d+|[一二两三四五六七八九十]+)\s*(分钟|小时|天)"#
        ), let value = parseNumberToken(match[1]) else { return 0 }
        switch match[2] {
        case "小时": return value * 60
        case "天": return value * 1440
        default: return value
        }
    }

    private static func detectExpenseCategory(from text: String) -> String {
        if containsAny(text, ["午饭", "晚饭", "早餐", "吃饭", "咖啡", "奶茶", "外卖", "火锅", "烧烤", "面条", "餐厅", "食堂"]) {
            return "餐饮"
        }
        if containsAny(text, ["打车", "地铁", "公交", "加油", "停车", "机票", "车票", "高铁", "火车", "动车", "出租"]) {
            return "交通"
        }
        if containsAny(text, ["购物", "买了", "衣服", "鞋", "淘宝", "京东", "超市", "日用品"]) {
            return "购物"
        }
        if containsAny(text, ["电影", "游戏", "演唱会", "KTV", "门票", "演出"]) {
            return "娱乐"
        }
        if containsAny(text, ["看病", "买药", "医院", "体检", "药店", "挂号"]) {
            return "医疗"
        }
        return "其他"
    }

    /// 车次 / 航班号 / 座位，拼成一段文本附到备注里。
    private static func extractTicketInfo(from text: String) -> String {
        var parts: [String] = []
        if let match = firstMatch(in: text, pattern: #"(?:车次\s*)?([GDCZKT]\d{1,5})(?!\d)"#) {
            parts.append("车次 \(match[1])")
        }
        if let match = firstMatch(in: text, pattern: #"(?:航班\s*)?([A-Z]{2}\d{3,4})(?!\d)"#) {
            parts.append("航班 \(match[1])")
        }
        if let match = firstMatch(in: text, pattern: #"(\d{1,2}车\d{1,3}[A-F]?号?)"#) {
            parts.append(match[1])
        } else if let match = firstMatch(in: text, pattern: #"(\d{1,2}排\d{1,2}座)"#) {
            parts.append(match[1])
        }
        return parts.joined(separator: " · ")
    }

    /// 柜号 / 货架号，拼到备注里（取餐码本身走 pickupCode）。
    private static func extractPickupExtra(from text: String) -> String {
        var parts: [String] = []
        if let match = firstMatch(in: text, pattern: #"(?:柜号\s*(\d+)|(\d+)\s*号柜)"#) {
            let number = match[1].isEmpty ? match[2] : match[1]
            if !number.isEmpty {
                parts.append("\(number)号柜")
            }
        }
        if let match = firstMatch(in: text, pattern: #"货架(?:号)?\s*([A-Za-z0-9\-]{1,8})"#) {
            parts.append("货架 \(match[1])")
        }
        return parts.joined(separator: " · ")
    }

    /// “半小时后 / X分钟后 / X小时后 / X天后” -> 目标时间。
    private static func relativeIntervalDate(from text: String, now: Date) -> Date? {
        if text.contains("一个半小时后") {
            return now.addingTimeInterval(90 * 60)
        }
        if text.contains("半小时后") {
            return now.addingTimeInterval(30 * 60)
        }
        if let match = firstMatch(in: text, pattern: #"(\d+|[一二两三四五六七八九十]+)\s*(分钟|小时|天)后"#),
           let value = parseNumberToken(match[1]) {
            switch match[2] {
            case "小时": return now.addingTimeInterval(Double(value) * 3600)
            case "天": return now.addingTimeInterval(Double(value) * 86400)
            default: return now.addingTimeInterval(Double(value) * 60)
            }
        }
        return nil
    }

    /// 没写具体钟点时的默认时间：明早/今早 8 点，明晚/今晚 20 点，中午 12 点；
    /// 都没提时用设置里的“全天事项时间”（默认 10:00）。
    private static func defaultTime(from text: String) -> (hour: Int, minute: Int) {
        if containsAny(text, ["明早", "今早", "早上", "上午"]) {
            return (8, 0)
        }
        if containsAny(text, ["明晚", "今晚", "晚上", "傍晚"]) {
            return (20, 0)
        }
        if text.contains("中午") {
            return (12, 0)
        }
        return (AppSettings.allDayHour, AppSettings.allDayMinute)
    }

    private static func parseNumberToken(_ token: String) -> Int? {
        if let value = Int(token) {
            return value
        }
        let digits: [Character: Int] = [
            "零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
            "五": 5, "六": 6, "七": 7, "八": 8, "九": 9,
        ]
        if token == "十" {
            return 10
        }
        if token.hasPrefix("十"), token.count == 2, let ones = digits[token.last!] {
            return 10 + ones
        }
        if token.count == 1, let value = digits[token.first!] {
            return value
        }
        if token.count == 2, token.last == "十", let tens = digits[token.first!] {
            return tens * 10
        }
        return nil
    }

    // MARK: - Repeat

    private static func detectRepeat(from text: String) -> (RepeatRule, Int?) {
        if containsAny(text, ["工作日", "周一到周五", "周一至周五"]) {
            return (.weekdays, nil)
        }
        if text.contains("周末") {
            return (.weekends, nil)
        }
        if let weekday = weeklyWeekday(in: text) {
            return (.weekly, weekday)
        }
        if containsAny(text, ["每周", "每星期"]) {
            return (.weekly, mentionedWeekday(in: text))
        }
        if containsAny(text, ["每天", "每日", "天天"]) {
            return (.daily, nil)
        }
        return (.once, nil)
    }

    private static func weeklyWeekday(in text: String) -> Int? {
        guard let range = text.range(of: "每") else { return nil }
        let tail = String(text[range.lowerBound...])
        return mentionedWeekday(in: tail)
    }

    private static func mentionedWeekday(in text: String) -> Int? {
        let mapping: [(String, Int)] = [
            ("周日", 1), ("星期日", 1), ("周天", 1), ("星期天", 1),
            ("周一", 2), ("星期一", 2),
            ("周二", 3), ("星期二", 3),
            ("周三", 4), ("星期三", 4),
            ("周四", 5), ("星期四", 5),
            ("周五", 6), ("星期五", 6),
            ("周六", 7), ("星期六", 7),
        ]
        for (word, weekday) in mapping where text.contains(word) {
            return weekday
        }
        return nil
    }

    // MARK: - Date (once)

    private static func resolveOnceDate(
        from text: String,
        hour: Int,
        minute: Int,
        now: Date,
        calendar: Calendar
    ) -> Date? {
        // 1) 明确日期：NSDataDetector 能识别 “12月5日” 等写法。
        if let detected = detectedDate(in: text) {
            var components = calendar.dateComponents([.year, .month, .day], from: detected)
            components.hour = hour
            components.minute = minute
            if let date = calendar.date(from: components), date > now {
                return date
            }
        }

        // 2) 相对日期：今天 / 明天 / 后天 / 大后天。
        let dayOffset: Int?
        if text.contains("大后天") {
            dayOffset = 3
        } else if text.contains("后天") {
            dayOffset = 2
        } else if text.contains("明天") || text.contains("明早") || text.contains("明晚") {
            dayOffset = 1
        } else if containsAny(text, ["今天", "今晚", "今早"]) {
            dayOffset = 0
        } else {
            dayOffset = nil
        }
        if let dayOffset, let base = calendar.date(byAdding: .day, value: dayOffset, to: now) {
            return makeDate(on: base, hour: hour, minute: minute, calendar: calendar)
        }

        // 2.5) 下周X / 本周X：按日历周算（周日为一周开始）。
        if text.contains("下周") || text.contains("下星期"), let weekday = mentionedWeekday(in: text) {
            if let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
               let day = calendar.date(byAdding: .day, value: 7 + (weekday - 1), to: weekStart) {
                return makeDate(on: day, hour: hour, minute: minute, calendar: calendar)
            }
        }
        if text.contains("本周") || text.contains("这周"), let weekday = mentionedWeekday(in: text) {
            if let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
               let day = calendar.date(byAdding: .day, value: weekday - 1, to: weekStart),
               let date = makeDate(on: day, hour: hour, minute: minute, calendar: calendar) {
                if date > now {
                    return date
                }
                return calendar.date(byAdding: .day, value: 7, to: date)
            }
        }

        // 2.6) 下个月X号 / 下月X号。
        if let match = firstMatch(in: text, pattern: #"下个?月\s*(\d{1,2})\s*[日号]"#),
           let dayNumber = Int(match[1]) {
            var components = calendar.dateComponents([.year, .month], from: now)
            components.month = (components.month ?? 1) + 1
            if components.month == 13 {
                components.month = 1
                components.year = (components.year ?? 2026) + 1
            }
            components.day = 1
            components.hour = hour
            components.minute = minute
            if let firstOfNextMonth = calendar.date(from: components),
               let range = calendar.range(of: .day, in: .month, for: firstOfNextMonth) {
                components.day = min(dayNumber, range.count)
                return calendar.date(from: components)
            }
        }

        // 2.7) 月底 / 月初。
        if text.contains("月底") {
            if let range = calendar.range(of: .day, in: .month, for: now) {
                var components = calendar.dateComponents([.year, .month], from: now)
                components.day = range.count
                components.hour = hour
                components.minute = minute
                if let date = calendar.date(from: components), date > now {
                    return date
                }
                if let nextMonth = calendar.date(byAdding: .month, value: 1, to: now),
                   let nextRange = calendar.range(of: .day, in: .month, for: nextMonth) {
                    var nextComponents = calendar.dateComponents([.year, .month], from: nextMonth)
                    nextComponents.day = nextRange.count
                    nextComponents.hour = hour
                    nextComponents.minute = minute
                    return calendar.date(from: nextComponents)
                }
            }
        }
        if text.contains("月初") {
            var components = calendar.dateComponents([.year, .month], from: now)
            components.day = 1
            components.hour = hour
            components.minute = minute
            if let date = calendar.date(from: components), date > now {
                return date
            }
            if let nextMonth = calendar.date(byAdding: .month, value: 1, to: now) {
                var nextComponents = calendar.dateComponents([.year, .month], from: nextMonth)
                nextComponents.day = 1
                nextComponents.hour = hour
                nextComponents.minute = minute
                return calendar.date(from: nextComponents)
            }
        }

        // 3) 只提了星期几：取下一次出现的那天（今天算在内，时间已过则顺延一周）。
        if let weekday = mentionedWeekday(in: text) {
            var components = DateComponents()
            components.weekday = weekday
            components.hour = hour
            components.minute = minute
            return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime)
        }

        // 4) 什么都没提：今天还没到这个时间就今天，否则明天。
        if let today = makeDate(on: now, hour: hour, minute: minute, calendar: calendar), today > now {
            return today
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) {
            return makeDate(on: tomorrow, hour: hour, minute: minute, calendar: calendar)
        }
        return nil
    }

    private static func makeDate(on day: Date, hour: Int, minute: Int, calendar: Calendar) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = hour
        components.minute = minute
        return calendar.date(from: components)
    }

    private static func detectedDate(in text: String) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        let matches = detector.matches(in: text, options: [], range: range)
        return matches.first?.date
    }

    // MARK: - Time

    private static func parseTime(from text: String) -> (hour: Int, minute: Int)? {
        var hour: Int?
        var minute = 0

        if let match = firstMatch(in: text, pattern: #"(\d{1,2})[:：](\d{2})"#) {
            hour = Int(match[1])
            minute = Int(match[2]) ?? 0
        } else if let match = firstMatch(in: text, pattern: #"(\d{1,2}|[零一二两三四五六七八九十]{1,3})点(?:(\d{1,2})分?|(半))?"#) {
            hour = parseHourToken(match[1])
            if match.count > 3, match[3] == "半" {
                minute = 30
            } else if match.count > 2 {
                minute = Int(match[2]) ?? 0
            }
        }

        guard var resolvedHour = hour else { return nil }

        if containsAny(text, ["下午", "晚上", "傍晚", "晚间"]), resolvedHour < 12 {
            resolvedHour += 12
        } else if text.contains("中午"), resolvedHour < 11 {
            resolvedHour += 12
        }
        resolvedHour = min(max(resolvedHour, 0), 23)
        minute = min(max(minute, 0), 59)
        return (resolvedHour, minute)
    }

    private static func parseHourToken(_ token: String) -> Int? {
        if let value = Int(token) {
            return value
        }
        let numerals: [String: Int] = [
            "零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5,
            "六": 6, "七": 7, "八": 8, "九": 9, "十": 10, "十一": 11, "十二": 12,
        ]
        return numerals[token]
    }

    // MARK: - Pickup code

    private static func extractPickupCode(from text: String) -> String {
        if let match = firstMatch(
            in: text,
            pattern: #"(?:取件码|取货码|提货码|取餐码|快递码)[^0-9A-Za-z]{0,6}([0-9A-Za-z\-]{4,12})"#
        ) {
            return match[1]
        }
        if containsAny(text, ["取件", "快递", "包裹", "驿站"]),
           let match = firstMatch(in: text, pattern: #"([0-9]{4,8})"#) {
            return match[1]
        }
        return ""
    }

    // MARK: - Title

    private static func cleanTitle(from text: String, category: ReminderCategory, pickupCode: String, amountText: String) -> String {
        var cleaned = text

        let phrases = [
            "大后天", "后天", "明天", "明早", "明晚", "今天", "今晚", "今早",
            "每天", "每日", "天天", "工作日", "周一到周五", "周一至周五", "周末",
            "每周", "每星期", "上午", "下午", "晚上", "早上", "中午", "凌晨", "傍晚", "晚间",
            "提醒我", "记得", "别忘了", "置顶", "紧急：", "紧急:", "紧急",
            "下周", "下星期", "本周", "这周", "下个月", "下月", "月底", "月初",
            "一个半小时后", "半小时后",
        ]
        for phrase in phrases {
            cleaned = cleaned.replacingOccurrences(of: phrase, with: "")
        }
        cleaned = removingMatches(in: cleaned, pattern: #"提前\s*(\d+|[一二两三四五六七八九十]+)\s*(分钟|小时|天)\s*提醒?"#)
        cleaned = removingMatches(in: cleaned, pattern: #"(\d+|[一二两三四五六七八九十]+)\s*(分钟|小时|天)后"#)
        cleaned = removingMatches(in: cleaned, pattern: #"\d{1,2}\s*[日号]"#)

        cleaned = removingMatches(in: cleaned, pattern: #"\d{1,2}[:：]\d{2}"#)
        cleaned = removingMatches(in: cleaned, pattern: #"(\d{1,2}|[零一二两三四五六七八九十]{1,3})点(?:\d{1,2}分?|半)?"#)
        cleaned = removingMatches(in: cleaned, pattern: #"(周|星期)[一二三四五六日天]"#)
        cleaned = removingMatches(in: cleaned, pattern: #"\d{1,2}月\d{1,2}[日号]"#)
        if !pickupCode.isEmpty {
            cleaned = cleaned.replacingOccurrences(of: pickupCode, with: "")
            cleaned = cleaned.replacingOccurrences(of: "取件码", with: "")
            cleaned = cleaned.replacingOccurrences(of: "取货码", with: "")
            cleaned = cleaned.replacingOccurrences(of: "取餐码", with: "")
        }
        if !amountText.isEmpty {
            cleaned = removingMatches(in: cleaned, pattern: #"[¥￥]\s*\d+(?:\.\d{1,2})?"#)
            cleaned = removingMatches(in: cleaned, pattern: #"\d+(?:\.\d{1,2})?\s*(?:元|块)"#)
            cleaned = cleaned.replacingOccurrences(of: "花了", with: "")
        }

        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: " ，。,、：:；;的了去把"))
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned.isEmpty {
            switch category {
            case .pickup: return "取快递"
            case .ticket: return "票务提醒"
            case .schedule: return "日程提醒"
            case .expense: return "记账"
            case .note: return "笔记提醒"
            case .todo: return text
            }
        }
        return cleaned
    }

    // MARK: - Helpers

    private static func containsAny(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains($0) }
    }

    private static func firstMatch(in text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        var groups: [String] = []
        for index in 0..<match.numberOfRanges {
            let groupRange = match.range(at: index)
            if groupRange.location == NSNotFound {
                groups.append("")
            } else if let swiftRange = Range(groupRange, in: text) {
                groups.append(String(text[swiftRange]))
            } else {
                groups.append("")
            }
        }
        return groups
    }

    private static func removingMatches(in text: String, pattern: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
    }
}
