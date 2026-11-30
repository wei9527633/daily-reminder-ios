import SwiftUI

struct ReminderRowView: View {
    @EnvironmentObject private var store: ReminderStore
    let item: ReminderItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.category.systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(
                    item.category.accentColor.opacity(item.isEnabled ? 1 : 0.35),
                    in: RoundedRectangle(cornerRadius: 11)
                )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Text(item.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(item.isEnabled ? .primary : .secondary)
                        .lineLimit(2)
                    priorityChip
                }

                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.caption2)
                        .foregroundStyle(item.isOverdue ? .red : .secondary)
                    Text(item.dateText)
                        .font(.caption)
                        .foregroundStyle(item.isOverdue ? .red : .secondary)
                    if item.isOverdue {
                        Text("已逾期")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.red)
                    }
                }

                if hasDetailRow {
                    HStack(spacing: 6) {
                        if !item.pickupCode.isEmpty {
                            Label(item.pickupCode, systemImage: "number")
                                .font(.caption.monospaced().weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                                .foregroundStyle(.orange)
                        }
                        if !item.amountText.isEmpty {
                            Text(item.amountText)
                                .font(.caption.monospaced().weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.teal.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                                .foregroundStyle(.teal)
                        }
                        if !item.expenseCategory.isEmpty {
                            Text(item.expenseCategory)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                                .foregroundStyle(.secondary)
                        }
                        if let advanceText = item.advanceText {
                            Text(advanceText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if !item.notes.isEmpty {
                    Text(item.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Toggle("", isOn: Binding(
                get: { item.isEnabled },
                set: { store.setEnabled($0, for: item) }
            ))
            .labelsHidden()
            .tint(item.category.accentColor)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .cardStyle(accent: item.isOverdue ? .red : nil)
        .opacity(item.isEnabled ? 1 : 0.65)
    }

    private var hasDetailRow: Bool {
        !item.pickupCode.isEmpty || !item.amountText.isEmpty
            || !item.expenseCategory.isEmpty || item.advanceText != nil
    }

    @ViewBuilder
    private var priorityChip: some View {
        if item.priority == .urgent {
            Text("紧急")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(.red)
        } else if item.priority == .low {
            Text("低")
                .font(.caption2)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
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
