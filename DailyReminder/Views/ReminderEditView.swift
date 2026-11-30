import SwiftUI

struct ReminderEditView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss

    let item: ReminderItem?

    @State private var title: String
    @State private var notes: String
    @State private var category: ReminderCategory
    @State private var priority: ReminderPriority
    @State private var isPinned: Bool
    @State private var time: Date
    @State private var targetDate: Date
    @State private var repeatRule: RepeatRule
    @State private var weekday: Int
    @State private var advanceMinutes: Int
    @State private var pickupCode: String
    @State private var amountText: String
    @State private var expenseCategory: String
    @State private var isEnabled: Bool
    @State private var isReparsing = false

    private var advanceOptions: [(title: String, minutes: Int)] {
        var options: [(title: String, minutes: Int)] = [
            ("不提前", 0),
            ("提前 5 分钟", 5),
            ("提前 15 分钟", 15),
            ("提前 30 分钟", 30),
            ("提前 1 小时", 60),
            ("提前 1 天", 1440),
        ]
        // 解析出不在预设里的分钟数（如提前 45 分钟）时补一个选项，避免 Picker 空白。
        if !options.contains(where: { $0.minutes == advanceMinutes }) {
            options.append(("提前 \(advanceMinutes) 分钟", advanceMinutes))
            options.sort { $0.minutes < $1.minutes }
        }
        return options
    }

    init(item: ReminderItem?) {
        self.item = item
        _title = State(initialValue: item?.title ?? "")
        _notes = State(initialValue: item?.notes ?? "")
        _category = State(initialValue: item?.category ?? .todo)
        _priority = State(initialValue: item?.priority ?? .normal)
        _isPinned = State(initialValue: item?.isPinned ?? false)
        _repeatRule = State(initialValue: item?.repeatRule ?? .daily)
        _weekday = State(initialValue: item?.weekday ?? 2)
        _advanceMinutes = State(initialValue: item?.advanceMinutes ?? AppSettings.defaultAdvanceMinutes)
        _pickupCode = State(initialValue: item?.pickupCode ?? "")
        _amountText = State(initialValue: item?.amountText ?? "")
        _expenseCategory = State(initialValue: item?.expenseCategory ?? "其他")
        _isEnabled = State(initialValue: item?.isEnabled ?? true)

        var components = DateComponents()
        components.hour = item?.hour ?? AppSettings.allDayHour
        components.minute = item?.minute ?? AppSettings.allDayMinute
        _time = State(initialValue: Calendar.current.date(from: components) ?? Date())
        _targetDate = State(initialValue: item?.targetDate ?? Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date())
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("提醒内容") {
                    TextField("标题，比如：喝水", text: $title)
                    TextField("备注（可选，快速记录的原文会存在这里）", text: $notes, axis: .vertical)
                        .lineLimit(1...3)
                    Picker("分类", selection: $category) {
                        ForEach(ReminderCategory.allCases) { category in
                            Label(category.title, systemImage: category.systemImage).tag(category)
                        }
                    }
                    Picker("优先级", selection: $priority) {
                        ForEach(ReminderPriority.allCases) { priority in
                            Text(priority.title).tag(priority)
                        }
                    }
                    if category == .pickup {
                        TextField("取件码（可选）", text: $pickupCode)
                            .keyboardType(.asciiCapable)
                            .autocorrectionDisabled()
                    }
                    if category == .expense {
                        TextField("金额，比如 ¥38.50（可选）", text: $amountText)
                            .keyboardType(.decimalPad)
                            .autocorrectionDisabled()
                        Picker("记账分类", selection: $expenseCategory) {
                            ForEach(ReminderItem.expenseCategories, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                    }
                }

                Section("时间") {
                    Picker("重复", selection: $repeatRule) {
                        ForEach(RepeatRule.allCases) { rule in
                            Text(rule.title).tag(rule)
                        }
                    }
                    if repeatRule == .once {
                        DatePicker("提醒时间", selection: $targetDate, displayedComponents: [.date, .hourAndMinute])
                    } else {
                        DatePicker("提醒时间", selection: $time, displayedComponents: .hourAndMinute)
                    }
                    if repeatRule == .weekly {
                        Picker("星期", selection: $weekday) {
                            ForEach(1...7, id: \.self) { day in
                                Text(ReminderItem.weekdayName(day)).tag(day)
                            }
                        }
                    }
                    Picker("提前提醒", selection: $advanceMinutes) {
                        ForEach(advanceOptions, id: \.minutes) { option in
                            Text(option.title).tag(option.minutes)
                        }
                    }
                }

                Section {
                    Toggle("置顶", isOn: $isPinned)
                    Toggle("启用提醒", isOn: $isEnabled)
                }

                if item != nil {
                    Section {
                        Button(isReparsing ? "解析中…" : "重新解析备注") {
                            reparse()
                        }
                        .disabled(isReparsing)
                        Button("删除这个提醒", role: .destructive) {
                            if let item {
                                store.delete(item)
                            }
                            dismiss()
                        }
                    } footer: {
                        Text("解析不准时，改一下备注原文，再点重新解析即可。")
                    }
                }
            }
            .navigationTitle(item == nil ? "添加提醒" : "编辑提醒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private func reparse() {
        let source = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? title : notes
        guard AppSettings.cloudAIReady else {
            applyParsed(NaturalLanguageParser.parse(source))
            return
        }
        isReparsing = true
        Task {
            let parsed = await CloudAIParser.parse(source) ?? NaturalLanguageParser.parse(source)
            applyParsed(parsed)
            isReparsing = false
        }
    }

    private func applyParsed(_ parsed: ParsedReminder) {
        title = parsed.title
        category = parsed.category
        priority = parsed.priority
        isPinned = parsed.isPinned
        repeatRule = parsed.repeatRule
        weekday = parsed.weekday
        pickupCode = parsed.pickupCode
        amountText = parsed.amountText
        if !parsed.expenseCategory.isEmpty {
            expenseCategory = parsed.expenseCategory
        }
        advanceMinutes = parsed.advanceMinutes
        var components = DateComponents()
        components.hour = parsed.hour
        components.minute = parsed.minute
        time = Calendar.current.date(from: components) ?? time
        if let parsedDate = parsed.targetDate {
            targetDate = parsedDate
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPickupCode = pickupCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAmount = amountText.trimmingCharacters(in: .whitespacesAndNewlines)

        let effectiveDate = repeatRule == .once ? targetDate : time
        let components = Calendar.current.dateComponents([.hour, .minute], from: effectiveDate)

        if let item {
            var updated = item
            updated.title = trimmedTitle
            updated.notes = trimmedNotes
            updated.category = category
            updated.priority = priority
            updated.isPinned = isPinned
            updated.hour = components.hour ?? 9
            updated.minute = components.minute ?? 0
            updated.repeatRule = repeatRule
            updated.weekday = weekday
            updated.targetDate = repeatRule == .once ? targetDate : nil
            updated.advanceMinutes = advanceMinutes
            updated.pickupCode = trimmedPickupCode
            updated.amountText = trimmedAmount
            updated.expenseCategory = category == .expense ? expenseCategory : ""
            updated.isEnabled = isEnabled
            store.update(updated)
        } else {
            let newItem = ReminderItem(
                title: trimmedTitle,
                notes: trimmedNotes,
                category: category,
                priority: priority,
                isPinned: isPinned,
                hour: components.hour ?? 9,
                minute: components.minute ?? 0,
                repeatRule: repeatRule,
                weekday: weekday,
                targetDate: repeatRule == .once ? targetDate : nil,
                advanceMinutes: advanceMinutes,
                pickupCode: trimmedPickupCode,
                amountText: trimmedAmount,
                expenseCategory: category == .expense ? expenseCategory : "",
                isEnabled: isEnabled
            )
            store.add(newItem)
        }
        dismiss()
    }
}
