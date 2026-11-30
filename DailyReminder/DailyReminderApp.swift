import SwiftUI
import UserNotifications

@main
struct DailyReminderApp: App {
    @StateObject private var store = ReminderStore()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationManager.shared
        NotificationManager.shared.registerCategories()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .task {
                    await NotificationManager.shared.requestAuthorizationIfNeeded()
                    await NotificationManager.shared.rescheduleAll(store.reminders)
                }
        }
    }
}
