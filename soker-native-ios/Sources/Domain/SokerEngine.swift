import Foundation

enum RenderMode: String, Codable {
    case rich = "brief_rich", quiet = "brief_quiet", vip = "brief_vip", single = "brief_single"
    case offline = "brief_offline", weekly = "brief_weekly"
    case draft = "draft_comment", receipt = "action_receipt", plain = "chat_plain"
    var scene: EditorialScene? {
        switch self {
        case .rich: .rich
        case .quiet: .quiet
        case .vip: .vip
        case .single: .single
        case .offline: .offline
        case .weekly: .weekly
        default: nil
        }
    }
}
struct ModelBrief: Codable, Equatable {
    struct Item: Codable, Equatable {
        let id: String
        let headline: String
        let analysis: String
        let advice: String?
        var analysis_paragraphs: [String]? = nil
        var follow_up: String? = nil
    }
    let overview: String
    let items: [Item]
    let footer: String?
}
struct ModelTurn {
    let user: ChatEntry
    let tab: SokerTab
    let replyID: UUID
    let momentID: String?
}

struct SokerEngineInput {
    let userText: String
    let conversationHistory: [ChatEntry]
    let currentTab: SokerTab
    let customers: [CustomerMemory]
    let tasks: [SalesTask]
    let toneStyle: Tone
    var context = ConversationContext()
}

struct ConversationContext {
    var memory = ConversationMemory()
    var pendingBatch: [BatchComment]? = nil
    var dailyReport: ReportLayout? = nil
    var latestReport: ReportLayout? = nil
    var pendingDraft: DraftSet?
    var hasConfirmedDraft = false
    var directory: [Contact] = []
    var leads: [Lead] = []
    var moments: [Moment] = []
    var reportTargets: [InteractionTarget] = []
    var selectedMomentID: String?
    var draftTonePreference: String?
    var weChatDisconnected = false
    var localPractice = false
    var now = Date.now
}

extension ConversationContext {
    /// Resolve each mentioned alias independently. A longer explicit remark takes precedence over its own prefix.
    func contacts(mentionedIn text: String) -> [Contact] {
        let aliases = Set(directory.flatMap { [$0.name, $0.displayName, $0.handle] }.filter { !$0.isEmpty })
        var remaining = text
        var mentioned: [String] = []
        for alias in aliases.sorted(by: { $0.count == $1.count ? $0 < $1 : $0.count > $1.count }) where remaining.contains(alias) {
            mentioned.append(alias)
            remaining = remaining.replacingOccurrences(of: alias, with: "\u{FFFC}")
        }
        let featured = Set(reportTargets.compactMap(\.customerID))
        let recent = Set(moments.filter { $0.visible && $0.hoursAgo <= 24 && $0.level != .discard }.map(\.contactID))
        var selected = Set<String>()
        for alias in mentioned {
            let matching = directory.filter { [$0.name, $0.displayName, $0.handle].contains(alias) }
            let inReport = matching.filter { featured.contains($0.id) }
            let active = matching.filter { recent.contains($0.id) }
            let pool = !inReport.isEmpty ? inReport : !active.isEmpty ? active : matching
            let exact = pool.filter { $0.displayName == alias || $0.handle == alias }
            let narrowed = exact.isEmpty ? pool : exact
            let byTopic = narrowed.filter { person in
                let details = person.displayName.components(separatedBy: CharacterSet(charactersIn: "（）()")).dropFirst()
                return details.contains { !$0.isEmpty && text.contains($0) } || moments.contains { post in
                    post.contactID == person.id && post.visible && !post.shortAction.isEmpty && text.contains(post.shortAction)
                }
            }
            selected.formUnion((byTopic.count == 1 ? byTopic : narrowed).map(\.id))
        }
        return directory.filter { selected.contains($0.id) }
    }
}

struct BatchComment: Codable, Equatable {
    let target: InteractionTarget
    let context: String
    var text: String

    static func response(_ comments: [Self]) -> SokerEngineResponse {
        let paragraphs = comments.map { "**\($0.target.name)**（\($0.context)）\n> \($0.text)" }
        let pair = comments.count >= 3 ? Array(comments[1...2]) : Array(comments.prefix(1))
        var result = SokerEngineResponse((paragraphs + ["要不要全发，还是改哪一句？"]).joined(separator: "\n\n"),
                                         suggestions: ["全都按这几句发", "只发" + pair.map(\.target.name).joined(separator: "和"), "整体语气再随意一点"])
        result.batchDrafts = comments.map { .init(id: $0.target.id, text: $0.text) }
        return result
    }

    static func selection(_ command: String, from draft: [Self]) -> [Self]? {
        let words = command.condensed.trimmingCharacters(in: CharacterSet(charactersIn: "。！!"))
        if ["全都按这几句发", "全发", "全部发送", "都发", "全都发"].contains(words) { return draft }
        let suffix: String
        if words.hasPrefix("只发") { suffix = String(words.dropFirst(2)) }
        else if words.hasPrefix("给"), let ending = ["发出去", "发送", "发出"].first(where: words.hasSuffix) {
            suffix = String(words.dropFirst().dropLast(ending.count))
        } else { return nil }
        if ["前两条", "前两句", "前2条", "前2句"].contains(suffix), draft.count >= 2 { return Array(draft.prefix(2)) }
        let names = suffix.components(separatedBy: CharacterSet(charactersIn: "、和与，,"))
        guard names.allSatisfy({ name in draft.filter { $0.target.name == name }.count == 1 }) else { return nil }
        return draft.filter { names.contains($0.target.name) }
    }
}

struct ConversationMemory: Codable {
    var lastMentionedCustomers: [String] = []
    var lastMentionedPost: String?
    var pendingIntent: PendingIntent?

    enum PendingIntent: Codable {
        case like(candidateIDs: [String])
        case draft(ActionKind, candidateIDs: [String])
        case reminder(String)
        case transfer(leadID: String?)
    }
}

@MainActor
protocol SokerEngineProtocol {
    func respond(to input: SokerEngineInput) async -> SokerEngineResponse
    func refineReport(_ report: Report, input: SokerEngineInput) async -> SokerEngineResponse?
}

extension SokerEngineProtocol {
    func refineReport(_ report: Report, input: SokerEngineInput) async -> SokerEngineResponse? { nil }
}

struct SokerEngineResponse: Codable, Equatable {
    struct Mascot: Codable, Equatable {
        let mood: MascotMood
        let pillText: String
        let durationMS: Int

        enum CodingKeys: String, CodingKey {
            case mood
            case pillText = "pill_text"
            case durationMS = "duration_ms"
        }
    }

    struct Activity: Codable, Equatable {
        let category: String
        let summary: String
    }

    struct PendingAction: Codable, Equatable {
        enum Kind: String, Codable {
            case none
            case executeLike = "execute_like"
            case executeComment = "execute_comment"
            case createTask = "create_task"
            case transferToYangke = "transfer_to_yangke"
        }

        let type: Kind
        var targets: [String] = []
        var taskTitle: String?

        enum CodingKeys: String, CodingKey {
            case type, targets
            case taskTitle = "task_title"
        }

        init(type: Kind, targets: [String] = [], taskTitle: String? = nil) {
            self.type = type
            self.targets = targets
            self.taskTitle = taskTitle
        }

        init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            type = try box.decode(Kind.self, forKey: .type)
            targets = (try? box.decode([String].self, forKey: .targets)) ?? []
            taskTitle = try? box.decode(String.self, forKey: .taskTitle)
        }
    }

    var renderMode: RenderMode?
    var brief: ModelBrief?
    var draftKind: ActionKind?
    var nativeIntent: String?
    var replyMarkdown: String
    var trace: Trace?
    var mascot: Mascot?
    var activityLog: Activity?
    var pendingAction = PendingAction(type: .none)
    struct BatchLine: Codable, Equatable {
        let id: String
        let text: String
    }
    var draftTargetID: String?
    var selectedIDs: [String]?
    var batchDrafts: [BatchLine]?
    var draftOptions: [DraftOption]?
    var suggestedReplies: [String]?

    enum CodingKeys: String, CodingKey {
        case renderMode = "render_mode"
        case brief
        case nativeIntent = "native_intent"
        case draftKind = "draft_kind"
        case trace, mascot
        case replyMarkdown = "reply_markdown"
        case activityLog = "activity_log"
        case pendingAction = "pending_action"
        case draftTargetID = "draft_target_id"
        case selectedIDs = "selected_ids"
        case batchDrafts = "batch_drafts"
        case draftOptions = "draft_options"
        case suggestedReplies = "suggested_replies"
    }

    init(_ reply: String, trace: Trace? = nil, mood: MascotMood? = nil, pill: String = "",
         activity: Activity? = nil, action: PendingAction = .init(type: .none), suggestions: [String]? = nil) {
        replyMarkdown = reply
        self.trace = trace
        mascot = mood.map { Mascot(mood: $0, pillText: pill, durationMS: 2_200) }
        activityLog = activity
        pendingAction = action
        suggestedReplies = suggestions
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        renderMode = try? box.decode(RenderMode.self, forKey: .renderMode)
        brief = try? box.decode(ModelBrief.self, forKey: .brief)
        nativeIntent = try? box.decode(String.self, forKey: .nativeIntent)
        draftKind = try? box.decode(ActionKind.self, forKey: .draftKind)
        replyMarkdown = try box.decode(String.self, forKey: .replyMarkdown)
        trace = try? box.decode(Trace.self, forKey: .trace)
        mascot = try? box.decode(Mascot.self, forKey: .mascot)
        activityLog = try? box.decode(Activity.self, forKey: .activityLog)
        pendingAction = try box.decodeIfPresent(PendingAction.self, forKey: .pendingAction) ?? .init(type: .none)
        draftTargetID = try? box.decode(String.self, forKey: .draftTargetID)
        selectedIDs = try? box.decode([String].self, forKey: .selectedIDs)
        batchDrafts = try? box.decode([BatchLine].self, forKey: .batchDrafts)
        draftOptions = try? box.decode([DraftOption].self, forKey: .draftOptions)
        suggestedReplies = (try? box.decode([String].self, forKey: .suggestedReplies)).map(ChannelMarkdown.suggestions)
    }

    var chatEntry: ChatEntry {
        var entry = ChatEntry.assistant(replyMarkdown, trace: trace, suggestions: suggestedReplies)
        entry.renderMode = renderMode
        return entry
    }

    func receipt(_ text: String, mood: MascotMood) -> Self {
        var result = Self(text, mood: mood, suggestions: suggestedReplies ?? [])
        result.renderMode = .receipt
        return result
    }
}

struct LocalConversationPlan {
    enum Operation {
        case reply, remoteReply, clearDraft
        case batch([BatchComment]), sendBatch([BatchComment])
        case makeDraft(DraftSet, isRewrite: Bool)
        case send(DraftSet, index: Int, revised: Bool)
        case like([InteractionTarget])
        case task(String)
        case link(Lead, Contact)
        case remember(Lead, String)
        case report, read(Moment), search(String)
    }

    let response: SokerEngineResponse
    let operation: Operation
    let memory: ConversationMemory
}
