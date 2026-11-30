import AppIntents
import Foundation

/// 快捷指令：一句话记提醒。App 不在前台时也能跑，用同一份 reminders.json。
struct AddReminderIntent: AppIntent {
    static var title: LocalizedStringResource = "记一条提醒"
    static var description = IntentDescription("输入一句话，本地解析成提醒并保存。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "内容", description: "比如：明天下午3点开会")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("记一下 \(\.$text)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parsed = NaturalLanguageParser.parse(text)
        var item = parsed.makeItem()
        if item.advanceMinutes == 0 {
            item.advanceMinutes = AppSettings.defaultAdvanceMinutes
        }
        let saved = item
        await MainActor.run {
            let store = ReminderStore()
            store.add(saved)
        }
        return .result(dialog: "已记下：\(saved.title)，\(parsed.summaryText)")
    }
}

/// 快捷指令：查待取件码。
struct PendingPickupsIntent: AppIntent {
    static var title: LocalizedStringResource = "查待取件码"
    static var description = IntentDescription("列出当前待取件的取件码。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let pickups = await MainActor.run { () -> [ReminderItem] in
            let store = ReminderStore()
            return store.pendingPickups
        }
        if pickups.isEmpty {
            return .result(dialog: "现在没有待取件。")
        }
        let lines = pickups.map { item in
            item.pickupCode.isEmpty ? item.title : "\(item.title)：\(item.pickupCode)"
        }
        return .result(dialog: "待取件有 \(pickups.count) 件：\(lines.joined(separator: "；"))")
    }
}

/// Siri / 快捷指令短语。
struct DailyReminderShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddReminderIntent(),
            phrases: [
                "用\(.applicationName)记一下",
                "在\(.applicationName)里记一条提醒",
                "用\(.applicationName)添加提醒",
            ],
            shortTitle: "记一条提醒",
            systemImageName: "text.badge.plus"
        )
        AppShortcut(
            intent: PendingPickupsIntent(),
            phrases: [
                "用\(.applicationName)查取件码",
                "在\(.applicationName)里查待取件",
            ],
            shortTitle: "查待取件码",
            systemImageName: "shippingbox"
        )
    }
}
