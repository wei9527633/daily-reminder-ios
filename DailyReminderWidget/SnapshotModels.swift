import ActivityKit
import Foundation

/// 与主 App 写入的快照 JSON 对应的轻量结构（字段名必须两边一致）。
/// 小组件不 import 主 App 模块，自己读 App Group 容器里的 snapshot 文件。
struct WidgetSnapshot: Codable {
    var updatedAt: Date
    var nextReminders: [WidgetReminder]
    var pickups: [WidgetReminder]
}

struct WidgetReminder: Codable, Identifiable {
    var id: String
    var title: String
    var dateText: String
    var timeText: String
    var categoryTitle: String
    var pickupCode: String
    var isOverdue: Bool
}

/// App Group 容器解析：SideStore/AltStore 重签名会在 Info.plist 写入 ALTAppGroups，
/// 优先用它的第一个值，否则用工程里写死的 group id。
enum AppGroupResolver {
    static let fallbackGroupID = "group.com.deng.dailyreminder"

    static var groupID: String {
        if let groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let first = groups.first, !first.isEmpty {
            return first
        }
        return fallbackGroupID
    }

    static var snapshotURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("widget-snapshot.json")
    }

    static func loadSnapshot() -> WidgetSnapshot? {
        guard let url = snapshotURL,
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}

/// 实时活动属性：与主 App 里的同名定义保持完全一致（系统按类型名匹配）。
struct PickupActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var code: String
        var timeText: String
        var isPickup: Bool
    }

    var reminderID: String
}
