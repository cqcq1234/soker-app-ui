import Foundation

enum SokerTab: String, CaseIterable, Codable, Identifiable {
    case acquisition, nurture, tasks

    var id: Self { self }

    var title: String {
        switch self {
        case .acquisition: "获客"
        case .nurture: "养客"
        case .tasks: "任务"
        }
    }

    var symbol: String {
        switch self {
        case .acquisition: "safari"
        case .nurture: "bubble"
        case .tasks: "scope"
        }
    }

    var placeholder: String {
        switch self {
        case .acquisition: "说说你想找什么样的客户"
        case .nurture: "发消息，如“再随意点”“改早报时间”"
        case .tasks: "直接派个任务，如“中午提醒我回周明”"
        }
    }
}

enum MascotMood: String, Codable {
    case normal, magnifier, curious, starry, celebrate, laugh, facepalm, sweat
}

enum WorkKind: String {
    case like, comment, think, douyin, sync, fileTask, fileCustomer

    var label: String {
        switch self {
        case .like: "点个赞"
        case .comment: "送出消息"
        case .think: "理思路"
        case .douyin: "找线索"
        case .sync: "整理名单"
        case .fileTask: "记下任务"
        case .fileCustomer: "整理客户"
        }
    }

    var captions: [String] {
        switch self {
        case .like: ["先看一眼动态还在不在", "轻轻点个赞", "记下这次互动"]
        case .comment: ["核对你选的那一句", "把消息送过去", "记下这次互动"]
        case .think: ["看一眼客户怎么说的", "把最值得聊的点挑出来", "想一句自然的开场白"]
        case .douyin: ["看看评论区都在问什么", "顺着原话核对主页", "把值得聊的人记下来"]
        case .sync: ["看看名单里有哪些好友", "把重复的好友合在一起", "按分组放好"]
        case .fileTask: ["核对跟进时间", "把提醒放进任务", "记好这次安排"]
        case .fileCustomer: ["对一下微信好友", "把原来的留言带过去", "收好客户记录"]
        }
    }

    var mood: MascotMood {
        switch self {
        case .like: .normal
        case .comment, .sync, .fileTask, .fileCustomer: .magnifier
        case .think: .curious
        case .douyin: .starry
        }
    }
}

struct WorkProgress: Identifiable {
    let id = UUID()
    let tab: SokerTab
    let kind: WorkKind
    var replyID: UUID?
    var acknowledgement: String?
    var fraction: Double = 0

    var percent: Int { Int((fraction * 100).rounded(.down)) }
    var caption: String { kind.captions[min(2, Int(fraction * 3))] }
}

struct Trace: Codable, Equatable {
    let summary: String
    let steps: [String]
}

struct ChatEntry: Codable, Identifiable {
    enum Role: String, Codable { case time, user, assistant, weChat }
    var id = UUID()
    var role: Role
    var text = ""
    var trace: Trace?
    var silentlyAppended: Bool? = nil
    var renderMode: RenderMode?
    var isAuthorizationCopy: Bool?
    var report: ReportLayout?
    var suggestedReplies: [String]?

    static func time(_ text: String) -> Self { .init(role: .time, text: text) }
    static func user(_ text: String) -> Self { .init(role: .user, text: text) }
    static func assistant(_ text: String, trace: Trace? = nil, suggestions: [String]? = nil) -> Self {
        .init(role: .assistant, text: text, trace: trace, suggestedReplies: suggestions.map(ChannelMarkdown.suggestions))
    }
    static var weChat: Self { .init(role: .weChat) }
}

/// A reserved assistant row. Only its finished ChatEntry belongs in saved history.
struct ChatReplySlot {
    let id: UUID
    let userID: UUID
    var canExpand = false
}

struct Account: Codable, Equatable {
    var name: String
    var mobile: String
    var weChatID: String
}

struct Contact: Codable, Equatable, Identifiable {
    var id: String
    var handle: String
    var name: String
    var remark: String
    var tags: Set<String>
    var role: String? = nil

    var displayName: String { remark.isEmpty ? name : remark }
}

struct ScopeTag: Identifiable, Codable {
    let id: String
    let name: String
    let memberIDs: Set<String>
    var recommended: Bool? = nil

    var isRecommended: Bool {
        recommended ?? name.containsAny(["客户", "老客", "潜客"])
    }
}

struct CustomerMemory: Codable, Identifiable {
    var contact: Contact
    var focused: Bool = false
    var watched: Bool = true
    var focus: String
    var initialInterest: String? = nil
    var lastTouch: String = ""
    var fromLead: Bool { initialInterest != nil }
    var id: String { contact.id }
}

struct Lead: Codable, Identifiable {
    enum Status: String, Codable { case new, pending, linked, ignored }
    let id: String
    let name: String
    let level: String
    let quote: String
    let evidence: String
    let topic: String
    let suggestion: String
    var status: Status = .new
    var pendingHandle: String? = nil
    var source: String? = nil
}

enum ContactMatch: Equatable {
    case empty, waiting, unique(Contact), ambiguous([Contact])
}

enum TaskKind: String, Codable {
    case vip, news, industry, weather, reminder, followUp, general

    var title: String {
        switch self {
        case .vip: "重要客户"
        case .news: "时事热点"
        case .industry: "职业相关"
        case .weather: "轻松陪伴"
        case .reminder: "定时提醒"
        case .followUp: "客户跟进"
        case .general: "任务"
        }
    }

    var symbol: String {
        switch self {
        case .vip: "star"
        case .news: "flame"
        case .industry: "briefcase"
        case .weather: "sun.max"
        case .reminder: "clock"
        case .followUp: "dot.radiowaves.left.and.right"
        case .general: "scope"
        }
    }
}

struct SalesTask: Codable, Identifiable {
    enum Status: String, Codable { case active, paused, done }
    var id = UUID().uuidString
    var kind: TaskKind
    var title: String
    var nextStep: String
    var cadence: String
    var context: String
    var instruction: String
    var customerID: String? = nil
    var recommendationID: String? = nil
    var status: Status = .active
    var due: Date? = nil
}

struct RecommendedTask: Identifiable {
    let id: String
    let kind: TaskKind
    let title: String
    let context: String
    let instruction: String
    let cadence: String
    var customerID: String? = nil
}

enum TaskEditorRoute: Identifiable, Equatable {
    case task(String), recommendation(String), followUp(String), new

    var id: String {
        switch self {
        case .task(let id): "task:" + id
        case .recommendation(let id): "recommendation:" + id
        case .followUp(let id): "followUp:" + id
        case .new: "new"
        }
    }
}

struct ActivityEntry: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var category: String
    var summary: String
}

enum Tone: String, Codable { case playful, crisp }
enum ActionKind: String, Codable {
    case like, comment, directMessage

    var title: String {
        switch self {
        case .like: "点赞"
        case .comment: "评论"
        case .directMessage: "私信"
        }
    }
}

struct InteractionTarget: Codable, Equatable {
    var id: String
    var name: String
    var tab: SokerTab
    var isSensitive: Bool = false
    var customerID: String? = nil
}

struct DraftOption: Codable, Equatable {
    var style: String
    var text: String
}

struct DraftSet: Codable, Equatable {
    var id = UUID()
    let target: InteractionTarget
    let kind: ActionKind
    let options: [DraftOption]

    var suggestions: [String] {
        var choices = ["发第1句", "再随意点"]
        if target.tab == .nurture && kind == .comment {
            choices.append("顺便点个赞")
        }
        return ChannelMarkdown.suggestions(choices)
    }

    var message: ChatEntry {
        let choices = options.enumerated().map { index, option in
            "\(index + 1). **\(option.style)**：\n> \(option.text)"
        }.joined(separator: "\n")
        return .assistant("""
        **\(target.name)**

        \(choices)

        你想发第几句？你点头我才发。
        """, trace: .init(summary: "看过原话 · 备了 3 种口吻",
                          steps: ["先看对方自己说了什么", "按熟络程度写了三种开场"]))
    }
}

struct InteractionReceipt: Codable {
    enum Outcome { case delivered, duplicate, unavailable, rejected }
    var key: String
    var target: InteractionTarget
    var kind: ActionKind
    var text: String?
    var date: Date
}

struct ReplyWatch: Codable {
    let target: InteractionTarget
    let expires: Date
}

enum ChallengeKind: String, Codable {
    case login, push, fastRestore

    var lifetime: TimeInterval {
        switch self {
        case .login: 180
        case .push: 120
        case .fastRestore: 180
        }
    }
}

struct WeChatChallenge: Codable, Equatable, Identifiable {
    let id: UUID
    let kind: ChallengeKind
    let payload: String
    let expires: Date

    func secondsRemaining(at date: Date) -> Int {
        max(0, Int(ceil(expires.timeIntervalSince(date))))
    }
}

enum WeChatPhase: Codable, Equatable {
    case unbound
    case preparingLogin
    case preparingRestore
    case verifyingLogin
    case loginSucceeded
    case preparingPush
    case loginCode(WeChatChallenge)
    case loginExpired
    case phoneConfirmation(WeChatChallenge)
    case reviewAccount
    case syncing
    case syncFailed
    case scope
    case priority
    case time
    case pushCode(WeChatChallenge)
    case pushExpired
    case active
    case offline
    case fastConfirm(WeChatChallenge)
    case fastFailed

    var challenge: WeChatChallenge? {
        switch self {
        case .loginCode(let code), .phoneConfirmation(let code), .pushCode(let code), .fastConfirm(let code): code
        default: nil
        }
    }

    var needsInput: Bool { self != .active }

    var hasLoginConfirmation: Bool {
        switch self {
        case .loginSucceeded, .syncing, .syncFailed, .scope, .priority, .time, .preparingPush, .pushCode, .pushExpired, .active: true
        default: false
        }
    }
    var isOffline: Bool {
        switch self {
        case .offline, .preparingRestore, .fastConfirm, .fastFailed: true
        default: false
        }
    }

    var status: String {
        switch self {
        case .unbound: "未连接微信"
        case .preparingLogin: "准备登录码"
        case .preparingRestore: "准备微信确认"
        case .verifyingLogin: "正在确认登录"
        case .loginSucceeded: "微信已登录"
        case .preparingPush: "准备微信推送码"
        case .loginCode: "等你扫一下"
        case .loginExpired: "登录码已过期"
        case .phoneConfirmation: "等微信确认"
        case .reviewAccount: "核对微信账号"
        case .syncing: "正在整理好友"
        case .syncFailed: "好友还没读完"
        case .scope: "选要留意的好友"
        case .priority: "挑几位重点"
        case .time: "设早报时间"
        case .pushCode: "连接微信推送"
        case .pushExpired: "推送码已过期"
        case .active: "微信已连接"
        case .offline, .fastFailed: "微信掉线了 · 点我重连"
        case .fastConfirm: "等你在微信确认"
        }
    }
}

struct WeChatSettings: Codable {
    var phase: WeChatPhase = .active
    var hasAccount = true
    var restoring = false
    var pushBound = true
    var rebindingPush: Bool?
    var firstLookAt: Date?
    var firstLookJob: String?
    var installationID: String?
    var savedGroups: [ScopeTag]?
    var scope: Set<String> = []
    var disconnectedAt: Date? = nil
    var disconnectNoticeSent = false
}

struct SokerData: Codable {
    var signedIn = true
    var account: Account
    var weChat = WeChatSettings()
    var douyinAuthorized = true
    var hasNewLeads = true
    var reportTime = DailyTime(hour: 8, minute: 30)
    var quietHours = true
    var autoLike = false
    var tone: Tone = .playful
    var people: [CustomerMemory]
    var directory: [Contact]
    var leads: [Lead]
    var mutedTopics: [String: Int] = [:]
    var tasks: [SalesTask]
    var activity: [ActivityEntry] = []
    var chats: [SokerTab: [ChatEntry]] = [:]
    var pendingBatch: [BatchComment]?
    var pendingDrafts: [SokerTab: DraftSet] = [:]
    var proactive: ProactiveState?
    var draftTonePreference: String?
    var weeklySummaryEnabled: Bool?
    var lastWeeklySummary: Date?
    var lastOfflineBrief: Date?
    var followedReportItems: Set<String>?
    var remoteReportIDs: Set<String>?
    var sharedPracticeMoments: [Moment]?
    var conversations: [SokerTab: ConversationMemory]?
    var receipts: [String: InteractionReceipt] = [:]
    var replyWatches: [ReplyWatch] = []
    var reportTargets: [InteractionTarget] = []
    var lastReportAt: Date? = nil
    var lastReportRead = true
    var unreadReportStreak = 0
    var quietReportStreak = 0
    var digestMode = false
    var vipSeen: Set<String> = []
    var deferredVIPs: Set<String>? = nil
}

struct DailyTime: Codable, Equatable {
    let hour: Int
    let minute: Int

    var label: String { String(format: "%02d:%02d", hour, minute) }
    static let shanghai = TimeZone(identifier: "Asia/Shanghai") ?? .current

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = shanghai
        return calendar
    }

    func next(after now: Date) -> Date? {
        Self.calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: minute),
                               matchingPolicy: .nextTime, direction: .forward)
    }

    func onDay(of date: Date) -> Date? {
        Self.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date)
    }

    static func parse(_ text: String) -> Self? {
        let input = text.replacingOccurrences(of: " ", with: "")
        let digits = ["零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5,
                      "六": 6, "七": 7, "八": 8, "九": 9]
        func number(_ raw: String) -> Int? {
            if let value = Int(raw) { return value }
            let parts = raw.components(separatedBy: "十")
            if parts.count == 2 {
                let tens = parts[0].isEmpty ? 1 : digits[parts[0]]
                let units = parts[1].isEmpty ? 0 : digits[parts[1]]
                if let tens, let units { return tens * 10 + units }
            }
            return digits[raw]
        }
        let part = "[0-9零一二两三四五六七八九十]{1,3}"
        let pattern = #"(?:(凌晨|早上|上午|中午|下午|傍晚|晚上))?("# + part
            + #")(?:(?:[:：]([0-9]{2}))|(?:点|時|时)(半|"# + part + #")?分?)"#
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: input, range: NSRange(input.startIndex..., in: input))
        else { return nil }
        func value(_ index: Int) -> String {
            Range(match.range(at: index), in: input).map { String(input[$0]) } ?? ""
        }
        guard var hour = number(value(2)) else { return nil }
        let period = value(1)
        if ["下午", "傍晚", "晚上", "中午"].contains(period), hour < 12 { hour += 12 }
        if period == "凌晨", hour == 12 { hour = 0 }
        let rawMinute = value(3).isEmpty ? value(4) : value(3)
        let minute = rawMinute == "半" ? 30 : (number(rawMinute) ?? 0)
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return .init(hour: hour, minute: minute)
    }

    static func isQuiet(at date: Date) -> Bool {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return minutes >= 22 * 60 + 30 || minutes < 7 * 60 + 30
    }

    static func stamp(_ date: Date, relativeTo now: Date = .now) -> String {
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        return calendar.isDate(date, inSameDayAs: now) ? "今天 \(time)" : "\(parts.month ?? 1)月\(parts.day ?? 1)日 \(time)"
    }
}
