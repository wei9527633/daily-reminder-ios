import Foundation

/// 提醒数据的本地持久化（Documents/reminders.json），无网络、无第三方依赖。
@MainActor
final class ReminderStore: ObservableObject {
    @Published private(set) var reminders: [ReminderItem] = []
    /// 最近删除（回收站）里的提醒，单独存 trash.json。
    @Published private(set) var trashedItems: [ReminderItem] = []
    /// 最近一次标记完成的时间，界面据此放完成特效。
    @Published private(set) var lastCompletedAt: Date?

    private let fileURL: URL
    private let trashFileURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = documents.appendingPathComponent("reminders.json")
        trashFileURL = documents.appendingPathComponent("trash.json")
        load()
        loadTrash()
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

    /// 删除 = 移入最近删除（软删除），可在回收站恢复；通知随 commit 全量重排自动取消。
    func delete(at offsets: IndexSet) {
        let removed = offsets.map { reminders[$0] }
        reminders.remove(atOffsets: offsets)
        moveToTrash(removed)
        commit()
    }

    func delete(_ item: ReminderItem) {
        let removed = reminders.filter { $0.id == item.id }
        reminders.removeAll { $0.id == item.id }
        moveToTrash(removed)
        commit()
    }

    private func moveToTrash(_ items: [ReminderItem]) {
        guard !items.isEmpty else { return }
        let now = Date()
        for var item in items {
            item.deletedAt = now
            trashedItems.append(item)
        }
        saveTrash()
    }

    /// 从最近删除恢复一条。
    func restore(_ item: ReminderItem) {
        guard let index = trashedItems.firstIndex(where: { $0.id == item.id }) else { return }
        var restored = trashedItems.remove(at: index)
        restored.deletedAt = nil
        reminders.append(restored)
        saveTrash()
        commit()
    }

    /// 彻底删除回收站里的一条；开启“删除关联数据”时一并删系统日历/提醒事项条目。
    func permanentDelete(_ item: ReminderItem) {
        trashedItems.removeAll { $0.id == item.id }
        if AppSettings.deleteLinkedData {
            EventKitSyncManager.shared.removeExternal(for: item)
        }
        saveTrash()
    }

    /// 清理超过 30 天的回收站条目（启动/回前台时调用）。
    func purgeOldTrash() {
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
        let expired = trashedItems.filter { ($0.deletedAt ?? .distantPast) < cutoff }
        guard !expired.isEmpty else { return }
        trashedItems.removeAll { ($0.deletedAt ?? .distantPast) < cutoff }
        if AppSettings.deleteLinkedData {
            for item in expired {
                EventKitSyncManager.shared.removeExternal(for: item)
            }
        }
        saveTrash()
    }

    /// 清空取件数据：所有取件提醒（含回收站里的）彻底删除。
    func clearPickups() {
        let removed = reminders.filter { $0.category == .pickup }
        reminders.removeAll { $0.category == .pickup }
        let trashedRemoved = trashedItems.filter { $0.category == .pickup }
        trashedItems.removeAll { $0.category == .pickup }
        if AppSettings.deleteLinkedData {
            for item in removed + trashedRemoved {
                EventKitSyncManager.shared.removeExternal(for: item)
            }
        }
        saveTrash()
        commit()
    }

    /// 清空全部数据：提醒 + 回收站；通知/小组件/实时活动随 commit 一并清掉。设置与 API Key 保留。
    func clearAll() {
        let all = reminders + trashedItems
        reminders = []
        trashedItems = []
        if AppSettings.deleteLinkedData {
            for item in all {
                EventKitSyncManager.shared.removeExternal(for: item)
            }
        }
        saveTrash()
        commit()
    }

    /// 标记完成：关闭提醒（保留记录），与通知“完成”动作语义一致。
    func complete(_ item: ReminderItem) {
        lastCompletedAt = Date()
        setEnabled(false, for: item)
    }

    /// App 回到前台/启动时调用：清过期回收站、顺延今天已过的单次提醒、刷新角标。
    func onForeground() {
        purgeOldTrash()
        autoPostponeTodayItems()
        updateBadge()
    }

    /// 当天自动顺延：今天的单次提醒时间已过时，按间隔往后推（不超过截止，超过则挪到明天全天事项时间）。
    func autoPostponeTodayItems() {
        let interval = AppSettings.postponeIntervalMinutes
        guard interval > 0 else { return }
        let calendar = Calendar.current
        let now = Date()
        let cutoffMinutes = AppSettings.postponeCutoffMinutes
        var cutoffComponents = calendar.dateComponents([.year, .month, .day], from: now)
        cutoffComponents.hour = cutoffMinutes / 60
        cutoffComponents.minute = cutoffMinutes % 60
        guard let cutoff = calendar.date(from: cutoffComponents) else { return }

        var changed = false
        for index in reminders.indices {
            let item = reminders[index]
            guard item.repeatRule == .once, item.isEnabled, let target = item.targetDate else { continue }
            guard calendar.isDateInToday(target), target <= now else { continue }
            var newTarget = target
            while newTarget <= now {
                newTarget = newTarget.addingTimeInterval(Double(interval) * 60)
            }
            if newTarget > cutoff {
                var tomorrowComponents = calendar.dateComponents(
                    [.year, .month, .day],
                    from: calendar.date(byAdding: .day, value: 1, to: now) ?? now
                )
                tomorrowComponents.hour = AppSettings.allDayHour
                tomorrowComponents.minute = AppSettings.allDayMinute
                newTarget = calendar.date(from: tomorrowComponents) ?? newTarget
            }
            reminders[index].targetDate = newTarget
            let timeComponents = calendar.dateComponents([.hour, .minute], from: newTarget)
            reminders[index].hour = timeComponents.hour ?? reminders[index].hour
            reminders[index].minute = timeComponents.minute ?? reminders[index].minute
            changed = true
        }
        if changed {
            commit()
        }
    }

    /// 桌面角标：窗口内到期（含已逾期）的启用中提醒数。
    func updateBadge() {
        let days = AppSettings.badgeWindowDays
        guard days > 0 else {
            NotificationManager.shared.updateBadge(count: 0)
            return
        }
        let horizon = Date().addingTimeInterval(Double(days) * 24 * 3600)
        let count = reminders.filter { item in
            guard item.isEnabled, let next = item.nextOccurrence else { return false }
            return next <= horizon
        }.count
        NotificationManager.shared.updateBadge(count: count)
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
        updateBadge()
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

    private func loadTrash() {
        guard let data = try? Data(contentsOf: trashFileURL) else { return }
        if let decoded = try? JSONDecoder().decode([ReminderItem].self, from: data) {
            trashedItems = decoded
        }
    }

    private func saveTrash() {
        guard let data = try? JSONEncoder().encode(trashedItems) else { return }
        try? data.write(to: trashFileURL, options: .atomic)
    }
}
