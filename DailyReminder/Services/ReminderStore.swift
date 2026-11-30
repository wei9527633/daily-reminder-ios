import Foundation

/// 提醒数据的本地持久化（Documents/reminders.json），无网络、无第三方依赖。
@MainActor
final class ReminderStore: ObservableObject {
    @Published private(set) var reminders: [ReminderItem] = []

    private let fileURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = documents.appendingPathComponent("reminders.json")
        load()
    }

    func add(_ item: ReminderItem) {
        reminders.append(item)
        commit()
    }

    func update(_ item: ReminderItem) {
        guard let index = reminders.firstIndex(where: { $0.id == item.id }) else { return }
        reminders[index] = item
        commit()
    }

    func delete(at offsets: IndexSet) {
        let removed = offsets.map { reminders[$0] }
        reminders.remove(atOffsets: offsets)
        for item in removed {
            EventKitSyncManager.shared.removeExternal(for: item)
        }
        commit()
    }

    func delete(_ item: ReminderItem) {
        reminders.removeAll { $0.id == item.id }
        EventKitSyncManager.shared.removeExternal(for: item)
        commit()
    }

    /// 标记完成：关闭提醒（保留记录），与通知“完成”动作语义一致。
    func complete(_ item: ReminderItem) {
        setEnabled(false, for: item)
    }

    /// 备份导入：整表替换。
    func replaceAll(with items: [ReminderItem]) {
        reminders = items
        commit()
    }

    /// 备份导出：当前全部提醒的 JSON 数据。
    func exportData() -> Data? {
        try? JSONEncoder().encode(reminders)
    }

    /// EventKit 同步回写外部标识：只落盘 + 刷新快照，不再触发同步，避免循环。
    func applyExternalIdentifiers(_ identifiers: [UUID: (event: String?, reminder: String?)]) {
        var changed = false
        for index in reminders.indices {
            guard let pair = identifiers[reminders[index].id] else { continue }
            if let event = pair.event, reminders[index].externalEventIdentifier != event {
                reminders[index].externalEventIdentifier = event
                changed = true
            }
            if let reminder = pair.reminder, reminders[index].externalReminderIdentifier != reminder {
                reminders[index].externalReminderIdentifier = reminder
                changed = true
            }
        }
        if changed {
            save()
            WidgetSnapshotWriter.write(reminders)
        }
    }

    func setEnabled(_ enabled: Bool, for item: ReminderItem) {
        guard let index = reminders.firstIndex(where: { $0.id == item.id }) else { return }
        reminders[index].isEnabled = enabled
        commit()
    }

    func togglePinned(for item: ReminderItem) {
        guard let index = reminders.firstIndex(where: { $0.id == item.id }) else { return }
        reminders[index].isPinned.toggle()
        commit()
    }

    /// 待取件：启用中的取件分类提醒，首页单独成组展示。
    var pendingPickups: [ReminderItem] {
        reminders.filter { $0.category == .pickup && $0.isEnabled }
    }

    private func commit() {
        reminders.sort {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            if $0.priority.sortOrder != $1.priority.sortOrder {
                return $0.priority.sortOrder < $1.priority.sortOrder
            }
            let lhsDate = $0.targetDate ?? Date.distantFuture
            let rhsDate = $1.targetDate ?? Date.distantFuture
            if $0.repeatRule == .once, $1.repeatRule == .once, lhsDate != rhsDate {
                return lhsDate < rhsDate
            }
            if $0.hour != $1.hour { return $0.hour < $1.hour }
            if $0.minute != $1.minute { return $0.minute < $1.minute }
            return $0.title.localizedCompare($1.title) == .orderedAscending
        }
        save()
        WidgetSnapshotWriter.write(reminders)
        LiveActivityManager.shared.refresh(with: reminders)
        EventKitSyncManager.shared.syncAll(reminders) { [weak self] identifiers in
            self?.applyExternalIdentifiers(identifiers)
        }
        let snapshot = reminders
        Task {
            await NotificationManager.shared.requestAuthorizationIfNeeded()
            await NotificationManager.shared.rescheduleAll(snapshot)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        if let decoded = try? JSONDecoder().decode([ReminderItem].self, from: data) {
            reminders = decoded
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(reminders) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
