import Foundation

/// 提醒分类。灵感来自常见的“快速记录后自动归类”做法，本 App 全部在本地完成。
enum ReminderCategory: String, Codable, CaseIterable, Identifiable {
    case todo
    case schedule
    case pickup
    case ticket
    case expense
    case note

    var id: String { rawValue }

    var title: String {
        switch self {
        case .todo: return "待办"
        case .schedule: return "日程"
        case .pickup: return "取件"
        case .ticket: return "票务"
        case .expense: return "记账"
        case .note: return "笔记"
        }
    }

    var systemImage: String {
        switch self {
        case .todo: return "checkmark.circle"
        case .schedule: return "calendar"
        case .pickup: return "shippingbox"
        case .ticket: return "ticket"
        case .expense: return "banknote"
        case .note: return "note.text"
        }
    }
}

/// 优先级：紧急 > 普通 > 低，同优先级按时间从近到远排。
enum ReminderPriority: String, Codable, CaseIterable, Identifiable {
    case urgent
    case normal
    case low

    var id: String { rawValue }

    var title: String {
        switch self {
        case .urgent: return "紧急"
        case .normal: return "普通"
        case .low: return "低"
        }
    }

    var sortOrder: Int {
        switch self {
        case .urgent: return 0
        case .normal: return 1
        case .low: return 2
        }
    }
}

/// 重复规则。weekday 采用 Calendar 的编号：1 = 周日，2 = 周一，…，7 = 周六。
enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case once
    case daily
    case weekdays
    case weekends
    case weekly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .once: return "不重复"
        case .daily: return "每天"
        case .weekdays: return "工作日"
        case .weekends: return "周末"
        case .weekly: return "每周"
        }
    }
}

struct ReminderItem: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var notes: String
    var category: ReminderCategory
    var priority: ReminderPriority
    var isPinned: Bool
    var hour: Int
    var minute: Int
    var repeatRule: RepeatRule
    /// 仅 repeatRule == .weekly 时使用，1 = 周日 … 7 = 周六。
    var weekday: Int
    /// 仅 repeatRule == .once 时使用：具体的提醒日期时间。
    var targetDate: Date?
    /// 提前提醒分钟数，0 表示不提前。
    var advanceMinutes: Int
    /// 取件 / 取餐码，分类为取件时从文本中提取。
    var pickupCode: String
    /// 记账金额展示文本，如 “¥38.50”，分类为记账时从文本中提取。
    var amountText: String
    /// 记账子分类（餐饮 / 交通 / 购物 / 娱乐 / 医疗 / 其他），v2 新增，旧数据为空。
    var expenseCategory: String
    /// 同步到系统日历后的 EKEvent 标识，v2 新增，未同步时为 nil。
    var externalEventIdentifier: String?
    /// 同步到系统提醒事项后的 EKReminder 标识，v2 新增，未同步时为 nil。
    var externalReminderIdentifier: String?
    var isEnabled: Bool
    var createdAt: Date
    /// 移入最近删除的时间（v2.1 新增）；在提醒列表中时为 nil。
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        category: ReminderCategory = .todo,
        priority: ReminderPriority = .normal,
        isPinned: Bool = false,
        hour: Int,
        minute: Int,
        repeatRule: RepeatRule = .daily,
        weekday: Int = 2,
        targetDate: Date? = nil,
        advanceMinutes: Int = 0,
        pickupCode: String = "",
        amountText: String = "",
        expenseCategory: String = "",
        externalEventIdentifier: String? = nil,
        externalReminderIdentifier: String? = nil,
        isEnabled: Bool = true,
        createdAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.category = category
        self.priority = priority
        self.isPinned = isPinned
        self.hour = hour
        self.minute = minute
        self.repeatRule = repeatRule
        self.weekday = weekday
        self.targetDate = targetDate
        self.advanceMinutes = advanceMinutes
        self.pickupCode = pickupCode
        self.amountText = amountText
        self.expenseCategory = expenseCategory
        self.externalEventIdentifier = externalEventIdentifier
        self.externalReminderIdentifier = externalReminderIdentifier
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.deletedAt = deletedAt
    }

    // 兼容旧版本 JSON：新字段缺失时用默认值，避免升级后数据读不出来。
    enum CodingKeys: String, CodingKey {
        case id, title, notes, category, priority, isPinned, hour, minute
        case repeatRule, weekday, targetDate, advanceMinutes, pickupCode, amountText
        case expenseCategory, externalEventIdentifier, externalReminderIdentifier
        case isEnabled, createdAt, deletedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        category = try container.decodeIfPresent(ReminderCategory.self, forKey: .category) ?? .todo
        priority = try container.decodeIfPresent(ReminderPriority.self, forKey: .priority) ?? .normal
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        hour = try container.decode(Int.self, forKey: .hour)
        minute = try container.decode(Int.self, forKey: .minute)
        repeatRule = try container.decode(RepeatRule.self, forKey: .repeatRule)
        weekday = try container.decodeIfPresent(Int.self, forKey: .weekday) ?? 2
        targetDate = try container.decodeIfPresent(Date.self, forKey: .targetDate)
        advanceMinutes = try container.decodeIfPresent(Int.self, forKey: .advanceMinutes) ?? 0
        pickupCode = try container.decodeIfPresent(String.self, forKey: .pickupCode) ?? ""
        amountText = try container.decodeIfPresent(String.self, forKey: .amountText) ?? ""
        expenseCategory = try container.decodeIfPresent(String.self, forKey: .expenseCategory) ?? ""
        externalEventIdentifier = try container.decodeIfPresent(String.self, forKey: .externalEventIdentifier)
        externalReminderIdentifier = try container.decodeIfPresent(String.self, forKey: .externalReminderIdentifier)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        deletedAt = try container.decodeIfPresent(Date.self, forKey: .deletedAt)
    }

    var timeText: String {
        String(format: "%02d:%02d", hour, minute)
    }

    var dateText: String {
        if repeatRule == .once, let targetDate {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "M月d日 HH:mm"
            return formatter.string(from: targetDate)
        }
        return "\(timeText) · \(repeatText)"
    }

    var repeatText: String {
        switch repeatRule {
        case .once:
            return "只提醒一次"
        case .daily:
            return "每天"
        case .weekdays:
            return "周一至周五"
        case .weekends:
            return "周六、周日"
        case .weekly:
            return "每\(Self.weekdayName(weekday))"
        }
    }

    var advanceText: String? {
        guard advanceMinutes > 0 else { return nil }
        if advanceMinutes % 1440 == 0 {
            return "提前 \(advanceMinutes / 1440) 天"
        }
        if advanceMinutes % 60 == 0 {
            return "提前 \(advanceMinutes / 60) 小时"
        }
        return "提前 \(advanceMinutes) 分钟"
    }

    /// 一次性提醒的时间已过且仍启用，视为逾期（保持可见，不自动消失）。
    var isOverdue: Bool {
        guard repeatRule == .once, isEnabled, let targetDate else { return false }
        return targetDate < Date()
    }

    /// 金额数值（从 amountText 里提取），记账汇总用；解析不出时为 0。
    var amountValue: Double {
        let digits = amountText.filter { $0.isNumber || $0 == "." }
        return Double(digits) ?? 0
    }

    /// 下一次触发时间：小组件快照、系统日历同步、实时活动共用。
    var nextOccurrence: Date? {
        let calendar = Calendar.current
        let now = Date()
        switch repeatRule {
        case .once:
            return targetDate
        case .daily:
            var components = DateComponents()
            components.hour = hour
            components.minute = minute
            return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime)
        case .weekdays:
            return nextOccurrence(weekdays: [2, 3, 4, 5, 6], calendar: calendar, now: now)
        case .weekends:
            return nextOccurrence(weekdays: [1, 7], calendar: calendar, now: now)
        case .weekly:
            return nextOccurrence(weekdays: [weekday], calendar: calendar, now: now)
        }
    }

    private func nextOccurrence(weekdays: [Int], calendar: Calendar, now: Date) -> Date? {
        var best: Date?
        for day in weekdays {
            var components = DateComponents()
            components.weekday = day
            components.hour = hour
            components.minute = minute
            if let candidate = calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime) {
                if best == nil || candidate < best! {
                    best = candidate
                }
            }
        }
        return best
    }

    /// 记账子分类全集，解析与编辑页共用。
    static let expenseCategories = ["餐饮", "交通", "购物", "娱乐", "医疗", "其他"]

    static func weekdayName(_ weekday: Int) -> String {
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        guard (1...7).contains(weekday) else { return "周一" }
        return names[weekday - 1]
    }

    static var preview: ReminderItem {
        ReminderItem(title: "喝水", notes: "一杯温水", category: .todo, hour: 9, minute: 0, repeatRule: .daily)
    }

    static var previewPickup: ReminderItem {
        ReminderItem(
            title: "取快递",
            category: .pickup,
            hour: 18,
            minute: 0,
            repeatRule: .once,
            targetDate: Date(),
            pickupCode: "123456"
        )
    }
}
