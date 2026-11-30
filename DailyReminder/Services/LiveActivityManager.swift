import ActivityKit
import Foundation

/// 实时活动（灵动岛 / 锁屏）的属性与状态。
/// 小组件 target 里有一份同名同字段的定义，系统按类型名匹配，两边必须保持一致。
struct PickupActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var code: String
        var timeText: String
        var isPickup: Bool
    }

    var reminderID: String
}

/// 管理实时活动的启动 / 更新 / 结束：
/// 有启用中的待取件时展示取件码；否则下一条提醒在 2 小时内时展示倒计时。
/// 所有调用都用 try? 包住，失败绝不影响 App 本身。
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private init() {}

    func refresh(with reminders: [ReminderItem]) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let enabled = reminders.filter { $0.isEnabled }
        let desired: (item: ReminderItem, state: PickupActivityAttributes.ContentState)?

        if let pickup = enabled.first(where: { $0.category == .pickup && !$0.pickupCode.isEmpty }) {
            desired = (
                pickup,
                PickupActivityAttributes.ContentState(
                    title: pickup.title,
                    code: pickup.pickupCode,
                    timeText: pickup.dateText,
                    isPickup: true
                )
            )
        } else if let next = nextUpcoming(in: enabled),
                  let date = next.nextOccurrence,
                  date.timeIntervalSinceNow > 0,
                  date.timeIntervalSinceNow <= 2 * 3600 {
            desired = (
                next,
                PickupActivityAttributes.ContentState(
                    title: next.title,
                    code: "",
                    timeText: next.dateText,
                    isPickup: false
                )
            )
        } else {
            desired = nil
        }

        let current = Activity<PickupActivityAttributes>.activities

        guard let desired else {
            for activity in current {
                Task {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
            return
        }

        if let existing = current.first(where: { $0.attributes.reminderID == desired.item.id.uuidString }) {
            Task {
                await existing.update(ActivityContent(state: desired.state, staleDate: nil))
            }
            // 同一时间只保留一个活动，结束其余的。
            for activity in current where activity.id != existing.id {
                Task {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        } else {
            for activity in current {
                Task {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
            let attributes = PickupActivityAttributes(reminderID: desired.item.id.uuidString)
            let content = ActivityContent(state: desired.state, staleDate: nil)
            _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    private func nextUpcoming(in reminders: [ReminderItem]) -> ReminderItem? {
        reminders
            .compactMap { item -> (item: ReminderItem, date: Date)? in
                guard let date = item.nextOccurrence, date > Date() else { return nil }
                return (item, date)
            }
            .min { $0.date < $1.date }?
            .item
    }
}
