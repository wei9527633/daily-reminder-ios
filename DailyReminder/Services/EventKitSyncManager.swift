import EventKit
import Foundation

/// 与系统日历 / 提醒事项的单向同步（App -> 系统），默认关闭，在设置里打开。
/// 日程 -> EKEvent，待办 -> EKReminder；外部标识存回模型，编辑/完成/删除时更新或移除。
/// 没有权限或同步失败时一律静默，绝不打扰主流程。
@MainActor
final class EventKitSyncManager {
    static let shared = EventKitSyncManager()

    private let store = EKEventStore()

    private init() {}

    // MARK: - Authorization

    func requestCalendarAccess() async -> Bool {
        do {
            return try await store.requestFullAccessToEvents()
        } catch {
            return false
        }
    }

    func requestRemindersAccess() async -> Bool {
        do {
            return try await store.requestFullAccessToReminders()
        } catch {
            return false
        }
    }

    var calendarAccessGranted: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    var remindersAccessGranted: Bool {
        EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    }

    // MARK: - Sync

    /// 全量同步当前列表；通过回调把新生成的外部标识写回 Store（不触发二次同步）。
    func syncAll(
        _ items: [ReminderItem],
        onIdentifiers: @escaping ([UUID: (event: String?, reminder: String?)]) -> Void
    ) {
        let syncCalendar = AppSettings.syncCalendarEnabled && calendarAccessGranted
        let syncReminders = AppSettings.syncRemindersEnabled && remindersAccessGranted
        guard syncCalendar || syncReminders else { return }

        var identifiers: [UUID: (event: String?, reminder: String?)] = [:]
        for item in items {
            var eventID = item.externalEventIdentifier
            var reminderID = item.externalReminderIdentifier
            if syncCalendar, item.category == .schedule {
                eventID = syncEvent(for: item) ?? eventID
            }
            if syncReminders, item.category == .todo {
                reminderID = syncReminder(for: item) ?? reminderID
            }
            if eventID != item.externalEventIdentifier || reminderID != item.externalReminderIdentifier {
                identifiers[item.id] = (eventID, reminderID)
            }
        }
        if !identifiers.isEmpty {
            onIdentifiers(identifiers)
        }
    }

    /// 删除提醒时移除对应的系统日历事件 / 提醒事项。
    func removeExternal(for item: ReminderItem) {
        if let eventID = item.externalEventIdentifier,
           let event = store.event(withIdentifier: eventID) {
            try? store.remove(event, span: .thisEvent)
        }
        if let reminderID = item.externalReminderIdentifier,
           let reminder = store.calendarItem(withIdentifier: reminderID) as? EKReminder {
            try? store.remove(reminder, commit: true)
        }
    }

    // MARK: - Private

    private func syncEvent(for item: ReminderItem) -> String? {
        guard let start = item.nextOccurrence else { return nil }
        let event: EKEvent
        if let existingID = item.externalEventIdentifier,
           let existing = store.event(withIdentifier: existingID) {
            event = existing
        } else {
            event = EKEvent(eventStore: store)
            event.calendar = store.defaultCalendarForNewEvents
        }
        event.title = item.title
        event.startDate = start
        event.endDate = start.addingTimeInterval(3600)
        event.notes = item.notes.isEmpty ? nil : item.notes
        do {
            try store.save(event, span: .thisEvent)
            return event.eventIdentifier
        } catch {
            return nil
        }
    }

    private func syncReminder(for item: ReminderItem) -> String? {
        let reminder: EKReminder
        if let existingID = item.externalReminderIdentifier,
           let existing = store.calendarItem(withIdentifier: existingID) as? EKReminder {
            reminder = existing
        } else {
            reminder = EKReminder(eventStore: store)
            reminder.calendar = store.defaultCalendarForNewReminders()
        }
        reminder.title = item.title
        reminder.notes = item.notes.isEmpty ? nil : item.notes
        reminder.isCompleted = !item.isEnabled
        switch item.priority {
        case .urgent: reminder.priority = 1
        case .normal: reminder.priority = 5
        case .low: reminder.priority = 9
        }
        if let due = item.nextOccurrence {
            reminder.dueDateComponents = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: due
            )
        }
        do {
            try store.save(reminder, commit: true)
            return reminder.calendarItemIdentifier
        } catch {
            return nil
        }
    }
}
