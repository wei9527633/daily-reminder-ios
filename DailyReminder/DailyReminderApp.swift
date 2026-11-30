import SwiftUI
import UserNotifications

@main
struct DailyReminderApp: App {
    @StateObject private var store = ReminderStore()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationManager.shared
        NotificationManager.shared.registerCategories()
    }

    @AppStorage(AppSettings.themeModeKey) private var themeMode = "system"
    @AppStorage(AppSettings.fontSizeKey) private var fontSize = "standard"

    private var colorScheme: ColorScheme? {
        switch themeMode {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    private var dynamicTypeSize: DynamicTypeSize {
        switch fontSize {
        case "small": return .small
        case "large": return .xLarge
        default: return .large
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(colorScheme)
                .dynamicTypeSize(dynamicTypeSize)
                .task {
                    store.onForeground()
                    await NotificationManager.shared.requestAuthorizationIfNeeded()
                    await NotificationManager.shared.rescheduleAll(store.reminders)
                }
        }
    }
}
