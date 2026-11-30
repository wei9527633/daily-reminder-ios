# 日常提醒（iOS）

一个本地优先的 iPhone 日常提醒 App，SwiftUI 编写，无第三方依赖，数据只存在手机本地。

功能思路参考了 Yore 这类“快速记录、自动整理”的产品形态，但实现完全独立：不联网、不调用云端 AI、不使用对方的名称、图标或界面素材。

## 已实现（v1）

- **快速记录**：输入一句话，本地解析出标题、分类、日期时间、重复规则、取件码和金额，确认后保存。
  - 例：`明天下午3点开会`、`每天早上9点喝水`、`快递取件码 123456`、`周五晚上8点看电影`、`午饭花了38元`、`紧急：明天下午3点交报告`
- **分类**：待办、日程、取件、票务、记账、笔记，列表顶部可按分类筛选。
- **待取件专区**：有启用中的取件提醒时，列表顶部单独成组展示；左滑可分享取件码文本给家人。
- **提醒调度**：本地通知，支持不重复 / 每天 / 工作日 / 周末 / 每周，支持提前 5 分钟到 1 天提醒。
- **通知动作**：长按通知可点“10 分钟后提醒”稍后提醒，或点“完成”关闭本次通知（重复提醒的开关不变）。
- **优先级与置顶**：紧急 > 普通 > 低，同级按时间排；右滑置顶，置顶项排最前。
- **逾期可见**：一次性提醒过期后标红显示“已逾期”，不会自动消失。
- **重新解析**：解析不准时，在编辑页改备注原文后点“重新解析备注”。
- **本地存储**：提醒保存在 App 沙盒的 `reminders.json`，不上传任何服务器。

## 还没做（v2 候选）

- 灵动岛 / 实时活动（取件码、票务、待办）
- 主屏幕 / 锁屏小组件
- 快捷指令、分享菜单、截图与语音输入
- iCloud 同步、同步到系统日历 / 提醒事项
- 云端 AI 理解（当前是本地规则解析，覆盖常见中文说法，复杂句子可能解析不准）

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
  Views/
    ContentView.swift           主界面与通知权限提示
    ReminderListView.swift      分类筛选、待取件专区、滑动操作
    ReminderRowView.swift       列表行（取件码 / 金额 / 逾期标识）
    ReminderEditView.swift      添加与编辑、重新解析
    QuickCaptureView.swift      快速记录
project.yml                     XcodeGen 工程配置
.github/workflows/build-ipa.yml GitHub Actions 编译未签名 IPA
```

## 说明

- 最低系统 iOS 17。
- Bundle ID 默认 `com.deng.dailyreminder`，SideStore 签名时可按需要改。
- 图标是占位图（蓝色铃铛），可替换 `Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`。
