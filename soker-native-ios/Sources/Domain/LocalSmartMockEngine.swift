import Foundation

struct LocalSmartMockEngine: SokerEngineProtocol {
    /// Advice and questions about an action do not authorize that action.
    nonisolated static func isQuestion(_ text: String) -> Bool {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.hasSuffix("？") || words.hasSuffix("?") || words.hasSuffix("吗") ||
            words.containsAny(["为什么", "怎么办", "如何", "什么是", "是什么意思", "哪种", "有何", "有啥", "怎么理解", "怎么样", "怎么做",
                               "怎么看", "怎么写", "怎么选", "怎么判断", "有什么", "有必要", "应不应该", "是不是", "区别", "分析一下", "解释一下", "我应该", "会不会", "利弊", "还是应该"]) ||
            ["请问", "我想问", "举例", "举个例子", "请举例", "帮我分析", "我在想", "告诉我", "请解释", "教我", "给我解释", "介绍一下", "讲个", "聊聊", "你觉得", "你认为", "为什么", "说说", "讲讲", "解释", "比较", "对比", "如果", "怎样", "怎么", "应该", "是否"].contains(where: words.hasPrefix)
    }

    func respond(to input: SokerEngineInput) async -> SokerEngineResponse {
        plan(for: input).response
    }

    func plan(for input: SokerEngineInput) -> LocalConversationPlan {
        var turn = Turn(input: input, memory: input.context.memory)
        return turn.resolve()
    }
}

private struct Turn {
    let input: SokerEngineInput
    var memory: ConversationMemory

    var context: ConversationContext { input.context }
    var text: String { input.userText }
    var tab: SokerTab { input.currentTab }

    mutating func resolve() -> LocalConversationPlan {
        let compact = text.condensed.trimmingCharacters(in: CharacterSet(charactersIn: "。！!？?"))
        if let id = context.selectedMomentID {
            guard let moment = context.moments.first(where: { $0.id == id && $0.visible && $0.article != nil }) else {
                return reply("这条分享现在看不到了，先不写评论。", operation: .clearDraft)
            }
            return prepareDraft(named: [moment.target], kind: .comment)
        }
        if tab == .nurture, let draft = context.pendingBatch, !draft.isEmpty {
            if let selected = BatchComment.selection(text, from: draft) {
                return plan(.init("好，按你选的发。"), operation: .sendBatch(selected))
            }
            if compact.hasPrefix("只发") { return reply("这次要发给哪几位？按上面草稿里的名字告诉我就好。") }
        }
        if let choice = confirmation(compact) {
            memory.pendingIntent = nil
            return send(choice.index, edit: choice.edit)
        }
        if let pending = context.pendingDraft {
            let editWords = ["再随意", "改短", "简短", "短点", "别太客气", "太客气", "口语一点", "换种", "换语气", "换个语气",
                             "换个口吻", "改口吻", "改成", "干练点", "更自然", "重写"]
            if editWords.contains(where: compact.hasPrefix) ||
                (!LocalSmartMockEngine.isQuestion(text) && text.containsAny(editWords)) {
                return draftPlan(rewrite(pending, with: text), isRewrite: true)
            }
        }
        let courteousRequest = ["请", "能帮", "能否", "能不能", "可以", "你能", "你可以", "麻烦", "帮", "替", "给", "把", "模拟", "试着", "顺手"].contains(where: compact.hasPrefix)
        let adviceOnly = text.containsAny(["如何", "怎么", "应该", "为什么", "区别", "合适", "会不会", "风险", "还是", "如果", "假如", "要不要", "有没有必要", "是什么", "有什么", "有哪些", "分析一下"])
        let draftObject = text.containsAny(["评论", "私信", "回话", "开场白"])
        let asksForDraft = courteousRequest && draftObject && !adviceOnly &&
            text.containsAny(["拟", "写", "起草", "发", "留", "评论一下", "私信一下"])
        let likeEnding = compact.range(of: #"(?:点(?:一?个|一?下|点)?[赞讚]|[赞讚]一下)(?:一下|一个|吧|就好|就行|吗|嘛|呗|可以吗|好吗|，?谢谢)*$"#, options: .regularExpression) != nil
        let likePrefix = ["先", "顺", "都", "点", "赞一下", "他们", "她们", "大家", "好", "我想", "这条", "这些", "这几", "那条"].contains(where: compact.hasPrefix)
        let mentionsCustomer = context.directory.contains { compact.contains($0.displayName) }
        let likeCommand = !adviceOnly && ((likeEnding && (courteousRequest || likePrefix || mentionsCustomer)) ||
            (compact.hasPrefix("点赞") && mentionsCustomer))
        let reminder = text.containsAny(["提醒我", "建个任务", "新建任务", "创建任务", "帮我记下"])
        let transferRequest = tab == .acquisition && text.containsAny(["已加微信", "加了微信", "微信加上了", "转到养客", "转入养客"])
        let searchRequest = tab == .acquisition && (compact.hasPrefix("找") || text.containsAny(["帮我找", "找线索", "找一找", "筛", "捞", "扫一遍", "看看线索"]))
        let readRequest = tab == .nurture && text.containsAny(["读一下", "说说这篇", "解读", "读读", "深读", "看一下", "看看"]) && text.containsAny(["长文", "文章", "正文", "这篇"])
        let operationalRequest = !adviceOnly && (reminder || transferRequest || searchRequest || readRequest)
        if !adviceOnly && text.containsAny(["别点赞", "不点赞", "不要赞", "不用赞", "取消点赞", "取消评论", "不要评论", "别评论", "不要私信", "不要给", "不用给", "先别", "别点", "不点", "不要点", "别给", "先不用", "别发", "不要发"]) {
            memory.pendingIntent = nil
            return reply("好，这次先放着。", operation: .clearDraft)
        }
        if text.containsAny(["不要提醒", "不用提醒", "别提醒", "不要转", "别转", "取消转入"]) { return reply("好，这次先放着。") }
        if LocalSmartMockEngine.isQuestion(text) && !asksForDraft && !likeCommand && !operationalRequest {
            let people = namedTargets(text, for: .directMessage)
            if people.count == 1 { remember(people) }
            return reply("这台手机还没配置自由对话，配好后再问我一次。", operation: .remoteReply)
        }
        if text.containsAny(["别发", "先不发", "不要发", "取消草稿", "算了"]) {
            memory.pendingIntent = nil
            return reply("好，这次先放着。", operation: .clearDraft)
        }
        if let pending = memory.pendingIntent, case .reminder = pending, !text.contains("提醒"), DailyTime.parse(text) != nil {
            return continueIntent(pending)
        }
        if reminder || tab == .tasks {
            return task(text)
        }
        if transferRequest {
            return transfer()
        }
        if likeCommand && (tab == .nurture || (context.localPractice && tab == .acquisition)) {
            if compact == "顺便点个赞", let pending = context.pendingDraft, pending.kind == .comment {
                guard let samePost = context.moments.first(where: { $0.target.id == pending.target.id && $0.visible }) else {
                    return reply("刚才那条动态现在看不到了，这次先不点。")
                }
                return like(named: [samePost.target], allowReport: false)
            }
            let named = namedTargets(text, for: .like)
            if named.isEmpty && !text.containsAny(["他们", "她们", "大家", "都", "这几", "这些"]) && !hasNamedLikeRequest() {
                if let id = memory.lastMentionedPost, let post = context.moments.first(where: { $0.id == id && $0.visible && $0.signal != .reply }) {
                    return like(named: [post.target], allowReport: false)
                }
                let previous = conversationTargets(for: .like)
                if previous.count == 1 { return like(named: previous, allowReport: false) }
            }
            return like(named: named, allowReport: !hasNamedLikeRequest())
        }
        if tab == .nurture, !adviceOnly, !text.contains("私信") {
            let named = namedTargets(text, for: .comment)
            let drafting = text.containsAny(["拟", "评论", "各写", "各来"])
            let collective = text.containsAny(["他们", "她们", "这些", "这几", "都", "每人", "每位", "各", "全部"])
            let previous = context.pendingBatch ?? []
            let revising = !previous.isEmpty && text.containsAny(["随意", "短点", "短一点", "轻松", "改写", "口吻", "重写"])
            if revising || (drafting && (collective || (named.count > 1 && !isAmbiguous(named)))) {
                var targets = named
                if targets.isEmpty {
                    targets = !previous.isEmpty ? previous.map(\.target) : context.reportTargets
                }
                var seen = Set<String>()
                let drafts: [BatchComment] = targets.compactMap { target in
                    guard let post = context.moments.first(where: { $0.target.id == target.id && $0.visible }),
                          !post.sensitive, post.signal != .reply, post.level != .discard,
                          seen.insert(post.contactID).inserted else { return nil }
                    let samples = LocalFixtures.draftOptions(target: post.target, kind: .comment)
                    let known = LocalFixtures.moments.contains { $0.id == post.id && $0.copy == post.copy }
                    let topic = String(post.copy.prefix(14))
                    let line = known ? samples[revising ? 1 : 0].text :
                        revising ? "刚刷到你说「\(topic)」，一下就有画面了。" : "看到你提到「\(topic)」，谢谢你分享这段近况。"
                    return BatchComment(target: post.target, context: post.shortAction, text: line)
                }
                if !drafts.isEmpty {
                    remember(drafts.map(\.target))
                    memory.pendingIntent = nil
                    return plan(BatchComment.response(drafts), operation: .batch(drafts))
                }
            }
        }
        if asksForDraft || text.containsAny(["拟评论", "拟私信", "拟句", "拟一", "拟三", "写句", "写评论", "写私信", "发私信", "发评论", "条评论", "条私信", "给他发", "聊两句", "回一句", "评论一下", "评论这条"]) || ["评论", "私信"].contains(compact) {
            let kind: ActionKind = text.contains("私信") || (tab == .acquisition && !text.contains("评论")) ? .directMessage : .comment
            var named = namedTargets(text, for: kind)
            if named.isEmpty, let id = memory.lastMentionedPost, let post = context.moments.first(where: { $0.id == id && $0.visible }) {
                named = [post.target]
            } else if named.isEmpty, text.containsAny(["给他", "给她", "这条", "同一个"]) || ["评论", "私信"].contains(compact) {
                named = conversationTargets(for: kind)
            }
            return prepareDraft(named: named, kind: kind)
        }
        if tab == .nurture && (["早报", "今日早报", "今天的早报"].contains(compact) || text.hasPrefix("今天谁") || text.containsAny(["扫一遍", "看看朋友圈"]) || (text.contains("早报") && text.containsAny(["来一份", "给我一份", "看看", "发份", "看一下", "生成"]))) {
            memory.pendingIntent = nil
            return reply("我把今天值得留意的动态理一下。", operation: .report)
        }
        if readRequest {
            memory.pendingIntent = nil
            return article()
        }
        if let pending = memory.pendingIntent {
            switch pending {
            case .draft(let kind, let ids):
                let candidates = context.directory.filter { ids.contains($0.id) }
                let ordinals = ["第一位", "第二位", "第三位", "第四位"]
                if let i = ordinals.firstIndex(of: compact), i < candidates.count {
                    return prepareDraft(named: [target(for: candidates[i], kind: kind)], kind: kind)
                }
                let phrase = compact.trimmingCharacters(in: CharacterSet(charactersIn: "的那位条个"))
                let topic = context.moments.filter { ids.contains($0.contactID) && $0.visible && phrase.count >= 2 &&
                    ($0.copy.contains(phrase) || $0.shortAction.contains(phrase)) }
                if Set(topic.map(\.contactID)).count == 1, let post = topic.first {
                    return prepareDraft(named: [post.target], kind: kind)
                }
                if !namedTargets(text, for: kind).isEmpty { return continueIntent(pending) }
            case .like:
                if !namedTargets(text, for: .directMessage).isEmpty { return continueIntent(pending) }
            case .transfer(let leadID):
                let handle = compact.range(of: #"^[a-zA-Z][a-zA-Z0-9_-]{4,32}$"#, options: .regularExpression) != nil
                if (leadID != nil && handle) || !namedTargets(text, for: .directMessage).isEmpty { return continueIntent(pending) }
            case .reminder: break
            }
        }
        if searchRequest {
            return reply("我去看看相关的留言和主页。", operation: .search(text))
        }

        let named = namedTargets(text, for: .directMessage)
        if named.count == 1 { remember(named) }
        return reply("这台手机还没配置自由对话，配好后再问我一次。", operation: .remoteReply)
    }

    mutating func continueIntent(_ intent: ConversationMemory.PendingIntent) -> LocalConversationPlan {
        switch intent {
        case .like(let candidateIDs):
            let named = matchingCandidates(namedTargets(text, for: .like), candidateIDs)
            return like(named: named, allowReport: false)
        case .draft(let kind, let candidateIDs):
            let named = matchingCandidates(namedTargets(text, for: kind), candidateIDs)
            return prepareDraft(named: named, kind: kind)
        case .reminder(let original):
            guard DailyTime.parse(text) != nil else {
                return reply("告诉我想几点提醒你，比如「中午 12 点」。")
            }
            return task("\(text) \(original)")
        case .transfer(let leadID):
            return transfer(leadID: leadID, handle: leadID == nil ? nil : text)
        }
    }

    func matchingCandidates(_ targets: [InteractionTarget], _ candidateIDs: [String]) -> [InteractionTarget] {
        candidateIDs.isEmpty ? targets : targets.filter { candidateIDs.contains(identity(of: $0)) }
    }

    mutating func like(named: [InteractionTarget], allowReport: Bool) -> LocalConversationPlan {
        if isAmbiguous(named) || (named.count > 1 && text.contains("哪")) {
            let names = named.map(\.name).joined(separator: "、")
            memory.pendingIntent = .like(candidateIDs: named.map(identity))
            return reply("找到了 \(names)。你想给哪位点？回微信备注就好。")
        }
        let candidates = named.isEmpty && allowReport ? reportLikes() : named
        let targets = unique(candidates.filter { target in
            !target.isSensitive && !target.id.hasPrefix("dm:")
        })
        guard !targets.isEmpty else {
            if candidates.contains(where: \.isSensitive) {
                memory.pendingIntent = nil
                return reply("这条说的是让人难过的近况，我先不点。留句真诚的问候更合适。", mood: .sweat)
            }
            if !candidates.isEmpty {
                memory.pendingIntent = nil
                return reply("这位最近没有可以点赞的动态。有新的我再帮你留意。")
            }
            if case .like = memory.pendingIntent {} else {
                memory.pendingIntent = .like(candidateIDs: [])
            }
            return reply("这次没对到可点赞的动态，回我客户名字，我接着帮你点。")
        }
        memory.pendingIntent = nil
        remember(targets)
        let names = targets.map(\.name)
        let response = SokerEngineResponse("给 **\(targets.count) 条** 动态点上赞了。这次互动也记下了。",
                                           mood: .celebrate, pill: "赞已点好",
                                           activity: .init(category: tab == .acquisition ? "抖音获客 · 点赞" : "微信养客 · 点赞", summary: names.joined(separator: "、")),
                                           action: .init(type: .executeLike, targets: names))
        return plan(response, operation: .like(targets))
    }

    mutating func prepareDraft(named: [InteractionTarget], kind: ActionKind) -> LocalConversationPlan {
        guard let target = named.first, named.count == 1 else {
            if !named.isEmpty {
                memory.pendingIntent = .draft(kind, candidateIDs: named.map(identity))
                let names = named.map(\.name).joined(separator: "、")
                let posts = named.compactMap { target in context.moments.first { $0.target.id == target.id } }
                let topics = posts.enumerated().map { "\($0.offset + 1). 「" + String($0.element.copy.prefix(14)) + "」" }.joined(separator: "、")
                return reply("你想评论哪条动态？" + (topics.isEmpty ? names : topics) + "。回话题或第几位就行。", operation: .remoteReply)
            }
            if case .draft = memory.pendingIntent {} else { memory.pendingIntent = .draft(kind, candidateIDs: []) }
            return reply("想给谁写？告诉我名字或微信备注，我先备 3 句给你看。", operation: .clearDraft)
        }
        memory.pendingIntent = nil
        remember([target])
        guard !target.isSensitive else {
            return reply("这条说的是让人难过的近况。先留一点空间，方便时轻声问候就好。", operation: .clearDraft, mood: .sweat)
        }
        let channel: ActionKind = target.id == "zhao-reply" || target.id.hasPrefix("dm:") ? .directMessage : kind
        let options: [DraftOption]
        let source = context.moments.first { $0.id == target.id }
        if context.localPractice, let post = source, post.postedAt != nil {
            let quote = String(post.copy.prefix(10))
            options = [
                .init(style: "顺着原话", text: "看到你说「\(quote)」，这件事最近进展怎么样？"),
                .init(style: "轻松问问", text: "刚看到你分享的近况，有空想听你多聊两句。"),
                .init(style: "接着聊聊", text: "你提的「\(quote)」我记下了，下次碰面接着聊呀。")
            ]
        } else if let moment = source, let article = moment.card.article,
           article.title != LocalFixtures.article.title || target.id != "zhou-yocar" {
            let topic = String((article.caption ?? article.title).prefix(12))
            options = [
                .init(style: "专业共鸣", text: "看到你提到「\(topic)」，这件事现在最难拿准的是哪一块？"),
                .init(style: "轻松递话", text: "刚看见你转的这篇，有哪一点跟你最近的感受特别像？"),
                .init(style: "顺势接话", text: "这篇我先记下了，下次碰面想听听你最在意的那一段。")
            ]
        } else {
            options = LocalFixtures.draftOptions(target: target, kind: channel)
        }
        return draftPlan(.init(target: target, kind: channel, options: options), isRewrite: false)
    }

    func draftPlan(_ draft: DraftSet, isRewrite: Bool) -> LocalConversationPlan {
        let entry = draft.message
        var response = SokerEngineResponse(entry.text, trace: entry.trace, mood: .curious, pill: "三句写好了",
                                           activity: .init(category: "\(tab == .acquisition ? "抖音获客" : "微信养客") · 拟稿",
                                                           summary: "给 \(draft.target.name) 备了三句\(draft.kind.title)。"))
        response.draftOptions = draft.options
        response.suggestedReplies = draft.suggestions
        return plan(response, operation: .makeDraft(draft, isRewrite: isRewrite))
    }

    func send(_ index: Int, edit: Bool) -> LocalConversationPlan {
        guard let pending = context.pendingDraft, pending.options.indices.contains(index) else {
            return reply(context.hasConfirmedDraft ? "刚才那次已经收到了。这次先不重复发。" :
                         "手上没有待确认的草稿。告诉我想写给谁，我先备三句。")
        }
        let draft = edit ? rewrite(pending, with: text) : pending
        if edit && draft.options[index].text == pending.options[index].text {
            return reply("这句已经很短了。你可以说想删掉哪一段，我再改。")
        }
        let channel = tab == .acquisition ? "抖音获客" : "微信养客"
        let response = SokerEngineResponse("给 **\(draft.target.name)** 的\(draft.kind.title)送到了，用的是第 \(index + 1) 句。",
                                           mood: .celebrate, pill: "消息已送出",
                                           activity: .init(category: "\(channel) · \(draft.kind.title)",
                                                           summary: "\(draft.target.name) · \(draft.options[index].text)"),
                                           action: .init(type: .executeComment, targets: [draft.target.name]))
        return plan(response, operation: .send(draft, index: index, revised: edit))
    }

    mutating func task(_ instruction: String) -> LocalConversationPlan {
        let reminder = instruction.contains("提醒")
        if reminder && DailyTime.parse(instruction) == nil {
            memory.pendingIntent = .reminder(instruction)
            return reply("可以，告诉我想几点提醒你。")
        }
        memory.pendingIntent = nil
        let subject = instruction.range(of: "提醒我").map { String(instruction[$0.upperBound...]) } ?? instruction
        let title = reminder ? "提醒你\(subject)" : instruction
        let response = SokerEngineResponse("记好了，已经放进「任务」。", mood: .celebrate, pill: "任务已建立",
                                           activity: .init(category: "任务 · 新建", summary: instruction),
                                           action: .init(type: .createTask, taskTitle: title))
        return plan(response, operation: .task(instruction))
    }

    mutating func transfer(leadID: String? = nil, handle: String? = nil) -> LocalConversationPlan {
        let named = context.leads.filter { lead in
            if let leadID { return lead.id == leadID }
            return leadAliases(lead).contains { text.contains($0) }
        }
        guard named.count == 1, let lead = named.first else {
            memory.pendingIntent = .transfer(leadID: nil)
            return reply("是哪位抖音线索加了微信？把名字回我，我接着把他转去养客。")
        }
        let fullName = lead.name.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        let explicit = handle ?? text.firstMatch(#"(?:微信号|备注)(?:是|为|叫|：|:)\s*([^，。！；]+)$"#).first
        let contacts: [Contact]
        if let explicit {
            contacts = context.directory.filter {
                [$0.handle, $0.displayName, $0.name].contains { $0.caseInsensitiveCompare(explicit) == .orderedSame }
            }
        } else {
            contacts = context.directory.filter { $0.displayName == fullName }
        }
        guard contacts.count == 1, let contact = contacts.first else {
            if let explicit, contacts.isEmpty {
                memory.pendingIntent = nil
                return reply("微信好友暂时还没对上。先记下这个号码，通讯录同步后我再帮你关联。",
                             operation: .remember(lead, explicit))
            }
            memory.pendingIntent = .transfer(leadID: lead.id)
            return reply("把 \(lead.name) 的微信号或微信备注回我，我核对后转到「在养着」。")
        }
        memory.pendingIntent = nil
        memory.lastMentionedCustomers = [lead.id]
        let response = SokerEngineResponse("**\(contact.displayName)** 已转到「在养着」，原评论一起带过去了。",
                                           mood: .celebrate, pill: "已关联到在养着",
                                           activity: .init(category: "客户流转 · 获客 → 养客", summary: "已关联 \(contact.displayName)，保留原评论。"),
                                           action: .init(type: .transferToYangke, targets: [contact.displayName]))
        return plan(response, operation: .link(lead, contact))
    }

    mutating func article() -> LocalConversationPlan {
        let links = context.moments.filter { $0.article != nil && $0.visible }
        let named = links.first { text.contains($0.name) || ($0.article.map { text.contains($0.title) } ?? false) }
        let remembered = links.first { memory.lastMentionedCustomers.contains($0.contactID) }
        guard let moment = named ?? remembered ?? links.first, let entry = NurturePolicy.deepRead(moment) else {
            return reply("告诉我文章标题，或者是哪位客户转的，我再去找。")
        }
        remember([moment.target])
        memory.lastMentionedPost = moment.id
        let summary = moment.article?.readableBody == nil ? "保留了 \(moment.name) 的标题和配文。" : "读过 \(moment.name) 转的文章，记下值得聊的地方。"
        let response = SokerEngineResponse(entry.text, trace: entry.trace, mood: .curious, pill: moment.article?.readableBody == nil ? "看到配文了" : "长文看完了",
                                           activity: .init(category: "微信养客 · 深读", summary: summary),
                                           suggestions: moment.sensitive ? [] : ["给\(moment.name)拟评论"])
        return plan(response, operation: .read(moment))
    }

    func reply(_ message: String, operation: LocalConversationPlan.Operation = .reply,
               mood: MascotMood? = nil) -> LocalConversationPlan {
        plan(.init(message, mood: mood), operation: operation)
    }

    func plan(_ response: SokerEngineResponse, operation: LocalConversationPlan.Operation) -> LocalConversationPlan {
        .init(response: response, operation: operation, memory: memory)
    }

    mutating func remember(_ targets: [InteractionTarget]) {
        memory.lastMentionedCustomers = targets.map(identity)
        memory.lastMentionedPost = targets.count == 1 ? context.moments.first { $0.target.id == targets[0].id }?.id : nil
    }

    func identity(of target: InteractionTarget) -> String { target.customerID ?? target.id }

    func rememberedTargets(for kind: ActionKind) -> [InteractionTarget] {
        if tab == .acquisition {
            return context.leads.filter { memory.lastMentionedCustomers.contains($0.id) }
                .map { .init(id: $0.id, name: $0.name, tab: .acquisition) }
        }
        return context.directory.filter { memory.lastMentionedCustomers.contains($0.id) }
            .map { target(for: $0, kind: kind) }
    }

    func conversationTargets(for kind: ActionKind) -> [InteractionTarget] {
        let remembered = rememberedTargets(for: kind)
        guard remembered.isEmpty,
              let previous = input.conversationHistory.last(where: { $0.role == .assistant }), previous.report == nil
        else { return remembered }
        return namedTargets(previous.text, for: kind)
    }

    func leadAliases(_ lead: Lead) -> [String] {
        let full = lead.name.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        let short = full.components(separatedBy: CharacterSet(charactersIn: "-做")).first ?? full
        return full == short ? [full] : [full, short]
    }

    func namedTargets(_ text: String, for kind: ActionKind) -> [InteractionTarget] {
        if tab == .acquisition {
            return context.leads.filter { lead in leadAliases(lead).contains { text.contains($0) } }
                .map { .init(id: $0.id, name: $0.name, tab: .acquisition) }
        }
        return context.contacts(mentionedIn: text).map { target(for: $0, kind: kind) }
    }

    func target(for person: Contact, kind: ActionKind) -> InteractionTarget {
        let moments = context.moments.filter { $0.contactID == person.id }.sorted { $0.hoursAgo < $1.hoursAgo }
        if let selected = moments.first(where: { moment in
            (text.containsAny(["删", "照片"]) && !moment.visible) ||
            (text.containsAny(["生病", "严肃"]) && moment.sensitive)
        }) { return selected.target }
        if let featured = context.reportTargets.first(where: { $0.customerID == person.id }),
           let post = moments.first(where: { $0.target.id == featured.id && $0.visible }),
           kind == .comment || (kind == .like && post.signal != .reply) { return post.target }
        let latest = moments.first {
            $0.visible && $0.level != .discard && (kind != .like || $0.signal != .reply)
        }
        if let latest, kind != .directMessage || latest.sensitive || latest.id == "zhao-reply" || (context.localPractice && latest.postedAt != nil) {
            return latest.target
        }
        return .init(id: "dm:" + person.id, name: person.displayName, tab: .nurture, customerID: person.id)
    }

    func reportLikes() -> [InteractionTarget] {
        if tab == .acquisition {
            let mentioned = rememberedTargets(for: .like)
            return mentioned.isEmpty ? context.leads.map { .init(id: $0.id, name: $0.name, tab: .acquisition) } : mentioned
        }
        let targets = context.reportTargets.compactMap { target -> InteractionTarget? in
            if let moment = context.moments.first(where: { $0.target.id == target.id }) {
                if moment.signal != .reply { return moment.target }
            }
            guard let contact = context.directory.first(where: {
                $0.id == target.customerID || $0.displayName == target.name
            }) else { return nil }
            let alternate = self.target(for: contact, kind: .like)
            return alternate.id.hasPrefix("dm:") ? nil : alternate
        }
        return targets.isEmpty ? rememberedTargets(for: .like).filter { !$0.id.hasPrefix("dm:") } : targets
    }

    func isAmbiguous(_ candidates: [InteractionTarget]) -> Bool {
        guard candidates.count > 1 else { return false }
        let contacts = context.directory.filter { contact in candidates.contains { identity(of: $0) == contact.id } }
        return Dictionary(grouping: contacts, by: \.name).values.contains { $0.count > 1 }
    }

    func hasNamedLikeRequest() -> Bool {
        guard let name = text.firstMatch(#"给(.+?)(?:点(?:一?下|一?个)?赞|点赞)"#).first else { return false }
        return !name.containsAny(["他", "她", "它", "这几", "这条", "那条", "这篇", "这段", "相关内容", "上面", "刚才", "这位", "大家", "这些", "都", "早报", "我"])
    }

    func unique(_ values: [InteractionTarget]) -> [InteractionTarget] {
        var seen = Set<String>()
        return values.filter { seen.insert($0.id).inserted }
    }

    func confirmation(_ text: String) -> (index: Int, edit: Bool)? {
        let patterns = [
            #"^(?:(?:好|可以)[，,]?)?(?:帮我)?发送?第?([123一二三])(?:(?:句|条))?(?:吧)?$"#,
            #"^(?:就|选)第?([123一二三])(?:句|条)(?:吧)?$"#,
            #"^第([123一二三])(?:句|条)[，,]?发(?:出去|吧)?$"#
        ]
        let edit = text.firstMatch(#"^第([123一二三])(?:句|条)(?:改短点|改短一点|再短点|改短|短一点|再随意点|口语一点)(?:再)?发(?:出去|吧)?$"#).first
        if text.hasPrefix("就") || text.hasPrefix("选") {
            let preceding = input.conversationHistory.last { $0.role == .assistant }
            guard let draft = context.pendingDraft, preceding?.text == draft.message.text else { return nil }
        }
        let token = edit ?? patterns.lazy.compactMap { text.firstMatch($0).first }.first
        guard let token, let index = draftIndex(token) else { return nil }
        return (index, edit != nil)
    }

    func draftIndex(_ token: String) -> Int? {
        ["1": 0, "一": 0, "2": 1, "二": 1, "3": 2, "三": 2][token]
    }

    func rewrite(_ draft: DraftSet, with text: String) -> DraftSet {
        let index = text.firstMatch(#"第?\s*([123一二三])\s*(?:句|条)"#).first.flatMap(draftIndex)
        let shorter = text.containsAny(["短", "简洁", "干练"])
        let replacement = text.firstMatch(#"把(.+?)改成([^，。！？]+)"#)
        let options = draft.options.enumerated().map { offset, option in
            guard index == nil || index == offset else { return option }
            var line = option.text
            if let old = replacement[safe: 0], let new = replacement[safe: 1], line.contains(old) {
                line = line.replacingOccurrences(of: old, with: new)
            } else if shorter {
                let fragments = line.components(separatedBy: CharacterSet(charactersIn: "，。？！"))
                if let short = fragments.first(where: { $0.count >= 15 && $0.count < line.count }) {
                    line = short + (line.hasSuffix("？") ? "？" : "。")
                } else {
                    line = line.replacingOccurrences(of: "可以", with: "")
                        .replacingOccurrences(of: "一下", with: "")
                        .replacingOccurrences(of: "看完也觉得", with: "感觉")
                        .replacingOccurrences(of: "顺路", with: "")
                }
            } else {
                line = line.replacingOccurrences(of: "您好", with: "好")
                    .replacingOccurrences(of: "您", with: "你")
                    .replacingOccurrences(of: "方便吗", with: "有空吗")
                if line.hasSuffix("？") && !line.hasSuffix("呀？") {
                    line = String(line.dropLast()) + "呀？"
                } else if line.hasSuffix("。") {
                    line = String(line.dropLast()) + "呢。"
                }
            }
            if !(15...42).contains(line.count) { line = option.text }
            return DraftOption(style: option.style, text: line)
        }
        return .init(target: draft.target, kind: draft.kind, options: options)
    }

}

extension String {
    var condensed: String { filter { !$0.isWhitespace } }

    func containsAny(_ values: [String]) -> Bool { values.contains { contains($0) } }

    func firstMatch(_ pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: self, range: NSRange(startIndex..., in: self)) else { return [] }
        return (1..<match.numberOfRanges).compactMap { index in
            Range(match.range(at: index), in: self).map { String(self[$0]) }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
