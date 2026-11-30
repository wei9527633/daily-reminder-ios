# 日常提醒（iOS）

一个本地优先的 iPhone 日常提醒 App，SwiftUI 编写，无第三方依赖，数据只存在手机本地。

功能思路参考了 Yore 这类“快速记录、自动整理”的产品形态，但实现完全独立：不联网、不调用云端 AI、不使用对方的名称、图标或界面素材。

## 已实现（v2）

- **快速记录**：输入一句话，本地解析出标题、分类、日期时间、重复规则、取件码和金额，确认后保存。
  - 例：`明天下午3点开会`、`每天早上9点喝水`、`快递取件码 123456`、`周五晚上8点看电影`、`午饭花了38元`、`紧急：明天下午3点交报告`
  - v2 新增说法：`下周三上午10点面试`、`下个月5号交房租`、`月底还款`、`半小时后取餐`、`提前1小时提醒`；票务能认车次/航班号/座位，取件能认取餐码/柜号/货架号，记账自动分餐饮/交通/购物/娱乐/医疗/其他。
- **截图与语音输入**：快速记录页可选截图用本地 OCR 识别文字，或用语音（中文）说出来，识别结果自动填入再解析。
- **分类**：待办、日程、取件、票务、记账、笔记，列表顶部彩色 chip 筛选，支持搜索标题/备注/取件码。
- **界面**：卡片式列表、分类配色、顶部概览（今日 / 待取件 / 已逾期计数）、记账页本月汇总与子分类小计、深色模式、完成/置顶震动反馈。
- **待取件专区**：有启用中的取件提醒时，列表顶部单独成组展示；左滑可分享取件码文本给家人。
- **提醒调度**：本地通知，支持不重复 / 每天 / 工作日 / 周末 / 每周，支持提前 5 分钟到 1 天提醒（可在设置里设默认值）。
- **通知动作**：长按通知可点“10 分钟后提醒”稍后提醒，或点“完成”关闭本次通知（重复提醒的开关不变）。
- **优先级与置顶**：紧急 > 普通 > 低，同级按时间排；右滑置顶，置顶项排最前。
- **逾期可见**：一次性提醒过期后标红显示“已逾期”，不会自动消失（设置里可关）。
- **重新解析**：解析不准时，在编辑页改备注原文后点“重新解析备注”。
- **快捷指令 / Siri**：“用日常提醒记一下”一句话建提醒，“用日常提醒查取件码”查待取件，App 不用打开也能跑。
- **系统同步（可选，默认关）**：设置里开启后，日程同步到系统日历、待办同步到系统提醒事项，编辑/完成/删除时同步更新。
- **小组件**：主屏幕小/中尺寸显示下一条提醒与待取件码，锁屏小组件显示下一条提醒。数据经 App Group 快照共享；SideStore 重签名后按运行时解析的 group id 读取，读不到时显示占位提示。
- **实时活动 / 灵动岛**：有待取件时展示取件码，下一条提醒在 2 小时内时展示提醒，锁屏和灵动岛都能看。
- **备份**：设置里可导出 JSON 备份（分享），也可导入备份整表替换（导入前有确认提示）。
- **云端 AI 解析（可选，默认关）**：设置里开启后，快速记录先用云端大模型解析、失败自动回退本地规则，结果带“云端解析/本地解析”角标。走 OpenAI 兼容接口，预设 Gemini（默认）/ OpenAI / DeepSeek / 通义千问 / 自定义，Base URL 与模型名可改。API Key 由用户自己提供，只保存在本机 Keychain，费用按服务商计价由用户账号承担；关闭时与本地解析完全一致。
- **本地存储**：提醒保存在 App 沙盒的 `reminders.json`，不上传任何服务器（云端 AI 开启时仅把待解析的一句话发给用户选择的服务商）；v1 数据升级后可直接读取。

## 还没做

- iCloud 同步：免费 Apple ID + SideStore 签名不支持 iCloud 能力，暂不提供。本地解析覆盖常见中文说法，复杂句子可能解析不准，可开云端 AI 兜底。
- 分享菜单（从其他 App 分享进来）：可后续再加。

## 编译 IPA（无 Mac 路线）

本机是 Linux，编不了 IPA。用 GitHub Actions 的 macOS 机器编译未签名 IPA，再用 SideStore 签名安装：

1. 把本目录推到一个 GitHub 仓库（公开仓库的 macOS runner 免费）。
2. 打开仓库的 Actions 页，手动运行 **Build unsigned IPA**，或 push 到 `main` 分支自动触发。
3. 等构建完成，在该次运行的 Artifacts 里下载 `DailyReminder-unsigned-IPA`，解压得到 `DailyReminder-unsigned.ipa`。
4. 把 IPA 传到 iPhone，用 SideStore 打开并用自己的 Apple ID 签名安装。免费 Apple ID 签名 7 天过期，SideStore 可自动刷新续签。
5. 首次打开 App 时允许通知权限，否则提醒不会弹出。

有 Mac 的话也可以本地编译：

```bash
brew install xcodegen
xcodegen generate
open DailyReminder.xcodeproj
```

## 目录结构

```
DailyReminder/
  DailyReminderApp.swift        App 入口，注册通知动作
  Models/ReminderItem.swift     提醒模型、分类、优先级、重复规则
  Services/
    ReminderStore.swift         本地 JSON 持久化与排序
    NotificationManager.swift   本地通知调度、提前提醒、稍后提醒
    NaturalLanguageParser.swift 中文一句话解析（本地规则）
    AppSettings.swift           设置项（UserDefaults）
    TextRecognitionService.swift 截图 OCR（Vision）
    SpeechRecognitionService.swift 语音输入（Speech）
    ReminderIntents.swift       快捷指令 / Siri（App Intents）
    EventKitSyncManager.swift   系统日历 / 提醒事项同步
    WidgetSnapshotWriter.swift  小组件快照写入 App Group
    LiveActivityManager.swift   实时活动启停
    CloudAIParser.swift         云端 AI 解析（OpenAI 兼容，失败回退本地）
    KeychainHelper.swift        API Key 存取（Keychain）
  Views/
    ContentView.swift           主界面与通知权限提示
    ReminderListView.swift      概览、分类筛选、搜索、待取件专区
    ReminderRowView.swift       卡片式列表行
    ReminderEditView.swift      添加与编辑、重新解析
    QuickCaptureView.swift      快速记录（打字 / 截图 / 语音）
    SettingsView.swift          设置、同步开关、备份导入导出
    Theme.swift                 分类配色与卡片样式
DailyReminderWidget/
  DailyReminderWidgetBundle.swift 小组件入口
  ReminderWidget.swift          主屏幕 / 锁屏小组件
  PickupLiveActivity.swift      实时活动与灵动岛界面
  SnapshotModels.swift          快照结构与 App Group 读取
project.yml                     XcodeGen 工程配置（App + 小组件两个 target）
.github/workflows/build-ipa.yml GitHub Actions 编译未签名 IPA
```

## 说明

- 最低系统 iOS 17，版本 2.0。
- Bundle ID 默认 `com.deng.dailyreminder`（小组件 `com.deng.dailyreminder.widget`，App Group `group.com.deng.dailyreminder`），SideStore 签名时可按需要改；运行时会优先读重签名写入的 `ALTAppGroups`。
- 图标是占位图（蓝色铃铛），可替换 `Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`。
