import Foundation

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
    var pendingDraft: DraftSet?
    var hasConfirmedDraft = false
    var directory: [Contact] = []
    var leads: [Lead] = []
    var moments: [Moment] = []
    var reportTargets: [InteractionTarget] = []
    var selectedMomentID: String?
    var localPractice = false
    var now = Date.now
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
            targets = try box.decodeIfPresent([String].self, forKey: .targets) ?? []
            taskTitle = try box.decodeIfPresent(String.self, forKey: .taskTitle)
        }
    }

    var replyMarkdown: String
    var trace: Trace?
    var mascot: Mascot?
    var activityLog: Activity?
    var pendingAction = PendingAction(type: .none)
    var draftOptions: [DraftOption]?
    var suggestedReplies: [String]?

    enum CodingKeys: String, CodingKey {
        case trace, mascot
        case replyMarkdown = "reply_markdown"
        case activityLog = "activity_log"
        case pendingAction = "pending_action"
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
        replyMarkdown = try box.decode(String.self, forKey: .replyMarkdown)
        trace = try box.decodeIfPresent(Trace.self, forKey: .trace)
        mascot = try box.decodeIfPresent(Mascot.self, forKey: .mascot)
        activityLog = try box.decodeIfPresent(Activity.self, forKey: .activityLog)
        pendingAction = try box.decode(PendingAction.self, forKey: .pendingAction)
        draftOptions = try box.decodeIfPresent([DraftOption].self, forKey: .draftOptions)
        suggestedReplies = (try? box.decode([String].self, forKey: .suggestedReplies)).map(ChannelMarkdown.suggestions)
    }

    var chatEntry: ChatEntry { .assistant(replyMarkdown, trace: trace, suggestions: suggestedReplies) }
}

struct LocalConversationPlan {
    enum Operation {
        case reply, remoteReply, clearDraft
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
