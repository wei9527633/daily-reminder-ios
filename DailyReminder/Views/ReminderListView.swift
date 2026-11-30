import SwiftUI

struct ReminderListView: View {
    @EnvironmentObject private var store: ReminderStore
    @Binding var editingItem: ReminderItem?
    @State private var selectedCategory: ReminderCategory?
    @State private var searchText = ""
    @State private var hapticTrigger = 0
    @AppStorage(AppSettings.keepOverdueVisibleKey) private var keepOverdueVisible = true

    private var filteredReminders: [ReminderItem] {
        var items = store.reminders
        if let selectedCategory {
            items = items.filter { $0.category == selectedCategory }
        }
        if !keepOverdueVisible {
            items = items.filter { !$0.isOverdue }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            items = items.filter {
                $0.title.localizedCaseInsensitiveContains(query)
                    || $0.notes.localizedCaseInsensitiveContains(query)
                    || $0.pickupCode.localizedCaseInsensitiveContains(query)
            }
        }
        return items
    }

    private var todayCount: Int {
        let calendar = Calendar.current
        return store.reminders.filter { item in
            guard item.isEnabled, let date = item.nextOccurrence else { return false }
            return calendar.isDateInToday(date)
        }.count
    }

    private var overdueCount: Int {
        store.reminders.filter { $0.isOverdue }.count
    }

    private var monthExpenses: [ReminderItem] {
        let calendar = Calendar.current
        return store.reminders.filter {
            $0.category == .expense && calendar.isDate($0.createdAt, equalTo: Date(), toGranularity: .month)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            categoryChips
            Group {
                if store.reminders.isEmpty {
                    ContentUnavailableView(
                        "还没有提醒",
                        systemImage: "bell",
                        description: Text("点右上角的快速记录，一句话就能建好提醒。")
                    )
                } else if filteredReminders.isEmpty {
                    if !searchText.isEmpty {
                        ContentUnavailableView.search(text: searchText)
                    } else if let selectedCategory {
                        ContentUnavailableView(
                            selectedCategory.emptyTitle,
                            systemImage: selectedCategory.systemImage,
                            description: Text(selectedCategory.emptyHint)
                        )
                    } else {
                        ContentUnavailableView(
                            "没有符合条件的提醒",
                            systemImage: "tray",
                            description: Text("换个分类看看，或者新建一条。")
                        )
                    }
                } else {
                    list
                }
            }
        }
        .searchable(text: $searchText, prompt: "搜索标题、备注或取件码")
        .sensoryFeedback(.success, trigger: hapticTrigger)
    }

    private var list: some View {
        List {
            Section {
                overviewHeader
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
            }

            if selectedCategory == .expense, !monthExpenses.isEmpty {
                Section("本月记账") {
                    expenseSummary
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                }
            }

            if selectedCategory == nil, searchText.isEmpty, !store.pendingPickups.isEmpty {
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
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(.systemGroupedBackground))
        .animation(.snappy, value: store.reminders)
        .animation(.snappy, value: selectedCategory)
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "全部", systemImage: "square.grid.2x2", color: .accentColor, selected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(ReminderCategory.allCases) { category in
                    chip(
                        title: category.title,
                        systemImage: category.systemImage,
                        color: category.accentColor,
                        selected: selectedCategory == category
                    ) {
                        selectedCategory = category
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color(.systemGroupedBackground))
    }

    private func chip(title: String, systemImage: String, color: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? .white : .primary)
                .background(selected ? color : Color(.secondarySystemGroupedBackground), in: Capsule())
                .overlay(Capsule().stroke(color.opacity(selected ? 0 : 0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var overviewHeader: some View {
        HStack(spacing: 10) {
            overviewCard(title: "今日", value: "\(todayCount)", systemImage: "sun.max", color: .blue)
            overviewCard(title: "待取件", value: "\(store.pendingPickups.count)", systemImage: "shippingbox", color: .orange)
            overviewCard(title: "已逾期", value: "\(overdueCount)", systemImage: "exclamationmark.circle", color: .red)
        }
    }

    private func overviewCard(title: String, value: String, systemImage: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(color)
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.bold))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .cardStyle()
    }

    private var expenseSummary: some View {
        let total = monthExpenses.reduce(0) { $0 + $1.amountValue }
        let grouped = Dictionary(grouping: monthExpenses, by: { $0.expenseCategory.isEmpty ? "其他" : $0.expenseCategory })
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("本月支出")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "¥%.2f", total))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(.teal)
            }
            ForEach(ReminderItem.expenseCategories, id: \.self) { name in
                if let items = grouped[name], !items.isEmpty {
                    HStack {
                        Text(name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "¥%.2f", items.reduce(0) { $0 + $1.amountValue }))
                            .font(.caption.monospaced())
                    }
                }
            }
        }
        .padding(12)
        .cardStyle(accent: .teal)
    }

    private func row(for item: ReminderItem) -> some View {
        ReminderRowView(item: item)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
            .contentShape(Rectangle())
            .onTapGesture {
                editingItem = item
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    store.togglePinned(for: item)
                    hapticTrigger += 1
                } label: {
                    Label(item.isPinned ? "取消置顶" : "置顶", systemImage: item.isPinned ? "pin.slash" : "pin")
                }
                .tint(.orange)
                if item.isEnabled {
                    Button {
                        store.complete(item)
                        hapticTrigger += 1
                    } label: {
                        Label("完成", systemImage: "checkmark")
                    }
                    .tint(.green)
                }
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
