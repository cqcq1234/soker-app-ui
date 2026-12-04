import XCTest
@testable import Soker

final class SokerStoreTests: XCTestCase {
    @MainActor
    func testDraftRequiresAnExplicitSelectionAndSurvivesDuplicateInput() async {
        let store = makeStore()
        store.submit("给周明拟评论", on: .nurture)
        await finishWork(store, tab: .nurture)
        let draft = tryUnwrap(store.data.pendingDrafts[.nurture])
        XCTAssertEqual(draft.options.count, 3)
        XCTAssertTrue(draft.options.allSatisfy { (15...42).contains($0.text.count) })

        for phrase in ["好", "第1句挺好", "先别发第1句"] {
            store.submit(phrase, on: .nurture)
            XCTAssertTrue(store.data.receipts.isEmpty)
        }
        store.submit("给周明拟评论", on: .nurture)
        await finishWork(store, tab: .nurture)
        store.submit("第2句改短点", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertTrue(store.data.receipts.isEmpty)
        let edited = tryUnwrap(store.data.pendingDrafts[.nurture])
        XCTAssertNotEqual(edited.id, draft.id)
        XCTAssertEqual(edited.target.id, "zhou-yocar")

        store.submit("发第2句", on: .nurture)
        store.submit("发第2句", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.receipts.count, 1)
        XCTAssertEqual(store.data.receipts.values.first?.text, edited.options[1].text)
        XCTAssertEqual(store.data.replyWatches.first?.target.id, "zhou-yocar")
        XCTAssertEqual(store.data.activity.filter { $0.category == "微信养客 · 评论" }.count, 1)

        store.submit("给周明拟评论", on: .nurture)
        await finishWork(store, tab: .nurture)
        store.submit("发第1句", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.receipts.count, 1)
    }

    @MainActor
    func testExplicitShortenAndSendUsesTheRevisedText() async {
        let store = makeStore()
        store.submit("给周明拟评论", on: .nurture)
        await finishWork(store, tab: .nurture)
        let original = tryUnwrap(store.data.pendingDrafts[.nurture])
        store.submit("第2句改短点发", on: .nurture)
        await finishWork(store, tab: .nurture)
        let receipt = tryUnwrap(store.data.receipts.values.first)
        XCTAssertEqual(receipt.target.id, original.target.id)
        XCTAssertLessThan(receipt.text?.count ?? 0, original.options[1].text.count)
        XCTAssertTrue(store.entries(for: .nurture).contains { $0.text.contains(receipt.text ?? "") })
    }

    @MainActor
    func testAmbiguousSensitiveAndRemovedMomentsDontSend() async {
        let store = makeStore()
        store.submit("给王总拟评论", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.pendingDrafts[.nurture]?.target.id, "wang-fish")

        store.submit("给林疏影生病那条点个赞", on: .nurture)
        XCTAssertNil(store.work[.nurture])
        XCTAssertTrue(store.data.receipts.isEmpty)

        store.submit("给赵景明刚发的照片拟评论", on: .nurture)
        await finishWork(store, tab: .nurture)
        store.submit("发第1句", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertTrue(store.data.receipts.isEmpty)
        XCTAssertTrue(store.entries(for: .nurture).last?.text.contains("私密") == true)

        store.submit("给王总（精密部件）点个赞", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.receipts.values.first?.target.id, "wang-fish")
        XCTAssertEqual(store.data.activity.first?.category, "微信养客 · 点赞")
    }

    @MainActor
    func testFailedDeliveryKeepsTheExactDraftForRetry() async {
        let service = LocalSokerService()
        let store = makeStore(service: service)
        store.submit("给赵景明写私信", on: .nurture)
        await finishWork(store, tab: .nurture)
        let draft = tryUnwrap(store.data.pendingDrafts[.nurture])
        service.offlineDelivery = true
        store.submit("发第一句", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.pendingDrafts[.nurture], draft)
        XCTAssertTrue(store.data.receipts.isEmpty)
        service.offlineDelivery = false
        store.submit("发第一句", on: .nurture)
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.receipts.values.first?.kind, .directMessage)
    }

    @MainActor
    func testWorkRelaysToAnotherTabAndClearsAtCompletion() async {
        let store = makeStore()
        store.select(.acquisition)
        store.submit("找七座客户", on: .acquisition)
        XCTAssertNil(store.relay)
        store.select(.tasks)
        XCTAssertEqual(store.relay?.kind, .douyin)
        XCTAssertTrue(store.statusText.contains("%"))
        await finishWork(store, tab: .acquisition)
        XCTAssertNil(store.relay)
        XCTAssertEqual(store.mood, .celebrate)
        XCTAssertTrue(store.data.hasNewLeads)
    }

    @MainActor
    func testLeadMatchDeferralAndIgnoreSurviveRescan() async {
        let service = LocalSokerService()
        let store = makeStore(service: service)
        XCTAssertEqual(store.matchContact("wxid_chen_sz_precision"), .unique(LocalFixtures.directory[6]))
        store.data.directory.append(.init(id: "ambiguity-test", handle: "test-auto", name: "王总", remark: "王总（汽配）", tags: []))
        guard case .ambiguous(let matches) = store.matchContact("王总") else {
            return XCTFail("Expected the exact-name ambiguity")
        }
        XCTAssertEqual(matches.count, 2)
        XCTAssertTrue(store.linkLead("lead-chen", to: LocalFixtures.directory[6]))
        let linked = store.watchedPeople.first { $0.id == "lead-chen-wx" }
        XCTAssertEqual(linked?.initialInterest, "「明年打算搬两条线去越南，税务审计谁懂？」")
        XCTAssertTrue(linked?.fromLead == true)
        XCTAssertEqual(store.data.activity.first?.category, "客户流转 · 获客 → 养客")
        XCTAssertTrue(store.rememberLead("lead-li", handle: "li_autoparts"))
        XCTAssertEqual(store.matchContact("li_autoparts"), .waiting)
        service.includeNewContact = true
        store.refreshFriends()
        await finishWork(store, tab: .nurture)
        XCTAssertTrue(store.watchedPeople.contains { $0.id == "lead-li-wx" && $0.fromLead })
        store.ignoreLead("lead-dapeng")
        XCTAssertEqual(store.data.mutedTopics["family"], 1)
        store.submit("再找七座", on: .acquisition)
        await finishWork(store, tab: .acquisition)
        XCTAssertTrue(store.activeLeads.isEmpty)
    }

    @MainActor
    func testNaturalReminderCreatesTaskAndFiresOnce() {
        var time = referenceTime(hour: 10)
        let store = makeStore(now: { time })
        store.submit("中午12点提醒我回周明", on: .nurture)
        let reminder = tryUnwrap(store.data.tasks.first)
        XCTAssertEqual(reminder.title, "提醒你回周明")
        XCTAssertEqual(reminder.kind, .reminder)
        XCTAssertEqual(reminder.due, referenceTime(hour: 12))
        XCTAssertEqual(store.activeTaskCount, 4)
        XCTAssertEqual(DailyTime.parse("下午 三点半"), .init(hour: 15, minute: 30))
        XCTAssertNil(DailyTime.parse("27:00"))
        time = referenceTime(hour: 12)
        store.tick()
        store.tick()
        XCTAssertEqual(store.data.tasks.first?.status, .done)
        XCTAssertEqual(store.entries(for: .nurture).filter { $0.text.contains("到点了") }.count, 1)
    }

    @MainActor
    func testTaskRecommendationEditLifecycle() {
        let store = makeStore()
        XCTAssertEqual(store.recommendations.count, 4)
        store.saveTask(.recommendation("weather"), instruction: "早上八点说下天气")
        let created = tryUnwrap(store.data.tasks.first)
        XCTAssertEqual(created.kind, .weather)
        XCTAssertEqual(created.title, "天气提醒与轻松一刻")
        XCTAssertEqual(store.recommendations.count, 3)
        store.saveTask(.task(created.id), instruction: "早上九点提醒带伞")
        XCTAssertEqual(store.task(created.id)?.instruction, "早上九点提醒带伞")
        store.changeTask(created.id, to: .paused)
        XCTAssertEqual(store.task(created.id)?.status, .paused)
        store.changeTask(created.id, to: .done)
        XCTAssertEqual(store.task(created.id)?.status, .done)
        store.deleteTask(created.id)
        XCTAssertNil(store.task(created.id))
        XCTAssertEqual(store.recommendations.count, 4)
    }

    @MainActor
    func testFirstBindingExpirationSeparateConfirmationRetryAndPush() async {
        var time = referenceTime(hour: 10)
        let service = LocalSokerService()
        let store = makeStore(service: service, now: { time })
        store.data.weChat = .init(phase: .unbound, hasAccount: false, pushBound: false)
        store.data.people = []
        store.startWeChatLogin()
        await settle()
        XCTAssertEqual(store.data.weChat.phase.challenge?.secondsRemaining(at: time), 180)
        time.addTimeInterval(180)
        store.tick()
        XCTAssertEqual(store.data.weChat.phase, .loginExpired)
        store.startWeChatLogin()
        await settle()
        guard let code = store.data.weChat.phase.challenge else { return XCTFail("Expected renewed code") }
        store.checkWeChatCode()
        XCTAssertEqual(store.data.weChat.phase, .phoneConfirmation(code))
        service.failNextSync = true
        store.checkWeChatCode()
        XCTAssertEqual(store.data.weChat.phase, .verifyingLogin)
        await settle()
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.weChat.phase, .syncFailed)
        XCTAssertTrue(store.data.weChat.phase.hasLoginConfirmation)
        store.syncWeChatContacts()
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.weChat.phase, .scope)
        store.setScope(["manufacturing", "interest"])
        XCTAssertEqual(store.scopeCount, 5)
        store.setPriorities([])
        store.submit("每天早上八点半", on: .nurture)
        await settle()
        XCTAssertEqual(store.data.weChat.phase.challenge?.secondsRemaining(at: time), 120)
        time.addTimeInterval(120)
        store.tick()
        XCTAssertEqual(store.data.weChat.phase, .pushExpired)
        store.issuePushCode()
        await settle()
        store.checkWeChatCode()
        XCTAssertTrue(store.entries(for: .nurture).last?.text.contains("你先去忙，有值得跟进的消息，我第一时间叫你") == true)
        await settle()
        await finishWork(store, tab: .nurture)
        XCTAssertEqual(store.data.weChat.phase, .active)
        XCTAssertTrue(store.data.weChat.pushBound)
        XCTAssertTrue(store.entries(for: .nurture).contains { $0.text.contains("见面早报") })
        XCTAssertFalse(store.entries(for: .nurture).contains { $0.role == .weChat })
    }

    @MainActor
    private func settle() async {
        try? await Task.sleep(for: .milliseconds(180))
    }

    @MainActor
    func testSkipClawbotCompletesSameAuthorizationRowAndResetClearsHistory() async throws {
        let store = makeStore()
        store.setWeChatPhase(.time)
        let authorizationID = try XCTUnwrap(store.entries(for: .nurture).last?.id)
        store.append(.user("我先忙"), to: .nurture)
        store.chooseReportTime(.init(hour: 8, minute: 30))
        XCTAssertEqual(store.entries(for: .nurture).last?.id, authorizationID)
        await settle()
        store.finishWeChatSetup(pushBound: false)
        XCTAssertEqual(store.entries(for: .nurture).last?.id, authorizationID)
        XCTAssertTrue(store.entries(for: .nurture).last?.text.contains("在 App 内第一时间通知") == true)
        XCTAssertFalse(store.data.weChat.pushBound)
        store.signOut()
        XCTAssertFalse(store.data.signedIn)
        XCTAssertEqual(store.data.weChat.phase, .unbound)
        XCTAssertTrue(store.data.tasks.isEmpty && store.data.people.isEmpty && store.data.receipts.isEmpty)
        XCTAssertFalse(store.entries(for: .nurture).contains { $0.text == "我先忙" })
    }

    @MainActor
    func testOfflineGraceNightSilenceAndBothRestorePaths() async {
        var time = referenceTime(hour: 23)
        let service = LocalSokerService()
        let store = makeStore(service: service, now: { time })
        let scope = store.data.weChat.scope
        let priority = store.watchedPeople.filter(\.focused).map(\.id)
        let reportTime = store.data.reportTime
        store.receiveWeChatHealth(isConnected: false, observedAt: time.addingTimeInterval(-100))
        store.tick()
        XCTAssertEqual(store.data.weChat.phase, .active)
        time.addTimeInterval(81)
        store.tick()
        XCTAssertEqual(store.data.weChat.phase, .offline)
        XCTAssertFalse(store.data.weChat.disconnectNoticeSent)
        XCTAssertFalse(store.canUseWeChat())
        time.addTimeInterval(9 * 3600)
        store.tick()
        XCTAssertTrue(store.data.weChat.disconnectNoticeSent)
        store.startFastRestore()
        await settle()
        store.checkWeChatCode()
        await settle()
        XCTAssertEqual(store.data.weChat.phase, .active)
        XCTAssertEqual(store.data.weChat.scope, scope)

        store.receiveWeChatHealth(isConnected: false, observedAt: time.addingTimeInterval(-181))
        store.tick()
        service.failFastRestore = true
        store.startFastRestore()
        await settle()
        store.checkWeChatCode()
        XCTAssertEqual(store.data.weChat.phase, .fastFailed)
        store.startWeChatLogin()
        await settle()
        store.checkWeChatCode()
        store.checkWeChatCode()
        await settle()
        XCTAssertEqual(store.data.weChat.phase, .active)
        XCTAssertEqual(store.watchedPeople.filter(\.focused).map(\.id), priority)
        XCTAssertEqual(store.data.reportTime, reportTime)
    }

    @MainActor
    func testPriorityAlertWaitsUntilQuietHoursEnd() {
        var time = referenceTime(hour: 23)
        let service = LocalSokerService()
        let store = makeStore(service: service, now: { time })
        let late = Moment(id: "late-moment", contactID: "zhou", name: "周明", signal: .question,
                          shortAction: "刚问了一件事", copy: "月底前想核对厂房的电费。", hoursAgo: 0.02)
        service.extraMoments = [late]
        store.tick()
        XCTAssertEqual(store.data.deferredVIPs, [late.id])
        XCTAssertFalse(store.data.vipSeen.contains(late.id))

        time = DailyTime.calendar.date(byAdding: .hour, value: 9, to: time)!
        service.extraMoments[0].hoursAgo = 9
        store.tick()
        store.tick()
        XCTAssertNil(store.data.deferredVIPs)
        XCTAssertTrue(store.data.vipSeen.contains(late.id))
        XCTAssertEqual(store.entries(for: .nurture).filter { $0.text.contains(late.copy) }.count, 1)
    }

    @MainActor
    func testReportVariantsAndUnavailableArticleUseOnlyEvidence() {
        let clock = referenceTime(hour: 8)
        let fixtures = LocalFixtures.moments
        let rich = NurturePolicy.report(.automatic, moments: fixtures, scopeCount: 6, tone: .playful, quietStreak: 0, now: clock)
        XCTAssertEqual(rich.kind, .rich)
        let text = rich.entry.text
        let sections = text.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
        XCTAssertTrue(sections.first?.contains("周明**（转发冯骥长文）") == true)
        XCTAssertTrue(text.contains("工具人人能用"))
        XCTAssertNotNil(rich.entry.trace)
        XCTAssertEqual(Set(rich.targets.map(\.id)).count, rich.targets.count)

        let quietMoments = fixtures.filter { $0.level == .light || $0.level == .discard || $0.hoursAgo > 24 }
        let quiet = NurturePolicy.report(.automatic, moments: quietMoments, scopeCount: 6, tone: .playful, quietStreak: 2, now: clock)
        XCTAssertEqual(quiet.kind, .quiet)
        XCTAssertEqual(quiet.targets.count, 1)
        let fourth = NurturePolicy.report(.automatic, moments: quietMoments, scopeCount: 6, tone: .playful, quietStreak: 3, now: clock)
        XCTAssertEqual(fourth.kind, .dayFour)

        var unavailable = tryUnwrap(fixtures.first { $0.id == "zhou-yocar" })
        unavailable.article = .init(title: "测试文章", caption: "看完想给他多一点时间", body: nil, findings: "", icebreaker: "")
        let deepRead = tryUnwrap(NurturePolicy.deepRead(unavailable))
        XCTAssertTrue(deepRead.text.contains("这篇正文没读到"))
        XCTAssertTrue(deepRead.text.contains("看完想给他多一点时间"))
        XCTAssertFalse(deepRead.text.contains("18%"))
        var blank = unavailable
        blank.article = .init(title: "预算", caption: "还要再算", body: " \n", findings: "不该出现的涨幅",
                              icebreaker: "不该采用的建议", publisher: "行业观察")
        let blankReport = NurturePolicy.report(.vip, moments: [blank], scopeCount: 1, tone: .crisp, quietStreak: 0, now: clock)
        XCTAssertNil(blank.article?.readableBody)
        XCTAssertTrue(blankReport.memories.isEmpty)
        XCTAssertEqual(blank.card.displayFact, NurturePolicy.unreadArticle)
        XCTAssertNil(blank.card.article?.findings)
        XCTAssertNil(blank.card.article?.icebreaker)
    }

    @MainActor
    private func makeStore(service: LocalSokerService? = nil, now: @escaping () -> Date = Date.init) -> SokerStore {
        SokerStore(service: service ?? LocalSokerService(), now: now, persistenceKey: nil, workSeconds: 0.06)
    }

    @MainActor
    private func finishWork(_ store: SokerStore, tab: SokerTab) async {
        for _ in 0..<30 {
            if store.work[tab] == nil { return }
            try? await Task.sleep(for: .milliseconds(30))
        }
        XCTFail("Work did not finish")
    }

    private func referenceTime(hour: Int) -> Date {
        DailyTime.calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: hour))!
    }

    private func tryUnwrap<T>(_ optional: T?, file: StaticString = #filePath, line: UInt = #line) -> T {
        try! XCTUnwrap(optional, file: file, line: line)
    }
}
