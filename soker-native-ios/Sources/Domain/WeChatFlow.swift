import Foundation

extension SokerStore {
    func setWeChatPhase(_ phase: WeChatPhase) {
        data.weChat.phase = phase
        if phase.needsInput { showWeChatStep(bump: true) }
        else { removeWeChatStep() }
    }

    func openWeChat() {
        select(.nurture)
        if data.weChat.phase == .active {
            data.weChat.restoring = false
            setWeChatPhase(.reviewAccount)
        } else {
            showWeChatStep(bump: true)
        }
    }

    func showWeChatStep(bump: Bool) {
        guard data.weChat.phase.needsInput else { return }
        let existing = entries(for: .nurture).last { $0.role == .weChat }
        guard existing == nil || bump else { return }
        removeWeChatStep()
        append(existing ?? .weChat, to: .nurture)
    }

    private func removeWeChatStep() {
        guard entries(for: .nurture).contains(where: { $0.role == .weChat }) else { return }
        data.chats[.nurture]?.removeAll { $0.role == .weChat }
    }

    func startWeChatLogin() {
        guard [.unbound, .loginExpired, .reviewAccount].contains(data.weChat.phase) || data.weChat.phase.isOffline else { return }
        if data.weChat.phase.isOffline { data.weChat.restoring = true }
        prepareCode(.login)
    }

    func reuseWeChatAccount() {
        guard data.weChat.phase == .unbound, data.weChat.hasAccount else { return }
        setWeChatPhase(.reviewAccount)
    }

    func startFastRestore() {
        guard data.weChat.phase == .offline || data.weChat.phase == .fastFailed else { return }
        data.weChat.restoring = true
        prepareCode(.fastRestore)
    }

    private func prepareCode(_ kind: ChallengeKind) {
        let phase: WeChatPhase = switch kind {
        case .login: .preparingLogin
        case .push: .preparingPush
        case .fastRestore: .preparingRestore
        }
        runAuthorization(phase, seconds: 1.5) { store in
            let code: WeChatChallenge?
            if let gateway = store.service as? GatewaySokerService {
                code = try? await gateway.challenge(kind, now: store.now())
            } else {
                code = store.service.issueChallenge(kind, now: store.now())
            }
            guard !Task.isCancelled, store.data.weChat.phase == phase else { return }
            guard let code else {
                store.setWeChatPhase(kind == .push ? .pushExpired : kind == .fastRestore ? .fastFailed : .loginExpired)
                return
            }
            store.authorizationReady = true
            try? await Task.sleep(for: .seconds(min(0.18, store.workSeconds)))
            guard !Task.isCancelled, store.data.weChat.phase == phase else { return }
            switch kind {
            case .login: store.setWeChatPhase(.loginCode(code))
            case .push: store.setWeChatPhase(.pushCode(code))
            case .fastRestore: store.setWeChatPhase(.fastConfirm(code))
            }
        }
    }

    private func runAuthorization(_ phase: WeChatPhase, seconds: Double,
                                  advance: @escaping @MainActor (SokerStore) async -> Void) {
        authorizationTask?.cancel()
        authorizationStart = .now
        authorizationReady = false
        authorizationDuration = min(seconds, workSeconds)
        setWeChatPhase(phase)
        authorizationTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(min(seconds, workSeconds)))
            guard !Task.isCancelled, data.weChat.phase == phase else { return }
            await advance(self)
            if !Task.isCancelled, data.weChat.phase == phase { authorizationTask = nil }
        }
    }

    func checkWeChatCode(userChecked: Bool = true) {
        let phase = data.weChat.phase
        guard let code = phase.challenge else { return }
        if code.secondsRemaining(at: now()) == 0 {
            expireWeChatCode()
            return
        }
        if let gateway = service as? GatewaySokerService {
            guard channelPoll == nil else { return }
            channelPoll = Task { [weak self] in
                let event = try? await gateway.check(code.id)
                guard !Task.isCancelled, let self else { return }
                self.channelPoll = nil
                guard self.data.weChat.phase == phase, let event else { return }
                self.advanceCode(phase, code: code, event: event)
            }
        } else {
            let waitingForPhone: Bool
            if case .phoneConfirmation = phase { waitingForPhone = true } else { waitingForPhone = false }
            let event = service.checkChallenge(code, userChecked: userChecked, waitingForPhone: waitingForPhone, now: now())
            advanceCode(phase, code: code, event: event)
        }
    }

    private func advanceCode(_ phase: WeChatPhase, code: WeChatChallenge, event: ChannelEvent) {
        switch (phase, event) {
        case (.loginCode, .scanned): setWeChatPhase(.phoneConfirmation(code))
        case (.loginCode, .confirmed), (.phoneConfirmation, .confirmed):
            runAuthorization(.verifyingLogin, seconds: 2.1) { store in
                if store.data.weChat.restoring { store.restoreWeChat() }
                else { store.showLoginSuccess() }
            }
        case (.pushCode, .confirmed): finishWeChatSetup(pushBound: true)
        case (.fastConfirm, .confirmed):
            runAuthorization(.verifyingLogin, seconds: 2.1) { $0.restoreWeChat() }
        case (.fastConfirm, .rejected): setWeChatPhase(.fastFailed)
        case (.pushCode, .rejected): setWeChatPhase(.pushExpired)
        case (.loginCode, .rejected), (.phoneConfirmation, .rejected): setWeChatPhase(.loginExpired)
        default: break
        }
    }

    private func showLoginSuccess() {
        data.weChat.hasAccount = true
        runAuthorization(.loginSucceeded, seconds: 1.35) { $0.syncWeChatContacts() }
    }

    func expireWeChatCode() {
        guard let code = data.weChat.phase.challenge, code.secondsRemaining(at: now()) == 0 else { return }
        switch data.weChat.phase {
        case .loginCode, .phoneConfirmation: setWeChatPhase(.loginExpired)
        case .pushCode: setWeChatPhase(.pushExpired)
        case .fastConfirm: setWeChatPhase(.fastFailed)
        default: break
        }
    }

    func syncWeChatContacts() {
        guard [.reviewAccount, .loginSucceeded, .syncFailed].contains(data.weChat.phase), work[.nurture] == nil else { return }
        data.weChat.hasAccount = true
        setWeChatPhase(.syncing)
        playWork(.sync, on: .nurture, duration: min(workSeconds, 4), celebrate: false, prepare: {
            if let gateway = self.service as? GatewaySokerService { return try? await gateway.loadDirectory() }
            return self.service.syncContacts()
        }) { [weak self] directory in
            guard let self, self.data.weChat.phase == .syncing else { return }
            guard let directory else {
                self.setWeChatPhase(.syncFailed)
                self.pulse(.sweat)
                return
            }
            self.data.directory = directory
            self.data.weChat.savedGroups = self.groups
            self.setWeChatPhase(.scope)
        }
    }

    func refreshFriends(replyID: UUID? = nil) {
        guard data.weChat.phase == .active || canPracticeBeforeBinding, work[.nurture] == nil else { return }
        playWork(.sync, on: .nurture, celebrate: true, replyID: replyID, acknowledgement: "好，我去对一下好友名单。", prepare: {
            if let gateway = self.service as? GatewaySokerService { return try? await gateway.loadDirectory() }
            return self.service.syncContacts()
        }) { [weak self] directory in
            guard let self, self.data.weChat.phase == .active || self.canPracticeBeforeBinding else { return }
            guard let directory else {
                self.tell("好友名单刚才没读完。你说一声「同步通讯录」，我再试一次。", in: .nurture, replyID: replyID)
                return
            }
            self.data.directory = directory
            self.data.weChat.savedGroups = self.groups
            self.resolvePendingLeads()
            self.tell("好友名单整理好了。新加到的好友也一起对过了。", in: .nurture, replyID: replyID)
            self.log("微信养客", "好友名单已整理，已核对等待关联的线索。")
        }
    }

    func setScope(_ selection: Set<String>) {
        guard data.weChat.phase == .scope, !selection.isEmpty || !groups.contains(where: { !memberIDs(in: $0).isEmpty }) else { return }
        data.weChat.scope = selection
        let chosen = Set(groups.filter { selection.contains($0.id) }.flatMap(memberIDs(in:)))
        let people = data.directory.filter { chosen.contains($0.id) }
        for index in data.people.indices {
            let watched = chosen.contains(data.people[index].id) || data.people[index].fromLead
            data.people[index].watched = watched
            if !watched { data.people[index].focused = false }
        }
        for contact in people where !data.people.contains(where: { $0.id == contact.id }) {
            data.people.append(.init(contact: contact, focus: "", lastTouch: ""))
        }
        setWeChatPhase(.priority)
    }

    func setPriorities(_ ids: Set<String>) {
        guard data.weChat.phase == .priority else { return }
        for index in data.people.indices {
            data.people[index].focused = data.people[index].watched && ids.contains(data.people[index].id)
        }
        setWeChatPhase(.time)
    }

    func chooseReportTime(_ time: DailyTime, replyID: UUID? = nil) {
        data.reportTime = time
        awaitingReportTime = false
        if data.weChat.phase == .time {
            if replyID != nil {
                tell("好，早报定到每天 **\(time.label)**。", in: .nurture, replyID: replyID)
            }
            issuePushCode()
            if replyID != nil { showWeChatStep(bump: true) }
        } else {
            tell("好，早报改到每天 **\(time.label)**。", in: .nurture, replyID: replyID)
            pushSettings()
        }
    }

    func issuePushCode() {
        guard data.weChat.phase == .time || data.weChat.phase == .pushExpired else { return }
        prepareCode(.push)
    }

    func openClawbot() {
        select(.nurture)
        guard data.weChat.phase == .active else { showWeChatStep(bump: true); return }
        data.weChat.rebindingPush = true
        prepareCode(.push)
    }

    func finishWeChatSetup(pushBound: Bool) {
        if case .pushCode = data.weChat.phase { }
        else if data.weChat.phase != .pushExpired { return }
        let rebind = data.weChat.rebindingPush == true
        data.weChat.rebindingPush = nil
        if !rebind || pushBound { data.weChat.pushBound = pushBound }
        data.weChat.hasAccount = true
        data.weChat.restoring = false
        data.weChat.disconnectedAt = nil
        data.weChat.disconnectNoticeSent = false
        let authRow = entries(for: .nurture).last { $0.role == .weChat }
        setWeChatPhase(.active)
        resolvePendingLeads()
        if rebind {
            pushSettings()
            finishAuthorization(authRow, copy: pushBound ? "微信 Clawbot 连上了。" : "好，先按原来的方式收消息。")
            return
        }

        if service is GatewaySokerService {
            finishAuthorization(authRow, copy: "设置好了，我正在安排第一次翻看。")
            queueFirstLook(rowID: authRow?.id)
        } else {
            data.weChat.firstLookAt = now().addingTimeInterval(workSeconds < 1 ? 0 : 14)
            finishAuthorization(authRow, copy: firstLookCopy)
            resumeFirstLook()
        }
        log("微信养客 · 连接", "微信已连上，留意 \(scopeCount) 位好友。")
    }

    private var firstLookCopy: String {
        WeChatCopy.handoff(store: self)
    }

    private func finishAuthorization(_ row: ChatEntry?, copy: String) {
        var completion = ChatEntry.assistant(copy)
        completion.isAuthorizationCopy = true
        if let row { completion.id = row.id }
        append(completion, to: .nurture)
    }

    func pushSettings() {
        guard let gateway = service as? GatewaySokerService else { return }
        let settings = gatewaySettings
        let previous = settingsTask
        let session = sessionID
        settingsTask = Task { [weak self] in
            await previous?.value
            guard !Task.isCancelled, self?.sessionID == session else { return }
            _ = try? await gateway.settings(settings, firstLook: false)
        }
    }

    private var gatewaySettings: GatewaySokerService.Settings {
        .init(scope: data.weChat.scope.sorted(), scopeCount: scopeCount, watchedIDs: scopeIDs.sorted(), priority: watchedPeople.filter(\.focused).map(\.id),
              reportTime: data.reportTime.label, pushBound: data.weChat.pushBound, quietHours: data.quietHours, tone: data.tone)
    }

    private func queueFirstLook(rowID: UUID?) {
        guard let gateway = service as? GatewaySokerService else { return }
        data.weChat.firstLookAt = now()
        let settings = gatewaySettings
        let session = sessionID
        firstLookTask = Task { [weak self] in
            let job = try? await gateway.settings(settings, firstLook: true)
            guard !Task.isCancelled, let self, self.sessionID == session else { return }
            self.firstLookTask = nil
            self.data.weChat.firstLookJob = job?.id
            let text = job == nil ? "这次还没开始翻看。你可以回我「重新翻看」，我再试一次。" : self.firstLookCopy
            if let rowID, let index = self.data.chats[.nurture]?.firstIndex(where: { $0.id == rowID }) {
                self.data.chats[.nurture]?[index].text = text
            } else {
                self.finishAuthorization(nil, copy: text)
            }
        }
    }

    func retryFirstLook() { queueFirstLook(rowID: nil) }

    func resumeFirstLook() {
        guard !(service is GatewaySokerService), firstLookTask == nil, let due = data.weChat.firstLookAt else { return }
        firstLookTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(max(0, due.timeIntervalSince(now()))))
            guard !Task.isCancelled else { return }
            firstLookTask = nil
            guard data.weChat.phase == .active, work[.nurture] == nil else { return }
            data.weChat.firstLookAt = nil
            startReport(.welcome)
        }
    }

    private func restoreWeChat() {
        data.weChat.restoring = false
        data.weChat.disconnectedAt = nil
        data.weChat.disconnectNoticeSent = false
        setWeChatPhase(.active)
        if let directory = service.syncContacts() { data.directory = directory }
        resolvePendingLeads()
        tell("微信连回来了。原来留意的 **\(scopeCount) 位** 好友、重点名单和 **\(data.reportTime.label)** 早报已经接上。", in: .nurture)
        log("微信养客 · 重连", "微信已恢复，继续沿用原关注名单、重点客户与早报时间。")
        pulse(.celebrate, "微信连回来了")
    }

    func receiveWeChatHealth(isConnected: Bool, observedAt: Date) {
        if isConnected {
            if data.weChat.restoring || data.weChat.phase.isOffline { restoreWeChat() }
            data.weChat.disconnectedAt = nil
            data.weChat.disconnectNoticeSent = false
        } else if data.weChat.phase == .active && data.weChat.disconnectedAt == nil {
            data.weChat.disconnectedAt = observedAt
        }
    }

    private func processWeChatHealth() {
        guard let since = data.weChat.disconnectedAt,
              now().timeIntervalSince(since) >= 180 else { return }
        if data.weChat.phase == .active {
            if work[.nurture]?.kind == .comment, data.pendingDrafts[.nurture] == nil {
                data.pendingDrafts[.nurture] = lastConfirmedDraft[.nurture]
            }
            cancelWork(on: .nurture, message: "微信刚断开，这次先停一下。连上后可以接着来。")
            setWeChatPhase(.offline)
            showWeChatStep(bump: true)
            log("微信养客 · 连接", "微信掉线超过 3 分钟，已在养客留好重连入口。")
        }
        guard !data.weChat.disconnectNoticeSent, data.weChat.pushBound,
              !(data.quietHours && DailyTime.isQuiet(at: now())) else { return }
        if service.sendWeChatNotice("微信掉线了，原来的名单和早报时间都有留着。有空来 Soker 确认一下就好。") {
            data.weChat.disconnectNoticeSent = true
            log("微信养客 · 连接", "已发微信重连提醒。")
        }
    }

    func canUseWeChat(replyID: UUID? = nil) -> Bool {
        if canPracticeBeforeBinding { return true }
        guard data.weChat.phase == .active else {
            if replyID != nil { tell("先把微信连上，就能接着来。", in: .nurture, replyID: replyID) }
            showWeChatStep(bump: true)
            return false
        }
        if data.weChat.disconnectedAt != nil {
            tell("微信刚断开，等它缓一缓。这次先帮你把话留着。", in: .nurture, replyID: replyID)
            return false
        }
        return true
    }

    func tick() {
        guard data.signedIn else { return }
        if data.weChat.phase == .loginSucceeded, authorizationTask == nil, work[.nurture] == nil { syncWeChatContacts() }
        expireWeChatCode()
        if data.weChat.phase.challenge != nil { checkWeChatCode(userChecked: false) }
        processWeChatHealth()
        processEditorialSchedule()
        processReminders()
        if let gateway = service as? GatewaySokerService {
            if data.weChat.phase == .active || data.weChat.phase.isOffline { refreshGateway(gateway) }
        } else if data.weChat.phase == .active && data.weChat.disconnectedAt == nil {
            if data.weChat.firstLookAt != nil { resumeFirstLook() }
            else { processReportSchedule(); processProactive() }
        }
    }

    private func refreshGateway(_ gateway: GatewaySokerService) {
        guard channelPoll == nil else { return }
        channelPoll = Task { [weak self] in
            let snapshot = try? await gateway.refresh()
            guard !Task.isCancelled, let self else { return }
            if let snapshot {
                self.receiveWeChatHealth(isConnected: snapshot.connected, observedAt: self.now())
                if let bound = snapshot.clawbotBound { self.data.weChat.pushBound = bound }
                if let authorized = snapshot.douyinAuthorized { self.data.douyinAuthorized = authorized }
                if let leads = snapshot.leads {
                    let known = Set(self.data.leads.map(\.id))
                    self.data.leads.append(contentsOf: leads.filter { !known.contains($0.id) })
                }
                for report in snapshot.reports ?? [] {
                    guard !(self.data.remoteReportIDs ?? []).contains(report.id) else { continue }
                    self.data.remoteReportIDs = (self.data.remoteReportIDs ?? []).union([report.id])
                    var layout = report.report
                    if report.kind == "vip" {
                        layout?.scene = .vip
                        if let id = report.targets?.first?.customerID, layout?.relatedTask == nil {
                            layout?.relatedTask = self.data.tasks.first { $0.customerID == id && $0.status == .active }?.title
                        }
                    }
                    self.showEngineResponse(.init(report.body, trace: report.trace, suggestions: report.suggestedReplies),
                                            on: .nurture, report: layout)
                    if report.kind == "daily", let targets = report.targets {
                        self.data.reportTargets = targets
                    }
                    self.log("微信养客", report.pushed ? "消息已发到 App 和微信。" : "消息已放在养客。")
                    self.data.weChat.firstLookAt = nil
                    if self.tab == .nurture { await gateway.markRead() }
                }
            }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self.channelPoll = nil }
        }
    }
}
