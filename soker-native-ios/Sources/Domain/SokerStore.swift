import Foundation
import Observation

@MainActor
@Observable
final class SokerStore {
    var tab: SokerTab = .nurture
    var data: SokerData {
        didSet {
            if let persistenceKey, let encoded = try? JSONEncoder().encode(data) {
                preferences.set(encoded, forKey: persistenceKey)
            }
        }
    }
    var modelQueue: [ModelTurn] = []
    var requiresConfiguredModel = false
    var work: [SokerTab: WorkProgress] = [:]
    private(set) var replySlots: [SokerTab: [ChatReplySlot]] = [:]
    var restingMood: MascotMood = .normal
    var temporaryMood: MascotMood?
    var temporaryStatus: String?
    var awaitingReportTime = false
    var conversationCustomerID: String?
    var lastConfirmedDraft: [SokerTab: DraftSet] = [:]
    var taskFeedback: String?

    var cardLikeQueue: [InteractionTarget] = []
    var cardLikeActive: InteractionTarget?
    var cardLikeProgress: Double?
    var cardLikeTotal = 0
    var cardLikeCompleted = 0
    var draftSheet: EditorialDraftRequest?
    var meetingCustomerID: String?
    var pendingEditorialSend: EditorialPendingSend?
    @ObservationIgnored var cardLikeTask: Task<Void, Never>?
    @ObservationIgnored var editorialSendTask: Task<Void, Never>?

    @ObservationIgnored var concurrentQuestions: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored var authorizationTask: Task<Void, Never>?
    var authorizationStart = Date.now
    var authorizationDuration: Double = 1
    var authorizationReady = false
    @ObservationIgnored var settingsTask: Task<Void, Never>?
    @ObservationIgnored var firstLookTask: Task<Void, Never>?
    @ObservationIgnored var channelPoll: Task<Void, Never>?
    var isLiveChannel: Bool { service is GatewaySokerService }
    var sessionID = UUID()
    @ObservationIgnored let localEngine = LocalSmartMockEngine()
    @ObservationIgnored let engine: (any SokerEngineProtocol)?
    @ObservationIgnored let service: any SokerService
    @ObservationIgnored let now: () -> Date
    @ObservationIgnored let workSeconds: Double
    @ObservationIgnored private let preferences: UserDefaults
    @ObservationIgnored private let persistenceKey: String?
    @ObservationIgnored private var replyTimers: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var running: [SokerTab: Task<Void, Never>] = [:]
    @ObservationIgnored private var moodReset: Task<Void, Never>?
    @ObservationIgnored private var taskFeedbackReset: Task<Void, Never>?

    init(service: any SokerService, now: @escaping () -> Date = Date.init,
         preferences: UserDefaults = .standard, persistenceKey: String? = "soker.native.state.v1",
         workSeconds: Double = 4, engine: (any SokerEngineProtocol)? = nil) {
        self.service = service
        self.engine = engine
        self.now = now
        self.preferences = preferences
        self.persistenceKey = persistenceKey
        self.workSeconds = workSeconds
        if let persistenceKey, let stored = preferences.data(forKey: persistenceKey),
           let decoded = try? JSONDecoder().decode(SokerData.self, from: stored) {
            data = decoded
        } else {
            data = persistenceKey == nil && !(service is GatewaySokerService)
                ? LocalFixtures.initial(now: now()) : Self.firstRun(now: now())
        }
        if service is LocalSokerService, let replacement = LocalFixtures.directory.first(where: { $0.id == "wang-other" }) {
            func oldAlias(_ contact: Contact) -> Bool {
                contact.id == "wang-other" && contact.handle == "wang_auto" && contact.displayName == "王总（汽配）"
            }
            if let index = data.directory.firstIndex(where: oldAlias) { data.directory[index] = replacement }
            if let index = data.people.firstIndex(where: { oldAlias($0.contact) }) { data.people[index].contact = replacement }
        }
        if service is LocalSokerService, let history = data.chats[.nurture],
           let last = history.last(where: { $0.report != nil })?.report,
           last.sections.flatMap(\.cards).contains(where: { ["zhou-article", "zhao-reply", "lin-private-article"].contains($0.id) }) {
            let scope = Set(data.people.filter(\.watched).map(\.id))
            let fresh = NurturePolicy.report(.rich, moments: LocalFixtures.moments.filter { scope.contains($0.contactID) },
                                             scopeCount: scope.count, tone: data.tone, quietStreak: 0, now: now(),
                                             focusedIDs: Set(data.people.filter(\.focused).map(\.id)))
            data.chats[.nurture]?.append(fresh.entry)
            data.reportTargets = fresh.targets
            let samples = LocalFixtures.initial(now: now())
            for i in data.people.indices {
                if let sample = samples.people.first(where: { $0.id == data.people[i].id }),
                   ["最近在算东南亚建厂成本，尤其在意电价和本地税务审计", "周日在城里，想亲手量一下七座的后车门开口", "近期未见可见动态"].contains(data.people[i].focus) {
                    data.people[i].focus = sample.focus
                }
            }
            if let i = data.tasks.firstIndex(where: { $0.id == "watch-zhou" && $0.context.hasPrefix("周明最新动态是转发《东南亚建厂隐性成本复盘》") }),
               let sample = LocalFixtures.tasks.first(where: { $0.id == "watch-zhou" }) {
                data.tasks[i].context = sample.context
                data.tasks[i].nextStep = sample.nextStep
            }
        }
        if service is LocalSokerService, let history = data.chats[.nurture] {
            let photoSamples = Dictionary(uniqueKeysWithValues: (LocalFixtures.moments + LocalFixtures.editorialSamples)
                .filter { $0.photoAssets != nil }.map { ($0.id, $0.card) })
            var changed = false
            let refreshed = history.map { entry -> ChatEntry in
                guard var report = entry.report else { return entry }
                var updated = false
                for section in report.sections.indices {
                    for row in report.sections[section].cards.indices {
                        var card = report.sections[section].cards[row]
                        guard card.photoAssets == nil, card.photoURLs?.isEmpty != false,
                              let sample = photoSamples[card.id] else { continue }
                        card.photoAssets = sample.photoAssets
                        card.photoLabels = sample.photoLabels
                        if card.quote?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
                            card = ReportCard(id: sample.id, title: card.title, context: sample.context,
                                              quote: sample.quote, fact: sample.fact, advice: sample.advice,
                                              article: card.article, headline: sample.headline, timeLabel: card.timeLabel,
                                              isImportant: card.isImportant, photoLabels: sample.photoLabels,
                                              photoAssets: sample.photoAssets, sensitive: card.sensitive,
                                              customerID: card.customerID ?? sample.customerID,
                                              relatedPosts: card.relatedPosts, interactionEcho: card.interactionEcho)
                        }
                        report.sections[section].cards[row] = card
                        updated = true
                    }
                }
                guard updated else { return entry }
                var result = entry
                result.report = report
                result.text = report.markdown
                changed = true
                return result
            }
            if changed { data.chats[.nurture] = refreshed }
        }
        if let gateway = service as? GatewaySokerService {
            gateway.restoreInstallation(data.weChat.installationID)
            gateway.restoreDirectory(data.directory, groups: data.weChat.savedGroups ?? [])
            data.weChat.installationID = gateway.installationID
        }
        switch data.weChat.phase {
        case .syncing, .loginSucceeded: data.weChat.phase = .syncFailed
        case .preparingLogin, .verifyingLogin: data.weChat.phase = .loginExpired
        case .preparingRestore: data.weChat.phase = .fastFailed
        case .preparingPush: data.weChat.phase = .pushExpired
        default: break
        }
    }

    var relay: WorkProgress? {
        SokerTab.allCases.lazy.filter { $0 != self.tab }.compactMap { self.work[$0] }.first
    }

    var mood: MascotMood {
        if let underway = work[tab] ?? relay { return underway.kind.mood }
        if let temporaryMood { return temporaryMood }
        if data.weChat.phase.isOffline { return .facepalm }
        return restingMood
    }

    var statusText: String {
        if let relay { return "\(relay.kind.label) \(relay.percent)%" }
        if let current = work[tab] { return "\(current.kind.label) \(current.percent)%" }
        if cardLikeProgress != nil { return "顺手点赞 · \(cardLikeCompleted)/\(cardLikeTotal)" }
        if let temporaryStatus { return temporaryStatus }
        if data.weChat.phase.isOffline { return data.weChat.phase.status }
        switch tab {
        case .acquisition:
            return data.douyinAuthorized ? "抖音已连接 · 留意新线索" : "抖音等你连接"
        case .nurture:
            return data.weChat.phase == .active ? "留意 \(scopeCount) 位 · 一切安稳" : data.weChat.phase.status
        case .tasks:
            return "执行 \(activeTaskCount) 个任务中"
        }
    }

    var activeTaskCount: Int { data.tasks.filter { $0.status == .active }.count }
    var activeLeads: [Lead] { data.leads.filter { $0.status == .new || $0.status == .pending } }
    var watchedPeople: [CustomerMemory] { data.people.filter(\.watched) }
    var groups: [ScopeTag] { service.groups }

    func memberIDs(in group: ScopeTag) -> Set<String> {
        Set(data.directory.filter { group.memberIDs.contains($0.id) || $0.tags.contains(group.id) }.map(\.id))
    }

    var initialScopeSelection: Set<String> {
        let validIDs = Set(groups.map(\.id))
        let saved = data.weChat.scope.intersection(validIDs)
        if !saved.isEmpty { return saved }
        return Set(groups.filter { $0.isRecommended && !memberIDs(in: $0).isEmpty }.map(\.id))
    }

    var scopeIDs: Set<String> {
        let chosen = groups.filter { data.weChat.scope.contains($0.id) }.flatMap(memberIDs(in:))
        let stopped = data.people.filter { !$0.watched }.map(\.id)
        return Set(chosen).union(watchedPeople.map(\.id)).subtracting(stopped)
    }

    var scopeCount: Int { scopeIDs.count }

    func select(_ destination: SokerTab) {
        tab = destination
        if destination == .acquisition && data.hasNewLeads { data.hasNewLeads = false }
    }

    func entries(for tab: SokerTab) -> [ChatEntry] { data.chats[tab, default: []] }

    func append(_ entry: ChatEntry, to tab: SokerTab) {
        data.chats[tab, default: []].append(entry)
    }

    func tell(_ text: String, in tab: SokerTab, replyID: UUID? = nil) {
        finishReply(.assistant(text), on: tab, replyID: replyID)
    }

    /// The visible row appears directly after its user message, even if another
    /// message arrives while this turn is waiting for the model or a receipt.
    func presentedEntries(for tab: SokerTab) -> [ChatEntry] {
        let slots = replySlots[tab, default: []]
        guard !slots.isEmpty else { return entries(for: tab) }
        let history = entries(for: tab)
        let committed = Set(history.map(\.id))
        let pending = Dictionary(uniqueKeysWithValues: slots.filter { !committed.contains($0.id) }
            .map { ($0.userID, $0.id) })
        return history.flatMap { entry in
            guard let id = pending[entry.id] else { return [entry] }
            return [entry, ChatEntry(id: id, role: .assistant)]
        }
    }

    func reserveReply(after user: ChatEntry, on tab: SokerTab) -> UUID {
        let slot = ChatReplySlot(id: UUID(), userID: user.id)
        replySlots[tab, default: []].append(slot)
        replyTimers[slot.id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(min(1.0, self?.workSeconds ?? 1.0)))
            guard !Task.isCancelled, let self else { return }
            self.replyTimers[slot.id] = nil
            guard let index = self.replySlots[tab]?.firstIndex(where: { $0.id == slot.id }) else { return }
            if self.work[tab]?.replyID != slot.id && self.entries(for: tab).contains(where: { $0.id == slot.id }) {
                self.discardReply(slot.id, on: tab)
            } else {
                self.replySlots[tab]?[index].canExpand = true
            }
        }
        return slot.id
    }

    func finishReply(_ entry: ChatEntry, on tab: SokerTab, replyID: UUID?) {
        guard let replyID else {
            append(entry, to: tab)
            return
        }
        guard let slot = replySlots[tab]?.first(where: { $0.id == replyID }),
              let userIndex = entries(for: tab).firstIndex(where: { $0.id == slot.userID }),
              !entries(for: tab).contains(where: { $0.id == replyID }) else { return }
        var finished = entry
        finished.id = replyID
        data.chats[tab]?.insert(finished, at: userIndex + 1)
        if slot.canExpand { discardReply(replyID, on: tab) }
    }

    func discardReply(_ id: UUID?, on tab: SokerTab) {
        guard let id else { return }
        replyTimers.removeValue(forKey: id)?.cancel()
        replySlots[tab]?.removeAll { $0.id == id }
    }

    func log(_ category: String, _ summary: String) {
        data.activity.insert(.init(date: now(), category: category, summary: summary), at: 0)
    }

    func pulse(_ mood: MascotMood, _ status: String? = nil, duration: Double = 2.4) {
        moodReset?.cancel()
        guard duration > 0 else {
            restingMood = mood
            temporaryMood = nil
            temporaryStatus = nil
            return
        }
        temporaryMood = mood
        temporaryStatus = status
        moodReset = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            temporaryMood = nil
            temporaryStatus = nil
        }
    }

    func announceTask(_ text: String) {
        taskFeedbackReset?.cancel()
        taskFeedback = text
        taskFeedbackReset = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            taskFeedback = nil
        }
    }

    func playWork(_ kind: WorkKind, on tab: SokerTab, duration: Double? = nil, celebrate: Bool = true,
                  replyID: UUID? = nil, acknowledgement: String? = nil,
                  finish: @escaping @MainActor () -> Void) {
        playWork(kind, on: tab, duration: duration, celebrate: celebrate,
                 replyID: replyID, acknowledgement: acknowledgement, prepare: {}) { _ in finish() }
    }

    func playWork<Value>(_ kind: WorkKind, on tab: SokerTab, duration: Double? = nil, celebrate: Bool,
                         replyID: UUID? = nil, acknowledgement: String? = nil,
                         prepare: @escaping @MainActor () async -> Value,
                         finish: @escaping @MainActor (Value) -> Void) {
        guard work[tab] == nil else { return }
        let progress = WorkProgress(tab: tab, kind: kind, replyID: replyID, acknowledgement: acknowledgement)
        let minimum = max(0.05, duration ?? workSeconds)
        let leadIn = replyID != nil && acknowledgement != nil ? min(1.0, workSeconds) : 0
        work[tab] = progress
        running[tab] = Task {
            let start = ContinuousClock.now
            let ticker = Task { @MainActor [weak self] in
                while !Task.isCancelled, self?.work[tab]?.id == progress.id {
                    let elapsed = start.duration(to: .now).components
                    let seconds = max(0, Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18 - leadIn)
                    let fraction = seconds <= minimum ? seconds / minimum * 0.85 :
                        0.85 + min(0.12, (seconds - minimum) / 70)
                    self?.work[tab]?.fraction = max(0, fraction)
                    try? await Task.sleep(for: .milliseconds(45))
                }
            }
            defer { ticker.cancel() }
            let result = await prepare()
            try? await Task.sleep(until: start.advanced(by: .seconds(minimum + leadIn)), clock: .continuous)
            guard !Task.isCancelled, work[tab]?.id == progress.id else { return }
            ticker.cancel()
            work[tab]?.fraction = 1
            try? await Task.sleep(for: .milliseconds(240))
            guard !Task.isCancelled, work[tab]?.id == progress.id else { return }
            work[tab] = nil
            running[tab] = nil
            if celebrate { pulse(.celebrate) }
            finish(result)
            if let replyID, work[tab]?.replyID != replyID, !entries(for: tab).contains(where: { $0.id == replyID }) {
                discardReply(replyID, on: tab)
            }
            drainModelQueue(on: tab)
        }
    }

    func cancelWork(on tab: SokerTab, message: String? = nil) {
        let replyID = work[tab]?.replyID
        running.removeValue(forKey: tab)?.cancel()
        work[tab] = nil
        if let replyID, let message {
            tell(message, in: tab, replyID: replyID)
        } else {
            discardReply(replyID, on: tab)
        }
    }

    func signOut() {
        modelQueue.removeAll()
        cardLikeTask?.cancel()
        cardLikeTask = nil
        cardLikeQueue = []
        cardLikeActive = nil
        cardLikeProgress = nil
        draftSheet = nil
        meetingCustomerID = nil
        editorialSendTask?.cancel()
        editorialSendTask = nil
        pendingEditorialSend = nil
        for tab in SokerTab.allCases { cancelWork(on: tab) }
        for timer in replyTimers.values { timer.cancel() }
        replyTimers.removeAll()
        replySlots.removeAll()
        moodReset?.cancel()
        taskFeedbackReset?.cancel()
        temporaryMood = nil
        temporaryStatus = nil
        taskFeedback = nil
        for question in concurrentQuestions.values { question.cancel() }
        concurrentQuestions.removeAll()
        authorizationTask?.cancel()
        authorizationTask = nil
        firstLookTask?.cancel()
        firstLookTask = nil
        channelPoll?.cancel()
        channelPoll = nil
        settingsTask?.cancel()
        settingsTask = nil
        sessionID = UUID()
        service.resetSession()
        data = Self.firstRun(now: now())
        if let gateway = service as? GatewaySokerService { data.weChat.installationID = gateway.installationID }
        restingMood = .normal
        lastConfirmedDraft.removeAll()
        awaitingReportTime = false
        conversationCustomerID = nil
        tab = .nurture
        data.signedIn = false
    }

    func markReportRead() {
        if let gateway = service as? GatewaySokerService { Task { await gateway.markRead() } }
        guard !data.lastReportRead else { return }
        data.lastReportRead = true
        data.unreadReportStreak = 0
        data.digestMode = false
    }

    private static func firstRun(now: Date) -> SokerData {
        var state = LocalFixtures.initial(now: now)
        state.weChat = .init(phase: .unbound, hasAccount: false, pushBound: false)
        state.douyinAuthorized = false
        state.hasNewLeads = false
        state.people = []
        state.directory = []
        state.leads = []
        state.tasks = []
        state.activity = []
        state.reportTargets = []
        state.lastReportAt = nil
        state.chats = [.nurture: [.time(DailyTime.stamp(now)), .weChat],
                       .acquisition: [.assistant(Self.douyinInvitation)]]
        return state
    }

    static func live() -> SokerStore {
        let service = LocalSokerService()
        let remote = LLMConfiguration.load().map { RemoteLLMEngine(configuration: $0) }
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--soker-live") {
            let gateway = GatewaySokerService(environment: ProcessInfo.processInfo.environment)
            let store = SokerStore(service: gateway, persistenceKey: "soker.live.state.v1", engine: remote)
            store.requiresConfiguredModel = true
            if arguments.contains("--soker-reset") { store.signOut(); store.data.signedIn = true }
            return store
        }
        #if DEBUG
        
        func option(_ key: String) -> String? {
            arguments.last { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) }
        }
        if let scenario = option("--soker-start") {
            service.codeOffset = Double(option("--soker-code-offset") ?? "") ?? 0
            service.failNextSync = arguments.contains("--soker-sync-fails-once")
            service.failFastRestore = arguments.contains("--soker-fast-restore-fails")
            service.includeNewContact = arguments.contains("--soker-new-wechat-friend")
            service.offlineDelivery = arguments.contains("--soker-send-fails")
            let speed = Double(option("--soker-work-seconds") ?? "") ?? 4
            let store = SokerStore(service: service, persistenceKey: nil, workSeconds: max(0.15, speed),
                                   engine: arguments.contains("--soker-remote") ? remote : nil)
            store.configureLocalScenario(scenario, service: service)
            return store
        }
        #endif
        if arguments.contains("--soker-reset") {
            UserDefaults.standard.removeObject(forKey: "soker.native.state.v1")
        }
        service.includesEditorialSamples = true
        let store = SokerStore(service: service, engine: remote)
        store.requiresConfiguredModel = true
        return store
    }

    #if DEBUG
    private func configureLocalScenario(_ scenario: String, service: LocalSokerService) {
        switch scenario {
        case "weekly":
            data.chats[.nurture] = []
            showWeeklyBrief()
        case "offline-brief":
            data.weChat.phase = .offline
            data.weChat.disconnectedAt = now().addingTimeInterval(-12 * 3600)
            data.lastOfflineBrief = now()
            data.chats[.nurture] = []
            showOfflineBrief()
        case "editorial":
            service.includesEditorialSamples = true
            data.chats[.nurture] = []
            let lin = LocalFixtures.moments.first { $0.id == "lin-maples" }?.target
            if let lin {
                data.receipts["editorial-echo"] = .init(key: "editorial-echo", target: lin, kind: .like,
                                                       text: nil, date: now().addingTimeInterval(-26 * 3600))
            }
            publishReport(.rich)
        case "single":
            if var moment = LocalFixtures.moments.first(where: { $0.id == "lin-maples" }) {
                moment.hoursAgo = 4
                data.chats[.nurture] = []
                publishReport(.automatic, using: [moment])
            }
        case "linked-article":
            guard let raw = ProcessInfo.processInfo.environment["SOKER_TEST_MOMENT"],
                  let moment = try? JSONDecoder().decode(Moment.self, from: Data(raw.utf8)) else { return }
            let report = NurturePolicy.report(.rich, moments: [moment], scopeCount: 1, tone: .crisp,
                                              quietStreak: 0, now: now(), focusedIDs: [moment.contactID])
            data.chats[.nurture] = [report.entry]
            data.reportTargets = report.targets
        case "first", "reuse":
            data = Self.firstRun(now: now())
            data.weChat.hasAccount = scenario == "reuse"
            data.lastReportRead = true
        case "many-tags":
            service.groups = (1...30).map { ScopeTag(id: "tag-\($0)", name: "客户分组 \($0)", memberIDs: ["zhou"], recommended: $0 == 1) }
            data.weChat.scope = []
            setWeChatPhase(.scope)
        case "offline", "offline-pending":
            let elapsed: TimeInterval = scenario == "offline" ? 185 : 60
            receiveWeChatHealth(isConnected: false, observedAt: now().addingTimeInterval(-elapsed))
            tick()
        case "push":
            data.chats[.nurture] = [.time(DailyTime.stamp(now()))]
            data.weChat.pushBound = false
            setWeChatPhase(.time)
            setWeChatPhase(.pushCode(service.issueChallenge(.push, now: now())))
        case "quiet", "dayFour", "vip":
            if let kind = ReportKind(rawValue: scenario) {
                service.scenario = kind
                data.chats[.nurture] = []
                publishReport(kind)
            }
        case "no-douyin":
            data.douyinAuthorized = false
            data.hasNewLeads = false
            data.leads.removeAll()
            data.chats[.acquisition] = [.time(DailyTime.stamp(now())), .assistant(Self.douyinInvitation)]
            tab = .acquisition
        case "acquisition": tab = .acquisition
        case "tasks": tab = .tasks
        default: break
        }
    }
    #endif
}
