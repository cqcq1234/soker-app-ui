import Foundation

extension SokerStore {
    static var douyinInvitation: String {
        """
        连上抖音后，我会在相关视频的评论区找真正有需求的人，附上对方原话和主页里能核对的线索。

        回我 **“连接抖音”** 就可以开始。
        """
    }

    func submit(_ raw: String, on tab: SokerTab, selectedMomentID: String? = nil) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, data.signedIn else { return }
        if engine is RemoteLLMEngine || requiresConfiguredModel {
            let stream: SokerTab = tab == .tasks ? .nurture : tab
            if tab == .tasks { select(stream) }
            let user = ChatEntry.user(text)
            append(user, to: stream)
            let slot = reserveReply(after: user, on: stream)
            guard engine != nil else { tell("这台手机还没连上对话服务，配置好就能继续。", in: stream, replyID: slot); return }
            data.proactive?.acknowledge()
            modelQueue.append(ModelTurn(user: user, tab: stream, replyID: slot, momentID: selectedMomentID))
            drainModelQueue(on: stream)
            return
        }
        if tab == .tasks, LocalSmartMockEngine.isQuestion(text) {
            select(.nurture)
            submit(text, on: .nurture)
            return
        }
        data.proactive?.acknowledge()
        let history = entries(for: tab)
        let user = ChatEntry.user(text)
        append(user, to: tab)
        let replyID = tab == .tasks ? nil : reserveReply(after: user, on: tab)
        if tab == .nurture, text.condensed == "重新翻看", isLiveChannel {
            discardReply(replyID, on: tab)
            retryFirstLook()
            return
        }
        if tab == .nurture, handleNurtureSettings(text, replyID: replyID) { return }
        if tab == .acquisition, !data.douyinAuthorized, ["连接抖音", "授权抖音", "同意授权"].contains(text.condensed) {
            authorizeDouyin(replyID: replyID)
            return
        }
        var memory = data.conversations?[tab] ?? ConversationMemory()
        if tab == .nurture, memory.lastMentionedCustomers.isEmpty, let id = conversationCustomerID {
            memory.lastMentionedCustomers = [id]
        }
        var command = text
        if tab == .nurture, let shared = recordPracticePost(text) {
            memory.lastMentionedCustomers = [shared.post.contactID]
            memory.lastMentionedPost = shared.post.id
            if shared.followUp.isEmpty {
                var conversations = data.conversations ?? [:]
                conversations[tab] = memory
                data.conversations = conversations
                let note = shared.post.sensitive ? "这条近况我记住了，方便时可以轻声问候。" :
                    "记下了**\(shared.post.name)**的这条动态。要点个赞，还是先拟几句评论？"
                showEngineResponse(.init(note, suggestions: shared.post.sensitive ? [] : ["给这条点个赞", "给这条拟评论"]), on: tab, replyID: replyID)
                return
            }
            command = shared.followUp
        }
        let moments = tab == .nurture ? visibleMoments() : []
        let directory = tab == .acquisition ? conversationDirectory : nurtureDirectory
        let previewLeads = service is LocalSokerService && !data.douyinAuthorized && data.leads.isEmpty
        let leads = previewLeads ? LocalFixtures.leads : activeLeads
        let input = SokerEngineInput(
            userText: command, conversationHistory: history, currentTab: tab, customers: watchedPeople,
            tasks: data.tasks, toneStyle: data.tone,
            context: .init(memory: memory, pendingBatch: tab == .nurture ? data.pendingBatch : nil,
                           latestReport: entries(for: .nurture).last(where: { $0.report != nil })?.report, pendingDraft: data.pendingDrafts[tab],
                           hasConfirmedDraft: lastConfirmedDraft[tab] != nil,
                           directory: directory, leads: leads, moments: moments,
                           reportTargets: contextualReportTargets(history: history, moments: moments),
                           selectedMomentID: selectedMomentID, localPractice: service is LocalSokerService, now: now())
        )
        let plan = localEngine.plan(for: input)
        if tab == .acquisition && !data.douyinAuthorized {
            switch plan.operation {
            case .reply, .remoteReply, .clearDraft, .task: break
            default:
                if service is LocalSokerService {
                    data.douyinAuthorized = true
                    if previewLeads { data.leads = leads }
                    break
                }
                showEngineResponse(.init(Self.douyinInvitation), on: tab, replyID: replyID)
                return
            }
        }
        guard work[tab] == nil else {
            if case .remoteReply = plan.operation, let replyID, let engine {
                answerWhileWorking(input, replyID: replyID, engine: engine)
            } else if data.pendingDrafts[tab] == nil, lastConfirmedDraft[tab] != nil, text.condensed.hasPrefix("发") {
                showEngineResponse(.init("刚才那次已经收到了。这次先不重复发。"), on: tab, replyID: replyID)
            } else {
                showEngineResponse(.init("我手上这件还在做。等它结束，再接你这句。"), on: tab, replyID: replyID)
            }
            return
        }
        var conversations = data.conversations ?? [:]
        conversations[tab] = plan.memory
        data.conversations = conversations
        apply(plan, input: input, replyID: replyID)
    }

    func likedMoment(_ id: String) -> Bool {
        let targetID = visibleMoments().first { $0.id == id }?.target.id ?? id
        return data.receipts.values.contains { $0.target.id == targetID && $0.kind == .like }
    }

    func interactionEcho(for moment: Moment) -> String? {
        guard !moment.sensitive else { return nil }
        let history = visibleMoments().filter {
            $0.contactID == moment.contactID && $0.visible && !$0.sensitive && $0.hoursAgo <= 24 &&
                ($0.signal == .like || ($0.signal == .reply && $0.interactionID != nil))
        }
        guard let reaction = history.min(by: { $0.hoursAgo < $1.hoursAgo }) else { return nil }
        let reactedAt = now().addingTimeInterval(-reaction.hoursAgo * 3600)
        guard data.receipts.values.contains(where: {
            $0.target.customerID == moment.contactID && $0.date <= reactedAt &&
                reactedAt.timeIntervalSince($0.date) <= 7 * 24 * 3600 &&
                (reaction.interactionID == nil || reaction.interactionID == $0.target.id)
        }) else { return nil }
        return reaction.signal == .like ? "你上次互动后，这位客户也给你点了个赞。" : "你上次互动后，这位客户也回了你。"
    }

    func cardLikeLabel(_ id: String) -> String? {
        if likedMoment(id) { return "✓ 已点赞" }
        let targetID = visibleMoments().first { $0.id == id }?.target.id ?? id
        if cardLikeActive?.id == targetID { return "正在点赞…" }
        if cardLikeQueue.contains(where: { $0.id == targetID }) { return "排队中…" }
        return nil
    }

    func likeReportMoments(_ ids: [String], on tab: SokerTab) {
        guard data.signedIn, tab == .nurture, canUseWeChat() else { return }
        let existing = Set(cardLikeQueue.map(\.id) + [cardLikeActive?.id].compactMap { $0 })
        let targets = ids.compactMap { eligibleEditorialMoment($0)?.target }.filter { !existing.contains($0.id) && !likedMoment($0.id) }
        var seen = Set<String>()
        cardLikeQueue += targets.filter { seen.insert($0.id).inserted }
        guard !cardLikeQueue.isEmpty else { return }
        cardLikeTotal = cardLikeCompleted + cardLikeQueue.count + (cardLikeActive == nil ? 0 : 1)
        guard cardLikeTask == nil else { return }
        cardLikeCompleted = 0
        cardLikeTotal = cardLikeQueue.count
        cardLikeProgress = 0
        cardLikeTask = Task { [weak self] in await self?.runCardLikes() }
    }

    private func runCardLikes() async {
        var sent: [String] = []
        var failed: [String] = []
        while !Task.isCancelled {
            while !cardLikeQueue.isEmpty {
                let target = cardLikeQueue.removeFirst()
                cardLikeActive = target
                try? await Task.sleep(for: .milliseconds(850 + cardLikeCompleted % 3 * 300))
                guard !Task.isCancelled else { return }
                let outcome = await performEditorialInteraction(target, kind: .like)
                guard !Task.isCancelled else { return }
                if outcome == .delivered || outcome == .duplicate { sent.append(target.name) }
                else { failed.append(target.name) }
                cardLikeCompleted += 1
                cardLikeActive = nil
                cardLikeProgress = Double(cardLikeCompleted) / Double(max(1, cardLikeTotal))
            }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            if cardLikeQueue.isEmpty { break }
        }
        let names = sent.joined(separator: "、")
        var lines = sent.isEmpty ? [] : ["✓ 已给\(names)点好赞。"]
        if !failed.isEmpty { lines.append("\(failed.joined(separator: "、"))的动态这次没点上。") }
        if !lines.isEmpty { appendEditorialReceipt(lines.joined(separator: "\n")) }
        cardLikeProgress = nil
        cardLikeTask = nil
        cardLikeCompleted = 0
        cardLikeTotal = 0
    }

    func eligibleEditorialMoment(_ id: String) -> Moment? {
        visibleMoments().first {
            ($0.id == id || $0.target.id == id) && $0.visible && !$0.sensitive && $0.level != .discard && $0.signal != .reply
        }
    }

    private func performEditorialInteraction(_ target: InteractionTarget, kind: ActionKind, text: String? = nil) async -> InteractionReceipt.Outcome {
        guard canUseWeChat() else { return .unavailable }
        if kind != .directMessage, eligibleEditorialMoment(target.id) == nil { return .unavailable }
        if let remote = await liveInteraction(target, kind: kind, text: text) {
            if remote == .delivered { log("微信养客 · " + kind.title, target.name + " · " + (text ?? "已点赞")) }
            return remote
        }
        return deliver(target, kind: kind, text: text)
    }

    func appendEditorialReceipt(_ text: String) {
        var entry = ChatEntry.assistant(text)
        entry.renderMode = .receipt
        entry.silentlyAppended = true
        append(entry, to: .nurture)
    }

    func showOfflineBrief(replyID: UUID? = nil, on tab: SokerTab = .nurture) {
        let overnight = data.weChat.disconnectedAt.map { $0 < DailyTime.calendar.startOfDay(for: now()) } ?? false
        let text = overnight ? "昨晚微信断开了，没看到新动态。连上之后，我再接着看。" :
            "微信连接断开，最近的朋友圈还没看全。重新连接后，我再接着看。"
        var layout = ReportLayout(overview: text, sections: [], adNote: nil, closing: "")
        layout.scene = .offline
        var response = SokerEngineResponse(text)
        response.renderMode = .offline
        showEngineResponse(response, on: tab, replyID: replyID, report: layout)
    }

    func showWeeklyBrief(replyID: UUID? = nil, on tab: SokerTab = .nurture) {
        let date = now()
        let week = DailyTime.calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let names = Set(data.receipts.values.filter { $0.date >= week && $0.date <= date }.map(\.target.name)).sorted()
        let text = names.isEmpty ? "这周没有需要特意回顾的互动。周末安心忙自己的事，有新动静我再来叫你。" :
            "这周和\(names.joined(separator: "、"))有过轻松互动。下次碰面，有话头就自然接上。"
        var layout = ReportLayout(overview: text, sections: [], adNote: nil, closing: "")
        layout.scene = .weekly
        var response = SokerEngineResponse(text)
        response.renderMode = .weekly
        showEngineResponse(response, on: tab, replyID: replyID, report: layout)
    }

    func processEditorialSchedule() {
        let date = now()
        let calendar = DailyTime.calendar
        if let since = data.weChat.disconnectedAt, let due = data.reportTime.onDay(of: date), date >= due, since < due,
           since <= calendar.startOfDay(for: date),
           data.lastOfflineBrief.map({ !calendar.isDate($0, inSameDayAs: date) }) ?? true {
            data.lastOfflineBrief = date
            showOfflineBrief()
        }
        if data.weeklySummaryEnabled == true, data.weChat.phase == .active,
           data.weChat.disconnectedAt == nil, calendar.component(.weekday, from: date) == 6,
           calendar.component(.hour, from: date) == 17,
           data.lastWeeklySummary.map({ !calendar.isDate($0, inSameDayAs: date) }) ?? true {
            data.lastWeeklySummary = date
            showWeeklyBrief()
        }
    }

    func drainModelQueue(on tab: SokerTab) {
        guard work[tab] == nil, let remote = engine as? RemoteLLMEngine,
              let index = modelQueue.firstIndex(where: { $0.tab == tab }) else { return }
        let turn = modelQueue.remove(at: index)
        let history = Array(entries(for: tab).prefix { $0.id != turn.user.id })
        let nurtureHistory = tab == .nurture ? history : entries(for: .nurture)
        let reports = nurtureHistory.compactMap(\.report).filter { $0.presentation != .offline && $0.presentation != .weekly }
        let moments = visibleMoments()
        let daily = reports.last { $0.presentation == .rich }
        let scope = daily?.momentIDs.compactMap { id in moments.first { $0.id == id && !$0.sensitive }?.target }
        let input = SokerEngineInput(userText: turn.user.text, conversationHistory: history, currentTab: tab,
            customers: watchedPeople, tasks: data.tasks, toneStyle: data.tone,
            context: .init(memory: data.conversations?[tab] ?? .init(), pendingBatch: tab == .nurture ? data.pendingBatch : nil,
                           dailyReport: daily, latestReport: reports.last, pendingDraft: data.pendingDrafts[tab],
                           directory: conversationDirectory, leads: activeLeads, moments: moments,
                           reportTargets: scope ?? contextualReportTargets(history: nurtureHistory, moments: moments),
                           selectedMomentID: turn.momentID, draftTonePreference: data.draftTonePreference,
                           weChatDisconnected: data.weChat.disconnectedAt != nil || data.weChat.phase.isOffline,
                           localPractice: !isLiveChannel, now: now()))
        playWork(.think, on: tab, duration: min(workSeconds, 0.8), celebrate: false, replyID: turn.replyID,
                 acknowledgement: "我看看上下文。", prepare: { await remote.respond(to: input) }) { [weak self] answer in
            self?.renderModelTurn(answer, input: input, replyID: turn.replyID)
        }
    }

    private func renderModelTurn(_ answer: SokerEngineResponse, input: SokerEngineInput, replyID: UUID) {
        let tab = input.currentTab
        var result = answer
        // Generated copy cannot create a receipt or an activity log by itself.
        result.activityLog = nil
        result.renderMode = answer.renderMode ?? .plain
        let mode = result.renderMode ?? .plain
        func plain(_ text: String? = nil) {
            result.renderMode = .plain
            result.pendingAction = .init(type: .none)
            if let text { result.replyMarkdown = text }
            showEngineResponse(result, on: tab, replyID: replyID)
        }
        if answer.nativeIntent == "meeting_note",
           let id = answer.selectedIDs?.first, input.context.directory.contains(where: { $0.id == id }) {
            meetingCustomerID = id
            plain()
            return
        }
        if answer.nativeIntent == "weekly_summary_on" || answer.nativeIntent == "weekly_summary_off" {
            let enabled = answer.nativeIntent == "weekly_summary_on"
            data.weeklySummaryEnabled = enabled
            plain(enabled ? "好，周五傍晚给你留一份温度小结。" : "好，先停掉周五的温度小结。")
            return
        }
        if answer.nativeIntent == "settings", handleNurtureSettings(input.userText, replyID: replyID) { return }
        if answer.nativeIntent == "share_post", !isLiveChannel, let shared = recordPracticePost(input.userText) {
            var memory = data.conversations ?? [:]
            memory[tab, default: .init()].lastMentionedPost = shared.post.id
            memory[tab, default: .init()].lastMentionedCustomers = [shared.post.contactID]
            data.conversations = memory
            plain()
            return
        }
        let visible = input.context.moments.filter { $0.visible && $0.level != .discard }
        func post(_ id: String) -> Moment? {
            visible.first { $0.id == id } ?? visible.first { $0.target.id == id }
        }
        if let scene = mode.scene {
            if scene == .offline || (input.context.weChatDisconnected && scene != .weekly) {
                showOfflineBrief(replyID: replyID, on: tab)
                return
            }
            if scene == .weekly {
                showWeeklyBrief(replyID: replyID, on: tab)
                return
            }
            guard let paper = answer.brief else { plain(); return }
            var reported = Set<String>()
            let sections: [ReportSection] = paper.items.compactMap { item in
                guard let moment = post(item.id), reported.insert(moment.contactID).inserted else { return nil }
                let evidence = moment.card
                var card = ReportCard(id: moment.id, title: moment.name, context: evidence.context,
                    quote: evidence.quote, fact: ChannelMarkdown.evidence(item.analysis) ?? evidence.displayFact,
                    advice: ChannelMarkdown.evidence(item.advice) ?? evidence.advice, article: evidence.article,
                    headline: ChannelMarkdown.evidence(item.headline) ?? evidence.headline,
                    timeLabel: moment.reportTimeLabel(at: input.context.now), isImportant: input.customers.contains { $0.id == moment.contactID && $0.focused })
                card.analysisParagraphs = item.analysis_paragraphs?.prefix(2).compactMap { paragraph in
                    let copy = ChannelMarkdown.clean(paragraph)
                    return !copy.isEmpty && ChannelMarkdown.allows(copy) ? copy : nil
                }
                card.followUp = ChannelMarkdown.evidence(item.follow_up) ?? evidence.followUp
                card.photoURLs = evidence.photoURLs
                card.photoLabels = evidence.photoLabels
                card.photoAssets = evidence.photoAssets
                card.sensitive = evidence.sensitive
                card.customerID = moment.contactID
                card.interactionEcho = interactionEcho(for: moment)
                if moment.sensitive {
                    card = moment.card
                    card.timeLabel = moment.reportTimeLabel(at: input.context.now)
                }
                let heading = scene == .quiet || (scene == .rich && moment.level == .light) ? "顺带一乐" :
                    card.isImportant == true || scene == .vip ? "重点先看" : "顺手推进"
                return .init(title: heading, cards: [card])
            }
            var layout = ReportLayout(overview: ChannelMarkdown.evidence(paper.overview) ?? result.replyMarkdown, sections: scene == .single || scene == .vip ? Array(sections.prefix(1)) : sections,
                                      adNote: nil, closing: "")
            layout.scene = scene
            layout.editorialFooter = ChannelMarkdown.evidence(paper.footer)
            if scene == .vip, let id = sections.first?.cards.first?.id, let customer = post(id)?.contactID {
                layout.relatedTask = input.tasks.first { $0.customerID == customer && $0.status == .active }?.title
            }
            if scene == .rich {
                layout.fuseSharedArticles()
                let count = layout.sections.filter { $0.title != "顺带一乐" }.flatMap(\.cards).count
                let scanned = Set(input.context.moments.filter { $0.visible && $0.hoursAgo <= 24 }.map(\.contactID)).count
                let skipped = input.context.moments.filter { $0.visible && $0.hoursAgo <= 24 && $0.signal == .advertising }.count
                result.trace = .init(summary: "已看 \(scanned) 位客户动态 · 直展前 \(min(4, count)) 位 · 跳过 \(skipped) 条硬广",
                                     steps: answer.trace?.steps ?? ["优先看重点客户和需要及时回应的动态。", "把轻松近况留在点赞区。"])
            }
            result.replyMarkdown = layout.markdown
            showEngineResponse(result, on: tab, replyID: replyID, report: layout)
            return
        }
        if mode == .draft {
            if let lines = answer.batchDrafts, !lines.isEmpty {
                let drafts = lines.compactMap { line -> BatchComment? in
                    guard let moment = post(line.id), !moment.sensitive, let copy = ChannelMarkdown.evidence(line.text),
                          !copy.contains(where: \.isNewline) else { return nil }
                    return .init(target: moment.target, context: moment.shortAction, text: copy)
                }
                guard drafts.count == lines.count, Set(drafts.map(\.target.customerID)).count == drafts.count else { plain(); return }
                data.pendingDrafts[tab] = nil
                data.pendingBatch = drafts
                result.replyMarkdown = BatchComment.response(drafts).replyMarkdown
            } else if let id = answer.draftTargetID, let options = answer.draftOptions, options.count == 3 {
                let candidate = post(id)?.target ?? input.context.leads.first(where: { $0.id == id }).map {
                    InteractionTarget(id: $0.id, name: $0.name, tab: .acquisition)
                } ?? input.context.directory.first(where: { $0.id == id && answer.draftKind == .directMessage }).map {
                    InteractionTarget(id: "dm:" + id, name: $0.displayName, tab: tab, customerID: id)
                }
                guard let target = candidate, !target.isSensitive, options.allSatisfy({ ChannelMarkdown.evidence($0.text) != nil }),
                      Set(options.map(\.text)).count == 3 else { plain(); return }
                let draft = DraftSet(target: target, kind: answer.draftKind ?? .comment, options: options)
                data.pendingBatch = nil
                data.pendingDrafts[tab] = draft
                lastConfirmedDraft[tab] = nil
                result.replyMarkdown = draft.message.text
            } else { plain(); return }
            showEngineResponse(result, on: tab, replyID: replyID)
            return
        }
        guard mode == .receipt else { plain(); return }
        let operation: LocalConversationPlan.Operation
        switch answer.pendingAction.type {
        case .executeComment:
            if let pending = data.pendingBatch, !pending.isEmpty,
               let subset = BatchComment.selection(input.userText, from: pending),
               Set(answer.selectedIDs ?? []) == Set(subset.map(\.target.id)), canUseWeChat(replyID: replyID) {
                sendBatch(subset, input: input, replyID: replyID, modelResponse: result)
                return
            }
            let consent = localEngine.plan(for: input)
            guard case .send = consent.operation else { plain("评论还留在草稿里。选好哪句，告诉我再发。"); return }
            operation = consent.operation
        case .executeLike:
            guard !LocalSmartMockEngine.isQuestion(input.userText) || input.userText.containsAny(["帮我", "替我", "请给"]),
                  !input.userText.containsAny(["不要", "先别", "别点", "不用点", "不点赞"]) else { plain("这次先不点赞。"); return }
            let ids = answer.selectedIDs ?? answer.pendingAction.targets
            let targets = ids.compactMap { post($0) }.filter { !$0.sensitive && $0.signal != .reply }.map(\.target)
            guard !targets.isEmpty else { plain("这次没有找到可以点赞的动态。"); return }
            operation = .like(targets)
        case .createTask:
            operation = .task(answer.pendingAction.taskTitle ?? input.userText)
        case .transferToYangke:
            let plan = localEngine.plan(for: input)
            guard case .link = plan.operation else { plain(); return }
            operation = plan.operation
        case .none:
            if answer.nativeIntent == "search_leads" { searchLeads(input.userText, replyID: replyID); return }
            if answer.nativeIntent == "connect_douyin" { authorizeDouyin(replyID: replyID); return }
            plain("这次还没有执行操作。")
            return
        }
        apply(.init(response: result, operation: operation, memory: input.context.memory), input: input, replyID: replyID)
    }

    /// A read-only question has its own reply slot and need not wait for a report or an action receipt.
    private func answerWhileWorking(_ input: SokerEngineInput, replyID: UUID, engine: any SokerEngineProtocol) {
        let session = sessionID
        concurrentQuestions[replyID] = Task { [weak self] in
            let answer = await engine.respond(to: input)
            guard let self, self.sessionID == session, !Task.isCancelled else { return }
            self.concurrentQuestions[replyID] = nil
            let response = answer.pendingAction.type == .none ? answer : SokerEngineResponse("刚才没理清这句，能再说一遍吗？")
            self.finishReply(response.chatEntry, on: input.currentTab, replyID: replyID)
        }
    }

    func showEngineResponse(_ response: SokerEngineResponse, on tab: SokerTab, replyID: UUID? = nil, report: ReportLayout? = nil) {
        if !response.replyMarkdown.isEmpty {
            if tab == .tasks { announceTask(response.replyMarkdown.replacingOccurrences(of: "**", with: "")) }
            var entry = response.chatEntry
            entry.report = report
            finishReply(entry, on: tab, replyID: replyID)
        }
        if let activity = response.activityLog { log(activity.category, activity.summary) }
        if let mascot = response.mascot {
            pulse(mascot.mood, mascot.pillText.isEmpty ? nil : mascot.pillText,
                  duration: Double(max(0, min(5_000, mascot.durationMS))) / 1000)
        }
    }

    private func apply(_ plan: LocalConversationPlan, input: SokerEngineInput, replyID: UUID?) {
        let tab = input.currentTab
        let response = plan.response
        switch (response.pendingAction.type, plan.operation) {
        case (.none, .reply):
            showEngineResponse(response, on: tab, replyID: replyID)
        case (.none, .batch(let seeds)):
            guard canUseWeChat(replyID: replyID) else { return }
            think(input, fallback: response, replyID: replyID, acknowledgement: "我按每个人的动态，各写一句。") { [weak self] answer in
                guard let self else { return }
                let lines = answer.batchDrafts ?? []
                let ready = seeds.map { seed -> BatchComment in
                    var item = seed
                    if let line = lines.first(where: { $0.id == seed.target.id }) { item.text = line.text }
                    return item
                }
                self.data.pendingDrafts[tab] = nil
                self.data.pendingBatch = ready
                self.showEngineResponse(BatchComment.response(ready), on: tab, replyID: replyID)
            }
        case (.none, .sendBatch(let selected)):
            guard canUseWeChat(replyID: replyID) else { return }
            sendBatch(selected, input: input, replyID: replyID)
        case (.none, .clearDraft):
            if tab == .nurture { data.pendingBatch = nil }
            data.pendingDrafts[tab] = nil
            showEngineResponse(response, on: tab, replyID: replyID)
        case (.none, .remoteReply):
            guard engine != nil, tab != .tasks else {
                showEngineResponse(response, on: tab, replyID: replyID)
                return
            }
            think(input, fallback: response, replyID: replyID) { [weak self] answer in
                guard let self else { return }
                if tab == .nurture, let lines = answer.batchDrafts, !lines.isEmpty {
                    let drafts = lines.compactMap { line -> BatchComment? in
                        guard let post = input.context.moments.first(where: { $0.id == line.id && $0.visible && !$0.sensitive && $0.signal != .reply }),
                              let text = ChannelMarkdown.evidence(line.text), !text.contains(where: \.isNewline), text.count <= 180 else { return nil }
                        return BatchComment(target: post.target, context: post.shortAction, text: text)
                    }
                    if drafts.count == lines.count, Set(drafts.map(\.target.customerID)).count == drafts.count {
                        self.data.pendingDrafts[tab] = nil
                        self.data.pendingBatch = drafts
                        self.showEngineResponse(BatchComment.response(drafts), on: tab, replyID: replyID)
                        return
                    }
                }
                self.showEngineResponse(answer, on: tab, replyID: replyID)
            }
        case (.none, .makeDraft(let localDraft, let isRewrite)):
            if tab == .nurture { data.pendingBatch = nil }
            if tab == .nurture && !canUseWeChat(replyID: replyID) { return }
            if !isRewrite { data.pendingDrafts[tab] = nil }
            let acknowledgement = isRewrite
                ? "我把刚才那三句再顺一顺。"
                : "好，我先给 **\(localDraft.target.name)** 拟三句\(localDraft.kind.title)，你过目再决定。"
            think(input, fallback: response, replyID: replyID, acknowledgement: acknowledgement) { [weak self] answer in
                guard let self else { return }
                if tab == .nurture && !self.canUseWeChat(replyID: replyID) { return }
                if tab == .acquisition && !self.activeLeads.contains(where: { $0.id == localDraft.target.id }) {
                    self.tell("这位线索已经移出了新线索。", in: tab, replyID: replyID)
                    return
                }
                guard let options = answer.draftOptions, options.count == 3 else {
                    self.showEngineResponse(answer, on: tab, replyID: replyID)
                    return
                }
                let draft = DraftSet(target: localDraft.target, kind: localDraft.kind, options: options)
                self.data.pendingDrafts[tab] = draft
                self.lastConfirmedDraft[tab] = nil
                var final = answer
                final.replyMarkdown = draft.message.text
                final.trace = answer.trace ?? draft.message.trace
                final.suggestedReplies = ChannelMarkdown.contextualSuggestions(answer.suggestedReplies, choices: draft.suggestions)
                self.showEngineResponse(final, on: tab, replyID: replyID)
            }
        case (.executeLike, .like(let targets)):
            guard tab != .nurture || canUseWeChat(replyID: replyID) else { return }
            let names = targets.map(\.name).joined(separator: "、")
            playWork(.like, on: tab, duration: min(workSeconds, 2.5), celebrate: false, replyID: replyID,
                     acknowledgement: "好，我去给 **\(names)** 的动态点个赞。", prepare: {
                guard self.isLiveChannel else { return nil as [InteractionReceipt.Outcome]? }
                var results: [InteractionReceipt.Outcome] = []
                for target in targets where !Task.isCancelled {
                    results.append(await self.liveInteraction(target, kind: .like, text: nil) ?? .rejected)
                }
                return results
            }) { [weak self] outcomes in
                guard let self, tab != .nurture || self.canUseWeChat(replyID: replyID) else { return }
                self.completeLikes(targets, response: response, on: tab, replyID: replyID, upstream: outcomes)
            }
        case (.executeComment, .send(let draft, let index, let revised)):
            if tab == .nurture && !canUseWeChat(replyID: replyID) { return }
            let selected = draft.options[index].text
            let acknowledgement = revised
                ? "我把改好的第 \(index + 1) 句发给 **\(draft.target.name)**。"
                : "好，我去把第 \(index + 1) 句发给 **\(draft.target.name)**。"
            data.pendingDrafts[tab] = nil
            lastConfirmedDraft[tab] = draft
            playWork(.comment, on: tab, duration: min(workSeconds, 2.5), celebrate: false,
                     replyID: replyID, acknowledgement: acknowledgement, prepare: {
                await self.liveInteraction(draft.target, kind: draft.kind, text: selected)
            }) { [weak self] outcome in
                self?.completeSend(draft, index: index, response: response, on: tab, replyID: replyID, upstream: outcome)
            }
        case (.createTask, .task(let instruction)):
            var final = response
            final.replyMarkdown = addFreeformTask(instruction, recordFeedback: false)
            archiveReceipt(final, kind: .fileTask, on: tab, replyID: replyID)
        case (.transferToYangke, .link(let lead, let contact)):
            if linkLead(lead.id, to: contact, recordFeedback: false) {
                archiveReceipt(response, kind: .fileCustomer, on: tab, replyID: replyID)
            } else if rememberLead(lead.id, handle: contact.handle) {
                showEngineResponse(.init("先记下这位的微信号。等好友名单同步，我再帮你关联。"), on: tab, replyID: replyID)
            } else {
                showEngineResponse(.init("这条线索已经处理过了，可以在客户本里看看。"), on: tab, replyID: replyID)
            }
        case (.none, .remember(let lead, let handle)):
            if rememberLead(lead.id, handle: handle) {
                showEngineResponse(response, on: tab, replyID: replyID)
            } else {
                tell("这条线索已经处理过了，可以在客户本里看看。", in: tab, replyID: replyID)
            }
        case (.none, .report):
            if canUseWeChat(replyID: replyID) {
                data.pendingDrafts[tab] = nil
                startReport(.automatic, replyID: replyID)
            }
        case (.none, .read(let moment)):
            guard canUseWeChat(replyID: replyID) else { return }
            data.pendingDrafts[tab] = nil
            if moment.article?.readableBody == nil {
                playWork(.think, on: tab, celebrate: false, replyID: replyID, acknowledgement: "我去看一眼原文。") { [weak self] in self?.showEngineResponse(response, on: tab, replyID: replyID) }
            } else {
                think(input, fallback: response, replyID: replyID, acknowledgement: "我去读一下原文，再对照客户的配文。") { [weak self] answer in
                    guard let self, let article = moment.article else { return }
                    self.recordFocus(for: moment.contactID, text: article.findings.replacingOccurrences(of: "**", with: ""))
                    self.showEngineResponse(answer, on: tab, replyID: replyID)
                }
            }
        case (.none, .search(let query)):
            searchLeads(query, replyID: replyID)
        default:
            showEngineResponse(.init("这次没对上要做的事。你可以再说一遍。"), on: tab, replyID: replyID)
        }
    }

    private func think(_ input: SokerEngineInput, fallback: SokerEngineResponse,
                       replyID: UUID?, acknowledgement: String? = nil,
                       finish: @escaping @MainActor (SokerEngineResponse) -> Void) {
        let engine = self.engine
        playWork(.think, on: input.currentTab, duration: min(workSeconds, acknowledgement == nil ? 1.0 : 2.5), celebrate: false,
                 replyID: replyID, acknowledgement: acknowledgement, prepare: {
            guard let engine else { return fallback }
            let answer = await engine.respond(to: input)
            // A formatting or connection failure cannot prevent an explicitly requested local rehearsal.
            if self.service is LocalSokerService, fallback.draftOptions != nil,
               answer.pendingAction.type == .none, answer.draftOptions == nil { return fallback }
            return answer.pendingAction.type == .none ? answer : .init("刚才没能理清楚，这次先不动。可以再说一次。")
        }, finish: finish)
    }

    private func archiveReceipt(_ response: SokerEngineResponse, kind: WorkKind, on tab: SokerTab, replyID: UUID?) {
        guard let replyID, tab != .tasks else { showEngineResponse(response, on: tab, replyID: replyID); return }
        // The task/contact already exists. Persist its reply now so a cold launch can recover it.
        playWork(kind, on: tab, duration: min(2.5, workSeconds), celebrate: true, replyID: replyID,
                 acknowledgement: kind == .fileTask ? "好，我把这件事记下来。" : "好，我把原来的留言一起带到客户本。") { [weak self] in
            self?.discardReply(replyID, on: tab)
        }
        showEngineResponse(response, on: tab, replyID: replyID)
    }

    private func sendBatch(_ selected: [BatchComment], input: SokerEngineInput, replyID: UUID?, modelResponse: SokerEngineResponse? = nil) {
        let tab = input.currentTab
        playWork(.comment, on: tab, duration: min(workSeconds, 2.5), celebrate: false, replyID: replyID,
                 acknowledgement: "好，我把选中的评论逐条送过去。", prepare: {
            if modelResponse == nil, let engine = self.engine {
                let interpretation = await engine.respond(to: input)
                if let ids = interpretation.selectedIDs, Set(ids) != Set(selected.map(\.target.id)) {
                    return ([BatchComment](), selected.map(\.target.name))
                }
            }
            var sent: [BatchComment] = []
            var failed: [String] = []
            for item in selected {
                guard !Task.isCancelled, self.data.pendingBatch?.contains(item) == true,
                      self.visibleMoments().contains(where: { $0.target.id == item.target.id && $0.visible && !$0.sensitive })
                else { failed.append(item.target.name); continue }
                let remote = await self.liveInteraction(item.target, kind: .comment, text: item.text)
                let result = remote ?? self.deliver(item.target, kind: .comment, text: item.text)
                if result == .delivered {
                    sent.append(item)
                    self.data.pendingBatch?.removeAll { $0 == item }
                } else { failed.append(item.target.name) }
            }
            return (sent, failed)
        }) { [weak self] result in
            guard let self else { return }
            let (sent, failed) = result
            var paragraphs = sent.map { "**\($0.target.name)**\n> \($0.text)" }
            if !sent.isEmpty { paragraphs.insert("这 \(sent.count) 条评论已送到。", at: 0) }
            if !failed.isEmpty { paragraphs.append(failed.joined(separator: "、") + "这次没有新增发送回执。") }
            let suggestions = modelResponse?.suggestedReplies
                ?? (self.data.pendingBatch?.isEmpty == false ? ["全都按这几句发", "整体语气再随意一点"] : [])
            var receipt = SokerEngineResponse(paragraphs.joined(separator: "\n\n"), mood: sent.isEmpty ? .sweat : .celebrate,
                                              suggestions: suggestions)
            receipt.renderMode = .receipt
            self.showEngineResponse(receipt, on: tab, replyID: replyID)
        }
    }

    private func completeLikes(_ targets: [InteractionTarget], response: SokerEngineResponse, on tab: SokerTab,
                               replyID: UUID? = nil, upstream: [InteractionReceipt.Outcome]? = nil) {
        var delivered: [InteractionTarget] = []
        var outcomes: [InteractionReceipt.Outcome] = []
        for (index, target) in targets.enumerated() {
            let outcome = upstream.map { index < $0.count ? $0[index] : .rejected }
                ?? deliver(target, kind: .like, recordActivity: false)
            outcomes.append(outcome)
            if outcome == .delivered { delivered.append(target) }
        }
        guard !delivered.isEmpty else {
            let names = targets.map { "**" + $0.name + "**" }.joined(separator: "、")
            if service is LocalSokerService && outcomes.allSatisfy({ $0 == .duplicate }) {
                showEngineResponse(response.receipt(names + "的动态都已经点过赞了。", mood: .celebrate), on: tab, replyID: replyID)
                return
            }
            let text: String
            if outcomes.contains(.unavailable) { text = names + "的动态刚才没能都打开，这次没点上。" }
            else if outcomes.allSatisfy({ $0 == .duplicate }) { text = names + "的动态前面已经点过赞了。" }
            else { text = "这次没能给" + names + "点上赞。你想再试时，叫我一声就好。" }
            showEngineResponse(response.receipt(text, mood: .sweat), on: tab, replyID: replyID)
            return
        }
        var final = response
        final.renderMode = .receipt
        let names = delivered.map { "**" + $0.name + "**" }.joined(separator: "、")
        final.replyMarkdown = "已经给" + names + "这 \(delivered.count) 位点上赞了。"
        let skipped = outcomes.count - delivered.count
        if skipped > 0 {
            final.replyMarkdown += "还有 \(skipped) 条已点过或暂时点不了。"
        }
        final.activityLog = .init(category: response.activityLog?.category ?? "微信养客 · 点赞",
                                  summary: "给 \(delivered.map(\.name).joined(separator: "、")) 的动态点了赞。")
        showEngineResponse(final, on: tab, replyID: replyID)
    }

    private func completeSend(_ draft: DraftSet, index: Int, response: SokerEngineResponse, on tab: SokerTab,
                              replyID: UUID? = nil, upstream: InteractionReceipt.Outcome? = nil) {
        let name = draft.target.name
        if tab == .nurture && !canUseWeChat(replyID: replyID) {
            data.pendingDrafts[tab] = draft
            return
        }
        if tab == .acquisition && !activeLeads.contains(where: { $0.id == draft.target.id }) {
            showEngineResponse(response.receipt("\(name)已经移出新线索，这次先不送出。", mood: .sweat), on: tab, replyID: replyID)
            return
        }
        switch upstream ?? deliver(draft.target, kind: draft.kind, text: draft.options[index].text, recordActivity: false) {
        case .delivered:
            var receipt = response
            receipt.renderMode = .receipt
            receipt.replyMarkdown = "第 \(index + 1) 句已经发给\(name)了。\n\n> \(draft.options[index].text)"
            receipt.activityLog = .init(category: (tab == .acquisition ? "抖音获客" : "微信养客") + " · " + draft.kind.title,
                                        summary: name + " · " + draft.options[index].text)
            showEngineResponse(receipt, on: tab, replyID: replyID)
        case .duplicate:
            showEngineResponse(response.receipt("给\(name)的这条已经发过啦。", mood: .celebrate), on: tab, replyID: replyID)
        case .unavailable:
            showEngineResponse(response.receipt("\(name)这条动态可能刚删了或设成私密，这次先不发啦。", mood: .sweat), on: tab, replyID: replyID)
        case .rejected:
            data.pendingDrafts[tab] = draft
            showEngineResponse(response.receipt("刚才这句没送到\(name)那里，草稿还在。", mood: .sweat), on: tab, replyID: replyID)
        }
    }

    private func handleNurtureSettings(_ text: String, replyID: UUID?) -> Bool {
        if LocalSmartMockEngine.isQuestion(text) { return false }
        let input = text.condensed
        if ["连接微信", "重连微信", "微信掉线了"].contains(input) {
            if data.weChat.phase == .unbound {
                discardReply(replyID, on: .nurture)
                startWeChatLogin()
                showWeChatStep(bump: true)
            } else if data.weChat.phase.isOffline {
                _ = canUseWeChat(replyID: replyID)
            }
            else { tell("微信这边还连着。", in: .nurture, replyID: replyID) }
        } else if ["绑微信推送", "绑定微信推送", "重绑微信推送"].contains(input) {
            discardReply(replyID, on: .nurture)
            openClawbot()
        } else if (data.weChat.phase == .time || awaitingReportTime) && !LocalSmartMockEngine.isQuestion(text) {
            let timeAnswer = input.range(of: #"^(?:每天|改到|定在|就定)?(?:凌晨|早上|上午|中午|下午|晚上|晚间)?[零〇一二两三四五六七八九十百\d:：点时半分刻钟]+(?:吧|左右)?$"#, options: .regularExpression) != nil
            guard timeAnswer else {
                if awaitingReportTime { awaitingReportTime = false }
                return false
            }
            if let time = DailyTime.parse(text) { chooseReportTime(time, replyID: replyID) }
            else { tell("回我一个时间就好，比如「早上 8 点半」。", in: .nurture, replyID: replyID) }
        } else if text.contains("早报") && !LocalSmartMockEngine.isQuestion(text) && text.containsAny(["改", "时间", "几点"]) {
            if let time = DailyTime.parse(text) { chooseReportTime(time, replyID: replyID) }
            else {
                awaitingReportTime = true
                tell("现在是每天 **\(data.reportTime.label)**。想改到几点？", in: .nurture, replyID: replyID)
            }
        } else if text.containsAny(["关掉自动点赞", "取消自动点赞", "不要自动点赞", "不再自动点赞"]) {
            data.autoLike = false
            tell("好，以后等你开口再点赞。", in: .nurture, replyID: replyID)
        } else if ["以后每天早报默认帮我点赞", "开启早报自动点赞"].contains(input) {
            data.autoLike = true
            tell("好，早报里适合互动的普通动态可以顺手点个赞。严肃和让人难过的事会跳过。", in: .nurture, replyID: replyID)
        } else if text.containsAny(["免打扰", "夜间静默"]) {
            data.quietHours = !text.containsAny(["关掉", "关闭", "取消"])
            pushSettings()
            tell(data.quietHours ? "夜里 **22:30 到 07:30** 我会安静些。" : "好，夜间也按原来的消息节奏提醒。", in: .nurture, replyID: replyID)
        } else if text.containsAny(["改口吻", "说话干练", "说话随意", "再随意点", "简洁点"]),
                  data.pendingDrafts[.nurture] == nil {
            data.tone = text.containsAny(["干练", "简洁", "直接"]) ? .crisp : .playful
            pushSettings()
            tell(data.tone == .crisp ? "好，之后先讲事实和下一步。" : "好，往后说得松弛一点。", in: .nurture, replyID: replyID)
        } else if text.containsAny(["同步通讯录", "同步好友", "刷新好友"]) {
            if canUseWeChat(replyID: replyID) {
                if work[.nurture] == nil { refreshFriends(replyID: replyID) }
                else { tell("我先把手上这件做完，你等会儿再叫我同步。", in: .nurture, replyID: replyID) }
            }
        } else {
            return false
        }
        return true
    }

    func authorizeDouyin(replyID: UUID? = nil) {
        if let gateway = service as? GatewaySokerService {
            playWork(.douyin, on: .acquisition, celebrate: true, replyID: replyID,
                     acknowledgement: "我去确认抖音的连接。", prepare: {
                (try? await gateway.douyinLogin()) == true
            }) { [weak self] confirmed in
                guard let self else { return }
                self.data.douyinAuthorized = confirmed
                self.tell(confirmed ? "抖音连上了，可以开始找线索。" : "抖音还没连上，稍后可以再试。",
                          in: .acquisition, replyID: replyID)
            }
            return
        }
        guard service.authorizeDouyin() else {
            tell("抖音这次没连上。准备好后再回我「连接抖音」。", in: .acquisition, replyID: replyID)
            return
        }
        data.douyinAuthorized = true
        log("抖音获客 · 连接", "已确认抖音获客连接。")
        searchLeads("", replyID: replyID, acknowledgement: "抖音连上了。我先看看有哪些带着具体需求的留言。")
    }

    func restartDouyinAuthorization() {
        select(.acquisition)
        if data.douyinAuthorized {
            data.douyinAuthorized = false
            cancelWork(on: .acquisition)
            data.pendingDrafts[.acquisition] = nil
        }
        tell(Self.douyinInvitation, in: .acquisition)
    }

    private func searchLeads(_ query: String, replyID: UUID?,
                             acknowledgement: String = "我去看看留言里提到的需求，再核对主页。") {
        playWork(.douyin, on: .acquisition, celebrate: true, replyID: replyID, acknowledgement: acknowledgement) { [weak self] in
            guard let self else { return }
            let candidates = self.service.findLeads(query: query)
                .filter { candidate in
                    let previous = self.data.leads.first { $0.id == candidate.id }
                    return previous == nil || previous?.status == .new
                }
                .enumerated()
                .sorted { left, right in
                    let a = self.data.mutedTopics[left.element.topic, default: 0]
                    let b = self.data.mutedTopics[right.element.topic, default: 0]
                    return a == b ? left.offset < right.offset : a < b
                }.map(\.element)
            for lead in candidates where !self.data.leads.contains(where: { $0.id == lead.id }) {
                self.data.leads.append(lead)
            }
            let entry = LocalFixtures.leadBrief(candidates)
            self.showEngineResponse(.init(entry.text, trace: entry.trace,
                                         activity: .init(category: "抖音获客", summary: "核对原评论和主页，留了 \(candidates.count) 条可继续聊的线索。")),
                                    on: .acquisition, replyID: replyID)
            self.data.hasNewLeads = self.tab != .acquisition && !candidates.isEmpty
        }
    }

    func visibleMoments() -> [Moment] {
        let ids = conversationScope
        let time = now()
        let posts = service.moments(now: time, watches: data.replyWatches).filter { ids.contains($0.contactID) }
        guard service is LocalSokerService else { return posts }
        let local = service as? LocalSokerService
        let sample = local?.includesEditorialSamples == true && local?.scenario == .automatic ? LocalFixtures.editorialSamples : []
        return (data.sharedPracticeMoments ?? []).map { post in
            var current = post
            if let date = post.postedAt { current.hoursAgo = max(0, time.timeIntervalSince(date) / 3600) }
            return current
        } + posts.map { post in
            guard !sample.isEmpty, post.id == "chen-photo" else { return post }
            var recent = post
            recent.hoursAgo = 12
            return recent
        } + sample
    }

    var canPracticeBeforeBinding: Bool {
        service is LocalSokerService && data.weChat.phase != .active && !data.weChat.phase.isOffline && data.weChat.disconnectedAt == nil
    }

    var conversationDirectory: [Contact] {
        var knownEditorial = Set(data.directory.map(\.id) + LocalFixtures.directory.map(\.id))
        let added = (service as? LocalSokerService)?.includesEditorialSamples == true
            ? LocalFixtures.editorialSamples.filter { knownEditorial.insert($0.contactID).inserted }.map {
                Contact(id: $0.contactID, handle: "", name: $0.name, remark: $0.name, tags: [])
            } : []
        guard canPracticeBeforeBinding else { return data.directory + added }
        let known = Set(data.directory.map(\.id))
        return data.directory + LocalFixtures.directory.filter { !known.contains($0.id) } + added
    }

    private var conversationScope: Set<String> {
        if canPracticeBeforeBinding && data.weChat.scope.isEmpty {
            return Set(LocalFixtures.tags.filter(\.isRecommended).flatMap(\.memberIDs))
        }
        return scopeIDs
    }

    private var nurtureDirectory: [Contact] {
        let ids = conversationScope
        var directory = conversationDirectory.filter { ids.contains($0.id) }
        if service is LocalSokerService {
            for post in data.sharedPracticeMoments ?? [] where !directory.contains(where: { $0.id == post.contactID }) {
                directory.append(.init(id: post.contactID, handle: "", name: post.name, remark: post.name, tags: []))
            }
        }
        return directory
    }

    private func contextualReportTargets(history: [ChatEntry], moments: [Moment]) -> [InteractionTarget] {
        if let report = history.compactMap(\.report).last(where: { !$0.momentIDs.isEmpty }) {
            return report.momentIDs.compactMap { id in
                moments.first { $0.id == id && $0.visible && !$0.sensitive }?.target
            }
        }
        if !data.reportTargets.isEmpty { return data.reportTargets }
        if canPracticeBeforeBinding {
            return NurturePolicy.report(.rich, moments: moments, scopeCount: conversationScope.count, tone: data.tone,
                                        quietStreak: 0, now: now()).targets
        }
        return []
    }

    private func recordPracticePost(_ text: String) -> (post: Moment, followUp: String)? {
        guard service is LocalSokerService else { return nil }
        let parts = text.firstMatch(#"(?s)^(?:客户)?([\p{Han}A-Za-z0-9·]{0,14}?)(?:刚刚|刚|昨天|今天|又)?(?:发了?(?:一条|条|个)?|的|分享了?)?(?:朋友圈|动态)[：:]\s*(.+)$"#)
        guard parts.count == 2 else { return nil }
        let label = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        let name = label.isEmpty || ["这条", "一条", "客户"].contains(label) ? "这位客户" : label
        let payload = parts[1]
        let quotes: [Character: Character] = ["「":"」", "“":"”", "\"":"\""]
        let endQuote = payload.first.flatMap { quotes[$0] }
        let split = endQuote.flatMap { payload.dropFirst().firstIndex(of: $0) }
            .map { payload.index(after: $0)..<payload.index(after: $0) }
            ?? payload.range(of: #"[，,。！\n]\s*(?=(?:请|帮我|麻烦|给|替我|顺手|点个赞|点赞|拟评论|拟私信|中午.*提醒))"#, options: .regularExpression)
        let trim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "「」“”\"，,"))
        let copy = String(split.map { payload[..<$0.lowerBound] } ?? payload[...]).trimmingCharacters(in: trim)
        guard !copy.isEmpty else { return nil }
        let followUp = split.map { String(payload[$0.upperBound...]).trimmingCharacters(in: trim.union(CharacterSet(charactersIn: "。"))) } ?? ""
        if let prior = data.sharedPracticeMoments?.first(where: { $0.name == name && $0.copy == copy }) { return (prior, followUp) }
        let matches = conversationDirectory.filter { $0.displayName == name || $0.name == name }
        let id = matches.count == 1 ? matches[0].id : "shared:" + name
        let post = Moment(id: UUID().uuidString, contactID: id, name: name, signal: .everyday,
                          shortAction: "发了条朋友圈", copy: copy, hoursAgo: 0,
                          sensitive: copy.containsAny(["生病", "住院", "手术", "去世", "事故", "葬礼", "离世", "病重", "悼念", "车祸", "难过", "抑郁"]),
                          postedAt: now())
        data.sharedPracticeMoments = [post] + (data.sharedPracticeMoments ?? [])
        return (post, followUp)
    }

    func recordFocus(for id: String, text: String) {
        guard let index = data.people.firstIndex(where: { $0.id == id }) else { return }
        if !data.people[index].focus.contains(text) {
            data.people[index].focus = [data.people[index].focus, text].filter { !$0.isEmpty }.joined(separator: "\n")
        }
    }

    private func liveInteraction(_ target: InteractionTarget, kind: ActionKind, text: String?) async -> InteractionReceipt.Outcome? {
        guard let gateway = service as? GatewaySokerService else { return nil }
        guard !target.isSensitive, !Task.isCancelled else { return .rejected }
        let key = [data.account.weChatID, target.tab.rawValue, target.id, kind.rawValue].joined(separator: ":")
        guard data.receipts[key] == nil else { return .duplicate }
        let session = sessionID
        let outcome = await gateway.execute(key: key, target: target, kind: kind, text: text)
        guard sessionID == session else { return .rejected }
        if outcome == .delivered {
            data.receipts[key] = .init(key: key, target: target, kind: kind, text: text, date: now())
        }
        return outcome
    }

    private func deliver(_ target: InteractionTarget, kind: ActionKind, text: String? = nil, recordActivity: Bool = true) -> InteractionReceipt.Outcome {
        guard !target.isSensitive else { return .rejected }
        let key = [data.account.weChatID, target.tab.rawValue, target.id, kind.rawValue].joined(separator: ":")
        guard data.receipts[key] == nil else { return .duplicate }
        let outcome = service.send(key: key, target: target, kind: kind, text: text)
        guard outcome == .delivered else { return outcome }
        data.receipts[key] = .init(key: key, target: target, kind: kind, text: text, date: now())
        if kind != .like {
            data.replyWatches.append(.init(target: target, expires: now().addingTimeInterval(72 * 3600)))
        }
        let channel = target.tab == .acquisition ? "抖音获客" : "微信养客"
        if recordActivity {
            log("\(channel) · \(kind.title)", "\(target.name) · \(text ?? "已给这条动态点赞。")")
        }
        return .delivered
    }

    private func preparedReport(_ kind: ReportKind, source: [Moment]? = nil) -> Report {
        let count = service is LocalSokerService ? conversationScope.union((data.sharedPracticeMoments ?? []).map(\.contactID)).count : scopeCount
        return NurturePolicy.report(kind, moments: source ?? visibleMoments(), scopeCount: count,
                                    tone: data.tone, quietStreak: data.quietReportStreak, now: now(), focusedIDs: Set(watchedPeople.filter(\.focused).map(\.id)))
    }

    func startReport(_ kind: ReportKind, replyID: UUID? = nil) {
        let report = preparedReport(kind)
        let input = SokerEngineInput(userText: "写一份养客早报", conversationHistory: entries(for: .nurture),
                                     currentTab: .nurture, customers: watchedPeople, tasks: data.tasks, toneStyle: data.tone,
                                     context: .init(pendingBatch: data.pendingBatch, latestReport: report.entry.report,
                                                    directory: nurtureDirectory, moments: visibleMoments(), reportTargets: report.targets))
        let engine = self.engine
        playWork(.think, on: .nurture, celebrate: false, replyID: replyID,
                 acknowledgement: "我把今天值得留意的动态理一下。", prepare: {
            await engine?.refineReport(report, input: input)
        }) { [weak self] wording in
            guard let self, self.canUseWeChat(replyID: replyID) else { return }
            self.publishReport(kind, replyID: replyID, prepared: report, wording: wording)
        }
    }

    func wireInteractionEchoes(into report: inout ReportLayout, using moments: [Moment]) {
        for section in report.sections.indices {
            for row in report.sections[section].cards.indices {
                let id = report.sections[section].cards[row].id
                if let moment = moments.first(where: { $0.id == id }) {
                    report.sections[section].cards[row].interactionEcho = interactionEcho(for: moment)
                }
            }
        }
    }

    func publishReport(_ kind: ReportKind, using source: [Moment]? = nil, replyID: UUID? = nil,
                       prepared: Report? = nil, wording: SokerEngineResponse? = nil) {
        let report = prepared ?? preparedReport(kind, source: source)
        var layout = report.entry.report
        let evidence = source ?? visibleMoments()
        if var paper = layout {
            wireInteractionEchoes(into: &paper, using: evidence)
            layout = paper
        }
        if report.kind == .vip, let customerID = report.targets.first?.customerID {
            layout?.relatedTask = data.tasks.first { $0.customerID == customerID && $0.status == .active }?.title
        }
        if let wording, layout != nil { layout?.overview = wording.replyMarkdown }
        data.pendingBatch = nil
        let body = layout?.markdown ?? wording?.replyMarkdown ?? report.entry.text
        if replyID == nil { append(.time(DailyTime.stamp(now())), to: .nurture) }
        let category = report.kind == .vip ? "微信养客 · 重点提醒" : "微信养客 · 早报"
        showEngineResponse(.init(body, trace: report.entry.trace,
                                 activity: .init(category: category,
                                                 summary: report.entry.trace?.summary ?? "已把这次值得看到的动静放进养客。"),
                                 suggestions: ChannelMarkdown.contextualSuggestions(wording?.suggestedReplies, choices: report.entry.suggestedReplies ?? [])),
                           on: .nurture, replyID: replyID, report: layout)
        if report.kind != .vip {
            data.reportTargets = report.targets
            let reportedReplies = (source ?? visibleMoments()).filter { $0.interactionID != nil && $0.level == .reply }
            let targetIDs = Set(reportedReplies.compactMap(\.interactionID))
            if !targetIDs.isEmpty { data.replyWatches.removeAll { targetIDs.contains($0.target.id) } }
            data.lastReportAt = now()
            data.lastReportRead = false
            data.quietReportStreak = report.kind == .quiet ? data.quietReportStreak + 1 : 0
        }
        for (id, focus) in report.memories { recordFocus(for: id, text: focus) }
        restingMood = report.kind == .vip ? .starry : report.kind == .quiet ? .laugh : .normal
        if data.weChat.pushBound && !(data.quietHours && DailyTime.isQuiet(at: now())) {
            _ = service.sendWeChatNotice(ChannelMarkdown.plainText(body))
        }
        if data.autoLike && report.kind != .vip {
            let ordinary = Set(visibleMoments().filter { !$0.sensitive && ($0.level == .light || $0.level == .deepRead) }.map(\.id))
            for target in report.targets where ordinary.contains(target.id) { _ = deliver(target, kind: .like) }
        }
    }

    func processReportSchedule() {
        let current = now()
        let muted = data.quietHours && DailyTime.isQuiet(at: current)
        let moments = visibleMoments()
        let focused = Set(watchedPeople.filter(\.focused).map(\.id))
        let deferred = data.deferredVIPs ?? []
        let vipCandidates = moments.filter {
            focused.contains($0.contactID) && $0.visible && ($0.hoursAgo <= 10.0 / 60 || deferred.contains($0.id)) &&
            $0.level.rawValue >= Moment.Level.opportunity.rawValue && !data.vipSeen.contains($0.id)
        }
        if muted {
            let waiting = deferred.union(vipCandidates.map(\.id))
            if waiting != deferred { data.deferredVIPs = waiting }
            return
        }

        if data.replyWatches.contains(where: { $0.expires < current }) { data.replyWatches.removeAll { $0.expires < current } }
        let calendar = DailyTime.calendar
        if work[.nurture] == nil, let due = data.reportTime.onDay(of: current), current >= due,
           data.lastReportAt.map({ $0 < due && !calendar.isDate($0, inSameDayAs: current) }) ?? true {
            if !data.lastReportRead { data.unreadReportStreak += 1 }
            if data.unreadReportStreak >= 3 { data.digestMode = true }
            let weekday = calendar.component(.weekday, from: current)
            if !data.digestMode || [2, 5].contains(weekday) {
                startReport(data.digestMode ? .digest : .automatic)
            } else {
                data.lastReportAt = current
            }
        }
        for var moment in vipCandidates {
            data.vipSeen.insert(moment.id)
            if deferred.contains(moment.id) { moment.hoursAgo = min(moment.hoursAgo, 24) }
            publishReport(.vip, using: [moment])
        }
        if data.deferredVIPs != nil { data.deferredVIPs = nil }
    }
}

struct EditorialDraftRequest: Identifiable {
    let id = UUID()
    let moment: Moment
    let kind: ActionKind
}

struct EditorialPendingSend: Identifiable {
    let id = UUID()
    let request: EditorialDraftRequest
    let text: String
    let preference: String?
    let deadline: Date
}

extension SokerStore {
    func openEditorialDraft(_ id: String, urgent: Bool) {
        guard let moment = eligibleEditorialMoment(id) else { return }
        draftSheet = .init(moment: moment, kind: urgent ? .directMessage : .comment)
    }

    func generateEditorialDraft(_ request: EditorialDraftRequest, instruction: String?) async -> [DraftOption] {
        guard eligibleEditorialMoment(request.moment.id) != nil else { return [] }
        guard let engine else {
            if requiresConfiguredModel { return [] }
            return LocalFixtures.draftOptions(target: request.moment.target, kind: request.kind)
        }
        let moment = request.moment
        let input = SokerEngineInput(
            userText: "给\(moment.name)拟三句\(request.kind.title)。" + (instruction ?? ""),
            conversationHistory: entries(for: .nurture), currentTab: .nurture, customers: watchedPeople,
            tasks: data.tasks, toneStyle: data.tone,
            context: .init(directory: conversationDirectory, moments: [moment], selectedMomentID: moment.id,
                           draftTonePreference: data.draftTonePreference, localPractice: !isLiveChannel, now: now())
        )
        let reply = await engine.respond(to: input)
        guard reply.renderMode == .draft, reply.draftTargetID == moment.id || reply.draftTargetID == moment.target.id,
              let options = reply.draftOptions, options.count == 3 else { return [] }
        let safe = options.compactMap { option -> DraftOption? in
            guard let body = ChannelMarkdown.evidence(option.text) else { return nil }
            return .init(style: ChannelMarkdown.evidence(option.style) ?? "自然", text: body)
        }
        return Set(safe.map(\.text)).count == 3 ? safe : []
    }

    func scheduleEditorialSend(_ request: EditorialDraftRequest, text: String, preference: String?) {
        guard editorialSendTask == nil, let copy = ChannelMarkdown.evidence(text),
              eligibleEditorialMoment(request.moment.id) != nil, canUseWeChat() else { return }
        let send = EditorialPendingSend(request: request, text: copy, preference: preference,
                                        deadline: .now.addingTimeInterval(4))
        pendingEditorialSend = send
        draftSheet = nil
        editorialSendTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, let self, self.pendingEditorialSend?.id == send.id else { return }
            self.pendingEditorialSend = nil
            guard self.eligibleEditorialMoment(request.moment.id) != nil else {
                self.editorialSendTask = nil
                self.appendEditorialReceipt("这条动态暂时看不到了，给\(request.moment.name)的草稿先留着。\n\n> \(copy)")
                return
            }
            let target = request.kind == .directMessage
                ? InteractionTarget(id: "dm:" + request.moment.contactID, name: request.moment.name, tab: .nurture,
                                    customerID: request.moment.contactID)
                : request.moment.target
            let outcome = await self.performEditorialInteraction(target, kind: request.kind, text: copy)
            guard !Task.isCancelled else { return }
            switch outcome {
            case .delivered:
                if let preference, !preference.isEmpty {
                    var existing = self.data.draftTonePreference?.components(separatedBy: " ") ?? []
                    if !existing.contains(preference) { existing.append(preference) }
                    self.data.draftTonePreference = existing.suffix(4).joined(separator: " ")
                }
                let note = preference?.isEmpty == false ? "\n\n记住了，下次拟稿也会按你喜欢的口吻来。" : ""
                self.appendEditorialReceipt("✓ 已给\(target.name)发\(request.kind.title)。\n\n> \(copy)" + note)
            case .duplicate:
                self.appendEditorialReceipt("给\(target.name)的这条已经发过了。")
            case .rejected, .unavailable:
                self.appendEditorialReceipt("这次没能送到\(target.name)那里。\n\n> \(copy)")
            }
            self.editorialSendTask = nil
        }
    }

    func undoEditorialSend() {
        guard let send = pendingEditorialSend, Date.now < send.deadline else { return }
        editorialSendTask?.cancel()
        editorialSendTask = nil
        pendingEditorialSend = nil
        appendEditorialReceipt("已撤销给\(send.request.moment.name)的\(send.request.kind.title)。\n\n> \(send.text)")
    }
}
