import SwiftUI

struct ReminderRowView: View {
    @EnvironmentObject private var store: ReminderStore
    let item: ReminderItem
    /// 点“重新解析”时回调（打开编辑页，复用已有的重新解析备注流程）。
    var onReparse: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            topRow
            middleRow
            bottomRow
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .cardStyle(accent: item.isOverdue ? .red : nil)
        .opacity(item.isEnabled ? 1 : 0.6)
    }

    // MARK: - Rows

    private var topRow: some View {
        HStack(spacing: 8) {
            statusChip
            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            Spacer(minLength: 4)
            if item.category == .note, let onReparse {
                Button(action: onReparse) {
                    Label("重新解析", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Toggle("", isOn: Binding(
                get: { item.isEnabled },
                set: { store.setEnabled($0, for: item) }
            ))
            .labelsHidden()
            .tint(item.category.accentColor)
            .scaleEffect(0.85)
        }
    }

    private var middleRow: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(item.isEnabled ? .primary : .secondary)
                    .strikethrough(!item.isEnabled)
                    .lineLimit(2)
                if !item.notes.isEmpty {
                    Text(item.notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if !item.pickupCode.isEmpty {
                    Text(item.pickupCode)
                        .font(.title3.monospaced().weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(.orange)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 4)
            if !item.amountText.isEmpty {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.amountText)
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(.teal)
                    if !item.expenseCategory.isEmpty {
                        Text(item.expenseCategory)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var bottomRow: some View {
        HStack(spacing: 6) {
            Label(item.category.title, systemImage: item.category.systemImage)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(item.category.accentColor.opacity(0.14), in: Capsule())
                .foregroundStyle(item.category.accentColor)
            priorityChip
            if let advanceText = item.advanceText {
                Text(advanceText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(item.dateText)
                .font(.caption)
                .foregroundStyle(item.isOverdue ? .red : .secondary)
        }
    }

    // MARK: - Chips

    private var status: (text: String, color: Color) {
        if item.isOverdue {
            return ("已逾期", .red)
        }
        if !item.isEnabled {
            return ("已完成", .green)
        }
        if item.category == .pickup {
            return ("待取件", .orange)
        }
        return ("待提醒", .blue)
    }

    private var statusChip: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(status.color)
                .frame(width: 7, height: 7)
            Text(status.text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(status.color)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(status.color.opacity(0.12), in: Capsule())
    }

    @ViewBuilder
    private var priorityChip: some View {
        if item.priority == .urgent {
            Text("紧急")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.red.opacity(0.15), in: Capsule())
                .foregroundStyle(.red)
        } else if item.priority == .low {
            Text("低")
                .font(.caption2)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.gray.opacity(0.15), in: Capsule())
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    List {
        ReminderRowView(item: .preview)
        ReminderRowView(item: .previewPickup)
    }
    .environmentObject(ReminderStore())
}
