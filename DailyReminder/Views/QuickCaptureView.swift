import PhotosUI
import SwiftUI

/// 快速记录：一句话输入（打字 / 截图识别 / 语音），本地解析后确认保存。
/// 从首页底部输入条进来时带 initialText，自动解析后直接展示确认区。
struct QuickCaptureView: View {
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss

    var initialText: String = ""

    @State private var text = ""
    @State private var parsed: ParsedReminder?
    @State private var photoItem: PhotosPickerItem?
    @State private var isRecognizing = false
    @State private var isParsing = false
    @StateObject private var speech = SpeechRecognitionService()

    private let examples = [
        "明天下午3点开会",
        "每天早上9点喝水",
        "快递取件码 123456",
        "周五晚上8点看电影",
        "午饭花了38元",
        "紧急：明天下午3点交报告",
        "下周三上午10点面试，提前1小时提醒",
        "半小时后取餐，取餐码 A123",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("一句话记录") {
                    TextEditor(text: $text)
                        .frame(minHeight: 80)
                        .onChange(of: text) { _, newValue in
                            // 底部输入条带入的初始文本自动解析时不要把结果清掉。
                            if newValue != initialText {
                                parsed = nil
                            }
                        }
                    HStack(spacing: 16) {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(isRecognizing ? "识别中…" : "截图识别", systemImage: "photo.on.rectangle")
                        }
                        .disabled(isRecognizing)
                        Button {
                            speech.toggle()
                        } label: {
                            Label(
                                speech.isRecording ? "停止" : "语音输入",
                                systemImage: speech.isRecording ? "stop.circle.fill" : "mic.circle"
                            )
                        }
                        .foregroundStyle(speech.isRecording ? .red : .accentColor)
                    }
                    .font(.subheadline)
                    if let errorMessage = speech.errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Text("比如：明天下午3点开会、每天早上9点喝水、快递取件码 123456、午饭花了38元。也可以选一张截图识别文字，或用语音说出来。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if initialText.isEmpty {
                    Section("试试这些") {
                        ForEach(examples, id: \.self) { example in
                            Button(example) {
                                text = example
                                runParse(example)
                            }
                        }
                    }
                }

                if let parsed {
                    Section("解析结果") {
                        HStack {
                            Text("解析方式")
                            Spacer()
                            Label(
                                parsed.isCloudParsed ? "云端解析" : "本地解析",
                                systemImage: parsed.isCloudParsed ? "cloud" : "iphone"
                            )
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                (parsed.isCloudParsed ? Color.blue : Color.gray).opacity(0.15),
                                in: Capsule()
                            )
                            .foregroundStyle(parsed.isCloudParsed ? .blue : .secondary)
                        }
                        LabeledContent("标题", value: parsed.title)
                        LabeledContent("分类与时间", value: parsed.summaryText)
                        if !parsed.pickupCode.isEmpty {
                            LabeledContent("取件码", value: parsed.pickupCode)
                        }
                        if !parsed.amountText.isEmpty {
                            LabeledContent("金额", value: parsed.amountText)
                        }
                        if !parsed.expenseCategory.isEmpty {
                            LabeledContent("记账分类", value: parsed.expenseCategory)
                        }
                        if !parsed.notes.isEmpty {
                            LabeledContent("备注", value: parsed.notes)
                        }
                    }
                }

                Section {
                    Button(isParsing ? "解析中…" : (parsed == nil ? "解析" : "保存这个提醒")) {
                        if let parsed {
                            store.add(parsed.makeItem())
                            dismiss()
                        } else {
                            runParse(text)
                        }
                    }
                    .disabled(isParsing || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("快速记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        speech.stop()
                        dismiss()
                    }
                }
            }
            .onChange(of: photoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    isRecognizing = true
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        let recognized = await TextRecognitionService.recognizeText(in: image)
                        if !recognized.isEmpty {
                            text = recognized
                            runParse(recognized)
                        }
                    }
                    isRecognizing = false
                    photoItem = nil
                }
            }
            .onChange(of: speech.transcript) { _, newValue in
                if speech.isRecording, !newValue.isEmpty {
                    text = newValue
                }
            }
            .onChange(of: speech.isRecording) { _, recording in
                if !recording, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    runParse(text)
                }
            }
            .onAppear {
                if !initialText.isEmpty, text.isEmpty {
                    text = initialText
                    runParse(initialText)
                }
            }
            .onDisappear {
                speech.stop()
            }
        }
    }

    /// 解析并套用设置里的默认提前提醒（句子里写了“提前X”时以句子为准）。
    private func parseWithDefaults(_ rawText: String) -> ParsedReminder {
        var result = NaturalLanguageParser.parse(rawText)
        if result.advanceMinutes == 0 {
            result.advanceMinutes = AppSettings.defaultAdvanceMinutes
        }
        return result
    }

    /// 云端开启时先试云端解析，任何失败都静默回退本地解析。
    private func runParse(_ rawText: String) {
        guard AppSettings.cloudAIReady else {
            parsed = parseWithDefaults(rawText)
            return
        }
        isParsing = true
        Task {
            var result: ParsedReminder?
            if let cloud = await CloudAIParser.parse(rawText) {
                result = cloud
            }
            if result == nil {
                result = parseWithDefaults(rawText)
            } else if result!.advanceMinutes == 0 {
                result!.advanceMinutes = AppSettings.defaultAdvanceMinutes
            }
            parsed = result
            isParsing = false
        }
    }
}

#Preview {
    QuickCaptureView()
        .environmentObject(ReminderStore())
}
