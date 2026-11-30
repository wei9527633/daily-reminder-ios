import Foundation
import WidgetKit

/// App Group 容器解析：SideStore/AltStore 重签名会在 Info.plist 写入 ALTAppGroups，
/// 优先用它的第一个值，否则用工程里写死的 group id。容器不可用时静默失败。
enum AppGroupResolver {
    static let fallbackGroupID = "group.com.deng.dailyreminder"

    static var groupID: String {
        if let groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let first = groups.first, !first.isEmpty {
            return first
        }
        return fallbackGroupID
    }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    static var snapshotURL: URL? {
        containerURL?.appendingPathComponent("widget-snapshot.json")
    }
}

/// 写给小组件的轻量快照。字段名必须与小组件 target 里的同名结构保持一致。
struct WidgetSnapshot: Codable {
    var updatedAt: Date
    var nextReminders: [WidgetReminder]
    var pickups: [WidgetReminder]
}

struct WidgetReminder: Codable {
    var id: String
    var title: String
    var dateText: String
    var timeText: String
    var categoryTitle: String
    var pickupCode: String
    var isOverdue: Bool
}

/// 每次提醒列表变化后，把“接下来几条 + 待取件”写进 App Group 并刷新小组件。
enum WidgetSnapshotWriter {
    static func write(_ reminders: [ReminderItem]) {
        guard let url = AppGroupResolver.snapshotURL else { return }

        let enabled = reminders.filter { $0.isEnabled }
        let upcoming = enabled
            .compactMap { item -> (item: ReminderItem, date: Date)? in
                guard let date = item.nextOccurrence else { return nil }
                return (item, date)
            }
            .sorted { $0.date < $1.date }
            .prefix(5)
            .map { makeWidgetReminder(from: $0.item) }

        let pickups = enabled
            .filter { $0.category == .pickup }
            .prefix(5)
            .map { makeWidgetReminder(from: $0) }

        let snapshot = WidgetSnapshot(
            updatedAt: Date(),
            nextReminders: Array(upcoming),
            pickups: Array(pickups)
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func makeWidgetReminder(from item: ReminderItem) -> WidgetReminder {
        WidgetReminder(
            id: item.id.uuidString,
            title: item.title,
            dateText: item.dateText,
            timeText: item.timeText,
            categoryTitle: item.category.title,
            pickupCode: item.pickupCode,
            isOverdue: item.isOverdue
        )
    }
}
