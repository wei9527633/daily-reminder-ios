import SwiftUI
import UserNotifications

struct ContentView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var showingAdd = false
    @State private var showingQuickCapture = false
    @State private var showingSettings = false
    @State private var editingItem: ReminderItem?
    @State private var notificationsDenied = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if notificationsDenied {
                    notificationWarning
                }
                ReminderListView(editingItem: $editingItem)
            }
            .navigationTitle("日常提醒")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("设置")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingQuickCapture = true
                    } label: {
                        Image(systemName: "text.badge.plus")
                    }
                    .accessibilityLabel("快速记录")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("添加提醒")
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingQuickCapture) {
                QuickCaptureView()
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
