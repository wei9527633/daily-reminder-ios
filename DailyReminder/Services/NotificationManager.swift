import Foundation
import UserNotifications

/// 本地通知调度。每次提醒列表变化后全量重排，避免标识符残留。
/// 通知带“10 分钟后提醒 / 完成”两个动作，长按通知即可操作，无需打开 App。
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    static let categoryIdentifier = "REMINDER_CATEGORY"
    static let snoozeActionIdentifier = "SNOOZE_ACTION"
    static let completeActionIdentifier = "COMPLETE_ACTION"

    private let center = UNUserNotificationCenter.current()

    private override init() {
        super.init()
    }

    func registerCategories() {
        let snooze = UNNotificationAction(
            identifier: Self.snoozeActionIdentifier,
            title: "10 分钟后提醒",
            options: []
        )
        let complete = UNNotificationAction(
            identifier: Self.completeActionIdentifier,
            title: "完成",
            options: [.destructive]
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: [snooze, complete],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestAuthorizationIfNeeded() async -> Bool {
        registerCategories()
        let status = await authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert, .sound, .badge])
            } catch {
                return false
            }
        @unknown default:
            return false
        }
    }

    /// 设置桌面图标角标数（0 清除）。
    func updateBadge(count: Int) {
        center.setBadgeCount(count) { _ in }
    }

    func rescheduleAll(_ reminders: [ReminderItem]) async {
        registerCategories()
        center.removeAllPendingNotificationRequests()
        for item in reminders where item.isEnabled {
            await schedule(item)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == Self.snoozeActionIdentifier {
            let original = response.notification.request.content
            let content = UNMutableNotificationContent()
            content.title = original.title
            content.body = original.body
            content.sound = .default
            content.categoryIdentifier = Self.categoryIdentifier
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 10 * 60, repeats: false)
            let request = UNNotificationRequest(
                identifier: "snooze-\(UUID().uuidString)",
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
        // “完成”动作仅关闭本次通知，不改动重复提醒的开关。
        completionHandler()
    }

    // MARK: - Scheduling

    private func makeContent(for item: ReminderItem, advance: Bool = false) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = advance ? "提前提醒：\(item.title)" : item.title
        if !item.pickupCode.isEmpty {
            content.body = "取件码：\(item.pickupCode)"
        } else if !item.notes.isEmpty {
            content.body = item.notes
        } else {
            content.body = "到时间了"
        }
        content.sound = .default
        content.categoryIdentifier = Self.categoryIdentifier
        return content
    }

    private func schedule(_ item: ReminderItem) async {
        let calendar = Calendar.current
        let content = makeContent(for: item)
        let advanceContent = makeContent(for: item, advance: true)

        switch item.repeatRule {
        case .once:
            let target: Date?
            if let targetDate = item.targetDate {
                target = targetDate
            } else {
                var components = DateComponents()
                components.hour = item.hour
                components.minute = item.minute
                target = calendar.nextDate(after: Date(), matching: components, matchingPolicy: .nextTime)
            }
            guard let target, target > Date() else { return }
            let dateComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: target)
            let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: false)
            await add(identifier: item.id.uuidString, content: content, trigger: trigger)

            if item.advanceMinutes > 0,
               let advanceDate = calendar.date(byAdding: .minute, value: -item.advanceMinutes, to: target),
               advanceDate > Date() {
                let advanceComponents = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: advanceDate)
                let advanceTrigger = UNCalendarNotificationTrigger(dateMatching: advanceComponents, repeats: false)
                await add(identifier: "\(item.id.uuidString)-advance", content: advanceContent, trigger: advanceTrigger)
            }

        case .daily:
            await scheduleRepeating(
                item: item,
                weekdays: [nil],
                content: content,
                advanceContent: advanceContent
            )

        case .weekdays:
            await scheduleRepeating(
                item: item,
                weekdays: [2, 3, 4, 5, 6],
                content: content,
                advanceContent: advanceContent
            )

        case .weekends:
            await scheduleRepeating(
                item: item,
                weekdays: [1, 7],
                content: content,
                advanceContent: advanceContent
            )

        case .weekly:
            await scheduleRepeating(
                item: item,
                weekdays: [item.weekday],
                content: content,
                advanceContent: advanceContent
            )
        }
    }

    private func scheduleRepeating(
        item: ReminderItem,
        weekdays: [Int?],
        content: UNMutableNotificationContent,
        advanceContent: UNMutableNotificationContent
    ) async {
        for weekday in weekdays {
            var components = DateComponents()
            components.weekday = weekday
            components.hour = item.hour
            components.minute = item.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let suffix = weekday.map { "-weekday-\($0)" } ?? ""
            await add(identifier: "\(item.id.uuidString)\(suffix)", content: content, trigger: trigger)

            if item.advanceMinutes > 0 {
                let shifted = shiftedTime(hour: item.hour, minute: item.minute, advance: item.advanceMinutes)
                var advanceComponents = DateComponents()
                if let weekday {
                    advanceComponents.weekday = shiftedWeekday(weekday, dayShift: shifted.dayShift)
                }
                advanceComponents.hour = shifted.hour
                advanceComponents.minute = shifted.minute
                let advanceTrigger = UNCalendarNotificationTrigger(dateMatching: advanceComponents, repeats: true)
                await add(
                    identifier: "\(item.id.uuidString)\(suffix)-advance",
                    content: advanceContent,
                    trigger: advanceTrigger
                )
            }
        }
    }

    private func shiftedTime(hour: Int, minute: Int, advance: Int) -> (hour: Int, minute: Int, dayShift: Int) {
        let total = hour * 60 + minute - advance
        let dayShift = total >= 0 ? total / 1440 : -((-total + 1439) / 1440)
        let remainder = total - dayShift * 1440
        return (remainder / 60, remainder % 60, dayShift)
    }

    private func shiftedWeekday(_ weekday: Int, dayShift: Int) -> Int {
        ((weekday - 1 + dayShift) % 7 + 7) % 7 + 1
    }

    private func add(identifier: String, content: UNMutableNotificationContent, trigger: UNNotificationTrigger) async {
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        do {
            try await center.add(request)
        } catch {
            // 单条失败不影响其他提醒；下次全量重排会重试。
        }
    }
}
