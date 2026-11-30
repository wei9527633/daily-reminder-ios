import SwiftUI
import WidgetKit

struct ReminderEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?
}

struct ReminderProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReminderEntry {
        ReminderEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ReminderEntry) -> Void) {
        completion(ReminderEntry(date: Date(), snapshot: AppGroupResolver.loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReminderEntry>) -> Void) {
        let entry = ReminderEntry(date: Date(), snapshot: AppGroupResolver.loadSnapshot())
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct ReminderWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: ReminderEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                inlineView
            case .accessoryRectangular:
                rectangularView
            case .systemMedium:
                mediumView
            default:
                smallView
            }
        }
        .containerBackground(.background, for: .widget)
    }

    private var nextReminder: WidgetReminder? {
        entry.snapshot?.nextReminders.first
    }

    private var firstPickup: WidgetReminder? {
        entry.snapshot?.pickups.first
    }

    private var placeholderView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("日常提醒", systemImage: "bell")
                .font(.caption.weight(.semibold))
            Text("打开日常提醒同步")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("日常提醒", systemImage: "bell")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.blue)
            if let next = nextReminder {
                Text(next.timeText)
                    .font(.system(.title3, design: .rounded).weight(.bold))
                Text(next.title)
                    .font(.caption)
                    .lineLimit(2)
                Text(next.dateText)
                    .font(.caption2)
                    .foregroundStyle(next.isOverdue ? .red : .secondary)
            } else if entry.snapshot == nil {
                placeholderView
            } else {
                Text("暂无提醒")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Label("下一条", systemImage: "clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
                if let next = nextReminder {
                    Text(next.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    Text(next.dateText)
                        .font(.caption)
                        .foregroundStyle(next.isOverdue ? .red : .secondary)
                } else {
                    Text(entry.snapshot == nil ? "打开日常提醒同步" : "暂无提醒")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Label("待取件", systemImage: "shippingbox")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                if let pickup = firstPickup {
                    Text(pickup.pickupCode.isEmpty ? pickup.title : pickup.pickupCode)
                        .font(.title3.weight(.bold).monospaced())
                    Text(pickup.title)
                        .font(.caption)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                } else {
                    Text("没有待取件")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let next = nextReminder {
                Text("\(next.timeText) \(next.title)")
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                Text(next.dateText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("日常提醒")
                    .font(.caption.weight(.semibold))
                Text("打开 App 同步")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var inlineView: some View {
        if let next = nextReminder {
            Text("\(next.timeText) \(next.title)")
        } else {
            Text("日常提醒")
        }
    }
}

struct ReminderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyReminderWidget", provider: ReminderProvider()) { entry in
            ReminderWidgetView(entry: entry)
        }
        .configurationDisplayName("日常提醒")
        .description("下一条提醒和待取件码")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}
