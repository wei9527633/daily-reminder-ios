import SwiftUI

struct ReminderRowView: View {
    @EnvironmentObject private var store: ReminderStore
    let item: ReminderItem

    private var categoryColor: Color {
        switch item.category {
        case .todo: return .blue
        case .schedule: return .purple
        case .pickup: return .orange
        case .ticket: return .pink
        case .expense: return .teal
        case .note: return .green
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.category.systemImage)
                .font(.body)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(categoryColor.opacity(item.isEnabled ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    Text(item.title)
                        .font(.body)
                        .foregroundStyle(item.isEnabled ? .primary : .secondary)
                    if item.priority == .urgent {
                        Text("紧急")
                            .font(.caption2)
                            .fontWeight(.semibold)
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
                HStack(spacing: 6) {
                    Text(item.dateText)
                        .font(.caption)
                        .foregroundStyle(item.isOverdue ? .red : .secondary)
                    if item.isOverdue {
                        Text("已逾期")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(.red)
                    }
                }
                HStack(spacing: 6) {
                    if !item.pickupCode.isEmpty {
                        Text(item.pickupCode)
                            .font(.caption.monospaced())
                            .fontWeight(.semibold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
                    }
                    if !item.amountText.isEmpty {
                        Text(item.amountText)
                            .font(.caption.monospaced())
                            .fontWeight(.semibold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.teal.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
                    }
                    if let advanceText = item.advanceText {
                        Text(advanceText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !item.notes.isEmpty {
                        Text(item.notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { item.isEnabled },
                set: { store.setEnabled($0, for: item) }
            ))
            .labelsHidden()
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    List {
        ReminderRowView(item: .preview)
        ReminderRowView(item: .previewPickup)
    }
    .environmentObject(ReminderStore())
}
