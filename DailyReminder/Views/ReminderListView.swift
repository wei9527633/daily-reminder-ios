import SwiftUI

struct ReminderListView: View {
    @EnvironmentObject private var store: ReminderStore
    @Binding var editingItem: ReminderItem?
    @State private var selectedCategory: ReminderCategory?

    private var filteredReminders: [ReminderItem] {
        guard let selectedCategory else { return store.reminders }
        return store.reminders.filter { $0.category == selectedCategory }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("分类", selection: $selectedCategory) {
                Text("全部").tag(ReminderCategory?.none)
                ForEach(ReminderCategory.allCases) { category in
                    Text(category.title).tag(ReminderCategory?.some(category))
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Group {
                if store.reminders.isEmpty {
                    ContentUnavailableView(
                        "还没有提醒",
                        systemImage: "bell",
                        description: Text("点右上角的快速记录，一句话就能建好提醒。")
                    )
                } else if filteredReminders.isEmpty {
                    ContentUnavailableView(
                        "这个分类下还没有提醒",
                        systemImage: "tray",
                        description: Text("换个分类看看，或者新建一条。")
                    )
                } else {
                    List {
                        if selectedCategory == nil, !store.pendingPickups.isEmpty {
                            Section("待取件") {
                                ForEach(store.pendingPickups) { item in
                                    row(for: item)
                                }
                            }
                        }
                        Section(selectedCategory == nil ? "全部提醒" : "提醒") {
                            ForEach(filteredReminders) { item in
                                row(for: item)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
        }
    }

    private func row(for item: ReminderItem) -> some View {
        ReminderRowView(item: item)
            .contentShape(Rectangle())
            .onTapGesture {
                editingItem = item
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    store.togglePinned(for: item)
                } label: {
                    Label(item.isPinned ? "取消置顶" : "置顶", systemImage: item.isPinned ? "pin.slash" : "pin")
                }
                .tint(.orange)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    store.delete(item)
                } label: {
                    Label("删除", systemImage: "trash")
                }
                if item.category == .pickup, !item.pickupCode.isEmpty {
                    ShareLink(item: "取件码：\(item.pickupCode)（\(item.title)）") {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                }
            }
    }
}
