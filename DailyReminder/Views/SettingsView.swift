import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss

    // 提醒
    @AppStorage(AppSettings.defaultAdvanceMinutesKey) private var defaultAdvanceMinutes = 0
    @AppStorage(AppSettings.allDayMinutesKey) private var allDayMinutes = 600
    @AppStorage(AppSettings.postponeIntervalMinutesKey) private var postponeIntervalMinutes = 60
    @AppStorage(AppSettings.postponeCutoffMinutesKey) private var postponeCutoffMinutes = 1260
    @AppStorage(AppSettings.keepOverdueVisibleKey) private var keepOverdueVisible = true
    @AppStorage(AppSettings.badgeWindowDaysKey) private var badgeWindowDays = 7

    // 显示
    @AppStorage(AppSettings.homeDisplayLimitKey) private var homeDisplayLimit = 0
    @AppStorage(AppSettings.hidePickupsOnHomeKey) private var hidePickupsOnHome = false
    @AppStorage(AppSettings.hideExpensesOnHomeKey) private var hideExpensesOnHome = false
    @AppStorage(AppSettings.completionEffectKey) private var completionEffect = "confetti"

    // AI
    @AppStorage(AppSettings.cloudAIEnabledKey) private var cloudAIEnabled = false
    @AppStorage(AppSettings.cloudAIProviderKey) private var cloudAIProvider = CloudAIProvider.gemini.rawValue
    @AppStorage(AppSettings.cloudAIBaseURLKey) private var cloudAIBaseURL = ""
    @AppStorage(AppSettings.cloudAIModelKey) private var cloudAIModel = ""
    @AppStorage(AppSettings.speechLanguageKey) private var speechLanguage = "system"
    @State private var apiKey = ""
    @State private var isTestingConnection = false
    @State private var connectionResult: String?

    // 自动化（系统同步）
    @AppStorage(AppSettings.syncCalendarEnabledKey) private var syncCalendarEnabled = false
    @AppStorage(AppSettings.syncRemindersEnabledKey) private var syncRemindersEnabled = false
    @State private var showingAutomationGuide = false

    // 数据
    @AppStorage(AppSettings.deleteLinkedDataKey) private var deleteLinkedData = true
    @State private var showingImporter = false
    @State private var pendingImport: [ReminderItem]?
    @State private var importError: String?
    @State private var showingClearPickupsConfirm = false
    @State private var showingClearAllConfirm1 = false
    @State private var showingClearAllConfirm2 = false

    // 通用
    @AppStorage(AppSettings.themeModeKey) private var themeMode = "system"
    @AppStorage(AppSettings.dynamicBackgroundKey) private var dynamicBackground = true
    @AppStorage(AppSettings.fontSizeKey) private var fontSize = "standard"
    @AppStorage(AppSettings.faceIDLockKey) private var faceIDLock = false
    @State private var showingFaceIDUnavailable = false

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined

    private let advanceOptions: [(title: String, value: Int)] = [
        ("不提前", 0), ("提前 5 分钟", 5), ("提前 15 分钟", 15),
        ("提前 30 分钟", 30), ("提前 1 小时", 60), ("提前 1 天", 1440),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    reminderSection
                    displaySection
                    aiSection
                    automationSection
                    dataSection
                    generalSection
                    aboutSection
                }
                .padding(16)
            }
            .background(DynamicBackground())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                await refreshNotificationStatus()
                apiKey = KeychainHelper.loadAPIKey() ?? ""
                if cloudAIBaseURL.isEmpty {
                    cloudAIBaseURL = CloudAIProvider.current.baseURL
                }
                if cloudAIModel.isEmpty {
                    cloudAIModel = CloudAIProvider.current.model
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .sheet(isPresented: $showingAutomationGuide) {
                AutomationGuideView()
            }
            .alert("导入备份", isPresented: Binding(
                get: { pendingImport != nil },
                set: { if !$0 { pendingImport = nil } }
            )) {
                Button("取消", role: .cancel) { pendingImport = nil }
                Button("替换导入", role: .destructive) {
                    if let pendingImport {
                        store.replaceAll(with: pendingImport)
                    }
                    pendingImport = nil
                }
            } message: {
                Text("导入将用备份里的 \(pendingImport?.count ?? 0) 条提醒替换现有 \(store.reminders.count) 条，现有数据会被覆盖。")
            }
            .alert("导入失败", isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
            .alert("清空取件数据？", isPresented: $showingClearPickupsConfirm) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) { store.clearPickups() }
            } message: {
                Text("所有取件提醒（含最近删除里的）会被彻底删除，通知一并取消，此操作不可恢复。")
            }
            .alert("清空全部数据？", isPresented: $showingClearAllConfirm1) {
                Button("取消", role: .cancel) {}
                Button("继续", role: .destructive) { showingClearAllConfirm2 = true }
            } message: {
                Text("将删除全部提醒和最近删除记录，通知、小组件和实时活动一并清空。设置与 API Key 会保留。")
            }
            .alert("真的清空吗？", isPresented: $showingClearAllConfirm2) {
                Button("取消", role: .cancel) {}
                Button("彻底清空", role: .destructive) { store.clearAll() }
            } message: {
                Text("此操作不可恢复，建议先导出备份。")
            }
            .alert("无法开启面容 ID 解锁", isPresented: $showingFaceIDUnavailable) {
                Button("好", role: .cancel) {}
            } message: {
                Text("这台设备没有可用的面容 ID / 触控 ID，也没有设置锁屏密码，无法启用解锁。")
            }
        }
    }

    // MARK: - 提醒

    private var reminderSection: some View {
        SettingsSectionView(title: "提醒") {
            SettingsPickerRow(
                icon: "bell.badge", color: .blue, title: "提前提醒",
                subtitle: "新建提醒默认提前多久通知",
                selection: $defaultAdvanceMinutes, options: advanceOptions
            )
            SettingsDivider()
            SettingsRow(icon: "sun.max", color: .orange, title: "全天事项时间", subtitle: "只写了日期没写时间时用这个时间") {
                DatePicker("", selection: timeBinding($allDayMinutes), displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            SettingsDivider()
            SettingsPickerRow(
                icon: "clock.arrow.circlepath", color: .purple, title: "当天自动顺延",
                subtitle: "今天已过期的单次提醒自动往后推",
                selection: $postponeIntervalMinutes,
                options: [("关", 0), ("30 分钟", 30), ("1 小时", 60), ("2 小时", 120)]
            )
            SettingsDivider()
            SettingsRow(icon: "moon", color: .indigo, title: "当天顺延截止", subtitle: "超过这个时间就挪到明天") {
                DatePicker("", selection: timeBinding($postponeCutoffMinutes), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .disabled(postponeIntervalMinutes == 0)
            }
            SettingsDivider()
            SettingsToggleRow(
                icon: "exclamationmark.circle", color: .red, title: "显示过期待办",
                subtitle: "过期未完成的单次提醒在时间线里标红显示",
                isOn: $keepOverdueVisible
            )
            SettingsDivider()
            SettingsPickerRow(
                icon: "app.badge", color: .pink, title: "桌面角标",
                subtitle: "图标角标统计窗口内到期的提醒数",
                selection: $badgeWindowDays,
                options: [("关", 0), ("今天", 1), ("近 3 天", 3), ("近 7 天", 7)]
            )
            .onChange(of: badgeWindowDays) { _, _ in store.updateBadge() }
            SettingsDivider()
            SettingsRow(icon: "bell", color: .teal, title: "通知权限", subtitle: notificationStatusText) {
                if notificationStatus == .denied {
                    Button("去设置") { openSystemSettings() }
                        .font(.subheadline)
                } else if notificationStatus == .notDetermined {
                    Button("请求权限") {
                        Task {
                            _ = await NotificationManager.shared.requestAuthorizationIfNeeded()
                            await refreshNotificationStatus()
                        }
                    }
                    .font(.subheadline)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
        }
    }

    // MARK: - 显示

    private var displaySection: some View {
        SettingsSectionView(title: "显示") {
            SettingsPickerRow(
                icon: "list.number", color: .blue, title: "首页显示条数",
                subtitle: "“全部”时间线最多显示几条（置顶不算）",
                selection: $homeDisplayLimit,
                options: [("全部", 0), ("10", 10), ("20", 20), ("30", 30), ("50", 50)]
            )
            SettingsDivider()
            SettingsToggleRow(
                icon: "shippingbox", color: .orange, title: "不显示取件",
                subtitle: "“全部”时间线里隐藏取件（取件页和卡片仍显示）",
                isOn: $hidePickupsOnHome
            )
            SettingsDivider()
            SettingsToggleRow(
                icon: "banknote", color: .teal, title: "不显示账单",
                subtitle: "“全部”时间线里隐藏记账（记账页和卡片仍显示）",
                isOn: $hideExpensesOnHome
            )
            SettingsDivider()
            SettingsPickerRow(
                icon: "sparkles", color: .purple, title: "完成特效",
                subtitle: "标记完成时播放的小动画",
                selection: $completionEffect,
                options: [("五彩纸屑", "confetti"), ("无", "none")]
            )
        }
    }

    // MARK: - AI

    private var aiSection: some View {
        SettingsSectionView(title: "AI") {
            SettingsToggleRow(
                icon: "cloud", color: .blue, title: "云端 AI 解析",
                subtitle: "用你自己的 API Key 解析一句话，失败回退本地",
                isOn: $cloudAIEnabled
            )
            if cloudAIEnabled {
                SettingsDivider()
                SettingsPickerRow(
                    icon: "server.rack", color: .indigo, title: "服务商",
                    subtitle: "OpenAI 兼容接口",
                    selection: $cloudAIProvider,
                    options: CloudAIProvider.allCases.map { (title: $0.rawValue, value: $0.rawValue) }
                )
                .onChange(of: cloudAIProvider) { _, newValue in
                    if let provider = CloudAIProvider(rawValue: newValue), provider != .custom {
                        cloudAIBaseURL = provider.baseURL
                        cloudAIModel = provider.model
                    }
                    connectionResult = nil
                }
                SettingsDivider()
                SettingsFieldRow(icon: "link", color: .gray, title: "Base URL", subtitle: "接口地址，可改") {
                    TextField("https://…", text: $cloudAIBaseURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
                SettingsDivider()
                SettingsFieldRow(icon: "cpu", color: .gray, title: "模型名", subtitle: "如 gemini-2.0-flash") {
                    TextField("模型名", text: $cloudAIModel)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
                SettingsDivider()
                SettingsFieldRow(icon: "key", color: .yellow, title: "API Key", subtitle: "只存在本机 Keychain") {
                    SecureField("API Key", text: $apiKey)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onChange(of: apiKey) { _, newValue in
                            KeychainHelper.saveAPIKey(newValue)
                        }
                }
                SettingsDivider()
                SettingsRow(icon: "network", color: .green, title: "测试连接", subtitle: connectionResult ?? "发一条最小请求验证配置") {
                    if isTestingConnection {
                        ProgressView()
                    } else {
                        Button("测试") { testConnection() }
                            .font(.subheadline)
                            .disabled(apiKey.isEmpty)
                    }
                }
                SettingsDivider()
                NavigationLink {
                    CustomInstructionView()
                } label: {
                    SettingsRowContent(icon: "text.badge.star", color: .purple, title: "自定义指令", subtitle: "拼到解析提示词后面的个人偏好") {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
            SettingsDivider()
            SettingsPickerRow(
                icon: "mic", color: .red, title: "语音识别语言",
                subtitle: "语音输入时用的识别语言",
                selection: $speechLanguage,
                options: [
                    ("跟随系统", "system"), ("简体中文", "zh-Hans"), ("繁体中文", "zh-Hant"),
                    ("English (US)", "en-US"), ("English (UK)", "en-GB"),
                ]
            )
        }
    }

    // MARK: - 自动化

    private var automationSection: some View {
        SettingsSectionView(title: "自动化") {
            SettingsToggleRow(
                icon: "calendar", color: .purple, title: "日程同步到系统日历",
                subtitle: "开启后日程写入系统日历，编辑删除同步更新",
                isOn: $syncCalendarEnabled
            )
            .onChange(of: syncCalendarEnabled) { _, enabled in
                guard enabled else { return }
                Task {
                    let granted = await EventKitSyncManager.shared.requestCalendarAccess()
                    if granted {
                        syncNow()
                    } else {
                        syncCalendarEnabled = false
                    }
                }
            }
            SettingsDivider()
            SettingsToggleRow(
                icon: "checklist", color: .blue, title: "待办同步到系统提醒事项",
                subtitle: "开启后待办写入提醒事项，编辑删除同步更新",
                isOn: $syncRemindersEnabled
            )
            .onChange(of: syncRemindersEnabled) { _, enabled in
                guard enabled else { return }
                Task {
                    let granted = await EventKitSyncManager.shared.requestRemindersAccess()
                    if granted {
                        syncNow()
                    } else {
                        syncRemindersEnabled = false
                    }
                }
            }
            SettingsDivider()
            SettingsRow(icon: "wand.and.stars", color: .pink, title: "快捷指令", subtitle: "已提供“添加提醒 / 查询取件码”两个动作") {
                Button("打开") {
                    if let url = URL(string: "shortcuts://") {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.subheadline)
            }
            SettingsDivider()
            SettingsRow(icon: "message", color: .green, title: "短信 / 通知自动化", subtitle: "收到短信或通知时自动记一条") {
                Button("看教程") { showingAutomationGuide = true }
                    .font(.subheadline)
            }
        }
    }

    // MARK: - 数据

    private var dataSection: some View {
        SettingsSectionView(title: "数据") {
            NavigationLink {
                TrashView()
                    .environmentObject(store)
            } label: {
                SettingsRowContent(icon: "trash", color: .gray, title: "最近删除", subtitle: "30 天后自动彻底删除") {
                    Text("\(store.trashedItems.count)")
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            SettingsDivider()
            SettingsToggleRow(
                icon: "link.badge.plus", color: .orange, title: "删除关联数据",
                subtitle: "彻底删除时一并删已同步的日历/提醒事项条目",
                isOn: $deleteLinkedData
            )
            SettingsDivider()
            if let exportURL = makeExportURL() {
                ShareLink(item: exportURL) {
                    SettingsRowContent(icon: "square.and.arrow.up", color: .blue, title: "导出备份", subtitle: "把全部提醒导出为 JSON") {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                SettingsDivider()
            }
            SettingsRow(icon: "square.and.arrow.down", color: .indigo, title: "导入备份", subtitle: "用备份 JSON 替换现有数据") {
                Button("导入") { showingImporter = true }
                    .font(.subheadline)
            }
            SettingsDivider()
            SettingsRow(icon: "shippingbox", color: .red, title: "清空取件数据", subtitle: "彻底删除全部取件提醒") {
                Button("清空", role: .destructive) { showingClearPickupsConfirm = true }
                    .font(.subheadline)
            }
            SettingsDivider()
            SettingsRow(icon: "trash.slash", color: .red, title: "清空数据", subtitle: "删除全部提醒与回收站（设置保留）") {
                Button("清空", role: .destructive) { showingClearAllConfirm1 = true }
                    .font(.subheadline)
            }
        }
    }

    // MARK: - 通用

    private var generalSection: some View {
        SettingsSectionView(title: "通用") {
            SettingsPickerRow(
                icon: "circle.lefthalf.filled", color: .gray, title: "主题",
                subtitle: "外观深浅模式",
                selection: $themeMode,
                options: [("跟随系统", "system"), ("浅色", "light"), ("深色", "dark")]
            )
            SettingsDivider()
            SettingsToggleRow(
                icon: "paintpalette", color: .pink, title: "动态背景",
                subtitle: "首页与设置页的柔和渐变背景",
                isOn: $dynamicBackground
            )
            SettingsDivider()
            SettingsPickerRow(
                icon: "textformat.size", color: .blue, title: "字体大小",
                subtitle: "App 内文字大小",
                selection: $fontSize,
                options: [("小", "small"), ("标准", "standard"), ("大", "large")]
            )
            SettingsDivider()
            SettingsToggleRow(
                icon: "faceid", color: .green, title: "面容 ID 解锁",
                subtitle: "打开 App 或切回前台时需要验证",
                isOn: $faceIDLock
            )
            .onChange(of: faceIDLock) { _, enabled in
                guard enabled else { return }
                var error: NSError?
                if !LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
                    faceIDLock = false
                    showingFaceIDUnavailable = true
                }
            }
        }
    }

    // MARK: - 关于

    private var aboutSection: some View {
        SettingsSectionView(title: "关于") {
            SettingsRow(icon: "info.circle", color: .gray, title: "版本", subtitle: "日常提醒") {
                Text(appVersion)
                    .foregroundStyle(.secondary)
            }
            SettingsDivider()
            SettingsRow(icon: "list.bullet", color: .gray, title: "提醒总数", subtitle: "当前提醒列表里的条数") {
                Text("\(store.reminders.count)")
                    .foregroundStyle(.secondary)
            }
            SettingsDivider()
            SettingsRow(icon: "lock.shield", color: .gray, title: "数据说明", subtitle: "数据只存在本机；云端解析只在开启时发送文字") {
                EmptyView()
            }
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1"
    }

    // MARK: - Helpers

    private var notificationStatusText: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral:
            return "已开启"
        case .denied:
            return "已关闭"
        case .notDetermined:
            return "未请求"
        @unknown default:
            return "未知"
        }
    }

    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                components.hour = minutes.wrappedValue / 60
                components.minute = minutes.wrappedValue % 60
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { newDate in
                let components = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                minutes.wrappedValue = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            }
        )
    }

    private func testConnection() {
        isTestingConnection = true
        connectionResult = nil
        Task {
            let success = await CloudAIParser.testConnection()
            isTestingConnection = false
            connectionResult = success ? "连接成功" : "连接失败，请检查 Base URL、模型名和 API Key。"
        }
    }

    private func refreshNotificationStatus() async {
        notificationStatus = await NotificationManager.shared.authorizationStatus()
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func syncNow() {
        EventKitSyncManager.shared.syncAll(store.reminders) { identifiers in
            store.applyExternalIdentifiers(identifiers)
        }
    }

    private func makeExportURL() -> URL? {
        guard let data = store.exportData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("daily-reminder-backup.json")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                let items = try JSONDecoder().decode([ReminderItem].self, from: data)
                pendingImport = items
            } catch {
                importError = "这个文件读不出来，请确认是本 App 导出的备份 JSON。"
            }
        case .failure:
            importError = "没有选中文件。"
        }
    }
}

// MARK: - 设置行组件

private struct SettingsSectionView<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                content
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
        }
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .padding(.leading, 62)
    }
}

private struct SettingsRowContent<Trailing: View>: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

private struct SettingsRow<Trailing: View>: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        SettingsRowContent(icon: icon, color: color, title: title, subtitle: subtitle) {
            trailing
        }
    }
}

private struct SettingsToggleRow: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        SettingsRowContent(icon: icon, color: color, title: title, subtitle: subtitle) {
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(.green)
        }
    }
}

private struct SettingsPickerRow<Value: Hashable>: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    @Binding var selection: Value
    let options: [(title: String, value: Value)]

    var body: some View {
        SettingsRowContent(icon: icon, color: color, title: title, subtitle: subtitle) {
            Picker("", selection: $selection) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index].title).tag(options[index].value)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
    }
}

private struct SettingsFieldRow<Field: View>: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    @ViewBuilder var field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsRowContent(icon: icon, color: color, title: title, subtitle: subtitle) {
                EmptyView()
            }
            field
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
        }
    }
}

// MARK: - 最近删除

private struct TrashView: View {
    @EnvironmentObject private var store: ReminderStore

    private var sortedTrash: [ReminderItem] {
        store.trashedItems.sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    var body: some View {
        List {
            if sortedTrash.isEmpty {
                ContentUnavailableView(
                    "最近删除是空的",
                    systemImage: "trash",
                    description: Text("删除的提醒会先放这里，30 天后自动彻底删除。")
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                ForEach(sortedTrash) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.category.systemImage)
                            .foregroundStyle(item.category.accentColor)
                            .frame(width: 36, height: 36)
                            .background(item.category.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.body.weight(.medium))
                                .lineLimit(1)
                            Text("\(item.category.title) · \(item.dateText)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let deletedAt = item.deletedAt {
                                Text("删除于 \(deletedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            store.restore(item)
                        } label: {
                            Label("恢复", systemImage: "arrow.uturn.backward")
                        }
                        .tint(.green)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            store.permanentDelete(item)
                        } label: {
                            Label("彻底删除", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(DynamicBackground())
        .navigationTitle("最近删除")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 自定义指令

private struct CustomInstructionView: View {
    @AppStorage(AppSettings.customAIInstructionKey) private var instruction = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("这段文字会拼到云端解析的提示词后面，作为你的个人偏好。比如：\"没写时间默认上午 9 点\"、\"取件类标题统一写成取快递\"。")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $instruction)
                .frame(minHeight: 180)
                .padding(8)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
            Spacer()
        }
        .padding(16)
        .background(DynamicBackground())
        .navigationTitle("自定义指令")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 自动化教程

private struct AutomationGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("iOS 不允许 App 直接读取短信或通知，但可以用系统「快捷指令」的自动化转发：收到短信/通知时，自动把文字交给本 App 解析成提醒。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    step(1, "打开「快捷指令」App，点底部「自动化」，点右上角 + 新建个人自动化。")
                    step(2, "触发条件选「收到信息」或「App 通知」（按系统版本名称略有不同），选好短信或目标 App。")
                    step(3, "添加动作：搜索本 App 的「添加提醒」，把文本参数设为自动化传入的「信息内容 / 通知内容」。")
                    step(4, "关掉「运行前询问」，保存。之后收到取件短信等就会自动建提醒。")
                    Text("提示：自动化只能拿到系统愿意传出的文本，银行类短信等敏感内容系统可能不传，这是系统限制。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .background(DynamicBackground())
            .navigationTitle("短信 / 通知自动化")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color(.systemBackground))
                .frame(width: 22, height: 22)
                .background(Color.primary, in: Circle())
            Text(text)
                .font(.subheadline)
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(ReminderStore())
}
