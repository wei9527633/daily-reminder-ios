import Foundation

/// App 设置（UserDefaults），设置页与各服务共用同一组 key。
enum AppSettings {
    static let defaultAdvanceMinutesKey = "defaultAdvanceMinutes"
    static let keepOverdueVisibleKey = "keepOverdueVisible"
    static let syncCalendarEnabledKey = "syncCalendarEnabled"
    static let syncRemindersEnabledKey = "syncRemindersEnabled"
    static let cloudAIEnabledKey = "cloudAIEnabled"
    static let cloudAIProviderKey = "cloudAIProvider"
    static let cloudAIBaseURLKey = "cloudAIBaseURL"
    static let cloudAIModelKey = "cloudAIModel"
    static let allDayMinutesKey = "allDayMinutes"
    static let postponeIntervalMinutesKey = "postponeIntervalMinutes"
    static let postponeCutoffMinutesKey = "postponeCutoffMinutes"
    static let badgeWindowDaysKey = "badgeWindowDays"
    static let homeDisplayLimitKey = "homeDisplayLimit"
    static let hidePickupsOnHomeKey = "hidePickupsOnHome"
    static let hideExpensesOnHomeKey = "hideExpensesOnHome"
    static let completionEffectKey = "completionEffect"
    static let customAIInstructionKey = "customAIInstruction"
    static let speechLanguageKey = "speechLanguage"
    static let deleteLinkedDataKey = "deleteLinkedData"
    static let themeModeKey = "themeMode"
    static let dynamicBackgroundKey = "dynamicBackground"
    static let fontSizeKey = "fontSize"
    static let faceIDLockKey = "faceIDLock"

    /// 新建提醒默认提前分钟数，0 = 不提前。
    static var defaultAdvanceMinutes: Int {
        get { UserDefaults.standard.integer(forKey: defaultAdvanceMinutesKey) }
        set { UserDefaults.standard.set(newValue, forKey: defaultAdvanceMinutesKey) }
    }

    /// 逾期一次性提醒是否保持可见（默认开，与 v1 行为一致）。
    static var keepOverdueVisible: Bool {
        get {
            if UserDefaults.standard.object(forKey: keepOverdueVisibleKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: keepOverdueVisibleKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: keepOverdueVisibleKey) }
    }

    /// 日程同步到系统日历（默认关）。
    static var syncCalendarEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: syncCalendarEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: syncCalendarEnabledKey) }
    }

    /// 待办同步到系统提醒事项（默认关）。
    static var syncRemindersEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: syncRemindersEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: syncRemindersEnabledKey) }
    }

    // MARK: - 云端 AI（默认关，Key 只存 Keychain）

    static var cloudAIEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: cloudAIEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: cloudAIEnabledKey) }
    }

    static var cloudAIProvider: String {
        get { UserDefaults.standard.string(forKey: cloudAIProviderKey) ?? CloudAIProvider.gemini.rawValue }
        set { UserDefaults.standard.set(newValue, forKey: cloudAIProviderKey) }
    }

    static var cloudAIBaseURL: String {
        get {
            let stored = UserDefaults.standard.string(forKey: cloudAIBaseURLKey) ?? ""
            return stored.isEmpty ? CloudAIProvider.current.baseURL : stored
        }
        set { UserDefaults.standard.set(newValue, forKey: cloudAIBaseURLKey) }
    }

    static var cloudAIModel: String {
        get {
            let stored = UserDefaults.standard.string(forKey: cloudAIModelKey) ?? ""
            return stored.isEmpty ? CloudAIProvider.current.model : stored
        }
        set { UserDefaults.standard.set(newValue, forKey: cloudAIModelKey) }
    }

    /// 云端解析是否可用：开关开且 Keychain 里有 Key。
    static var cloudAIReady: Bool {
        cloudAIEnabled && KeychainHelper.hasAPIKey
    }

    // MARK: - 提醒（v2.1）

    /// 全天事项默认时间（分钟，0 点起算），默认 10:00。
    static var allDayMinutes: Int {
        get {
            if UserDefaults.standard.object(forKey: allDayMinutesKey) == nil { return 600 }
            return UserDefaults.standard.integer(forKey: allDayMinutesKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: allDayMinutesKey) }
    }

    static var allDayHour: Int { allDayMinutes / 60 }
    static var allDayMinute: Int { allDayMinutes % 60 }

    /// 当天自动顺延间隔分钟数，0 = 关，默认 60。
    static var postponeIntervalMinutes: Int {
        get {
            if UserDefaults.standard.object(forKey: postponeIntervalMinutesKey) == nil { return 60 }
            return UserDefaults.standard.integer(forKey: postponeIntervalMinutesKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: postponeIntervalMinutesKey) }
    }

    /// 当天顺延截止（分钟，0 点起算），默认 21:00。
    static var postponeCutoffMinutes: Int {
        get {
            if UserDefaults.standard.object(forKey: postponeCutoffMinutesKey) == nil { return 1260 }
            return UserDefaults.standard.integer(forKey: postponeCutoffMinutesKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: postponeCutoffMinutesKey) }
    }

    /// 桌面角标统计窗口天数，0 = 关，默认 7。
    static var badgeWindowDays: Int {
        get {
            if UserDefaults.standard.object(forKey: badgeWindowDaysKey) == nil { return 7 }
            return UserDefaults.standard.integer(forKey: badgeWindowDaysKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: badgeWindowDaysKey) }
    }

    // MARK: - 显示（v2.1）

    /// 首页时间线非置顶条数上限，0 = 全部，默认 0。
    static var homeDisplayLimit: Int {
        get { UserDefaults.standard.integer(forKey: homeDisplayLimitKey) }
        set { UserDefaults.standard.set(newValue, forKey: homeDisplayLimitKey) }
    }

    /// “全部”时间线里不显示取件（取件筛选与仪表盘卡片不受影响），默认关。
    static var hidePickupsOnHome: Bool {
        get { UserDefaults.standard.bool(forKey: hidePickupsOnHomeKey) }
        set { UserDefaults.standard.set(newValue, forKey: hidePickupsOnHomeKey) }
    }

    /// “全部”时间线里不显示记账，默认关。
    static var hideExpensesOnHome: Bool {
        get { UserDefaults.standard.bool(forKey: hideExpensesOnHomeKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideExpensesOnHomeKey) }
    }

    /// 完成特效：confetti / none，默认 confetti。
    static var completionEffect: String {
        get { UserDefaults.standard.string(forKey: completionEffectKey) ?? "confetti" }
        set { UserDefaults.standard.set(newValue, forKey: completionEffectKey) }
    }

    // MARK: - AI（v2.1）

    /// 拼到云端解析系统提示词后面的用户自定义偏好。
    static var customAIInstruction: String {
        get { UserDefaults.standard.string(forKey: customAIInstructionKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: customAIInstructionKey) }
    }

    /// 语音识别语言：system / zh-Hans / zh-Hant / en-US / en-GB，默认 system。
    static var speechLanguage: String {
        get { UserDefaults.standard.string(forKey: speechLanguageKey) ?? "system" }
        set { UserDefaults.standard.set(newValue, forKey: speechLanguageKey) }
    }

    static var speechLocale: Locale {
        switch speechLanguage {
        case "zh-Hans": return Locale(identifier: "zh_CN")
        case "zh-Hant": return Locale(identifier: "zh_TW")
        case "en-US": return Locale(identifier: "en_US")
        case "en-GB": return Locale(identifier: "en_GB")
        default: return Locale.current
        }
    }

    // MARK: - 数据（v2.1）

    /// 彻底删除时一并删除已同步的系统日历/提醒事项条目，默认开。
    static var deleteLinkedData: Bool {
        get {
            if UserDefaults.standard.object(forKey: deleteLinkedDataKey) == nil { return true }
            return UserDefaults.standard.bool(forKey: deleteLinkedDataKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: deleteLinkedDataKey) }
    }

    // MARK: - 通用（v2.1）

    /// 主题：system / light / dark，默认 system。
    static var themeMode: String {
        get { UserDefaults.standard.string(forKey: themeModeKey) ?? "system" }
        set { UserDefaults.standard.set(newValue, forKey: themeModeKey) }
    }

    /// 动态背景，默认开。
    static var dynamicBackground: Bool {
        get {
            if UserDefaults.standard.object(forKey: dynamicBackgroundKey) == nil { return true }
            return UserDefaults.standard.bool(forKey: dynamicBackgroundKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: dynamicBackgroundKey) }
    }

    /// 字体大小：small / standard / large，默认 standard。
    static var fontSize: String {
        get { UserDefaults.standard.string(forKey: fontSizeKey) ?? "standard" }
        set { UserDefaults.standard.set(newValue, forKey: fontSizeKey) }
    }

    /// 面容 ID 解锁，默认关。
    static var faceIDLock: Bool {
        get { UserDefaults.standard.bool(forKey: faceIDLockKey) }
        set { UserDefaults.standard.set(newValue, forKey: faceIDLockKey) }
    }
}

/// 云端 AI 服务商预设（OpenAI 兼容接口），Base URL 与模型名都可在设置里改。
enum CloudAIProvider: String, CaseIterable, Identifiable {
    case gemini = "Gemini"
    case openAI = "OpenAI"
    case deepSeek = "DeepSeek"
    case qwen = "通义千问"
    case custom = "自定义"

    var id: String { rawValue }

    var baseURL: String {
        switch self {
        case .openAI: return "https://api.openai.com/v1"
        case .deepSeek: return "https://api.deepseek.com/v1"
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .qwen: return "https://dashscope.aliyuncs.com/compatible-mode/v1"
        case .custom: return ""
        }
    }

    var model: String {
        switch self {
        case .openAI: return "gpt-4o-mini"
        case .deepSeek: return "deepseek-chat"
        case .gemini: return "gemini-2.0-flash"
        case .qwen: return "qwen-turbo"
        case .custom: return ""
        }
    }

    static var current: CloudAIProvider {
        CloudAIProvider(rawValue: AppSettings.cloudAIProvider) ?? .gemini
    }
}
