import SwiftUI
import WidgetKit

@main
struct DailyReminderWidgetBundle: WidgetBundle {
    var body: some Widget {
        ReminderWidget()
        PickupLiveActivity()
    }
}
