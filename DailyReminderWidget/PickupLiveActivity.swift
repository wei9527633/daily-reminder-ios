import ActivityKit
import SwiftUI
import WidgetKit

/// 实时活动界面：取件码大字展示，或下一条提醒的标题与时间。
/// 包含锁屏横幅与灵动岛 minimal / compact / expanded 三种形态。
struct PickupLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PickupActivityAttributes.self) { context in
            // 锁屏 / 通知中心横幅
            HStack(spacing: 12) {
                Image(systemName: context.state.isPickup ? "shippingbox.fill" : "bell.fill")
                    .font(.title3)
                    .foregroundStyle(context.state.isPickup ? .orange : .blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(context.state.timeText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if context.state.isPickup, !context.state.code.isEmpty {
                    Text(context.state.code)
                        .font(.title3.weight(.bold).monospaced())
                        .foregroundStyle(.orange)
                }
            }
            .padding()
            .activityBackgroundTint(Color(.systemBackground))
            .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.isPickup ? "shippingbox.fill" : "bell.fill")
                        .foregroundStyle(context.state.isPickup ? .orange : .blue)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(context.state.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(context.state.timeText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isPickup, !context.state.code.isEmpty {
                        Text(context.state.code)
                            .font(.headline.monospaced())
                            .foregroundStyle(.orange)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.isPickup ? "shippingbox.fill" : "bell.fill")
                    .foregroundStyle(context.state.isPickup ? .orange : .blue)
            } compactTrailing: {
                if context.state.isPickup, !context.state.code.isEmpty {
                    Text(context.state.code)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.orange)
                } else {
                    Text(context.state.timeText)
                        .font(.caption2)
                        .lineLimit(1)
                }
            } minimal: {
                Image(systemName: context.state.isPickup ? "shippingbox.fill" : "bell.fill")
                    .foregroundStyle(context.state.isPickup ? .orange : .blue)
            }
        }
    }
}
