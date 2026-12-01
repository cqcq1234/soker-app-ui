import Foundation

struct LocalSmartMockEngine: SokerEngineProtocol {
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
        let compact = text.condensed.trimmingCharacters(in: CharacterSet(charactersIn: "。！!"))
        if text.containsAny(["别发", "先不发", "不要发", "取消草稿", "算了"]) {
            memory.pendingIntent = nil
            return reply("好，这次先放着。", operation: .clearDraft)
        }
        if text.containsAny(["别点", "不点", "不要点", "别给", "先不用"]) {
            memory.pendingIntent = nil
            return reply("好，这次先放着。")
        }
        if let choice = confirmation(compact) {
            memory.pendingIntent = nil
            return send(choice.index, edit: choice.edit)
        }
        if let pending = context.pendingDraft, text.containsAny(["随意", "改短", "简短", "短点", "客气", "口语", "换种", "改成", "干练"]) {
            return draftPlan(rewrite(pending, with: text), isRewrite: true)
        }
        if let pending = memory.pendingIntent, case .reminder = pending, !text.contains("提醒"), DailyTime.parse(text) != nil {
            return continueIntent(pending)
        }
        if text.containsAny(["提醒我", "建个任务", "新建任务", "帮我记下"]) || tab == .tasks {
            return task(text)
        }
        if tab == .acquisition && text.containsAny(["已加微信", "加了微信", "微信加上了", "转到养客", "转入养客"]) {
            return transfer()
        }
        if tab == .nurture && text.containsAny(["点赞", "点个赞", "点个讚", "点一下赞", "点一个赞", "都点个"]) {
            let named = namedTargets(text, for: .like)
            let singular = text.firstMatch(#"给[他她]点"#).isEmpty == false
            if singular && named.isEmpty {
                let remembered = rememberedTargets(for: .like)
                return like(named: remembered.count == 1 ? remembered : [], allowReport: false)
            }
            return like(named: named, allowReport: !hasNamedLikeRequest())
        }
        if text.containsAny(["拟", "写句", "评论", "私信", "聊两句", "聊聊", "回一句", "怎么回", "接话", "破冰", "给他发"]) {
            let kind: ActionKind = text.contains("私信") || (tab == .acquisition && !text.contains("评论")) ? .directMessage : .comment
            var named = namedTargets(text, for: kind)
            if named.isEmpty, text.containsAny(["给他", "给她", "这条", "同一个"]) {
                named = rememberedTargets(for: kind)
            }
            return prepareDraft(named: named, kind: kind)
        }
        if tab == .nurture && text.containsAny(["早报", "扫一遍", "今天谁", "看看朋友圈"]) {
            memory.pendingIntent = nil
            return reply("我把今天值得留意的动态理一下。", operation: .report)
        }
        if tab == .nurture && text.containsAny(["长文", "文章", "正文", "深读", "读一下"]) {
            memory.pendingIntent = nil
            return article()
        }
        if let pending = memory.pendingIntent { return continueIntent(pending) }
        if tab == .acquisition && text.containsAny(["找", "线索", "抖音", "制造", "七座", "扫", "筛", "查"]) {
            return reply("我去看看相关的留言和主页。", operation: .search(text))
        }

        let named = namedTargets(text, for: .directMessage)
        if named.count == 1 { remember(named) }
        return reply("想看哪位客户的近况，或者想先拟一句接话？告诉我名字就好。", operation: .remoteReply)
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
                                           activity: .init(category: "微信养客 · 点赞", summary: names.joined(separator: "、")),
                                           action: .init(type: .executeLike, targets: names))
        return plan(response, operation: .like(targets))
    }

    mutating func prepareDraft(named: [InteractionTarget], kind: ActionKind) -> LocalConversationPlan {
        guard let target = named.first, named.count == 1 else {
            if !named.isEmpty {
                memory.pendingIntent = .draft(kind, candidateIDs: named.map(identity))
                let names = named.map(\.name).joined(separator: "、")
                return reply("我找到了 \(names)。带上备注说是哪一位，我再替你写。", operation: .clearDraft)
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
        let options = LocalFixtures.draftOptions(target: target, kind: channel)
        return draftPlan(.init(target: target, kind: channel, options: options), isRewrite: false)
    }

    func draftPlan(_ draft: DraftSet, isRewrite: Bool) -> LocalConversationPlan {
        let entry = draft.message
        var response = SokerEngineResponse(entry.text, trace: entry.trace, mood: .curious, pill: "三句写好了",
                                           activity: .init(category: "\(tab == .acquisition ? "抖音获客" : "微信养客") · 拟稿",
                                                           summary: "给 \(draft.target.name) 备了三句\(draft.kind.title)。"))
        response.draftOptions = draft.options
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

    func article() -> LocalConversationPlan {
        let links = context.moments.filter { $0.article != nil && $0.visible }
        let named = links.first { text.contains($0.name) || ($0.article.map { text.contains($0.title) } ?? false) }
        let remembered = links.first { memory.lastMentionedCustomers.contains($0.contactID) }
        guard let moment = named ?? remembered ?? links.first, let entry = NurturePolicy.deepRead(moment) else {
            return reply("告诉我文章标题，或者是哪位客户转的，我再去找。")
        }
        let summary = moment.article?.body == nil ? "保留了 \(moment.name) 的标题和配文。" : "读过 \(moment.name) 转的文章，记下值得聊的地方。"
        let response = SokerEngineResponse(entry.text, trace: entry.trace, mood: .curious, pill: "长文看完了",
                                           activity: .init(category: "微信养客 · 深读", summary: summary))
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
        let exact = context.directory.filter { text.contains($0.displayName) || text.contains($0.handle) }
        let named = context.directory.filter { contact in
            text.contains(contact.name) && !exact.contains { $0.name == contact.name }
        }
        return (exact + named).map { target(for: $0, kind: kind) }
    }

    func target(for person: Contact, kind: ActionKind) -> InteractionTarget {
        let moments = context.moments.filter { $0.contactID == person.id }.sorted { $0.hoursAgo < $1.hoursAgo }
        if let selected = moments.first(where: { moment in
            (text.containsAny(["删", "照片"]) && !moment.visible) ||
            (text.containsAny(["生病", "严肃"]) && moment.sensitive)
        }) { return selected.target }
        let latest = moments.first {
            $0.visible && $0.level != .discard && (kind != .like || $0.signal != .reply)
        }
        if let latest, kind != .directMessage || latest.sensitive || latest.id == "zhao-reply" {
            return latest.target
        }
        return .init(id: "dm:" + person.id, name: person.displayName, tab: .nurture, customerID: person.id)
    }

    func reportLikes() -> [InteractionTarget] {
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
        return !name.containsAny(["他们", "她们", "这几位", "这几条", "大家", "都", "早报", "我"])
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
