import LocalAuthentication
import SwiftUI
import UserNotifications

struct ContentView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingAdd = false
    @State private var showingSettings = false
    @State private var editingItem: ReminderItem?
    @State private var notificationsDenied = false

    @AppStorage(AppSettings.faceIDLockKey) private var faceIDLock = false
    @State private var isLocked = false
    @State private var showConfetti = false
    @State private var lastBackgroundAt: Date?

    var body: some View {
        ZStack {
            mainContent
            if showConfetti {
                ConfettiView()
            }
            if isLocked {
                lockView
            }
        }
        .onAppear {
            if faceIDLock {
                isLocked = true
                authenticate()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                lastBackgroundAt = Date()
            case .active:
                store.onForeground()
                if faceIDLock, let last = lastBackgroundAt, Date().timeIntervalSince(last) > 30 {
                    isLocked = true
                    authenticate()
                }
            default:
                break
            }
        }
        .onChange(of: store.lastCompletedAt) { _, completedAt in
            guard completedAt != nil, AppSettings.completionEffect == "confetti" else { return }
            showConfetti = true
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                showConfetti = false
            }
        }
    }

    private var mainContent: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if notificationsDenied {
                    notificationWarning
                }
                ReminderListView(
                    editingItem: $editingItem,
                    showingSettings: $showingSettings,
                    showingAdd: $showingAdd
                )
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingSettings) {
                SettingsView()
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingAdd) {
                ReminderEditView(item: nil)
                    .environmentObject(store)
            }
            .sheet(item: $editingItem) { item in
                ReminderEditView(item: item)
                    .environmentObject(store)
            }
            .task {
                notificationsDenied = await NotificationManager.shared.authorizationStatus() == .denied
            }
        }
    }

    private var lockView: some View {
        ZStack {
            DynamicBackground()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("日常提醒已锁定")
                    .font(.headline)
                Button {
                    authenticate()
                } label: {
                    Label("解锁", systemImage: "faceid")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(Color(.systemBackground))
                }
            }
        }
    }

    private func authenticate() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // 设备没有可用的生物识别/密码时不锁死，直接放行。
            isLocked = false
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "解锁日常提醒") { success, _ in
            Task { @MainActor in
                if success {
                    isLocked = false
                }
            }
        }
    }

    private var notificationWarning: some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.slash")
            Text("通知未开启，提醒不会弹出。")
                .font(.footnote)
            Spacer()
            Button("去设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.footnote)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.15))
    }
}

#Preview {
    ContentView()
        .environmentObject(ReminderStore())
}
