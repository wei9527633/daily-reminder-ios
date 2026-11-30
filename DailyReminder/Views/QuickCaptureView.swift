import SwiftUI

/// 快速记录：一句话输入，本地解析出时间、重复、分类、取件码和金额，确认后保存。
struct QuickCaptureView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var parsed: ParsedReminder?

    private let examples = [
        "明天下午3点开会",
        "每天早上9点喝水",
        "快递取件码 123456",
        "周五晚上8点看电影",
        "午饭花了38元",
        "紧急：明天下午3点交报告",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("一句话记录") {
                    TextEditor(text: $text)
                        .frame(minHeight: 80)
                        .onChange(of: text) { _, _ in
                            parsed = nil
                        }
                    Text("比如：明天下午3点开会、每天早上9点喝水、快递取件码 123456、午饭花了38元")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("试试这些") {
                    ForEach(examples, id: \.self) { example in
                        Button(example) {
                            text = example
                            parsed = NaturalLanguageParser.parse(example)
                        }
                    }
                }

                if let parsed {
                    Section("解析结果") {
                        LabeledContent("标题", value: parsed.title)
                        LabeledContent("分类与时间", value: parsed.summaryText)
                        if !parsed.pickupCode.isEmpty {
                            LabeledContent("取件码", value: parsed.pickupCode)
                        }
                        if !parsed.amountText.isEmpty {
                            LabeledContent("金额", value: parsed.amountText)
                        }
                    }
                }

                Section {
                    Button(parsed == nil ? "解析" : "保存这个提醒") {
                        if let parsed {
                            store.add(parsed.makeItem())
                            dismiss()
                        } else {
                            parsed = NaturalLanguageParser.parse(text)
                        }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("快速记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    QuickCaptureView()
        .environmentObject(ReminderStore())
}
