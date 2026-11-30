import PhotosUI
import SwiftUI
import UIKit

struct ReminderListView: View {
    @EnvironmentObject private var store: ReminderStore
    @Binding var editingItem: ReminderItem?
    @Binding var showingSettings: Bool
    @Binding var showingAdd: Bool

    @State private var selectedCategory: ReminderCategory?
    @State private var searchText = ""
    @State private var showSearch = false
    @FocusState private var searchFocused: Bool
    @State private var hapticTrigger = 0
    @AppStorage(AppSettings.keepOverdueVisibleKey) private var keepOverdueVisible = true
    @AppStorage(AppSettings.homeDisplayLimitKey) private var homeDisplayLimit = 0
    @AppStorage(AppSettings.hidePickupsOnHomeKey) private var hidePickupsOnHome = false
    @AppStorage(AppSettings.hideExpensesOnHomeKey) private var hideExpensesOnHome = false

    // 底部输入条
    @State private var quickText = ""
    @State private var captureInitialText = ""
    @State private var showingCapture = false
    @State private var showingPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isRecognizing = false
    @StateObject private var speech = SpeechRecognitionService()

    // MARK: - Data

    private var filteredReminders: [ReminderItem] {
        var items = store.reminders
        if let selectedCategory {
            items = items.filter { $0.category == selectedCategory }
        } else {
            // “全部”时间线可按设置隐藏取件/账单（各自筛选与仪表盘卡片不受影响）。
            if hidePickupsOnHome {
                items = items.filter { $0.category != .pickup }
            }
            if hideExpensesOnHome {
                items = items.filter { $0.category != .expense }
            }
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
        // 首页显示条数：只限制“全部”非搜索时的非置顶条数，置顶永远显示。
        if selectedCategory == nil, query.isEmpty, homeDisplayLimit > 0 {
            let pinned = items.filter { $0.isPinned }
            let rest = items.filter { !$0.isPinned }
            items = pinned + Array(rest.prefix(homeDisplayLimit))
        }
        return items
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func count(for category: ReminderCategory?) -> Int {
        guard let category else { return store.reminders.count }
        return store.reminders.filter { $0.category == category }.count
    }

    private var upcomingTodos: [ReminderItem] {
        let todos = store.reminders
            .filter { $0.category == .todo && $0.isEnabled }
            .sorted { ($0.nextOccurrence ?? .distantFuture) < ($1.nextOccurrence ?? .distantFuture) }
        return Array(todos.prefix(3))
    }

    private var activeTodoCount: Int {
        store.reminders.filter { $0.category == .todo && $0.isEnabled }.count
    }

    private var monthExpenses: [ReminderItem] {
        let calendar = Calendar.current
        return store.reminders.filter {
            $0.category == .expense && calendar.isDate($0.createdAt, equalTo: Date(), toGranularity: .month)
        }
    }

    private var monthExpenseTotal: Double {
        monthExpenses.reduce(0) { $0 + $1.amountValue }
    }

    private var todayExpenseTotal: Double {
        let calendar = Calendar.current
        return monthExpenses
            .filter { calendar.isDateInToday($0.createdAt) }
            .reduce(0) { $0 + $1.amountValue }
    }

    private func groupDate(for item: ReminderItem) -> Date {
        if item.category == .note {
            return item.createdAt
        }
        return item.nextOccurrence ?? item.createdAt
    }

    private struct DayGroup: Identifiable {
        let day: Date
        let items: [ReminderItem]
        var id: Date { day }
    }

    private var dayGroups: [DayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredReminders) {
            calendar.startOfDay(for: groupDate(for: $0))
        }
        return grouped.keys.sorted().map { DayGroup(day: $0, items: grouped[$0] ?? []) }
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            header
            if showSearch {
                searchField
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            categoryChips
            list
        }
        .background(DynamicBackground())
        .safeAreaInset(edge: .bottom) {
            BottomInputBar(
                text: $quickText,
                speech: speech,
                isRecognizing: isRecognizing,
                onSubmit: submitQuickText,
                onManualAdd: { showingAdd = true },
                onPhotoPick: { showingPhotoPicker = true }
            )
        }
        .sheet(isPresented: $showingCapture) {
            QuickCaptureView(initialText: captureInitialText)
                .environmentObject(store)
        }
        .photosPicker(isPresented: $showingPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                isRecognizing = true
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    let recognized = await TextRecognitionService.recognizeText(in: image)
                    if !recognized.isEmpty {
                        quickText = recognized
                        submitQuickText()
                    }
                }
                isRecognizing = false
                photoItem = nil
            }
        }
        .onChange(of: speech.transcript) { _, newValue in
            if speech.isRecording, !newValue.isEmpty {
                quickText = newValue
            }
        }
        .onChange(of: speech.isRecording) { _, recording in
            if !recording, !quickText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                submitQuickText()
            }
        }
        .onChange(of: showSearch) { _, shown in
            if shown {
                searchFocused = true
            } else {
                searchText = ""
            }
        }
        .onDisappear {
            speech.stop()
        }
        .sensoryFeedback(.success, trigger: hapticTrigger)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Text("日常提醒")
                .font(.system(.title3, design: .rounded).weight(.bold))
            Spacer()
            HStack(spacing: 2) {
                Button {
                    withAnimation(.snappy) {
                        showSearch.toggle()
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .frame(width: 34, height: 30)
                }
                .accessibilityLabel("搜索")
                Divider()
                    .frame(height: 18)
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .frame(width: 34, height: 30)
                }
                .accessibilityLabel("设置")
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            .overlay(Capsule().stroke(Color.primary.opacity(0.06), lineWidth: 1))
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索标题、备注或取件码", text: $searchText)
                .focused($searchFocused)
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Chips

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "全部", count: count(for: nil), selected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(ReminderCategory.allCases) { category in
                    chip(title: category.title, count: count(for: category), selected: selectedCategory == category) {
                        selectedCategory = category
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func chip(title: String, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("\(title) \(count)")
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? Color(.systemBackground) : .primary)
                .background(
                    selected ? Color.primary : Color(.secondarySystemGroupedBackground),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - List

    private var list: some View {
        List {
            if !isSearching {
                Section {
                    todoCard
                        .dashboardRow()
                    expenseCard
                        .dashboardRow()
                    if !store.pendingPickups.isEmpty {
                        pickupCard
                            .dashboardRow()
                    }
                }
            }

            if filteredReminders.isEmpty {
                Section {
                    emptyState
                        .dashboardRow()
                }
            } else {
                ForEach(dayGroups) { group in
                    Section {
                        ForEach(group.items) { item in
                            row(for: item)
                        }
                    } header: {
                        HStack {
                            Text(dayTitle(for: group.day))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(group.items.count) 条")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .animation(.snappy, value: store.reminders)
        .animation(.snappy, value: selectedCategory)
    }

    private func dayTitle(for day: Date) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M/d EEEE"
        let base = formatter.string(from: day)
        if calendar.isDateInToday(day) {
            return "今天 · \(base)"
        }
        if calendar.isDateInTomorrow(day) {
            return "明天 · \(base)"
        }
        if calendar.isDateInYesterday(day) {
            return "昨天 · \(base)"
        }
        return base
    }

    // MARK: - Dashboard cards

    private var todoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                selectedCategory = .todo
            } label: {
                HStack {
                    Text("待办事项")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(activeTodoCount) 条待办")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if upcomingTodos.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle")
                    Text("暂无待办事项")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            } else {
                ForEach(upcomingTodos) { item in
                    HStack(spacing: 10) {
                        Text(item.dateText)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .frame(width: 92, alignment: .leading)
                        Text(item.title)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer()
                        if item.priority == .urgent {
                            Text("紧急")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.red.opacity(0.15), in: Capsule())
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
        }
        .padding(16)
        .cardStyle()
    }

    private var expenseCard: some View {
        let grouped = Dictionary(grouping: monthExpenses, by: { $0.expenseCategory.isEmpty ? "其他" : $0.expenseCategory })
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                selectedCategory = .expense
            } label: {
                HStack {
                    Text("账单")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("查看明细")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本月支出")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(String(format: "¥%.2f", monthExpenseTotal))
                        .font(.system(.title, design: .rounded).weight(.bold))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle().fill(Color.orange).frame(width: 6, height: 6)
                        Text("笔数").foregroundStyle(.secondary)
                        Text("\(monthExpenses.count) 笔").fontWeight(.medium)
                    }
                    HStack(spacing: 6) {
                        Circle().fill(Color.orange).frame(width: 6, height: 6)
                        Text("今日支出").foregroundStyle(.secondary)
                        Text(String(format: "¥%.2f", todayExpenseTotal)).fontWeight(.medium)
                    }
                }
                .font(.caption)
            }

            if !monthExpenses.isEmpty {
                Divider()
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
        }
        .padding(16)
        .cardStyle()
    }

    private var pickupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                selectedCategory = .pickup
            } label: {
                HStack {
                    Text("待取件")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(store.pendingPickups.count) 件")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            ForEach(store.pendingPickups) { item in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text(item.dateText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShareLink(item: "取件码：\(item.pickupCode)（\(item.title)）") {
                        Text(item.pickupCode.isEmpty ? "—" : item.pickupCode)
                            .font(.title3.monospaced().weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)
                    Button {
                        UIPasteboard.general.string = item.pickupCode
                        hapticTrigger += 1
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("复制取件码")
                }
            }
        }
        .padding(16)
        .cardStyle()
    }

    // MARK: - Empty state

    @ViewBuilder
    private var emptyState: some View {
        if isSearching {
            ContentUnavailableView.search(text: searchText)
                .padding(.vertical, 24)
        } else {
            HStack(spacing: 10) {
                Image(systemName: selectedCategory?.systemImage ?? "bell")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedCategory?.emptyTitle ?? "还没有提醒")
                        .font(.subheadline.weight(.semibold))
                    Text(selectedCategory?.emptyHint ?? "在下方输入一句话，自动整理成提醒。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(16)
            .cardStyle()
        }
    }

    // MARK: - Row

    private func row(for item: ReminderItem) -> some View {
        ReminderRowView(item: item, onReparse: { editingItem = item })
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

    // MARK: - Quick input

    private func submitQuickText() {
        let trimmed = quickText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        captureInitialText = trimmed
        showingCapture = true
        quickText = ""
    }
}

// MARK: - Dashboard row styling

private extension View {
    func dashboardRow() -> some View {
        self
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }
}

// MARK: - Bottom input bar

private struct BottomInputBar: View {
    @Binding var text: String
    @ObservedObject var speech: SpeechRecognitionService
    var isRecognizing: Bool
    var onSubmit: () -> Void
    var onManualAdd: () -> Void
    var onPhotoPick: () -> Void

    @FocusState private var focused: Bool

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 6) {
            if let errorMessage = speech.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }
            HStack(spacing: 10) {
                Menu {
                    Button("手动添加", systemImage: "square.and.pencil") {
                        onManualAdd()
                    }
                    Button("截图识别", systemImage: "photo.on.rectangle") {
                        onPhotoPick()
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .background(Color(.secondarySystemGroupedBackground), in: Circle())
                        .overlay(Circle().stroke(Color.primary.opacity(0.06), lineWidth: 1))
                }
                .accessibilityLabel("添加")

                TextField("输入一句话，自动整理…", text: $text, axis: .vertical)
                    .lineLimit(1...3)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { onSubmit() }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))

                trailingButton
            }
            .padding(8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26))
            .overlay(
                RoundedRectangle(cornerRadius: 26)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 3)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var trailingButton: some View {
        if isRecognizing {
            ProgressView()
                .frame(width: 40, height: 40)
        } else if hasText, !speech.isRecording {
            Button {
                onSubmit()
                focused = false
            } label: {
                Image(systemName: "arrow.up")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Color(.systemBackground))
                    .frame(width: 40, height: 40)
                    .background(Color.primary, in: Circle())
            }
            .accessibilityLabel("解析并添加")
        } else {
            Button {
                speech.toggle()
            } label: {
                Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color(.systemBackground))
                    .frame(width: 40, height: 40)
                    .background(speech.isRecording ? Color.red : Color.primary, in: Circle())
            }
            .accessibilityLabel(speech.isRecording ? "停止语音输入" : "语音输入")
        }
    }
}
