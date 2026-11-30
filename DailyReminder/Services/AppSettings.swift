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
