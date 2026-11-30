import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss

    @AppStorage(AppSettings.defaultAdvanceMinutesKey) private var defaultAdvanceMinutes = 0
    @AppStorage(AppSettings.keepOverdueVisibleKey) private var keepOverdueVisible = true
    @AppStorage(AppSettings.syncCalendarEnabledKey) private var syncCalendarEnabled = false
    @AppStorage(AppSettings.syncRemindersEnabledKey) private var syncRemindersEnabled = false

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var showingImporter = false
    @State private var pendingImport: [ReminderItem]?
    @State private var importError: String?

    @AppStorage(AppSettings.cloudAIEnabledKey) private var cloudAIEnabled = false
    @AppStorage(AppSettings.cloudAIProviderKey) private var cloudAIProvider = CloudAIProvider.gemini.rawValue
    @AppStorage(AppSettings.cloudAIBaseURLKey) private var cloudAIBaseURL = ""
    @AppStorage(AppSettings.cloudAIModelKey) private var cloudAIModel = ""
    @State private var apiKey = ""
    @State private var isTestingConnection = false
    @State private var connectionResult: String?

    private let advanceOptions: [(title: String, minutes: Int)] = [
        ("不提前", 0),
        ("提前 5 分钟", 5),
        ("提前 15 分钟", 15),
        ("提前 30 分钟", 30),
        ("提前 1 小时", 60),
        ("提前 1 天", 1440),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("提醒") {
                    Picker("默认提前提醒", selection: $defaultAdvanceMinutes) {
                        ForEach(advanceOptions, id: \.minutes) { option in
                            Text(option.title).tag(option.minutes)
                        }
                    }
                    Toggle("逾期提醒保持可见", isOn: $keepOverdueVisible)
                }

                Section("通知") {
                    LabeledContent("通知权限", value: notificationStatusText)
                    if notificationStatus == .denied {
                        Button("去系统设置开启") {
                            openSystemSettings()
                        }
                    } else if notificationStatus == .notDetermined {
                        Button("请求通知权限") {
                            Task {
                                _ = await NotificationManager.shared.requestAuthorizationIfNeeded()
                                await refreshNotificationStatus()
                            }
                        }
                    }
                }

                Section {
                    Toggle("日程同步到系统日历", isOn: $syncCalendarEnabled)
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
                    Toggle("待办同步到系统提醒事项", isOn: $syncRemindersEnabled)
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
                } header: {
                    Text("系统同步")
                } footer: {
                    Text("开启后会把日程写入系统日历、待办写入提醒事项，编辑或删除时同步更新。默认关闭。")
                }

                Section {
                    Toggle("启用云端 AI 解析", isOn: $cloudAIEnabled)
                    if cloudAIEnabled {
                        Picker("服务商", selection: $cloudAIProvider) {
                            ForEach(CloudAIProvider.allCases) { provider in
                                Text(provider.rawValue).tag(provider.rawValue)
                            }
                        }
                        .onChange(of: cloudAIProvider) { _, newValue in
                            if let provider = CloudAIProvider(rawValue: newValue), provider != .custom {
                                cloudAIBaseURL = provider.baseURL
                                cloudAIModel = provider.model
                            }
                            connectionResult = nil
                        }
                        TextField("Base URL", text: $cloudAIBaseURL)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        TextField("模型名", text: $cloudAIModel)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        SecureField("API Key", text: $apiKey)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .onChange(of: apiKey) { _, newValue in
                                KeychainHelper.saveAPIKey(newValue)
                            }
                        Button {
                            testConnection()
                        } label: {
                            if isTestingConnection {
                                Label("测试中…", systemImage: "hourglass")
                            } else {
                                Label("测试连接", systemImage: "network")
                            }
                        }
                        .disabled(isTestingConnection || apiKey.isEmpty)
                        if let connectionResult {
                            Text(connectionResult)
                                .font(.footnote)
                                .foregroundStyle(connectionResult.hasPrefix("连接成功") ? .green : .red)
                        }
                    }
                } header: {
                    Text("云端 AI 解析")
                } footer: {
                    Text("开启后，快速记录的文字会发给你选择的服务商解析（费用按服务商计价，由你自己的账号承担）；失败时自动回退本地解析。API Key 只保存在本机 Keychain，不会上传到其他地方。")
                }

                Section("备份") {
                    if let exportURL = makeExportURL() {
                        ShareLink(item: exportURL) {
                            Label("导出备份（JSON）", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button {
                        showingImporter = true
                    } label: {
                        Label("导入备份", systemImage: "square.and.arrow.down")
                    }
                }

                Section("关于") {
                    LabeledContent("版本", value: "2.0")
                    LabeledContent("提醒总数", value: "\(store.reminders.count)")
                    Text("数据只存在本机，不联网。iCloud 与云端 AI 因免费签名限制暂未提供。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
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
            .alert("导入备份", isPresented: Binding(
                get: { pendingImport != nil },
                set: { if !$0 { pendingImport = nil } }
            )) {
                Button("取消", role: .cancel) {
                    pendingImport = nil
                }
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
        }
    }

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

#Preview {
    SettingsView()
        .environmentObject(ReminderStore())
}
