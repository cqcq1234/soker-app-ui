import Foundation

extension SokerStore {
    static var douyinInvitation: String {
        """
        连上抖音后，我会在相关视频的评论区找真正有需求的人，附上对方原话和主页里能核对的线索。

        回我 **“连接抖音”** 就可以开始。
        """
    }

    func submit(_ raw: String, on tab: SokerTab) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, data.signedIn else { return }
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
        if tab == .acquisition && !data.douyinAuthorized {
            if ["连接抖音", "授权抖音", "同意授权"].contains(text.condensed) { authorizeDouyin(replyID: replyID) }
            else { showEngineResponse(.init(Self.douyinInvitation), on: tab, replyID: replyID) }
            return
        }
        guard work[tab] == nil else {
            if data.pendingDrafts[tab] == nil, lastConfirmedDraft[tab] != nil, text.condensed.hasPrefix("发") {
                showEngineResponse(.init("刚才那次已经收到了。这次先不重复发。"), on: tab, replyID: replyID)
            } else {
                showEngineResponse(.init("我手上这件还在做。等它结束，再接你这句。"), on: tab, replyID: replyID)
            }
            return
        }
        var memory = data.conversations?[tab] ?? ConversationMemory()
        if tab == .nurture, memory.lastMentionedCustomers.isEmpty, let id = conversationCustomerID {
            memory.lastMentionedCustomers = [id]
        }
        let input = SokerEngineInput(
            userText: text, conversationHistory: history, currentTab: tab, customers: watchedPeople,
            tasks: data.tasks, toneStyle: data.tone,
            context: .init(memory: memory, pendingDraft: data.pendingDrafts[tab],
                           hasConfirmedDraft: lastConfirmedDraft[tab] != nil,
                           directory: tab == .acquisition ? data.directory : data.directory.filter { scopeIDs.contains($0.id) },
                           leads: activeLeads, moments: tab == .nurture ? visibleMoments() : [],
                           reportTargets: data.reportTargets, now: now())
        )
        let plan = localEngine.plan(for: input)
        var conversations = data.conversations ?? [:]
        conversations[tab] = plan.memory
        data.conversations = conversations
        apply(plan, input: input, replyID: replyID)
    }

    func showEngineResponse(_ response: SokerEngineResponse, on tab: SokerTab, replyID: UUID? = nil) {
        if !response.replyMarkdown.isEmpty {
            if tab == .tasks { announceTask(response.replyMarkdown.replacingOccurrences(of: "**", with: "")) }
            finishReply(response.chatEntry, on: tab, replyID: replyID)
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
        case (.none, .clearDraft):
            data.pendingDrafts[tab] = nil
            showEngineResponse(response, on: tab, replyID: replyID)
        case (.none, .remoteReply):
            guard engine != nil, tab != .tasks else {
                showEngineResponse(response, on: tab, replyID: replyID)
                return
            }
            think(input, fallback: response, replyID: replyID) { [weak self] answer in
                self?.showEngineResponse(answer, on: tab, replyID: replyID)
            }
        case (.none, .makeDraft(let localDraft, let isRewrite)):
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
                let draft = DraftSet(target: localDraft.target, kind: localDraft.kind,
                                     options: answer.draftOptions ?? localDraft.options)
                self.data.pendingDrafts[tab] = draft
                self.lastConfirmedDraft[tab] = nil
                var final = answer
                final.replyMarkdown = draft.message.text
                final.trace = answer.trace ?? draft.message.trace
                self.showEngineResponse(final, on: tab, replyID: replyID)
            }
        case (.executeLike, .like(let targets)):
            guard canUseWeChat(replyID: replyID) else { return }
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
                guard let self, self.canUseWeChat(replyID: replyID) else { return }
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
            showEngineResponse(final, on: tab, replyID: replyID)
        case (.transferToYangke, .link(let lead, let contact)):
            if linkLead(lead.id, to: contact, recordFeedback: false) {
                showEngineResponse(response, on: tab, replyID: replyID)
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
            if moment.article?.body == nil {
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
            return answer.pendingAction.type == .none ? answer : fallback
        }, finish: finish)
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
            let text: String
            if outcomes.contains(.unavailable) { text = "那条动态刚才看不到了，这次先不点。" }
            else if outcomes.allSatisfy({ $0 == .duplicate }) { text = "前面已经点过赞，这次不用再点啦。" }
            else { text = "这次没点上。你想再试时，叫我一声就好。" }
            showEngineResponse(.init(text, mood: .sweat), on: tab, replyID: replyID)
            return
        }
        var final = response
        let skipped = outcomes.count - delivered.count
        if skipped > 0 {
            final.replyMarkdown = "给 **\(delivered.count) 条** 动态点上赞了。还有 \(skipped) 条已点过或暂时点不了。"
        }
        final.activityLog = .init(category: response.activityLog?.category ?? "微信养客 · 点赞",
                                  summary: "给 \(delivered.map(\.name).joined(separator: "、")) 的动态点了赞。")
        showEngineResponse(final, on: tab, replyID: replyID)
    }

    private func completeSend(_ draft: DraftSet, index: Int, response: SokerEngineResponse, on tab: SokerTab,
                              replyID: UUID? = nil, upstream: InteractionReceipt.Outcome? = nil) {
        if tab == .nurture && !canUseWeChat(replyID: replyID) {
            data.pendingDrafts[tab] = draft
            return
        }
        if tab == .acquisition && !activeLeads.contains(where: { $0.id == draft.target.id }) {
            showEngineResponse(.init("这位线索已经移出新线索，这次先不送出。"), on: tab, replyID: replyID)
            return
        }
        switch upstream ?? deliver(draft.target, kind: draft.kind, text: draft.options[index].text, recordActivity: false) {
        case .delivered:
            var receipt = response
            receipt.replyMarkdown = "第 \(index + 1) 句已经发给\(draft.target.name)了。\n\n> \(draft.options[index].text)"
            showEngineResponse(receipt, on: tab, replyID: replyID)
        case .duplicate:
            showEngineResponse(.init("这条已经发过啦。这次先不重复发。"), on: tab, replyID: replyID)
        case .unavailable:
            showEngineResponse(.init("这条动态对方可能刚删了或设成私密，这次先不发啦。", mood: .sweat), on: tab, replyID: replyID)
        case .rejected:
            data.pendingDrafts[tab] = draft
            showEngineResponse(.init("刚才这句没送到，草稿还在。你愿意的话，可以再选一次。", mood: .sweat), on: tab, replyID: replyID)
        }
    }

    private func handleNurtureSettings(_ text: String, replyID: UUID?) -> Bool {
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
        } else if data.weChat.phase == .time || awaitingReportTime {
            if let time = DailyTime.parse(text) { chooseReportTime(time, replyID: replyID) }
            else { tell("回我一个时间就好，比如「早上 8 点半」。", in: .nurture, replyID: replyID) }
        } else if text.contains("早报") && text.containsAny(["改", "时间", "几点", "每天"]) {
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
        service.moments(now: now(), watches: data.replyWatches).filter { scopeIDs.contains($0.contactID) }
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
        NurturePolicy.report(kind, moments: source ?? visibleMoments(), scopeCount: scopeCount,
                             tone: data.tone, quietStreak: data.quietReportStreak, now: now())
    }

    func startReport(_ kind: ReportKind, replyID: UUID? = nil) {
        let report = preparedReport(kind)
        let input = SokerEngineInput(userText: "写一份养客早报", conversationHistory: entries(for: .nurture),
                                     currentTab: .nurture, customers: watchedPeople, tasks: data.tasks, toneStyle: data.tone)
        let engine = self.engine
        playWork(.think, on: .nurture, celebrate: false, replyID: replyID,
                 acknowledgement: "我把今天值得留意的动态理一下。", prepare: {
            await engine?.refineReport(report, input: input)
        }) { [weak self] wording in
            guard let self, self.canUseWeChat(replyID: replyID) else { return }
            self.publishReport(kind, replyID: replyID, prepared: report, wording: wording)
        }
    }

    func publishReport(_ kind: ReportKind, using source: [Moment]? = nil, replyID: UUID? = nil,
                       prepared: Report? = nil, wording: SokerEngineResponse? = nil) {
        let report = prepared ?? preparedReport(kind, source: source)
        let body = wording?.replyMarkdown ?? report.entry.text
        if replyID == nil { append(.time(DailyTime.stamp(now())), to: .nurture) }
        let category = report.kind == .vip ? "微信养客 · 重点提醒" : "微信养客 · 早报"
        showEngineResponse(.init(body, trace: report.entry.trace,
                                 activity: .init(category: category,
                                                 summary: report.entry.trace?.summary ?? "已把这次值得看到的动静放进养客。")),
                           on: .nurture, replyID: replyID)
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
