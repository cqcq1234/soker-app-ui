import XCTest
import SwiftUI
@testable import Soker

final class SokerEngineTests: XCTestCase {
    @MainActor
    func testFirstRunPracticesActionsOnSharedContentAndPreservesOnboarding() async throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let store = SokerStore(service: LocalSokerService(), preferences: defaults, persistenceKey: "first", workSeconds: 0.06)
        XCTAssertEqual(store.data.weChat.phase, .unbound)
        store.submit("给他们点个赞", on: .nurture)
        XCTAssertEqual(store.work[.nurture]?.kind, .like)
        await complete(store, tab: .nurture)
        XCTAssertFalse(store.data.receipts.isEmpty)
        store.submit("许明刚发了条朋友圈：“第一批样品到店了”", on: .nurture)
        let post = try XCTUnwrap(store.data.sharedPracticeMoments?.first)
        XCTAssertEqual(post.name, "许明")
        XCTAssertEqual(post.copy, "第一批样品到店了")
        store.submit("可以帮我给这条朋友圈点个赞吗？", on: .nurture)
        XCTAssertEqual(store.work[.nurture]?.kind, .like)
        await complete(store, tab: .nurture)
        XCTAssertTrue(store.data.receipts.values.contains { $0.target.id == post.id && $0.kind == .like })
        store.submit("给他拟评论", on: .nurture)
        XCTAssertEqual(store.work[.nurture]?.kind, .think)
        await complete(store, tab: .nurture)
        XCTAssertEqual(store.data.pendingDrafts[.nurture]?.target.id, post.id)
        XCTAssertEqual(store.data.pendingDrafts[.nurture]?.options.count, 3)
        store.submit("发第1句", on: .nurture)
        XCTAssertEqual(store.work[.nurture]?.kind, .comment)
        await complete(store, tab: .nurture)
        XCTAssertTrue(store.data.receipts.values.contains { $0.target.id == post.id && $0.kind == .comment })
        store.submit("中午12点提醒我回许明", on: .nurture)
        XCTAssertEqual(store.work[.nurture]?.kind, .fileTask)
        XCTAssertEqual(store.activeTaskCount, 1)
        let duringAnimation = SokerStore(service: LocalSokerService(), preferences: defaults, persistenceKey: "first")
        XCTAssertEqual(duringAnimation.activeTaskCount, 1)
        XCTAssertTrue(duringAnimation.entries(for: .nurture).last?.text.contains("已经放进") == true)
        await complete(store, tab: .nurture)
        store.submit("陈厂长已加微信", on: .acquisition)
        XCTAssertEqual(store.work[.acquisition]?.kind, .fileCustomer)
        await complete(store, tab: .acquisition)
        XCTAssertTrue(store.watchedPeople.contains { $0.id == "lead-chen-wx" && $0.fromLead })
        XCTAssertEqual(store.data.weChat.phase, .unbound)
        let reopened = SokerStore(service: LocalSokerService(), preferences: defaults, persistenceKey: "first", workSeconds: 0.06)
        reopened.submit("许明发了条朋友圈：刚做完手术，帮我给这条点个赞", on: .nurture)
        XCTAssertNil(reopened.work[.nurture])
        XCTAssertEqual(reopened.data.sharedPracticeMoments?.count, 2)
        XCTAssertEqual(reopened.data.receipts.count, store.data.receipts.count)
    }

    func testSemanticMarkdownCleanupAndClawbotCapabilities() {
        let source = "# 一条消息\n---\n- **周明**（文章）：有更新✨\n> 客户原话\n| 表 | 格 |\n\u{60}\u{60}\u{60}swift\nprint(1)\n\u{60}\u{60}\u{60}\n**这段文字太长不能全部加粗**"
        let expected = "一条消息\n\n• 「周明」（文章）：有更新\n▏ 客户原话\n\n这段文字太长不能全部加粗"
        XCTAssertEqual(ChannelMarkdown.plainText(source), expected)
        XCTAssertEqual(ChannelMarkdown.plainText(source, supportsBold: true),
                       expected.replacingOccurrences(of: "「周明」", with: "**周明**"))
        XCTAssertEqual(ChannelMarkdown.clean("1. （专业共鸣）\n> 草稿正文"), "1. （专业共鸣）\n> 草稿正文")
    }

    func testSuggestionsAndReportCardsSurviveReloadAndOldChatStillDecodes() throws {
        let raw = #"{"reply_markdown":"要先看看哪位？","pending_action":{"type":"none"},"suggested_replies":["给周明拟评论","给周明拟评论","讲讲API","试一下✨","这句话实在太长所以不适合当作快捷输入推荐","给他们点个赞","中午12点提醒我回周明","第四条"]}"#
        let response = try JSONDecoder().decode(SokerEngineResponse.self, from: Data(raw.utf8))
        XCTAssertEqual(response.chatEntry.suggestedReplies, ["给周明拟评论", "给他们点个赞", "中午12点提醒我回周明"])
        let old = #"{"id":"61DD591F-C2EE-42A9-9A58-5942B20C31D9","role":"assistant","text":"昨天的消息"}"#
        XCTAssertNil(try JSONDecoder().decode(ChatEntry.self, from: Data(old.utf8)).report)
        let report = NurturePolicy.report(.rich, moments: LocalFixtures.moments, scopeCount: 6, tone: .playful,
                                          quietStreak: 0, now: Date(), focusedIDs: ["zhao", "zhou"])
        let saved = try JSONDecoder().decode(ChatEntry.self, from: JSONEncoder().encode(report.entry))
        let layout = try XCTUnwrap(saved.report)
        XCTAssertEqual(layout.sections.map(\.title), ["重点先看", "顺手推进", "顺带一乐"])
        XCTAssertEqual(layout.adNote, "另外跳过了 5 条硬广。")
        let article = try XCTUnwrap(layout.sections.first?.cards.first?.article)
        XCTAssertEqual(article.id, "zhou-yocar")
        XCTAssertEqual(article.caption, LocalFixtures.article.caption)
        XCTAssertTrue(article.readingPoints?.count == 3)
        XCTAssertTrue(ChannelMarkdown.plainText(layout.markdown).contains("▏ " + LocalFixtures.article.caption))
        XCTAssertEqual(saved.suggestedReplies?.count, 3)
        XCTAssertEqual(article.sourceLink?.absoluteString, LocalFixtures.article.originalURL)
    }

    func testArticleSourceSurvivesReportArchiveAndRejectsNonArticleDestinations() throws {
        var moment = try XCTUnwrap(LocalFixtures.moments.first { $0.article != nil })
        let url = "https://mp.weixin.qq.com/s?__biz=test&mid=1&idx=1&sn=example"
        moment.article?.originalURL = url
        let entry = NurturePolicy.report(.rich, moments: [moment], scopeCount: 1, tone: .crisp,
                                         quietStreak: 0, now: .now).entry
        let saved = try JSONDecoder().decode(ChatEntry.self, from: JSONEncoder().encode(entry))
        XCTAssertEqual(saved.report?.sections.first?.cards.first?.article?.sourceLink?.absoluteString, url)
        for invalid in ["https://mp.weixin.qq.com/", "https://mp.weixin.qq.com/s", "https://example.com/s/one", "file:///s/one"] {
            XCTAssertNil(ReportArticle.weChatLink(invalid))
        }
        XCTAssertTrue(entry.text.contains("**建议**"))
        let report = LocalFixtures.initial(now: .now).chats[.nurture]?.last?.report
        XCTAssertTrue(report?.lightNote?.contains("硬广") == true)
        XCTAssertTrue(report?.lightNote?.contains("风太大") == true)
        XCTAssertFalse(report?.lightNote?.contains("建议") == true)
    }

    @MainActor
    func testQuestionCanFinishWhileAnotherActionKeepsItsOwnProgress() async throws {
        let store = SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 1.5,
                               engine: ReadOnlyTestEngine())
        store.submit("给他们点个赞", on: .nurture)
        let actionID = try XCTUnwrap(store.work[.nurture]?.id)
        store.submit("为什么客户会换供应商？", on: .nurture)
        for _ in 0..<30 where store.concurrentQuestions.count > 0 { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertEqual(store.entries(for: .nurture).last?.text, "先问问交期和质量哪一项影响更大。")
        XCTAssertEqual(store.work[.nurture]?.id, actionID)
        store.signOut()
        XCTAssertTrue(store.concurrentQuestions.isEmpty)
    }

    func testInterleavedLegacyReportIsGroupedOnceInReadingOrder() throws {
        let items = LocalFixtures.moments
        let report = NurturePolicy.report(.rich, moments: items, scopeCount: 6, tone: .playful, quietStreak: 0,
                                          now: .now, focusedIDs: ["zhao", "lin"])
        let layout = try XCTUnwrap(report.entry.report)
        XCTAssertEqual(layout.sections.map(\.title), ["重点先看", "顺手推进", "顺带一乐"])
        XCTAssertEqual(layout.sections[0].cards.map(\.title), ["赵景明", "林疏影"])
        let data = try JSONEncoder().encode(layout)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let sections = try XCTUnwrap(old["sections"] as? [[String: Any]])
        let priority = try XCTUnwrap(sections[0]["cards"] as? [[String: Any]])
        old["sections"] = [sections[1], ["title": "重点先看 · 重要客户", "cards": [priority[0]]], sections[2],
                           ["title": "重点先看 · 回了你", "cards": priority]]
        let loaded = try JSONDecoder().decode(ReportLayout.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(loaded.sections.map(\.title), layout.sections.map(\.title))
        XCTAssertEqual(loaded.sections[0].cards.count, 2)
    }

    @MainActor
    func testAdviceQuestionsDoNotExecuteActionsOrOpenDraftSelectors() {
        let input = SokerEngineInput(userText: "", conversationHistory: [], currentTab: .nurture, customers: [],
                                     tasks: [], toneStyle: .playful)
        for question in ["怎么写客户私信？", "给他们点赞合适吗", "如何解读周明的文章", "早报有什么用", "分析一下这次见面的节奏", "举例说明点赞的风险", "我应该给他们点赞还是评论", "我有点担心频繁点赞"] {
            let turn = SokerEngineInput(userText: question, conversationHistory: [], currentTab: input.currentTab,
                                        customers: [], tasks: [], toneStyle: .playful)
            let plan = LocalSmartMockEngine().plan(for: turn)
            if case .remoteReply = plan.operation {} else { XCTFail(question) }
            XCTAssertEqual(plan.response.pendingAction.type, .none)
        }
    }

    @MainActor
    func testPoliteDraftRequestStoresThreeOptionsForConfirmation() async throws {
        let store = makeStore()
        store.submit("能帮我给周明写三句评论吗？", on: .nurture)
        await complete(store, tab: .nurture)
        XCTAssertEqual(store.data.pendingDrafts[.nurture]?.target.name, "周明")
        XCTAssertEqual(store.data.pendingDrafts[.nurture]?.options.count, 3)
        XCTAssertTrue(store.data.receipts.isEmpty)
    }

    @MainActor
    func testArticleShortcutPinsThePostAndLikeUntilTheUserConfirms() async throws {
        let service = LocalSokerService()
        let store = SokerStore(service: service, persistenceKey: nil, workSeconds: 0.05)
        var older = try XCTUnwrap(LocalFixtures.moments.first { $0.id == "zhou-yocar" })
        older.hoursAgo = 30
        service.extraMoments = [.init(id: "second-share", contactID: "zhou", name: "周明", signal: .link,
                                      shortAction: "分享文章", copy: "另一笔账", hoursAgo: 0.1, article: older.article)]
        store.submit("顺着这篇给周明拟评论", on: .nurture, selectedMomentID: older.id)
        await complete(store, tab: .nurture)
        let draft = try XCTUnwrap(store.data.pendingDrafts[.nurture])
        XCTAssertEqual(draft.target.id, older.id)
        XCTAssertEqual(draft.message.text.components(separatedBy: "\n").first, "**周明**")
        XCTAssertEqual(draft.message.text.components(separatedBy: "\n").filter { $0.hasPrefix("> ") }.count, 3)
        XCTAssertEqual(store.entries(for: .nurture).last?.suggestedReplies, ["发第1句", "再随意点", "顺便点个赞"])
        XCTAssertTrue(store.data.receipts.isEmpty)
        store.submit("顺便点个赞", on: .nurture)
        await complete(store, tab: .nurture)
        XCTAssertEqual(store.data.receipts.values.first?.target.id, older.id)
        XCTAssertEqual(store.data.receipts.values.first?.kind, .like)
        store.submit("顺着这篇给周明拟评论", on: .nurture, selectedMomentID: "removed")
        XCTAssertNil(store.data.pendingDrafts[.nurture])
    }

    func testArticleQuotationUsesOriginalPunctuationAndRejectsInventedNumbers() {
        let source = ["明年预算要重算了", "电价涨了18%。"]
        XCTAssertEqual(ChannelMarkdown.groundedQuotes(in: "读过了。\n\n> 明年预算要重算了。", sources: source),
                       "读过了。\n\n> 明年预算要重算了")
        XCTAssertNil(ChannelMarkdown.groundedQuotes(in: "> 电价涨了19%。", sources: source))
        XCTAssertTrue(ChannelMarkdown.groundedQuotes(in: "可以先聊电费。", sources: source)?.contains("> 明年预算要重算了") == true)
    }

    func testBothChannelsStripNestedAndTableSyntax() {
        let rendered = ChannelMarkdown.clean("### 今天 ###\n品名 | 总量\n--- | ---\n苹果 | 12\n\n- [x] __事实__\n  - > > 客户原话")
        XCTAssertEqual(rendered, "今天\n\n- 事实\n> 客户原话")
        XCTAssertEqual(ChannelMarkdown.plainText(rendered), "今天\n\n• 事实\n▏ 客户原话")
    }

    @MainActor
    func testLikeDefaultsToTheReportAndClarificationResumesWithOnlyAName() async {
        let store = makeStore()
        store.submit("给他们点个赞", on: .nurture)
        XCTAssertEqual(store.work[.nurture]?.kind, .like)
        store.select(.tasks)
        XCTAssertEqual(store.relay?.kind, .like)
        await complete(store, tab: .nurture)
        XCTAssertEqual(store.data.receipts.count, 4)
        XCTAssertTrue(store.data.receipts.values.contains { $0.target.id == "zhao-night" })

        let empty = makeStore()
        empty.data.reportTargets = []
        empty.data.chats[.nurture] = []
        empty.submit("给他们点个赞", on: .nurture)
        XCTAssertNil(empty.work[.nurture])
        XCTAssertNotNil(empty.data.conversations?[.nurture]?.pendingIntent)
        empty.submit("赵景明", on: .nurture)
        XCTAssertEqual(empty.work[.nurture]?.kind, .like)
        await complete(empty, tab: .nurture)
        XCTAssertEqual(empty.data.receipts.values.first?.target.name, "赵景明")
        XCTAssertNil(empty.data.conversations?[.nurture]?.pendingIntent)
    }

    @MainActor
    func testActionKeepsOneReplyIDWhenUserInterjectsOrChangesTab() async throws {
        let store = makeStore()
        store.submit("给周明点个赞", on: .nurture)
        let user = try XCTUnwrap(store.entries(for: .nurture).last)
        let reply = try XCTUnwrap(store.replySlots[.nurture]?.first)
        XCTAssertFalse(reply.canExpand)
        XCTAssertEqual(store.presentedEntries(for: .nurture).suffix(2).map(\.id), [user.id, reply.id])
        XCTAssertEqual(store.work[.nurture]?.replyID, reply.id)
        XCTAssertTrue(store.work[.nurture]?.acknowledgement?.contains("周明") == true)
        XCTAssertFalse(store.entries(for: .nurture).contains { $0.id == reply.id })

        store.submit("我等一下", on: .nurture)
        let interjection = try XCTUnwrap(store.entries(for: .nurture).first { $0.text == "我等一下" })
        store.select(.tasks)
        XCTAssertEqual(store.relay?.replyID, reply.id)
        await complete(store, tab: .nurture)

        let entries = store.presentedEntries(for: .nurture)
        let userIndex = try XCTUnwrap(entries.firstIndex { $0.id == user.id })
        XCTAssertEqual(entries[userIndex + 1].id, reply.id)
        XCTAssertTrue(entries[userIndex + 1].text.contains("点上赞了"))
        XCTAssertEqual(entries[userIndex + 2].id, interjection.id)
        XCTAssertEqual(entries.filter { $0.id == reply.id }.count, 1)
        XCTAssertTrue(store.replySlots[.nurture]?.isEmpty == true)
        XCTAssertNil(store.relay)
    }

    @MainActor
    func testShortReplyReusesThinkingRowWithoutAnActionStage() throws {
        let store = makeStore()
        store.submit("改早报时间", on: .nurture)
        let slot = try XCTUnwrap(store.replySlots[.nurture]?.last)
        XCTAssertFalse(slot.canExpand)
        XCTAssertNil(store.work[.nurture])
        let reply = try XCTUnwrap(store.presentedEntries(for: .nurture).last)
        XCTAssertEqual(reply.id, slot.id)
        XCTAssertTrue(reply.text.contains("想改到几点"))
        XCTAssertEqual(store.presentedEntries(for: .nurture).filter { $0.id == slot.id }.count, 1)
    }

    @MainActor
    func testShorthandConfirmationAndDraftRewrite() async {
        for command in ["发1", "就第一条"] {
            let store = makeStore()
            store.submit("给赵景明拟私信", on: .nurture)
            await complete(store, tab: .nurture)
            let original = store.data.pendingDrafts[.nurture]
            store.submit("再随意点", on: .nurture)
            XCTAssertEqual(store.work[.nurture]?.kind, .think)
            await complete(store, tab: .nurture)
            let options = store.data.pendingDrafts[.nurture]?.options
            XCTAssertEqual(options?.count, 3)
            XCTAssertNotEqual(options, original?.options)
            store.submit(command, on: .nurture)
            XCTAssertEqual(store.work[.nurture]?.kind, .comment)
            await complete(store, tab: .nurture)
            XCTAssertEqual(store.data.receipts.values.first?.text, options?.first?.text)
            XCTAssertEqual(store.data.receipts.values.first?.kind, .directMessage)
        }
    }

    @MainActor
    func testTransferAndTaskCanContinueWithShortReplies() async {
        let store = makeStore()
        store.submit("陈厂长已加微信", on: .acquisition)
        XCTAssertTrue(store.watchedPeople.contains { $0.id == "lead-chen-wx" && $0.fromLead })
        XCTAssertEqual(store.data.activity.first?.category, "客户流转 · 获客 → 养客")
        await complete(store, tab: .acquisition)
        store.submit("老李已加微信", on: .acquisition)
        XCTAssertNotNil(store.data.conversations?[.acquisition]?.pendingIntent)
        store.submit("li_autoparts", on: .acquisition)
        XCTAssertEqual(store.activeLeads.first { $0.id == "lead-li" }?.pendingHandle, "li_autoparts")
        store.submit("提醒我回周明", on: .tasks)
        XCTAssertEqual(store.activeTaskCount, 3)
        store.submit("中午12点", on: .tasks)
        XCTAssertEqual(store.activeTaskCount, 4)
        XCTAssertEqual(store.data.tasks.first?.kind, .reminder)
    }

    @MainActor
    func testDecodesFencedJSONWithOptionalActionFields() throws {
        let fence = String(repeating: "\u{0060}", count: 3)
        let input = #"{"reply_markdown":"先把时间对一对。","trace":null,"mascot":{"mood":"curious","pill_text":"想一想","duration_ms":2200},"activity_log":null,"pending_action":{"type":"none"}}"#
        let result = try RemoteLLMEngine.decode(fence + "json\n" + input + "\n" + fence)
        XCTAssertEqual(result.mascot?.mood, .curious)
        XCTAssertEqual(result.mascot?.durationMS, 2_200)
        XCTAssertEqual(result.pendingAction.type, .none)
        XCTAssertEqual(result.pendingAction.targets, [])
        let roundTrip = try JSONDecoder().decode(SokerEngineResponse.self, from: JSONEncoder().encode(result))
        XCTAssertEqual(roundTrip, result)
    }

    @MainActor
    func testModelOutputCannotPerformAnUnconfirmedAction() async {
        let store = SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 0.05,
                               engine: UnexpectedActionEngine())
        store.submit("今晚聊些什么", on: .nurture)
        XCTAssertEqual(store.work[.nurture]?.kind, .think)
        await complete(store, tab: .nurture)
        XCTAssertTrue(store.data.receipts.isEmpty)
        XCTAssertEqual(store.activeTaskCount, 3)
        XCTAssertFalse(store.entries(for: .nurture).contains { $0.text == "已帮你送出" })
    }

    @MainActor
    func testCompactScopeAndWaitingStageInNativePhoneWindow() async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let idleTimer = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = idleTimer }
        let store = SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 4)
        let host = UIHostingController(rootView: PickerReviewHost(store: store, picker: nil))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            previous?.makeKey()
        }
        func capture(_ name: String) {
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { context in
                if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) { window.layer.render(in: context.cgContext) }
            }
            let shot = XCTAttachment(image: image)
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        try await Task.sleep(for: .milliseconds(650))
        capture("日报阅读层次")
        store.data.chats[.nurture] = [.time("今天")]
        store.setWeChatPhase(.unbound)
        store.startWeChatLogin()
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(store.data.weChat.phase, .preparingLogin)
        capture("登录码扫描取景")

        store.setWeChatPhase(.syncFailed)
        store.syncWeChatContacts()
        try await Task.sleep(for: .milliseconds(1500))
        XCTAssertEqual(store.work[.nurture]?.kind, .sync)
        capture("联系人同步官方IP")
        let deadline = ContinuousClock.now.advanced(by: .seconds(8))
        while store.data.weChat.phase != .scope && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(90))
        }
        XCTAssertEqual(store.data.weChat.phase, .scope)
        host.rootView = PickerReviewHost(store: store, picker: .scope)
        try await Task.sleep(for: .milliseconds(1100))
        XCTAssertNotNil(host.presentedViewController)
        capture("关注客户实测高度")
        host.rootView = PickerReviewHost(store: store, picker: nil)
        try await Task.sleep(for: .milliseconds(450))
        store.setScope(store.initialScopeSelection)
        host.rootView = PickerReviewHost(store: store, picker: .priority)
        try await Task.sleep(for: .milliseconds(850))
        XCTAssertNotNil(host.presentedViewController)
        capture("重要客户筛选抽屉")
        host.rootView = PickerReviewHost(store: store, picker: nil)
        try await Task.sleep(for: .milliseconds(450))
        store.setPriorities(["zhou", "chen"])
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertEqual(store.data.weChat.phase, .time)
        capture("早报三个时段")
    }

    @MainActor
    func testColdProcessUsesDeviceConfigurationForRealConversationAndRewrite() async throws {
        guard ProcessInfo.processInfo.environment["SOKER_VERIFY_REMOTE"] == "1" else {
            throw XCTSkip("Enable the configured model to run the integration test.")
        }
        // The empty environment forces a physical phone to use the app's durable Keychain item.
        let config = try XCTUnwrap(LLMConfiguration.load(environment: [:]))
        let store = SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 0.1,
                               engine: RemoteLLMEngine(configuration: config))
        func answer(_ text: String) async throws -> ChatEntry {
            store.submit(text, on: .nurture)
            let deadline = ContinuousClock.now.advanced(by: .seconds(100))
            while store.work[.nurture] != nil && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(80))
            }
            XCTAssertNil(store.work[.nurture])
            let entry = try XCTUnwrap(store.entries(for: .nurture).last)
            XCTAssertEqual(entry.role, .assistant)
            return entry
        }
        let a = Int.random(in: 310...589), b = Int.random(in: 35...79)
        let math = try await answer("客户订了\(a)件，又加了\(b)件，一共多少件？只给阿拉伯数字。")
        XCTAssertTrue(math.text.contains(String(a + b)), math.text)
        let advice = try await answer("周明转发的文章标题是什么？只说标题。")
        XCTAssertTrue(advice.text.contains("后AI时代最重要的问题"), advice.text)
        _ = try await answer("给周明拟评论")
        let first = try XCTUnwrap(store.data.pendingDrafts[.nurture])
        XCTAssertEqual(first.options.count, 3)
        XCTAssertNotEqual(first.options, LocalFixtures.draftOptions(target: first.target, kind: first.kind))
        _ = try await answer("换个口吻，更轻松一些")
        let second = try XCTUnwrap(store.data.pendingDrafts[.nurture])
        XCTAssertEqual(second.options.count, 3)
        XCTAssertNotEqual(first.options, second.options)
        XCTAssertTrue(store.data.receipts.isEmpty)
    }

    @MainActor
    func testNativeComposerSendsFreeQuestionWithPhoneConfiguration() async throws {
        guard ProcessInfo.processInfo.environment["SOKER_VERIFY_REMOTE"] == "1" else {
            throw XCTSkip("Run with a configured conversation model.")
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        let config = try XCTUnwrap(LLMConfiguration.load(environment: [:]))
        let store = SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 0.1,
                               engine: RemoteLLMEngine(configuration: config))
        let window = try XCTUnwrap(scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first)
        let previous = window.rootViewController
        window.rootViewController = UIHostingController(rootView: SokerRoot(store: store))
        window.makeKeyAndVisible()
        defer { window.rootViewController = previous }
        try await Task.sleep(for: .milliseconds(450))
        // Asking to edit the report time focuses the same field used for any conversation.
        store.awaitingReportTime = true
        try await Task.sleep(for: .milliseconds(600))

        func composer(in view: UIView) -> UITextField? {
            if let field = view as? UITextField { return field }
            for child in view.subviews {
                if let field = composer(in: child) { return field }
            }
            return nil
        }
        let keyboardDeadline = ContinuousClock.now.advanced(by: .seconds(4))
        while composer(in: window) == nil && ContinuousClock.now < keyboardDeadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        let field = try XCTUnwrap(composer(in: window), "focused request \(store.awaitingReportTime), scene \(scene.activationState.rawValue)")
        let a = Int.random(in: 250...480), b = Int.random(in: 20...69)
        let question = "我有\(a)件样品，又到\(b)件，一共几件？只回答数字。"
        field.insertText(question)
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertEqual(field.text, question)
        field.sendActions(for: .editingChanged)
        try await Task.sleep(for: .milliseconds(100))
        field.sendActions(for: .editingDidEndOnExit)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(store.entries(for: .nurture).contains { $0.role == .user && $0.text == question })
        let deadline = ContinuousClock.now.advanced(by: .seconds(90))
        while store.work[.nurture] != nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(150))
        }
        let entry = try XCTUnwrap(store.entries(for: .nurture).last)
        XCTAssertEqual(entry.role, .assistant)
        XCTAssertTrue(entry.text.contains(String(a + b)), entry.text)
        let answer = XCTAttachment(string: "\(a) + \(b)\n" + entry.text)
        answer.name = "输入框自由发问"
        answer.lifetime = .keepAlways
        add(answer)
    }

    @MainActor
    func testNativeComposerBulkCommentsWithRealModel() async throws {
        try await verifyModelComposer(fishingDemo: false)
    }

    @MainActor
    func testFishingCustomerThenReportThenSendFromDeviceComposer() async throws {
        try await verifyModelComposer(fishingDemo: true)
    }

    @MainActor
    func testSixModelSelectedRenderModesOnDevice() async throws {
        try await verifyModelComposer(fishingDemo: false, editorialDemo: true)
    }

    @MainActor
    private func verifyModelComposer(fishingDemo: Bool, editorialDemo: Bool = false) async throws {
        guard ProcessInfo.processInfo.environment["SOKER_VERIFY_REMOTE"] == "1" else {
            throw XCTSkip("Run with a configured conversation model.")
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        let config = try XCTUnwrap(LLMConfiguration.load(environment: [:]))
        let engine = RemoteLLMEngine(configuration: config)
        let store = SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 0.1, engine: engine)
        let window = try XCTUnwrap(scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first)
        let previous = window.rootViewController
        window.rootViewController = UIHostingController(rootView: SokerRoot(store: store))
        window.makeKeyAndVisible()
        defer { window.rootViewController = previous }
        try await Task.sleep(for: .milliseconds(450))
        // Asking to edit the report time focuses the same field used for any conversation.
        store.awaitingReportTime = true
        try await Task.sleep(for: .milliseconds(600))

        func composer(in view: UIView) -> UITextField? {
            if let field = view as? UITextField { return field }
            for child in view.subviews {
                if let field = composer(in: child) { return field }
            }
            return nil
        }
        let keyboardDeadline = ContinuousClock.now.advanced(by: .seconds(4))
        while composer(in: window) == nil && ContinuousClock.now < keyboardDeadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        let field = try XCTUnwrap(composer(in: window), "focused request \(store.awaitingReportTime), scene \(scene.activationState.rawValue)")
        var transcript: [String] = []
        func turn(_ text: String) async throws -> ChatEntry {
            field.becomeFirstResponder()
            field.insertText(text)
            field.sendActions(for: .editingChanged)
            try await Task.sleep(for: .milliseconds(120))
            field.sendActions(for: .editingDidEndOnExit)
            try await Task.sleep(for: .milliseconds(200))
            let deadline = ContinuousClock.now.advanced(by: .seconds(150))
            while store.work[.nurture] != nil && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertTrue(store.entries(for: .nurture).contains { $0.role == .user && $0.text == text })
            let answer = try XCTUnwrap(store.entries(for: .nurture).last)
            XCTAssertEqual(answer.role, .assistant)
            transcript += [text, answer.text]
            return answer
        }
        defer {
            let result = XCTAttachment(string: transcript.joined(separator: "\n\n"))
            result.name = "对话逐轮记录"; result.lifetime = .keepAlways; add(result)
        }
        let names = ["周明","赵景明","林疏影","王总"]
        XCTAssertNotNil(store.entries(for: .nurture).first { $0.report != nil })
        if editorialDemo {
            let cases: [(String, RenderMode)] = [
                ("测试一下风平浪静的早报", .quiet), ("模拟一条重点提醒", .vip), ("演示只有一件简单事的早报", .single),
                ("给王总拟个评论", .draft), ("给他们都拟一个评论我看看", .draft),
                ("周明转的冯骥那篇文章我不太懂，见他怎么聊不露怯？", .plain)
            ]
            for (index, item) in cases.enumerated() {
                let before = engine.acceptedResponses
                let entry = try await turn(item.0)
                XCTAssertEqual(engine.acceptedResponses, before + 1)
                XCTAssertEqual(entry.renderMode, item.1, entry.text)
                transcript.append("render_mode = " + (entry.renderMode?.rawValue ?? "缺失"))
                XCTAssertLessThanOrEqual(entry.suggestedReplies?.count ?? 0, 3)
                if let scene = item.1.scene {
                    let layout = try XCTUnwrap(entry.report)
                    XCTAssertEqual(layout.presentation, scene)
                    let cards = layout.sections.flatMap(\.cards)
                    XCTAssertFalse(cards.isEmpty)
                    if scene == .vip {
                        XCTAssertEqual(cards.count, 1)
                        XCTAssertEqual(cards.first?.article?.sourceLink?.absoluteString, LocalFixtures.article.originalURL)
                    }
                    if scene == .single { XCTAssertEqual(cards.count, 1) }
                } else if index == 3 {
                    XCTAssertEqual(store.data.pendingDrafts[.nurture]?.target.id, "wang-fish")
                    XCTAssertEqual(entry.text.components(separatedBy: "\n").filter { $0.hasPrefix("> ") }.count, 3)
                } else if index == 4 {
                    XCTAssertEqual(store.data.pendingBatch?.map(\.target.name), names)
                    XCTAssertEqual(entry.text.components(separatedBy: "\n").filter { $0.hasPrefix("> ") }.count, 4)
                } else {
                    XCTAssertNil(entry.report)
                    XCTAssertFalse(entry.text.isEmpty)
                }
                try await Task.sleep(for: .milliseconds(800))
                let shot = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                let attachment = XCTAttachment(image: shot)
                attachment.name = "对话第\(index + 1)句-" + item.1.rawValue
                attachment.lifetime = .keepAlways
                add(attachment)
            }
            transcript.append("模型：\(engine.modelName)，六句有效返回：\(engine.acceptedResponses) 次")
            let rich = try await turn("给我看有事早报")
            XCTAssertEqual(rich.renderMode, .rich)
            XCTAssertGreaterThan(rich.report?.sections.flatMap(\.cards).count ?? 0, 1)
            let receipt = try await turn("中午12点提醒我回周明")
            XCTAssertEqual(receipt.renderMode, .receipt)
            XCTAssertTrue(receipt.text.contains("周明"))
            XCTAssertTrue(store.data.tasks.contains { $0.kind == .reminder && $0.title.contains("周明") })
            let weekly = try await turn("演示每周温度小结")
            XCTAssertEqual(weekly.renderMode, .weekly)
            store.data.weChat.disconnectedAt = DailyTime.calendar.startOfDay(for: store.now()).addingTimeInterval(-3600)
            let offline = try await turn("微信昨晚断开了，还有今天的早报吗？")
            XCTAssertEqual(offline.renderMode, .offline)
            XCTAssertTrue(offline.text.contains("没看到新动态"))
            return
        }
        if fishingDemo {
            var count = engine.acceptedResponses
            let first = try await turn("给王总拟个评论")
            XCTAssertGreaterThan(engine.acceptedResponses, count)
            count = engine.acceptedResponses
            XCTAssertTrue(first.text.hasPrefix("**王总**"), first.text)
            XCTAssertEqual(first.text.components(separatedBy: "\n").filter { $0.hasPrefix("> ") }.count, 3)
            XCTAssertEqual(store.data.pendingDrafts[.nurture]?.target.id, "wang-fish")
            let second = try await turn("给他们都拟一个评论")
            XCTAssertGreaterThan(engine.acceptedResponses, count)
            count = engine.acceptedResponses
            let draft = try XCTUnwrap(store.data.pendingBatch)
            XCTAssertEqual(draft.map(\.target.name), names)
            XCTAssertEqual(second.text.components(separatedBy: "\n").filter { $0.hasPrefix("> ") }.count, 4)
            XCTAssertTrue(store.data.receipts.isEmpty)
            _ = try await turn("给周明和林疏影发出去")
            XCTAssertGreaterThan(engine.acceptedResponses, count)
            count = engine.acceptedResponses
            let receipts = store.data.receipts.values.filter { $0.kind == .comment }
            XCTAssertEqual(Set(receipts.map(\.target.name)), ["周明","林疏影"])
            XCTAssertEqual(Set(receipts.compactMap(\.text)), Set([draft[0].text,draft[2].text]))
            let status = try await turn("现在连接的是真实模型吗？告诉我当前模型名称和连接状态。")
            XCTAssertGreaterThan(engine.acceptedResponses, count)
            XCTAssertTrue(status.text.lowercased().contains(config.model.lowercased()), status.text)
            transcript.append("已验收的真实模型返回：\(engine.acceptedResponses) 次。配置模型：\(config.model)")
            return
        }
        let likes = try await turn("给他们点个赞")
        XCTAssertTrue(names.allSatisfy(likes.text.contains), likes.text)
        XCTAssertEqual(Set(store.data.receipts.values.filter { $0.kind == .like }.map(\.target.name)), Set(names))
        var original: [String] = []
        for request in ["给他们都拟一个评论我看看", "都拟", "再随意一点"] {
            let answer = try await turn(request)
            let batch = try XCTUnwrap(store.data.pendingBatch)
            XCTAssertEqual(batch.map(\.target.name), names)
            XCTAssertEqual(answer.text.components(separatedBy: "\n").filter { $0.hasPrefix("> ") }.count, 4)
            XCTAssertTrue(answer.text.hasSuffix("要不要全发，还是改哪一句？"))
            XCTAssertLessThanOrEqual(answer.suggestedReplies?.count ?? 0, 3)
            XCTAssertTrue(store.data.receipts.values.allSatisfy { $0.kind == .like })
            if request == "再随意一点" { XCTAssertNotEqual(original, batch.map(\.text)) }
            XCTAssertNotEqual(batch.map(\.text), batch.map { LocalFixtures.draftOptions(target: $0.target, kind: .comment)[0].text })
            original = batch.map(\.text)
        }
        _ = try await turn("只发赵景明和林疏影")
        let receipts = store.data.receipts.values.filter { $0.kind == .comment }
        XCTAssertEqual(Set(receipts.map(\.target.name)), Set(names[1...2]))
        XCTAssertEqual(Set(receipts.compactMap(\.text)), Set(original[1...2]))
        XCTAssertEqual(store.data.pendingBatch?.map(\.target.name), ["周明","王总"])
    }

    func testNamesResolveWithinReportBeforeSearchingTheDirectory() throws {
        let fishing = try XCTUnwrap(LocalFixtures.directory.first { $0.id == "wang" })
        let auto = Contact(id: "other-wang", handle: "other", name: "王总", remark: "王总（汽配）", tags: [])
        let post = try XCTUnwrap(LocalFixtures.moments.first { $0.id == "wang-fish" })
        var context = ConversationContext(directory: [auto, fishing], moments: [post], reportTargets: [post.target])
        XCTAssertEqual(context.contacts(mentionedIn: "给王总拟个评论").map(\.id), ["wang"])
        XCTAssertEqual(context.contacts(mentionedIn: "王总").map(\.id), ["wang"])
        XCTAssertEqual(context.contacts(mentionedIn: "给王总（汽配）拟评论").map(\.id), [auto.id])
        context.reportTargets = []
        XCTAssertEqual(context.contacts(mentionedIn: "王总").map(\.id), ["wang"])
        context.moments = []
        context.directory[1].remark = "王总"
        XCTAssertEqual(context.contacts(mentionedIn: "王总").map(\.id), ["wang"])
        context.directory[1] = fishing
        let second = Moment(id: "auto-post", contactID: auto.id, name: "王总", signal: .everyday, shortAction: "发了配件图", copy: "新配件到了。", hoursAgo: 1)
        context.reportTargets = [post.target, second.target]
        context.moments = [post, second]
        XCTAssertEqual(context.contacts(mentionedIn: "王总").count, 2)
        XCTAssertEqual(context.contacts(mentionedIn: "发了配件图的王总").map(\.id), [auto.id])
    }

    @MainActor
    func testBatchNamedRecipientsAndPartialConfirmation() async throws {
        let store = makeStore()
        store.submit("给赵景明和林疏影拟评论", on: .nurture)
        await complete(store, tab: .nurture)
        let batch = try XCTUnwrap(store.data.pendingBatch)
        XCTAssertEqual(Set(batch.map(\.target.name)), ["赵景明", "林疏影"])
        XCTAssertNil(BatchComment.selection("只发赵景明和张先生", from: batch))
        XCTAssertEqual(BatchComment.selection("只发前两条", from: batch), batch)
        XCTAssertTrue(store.data.receipts.isEmpty)
        for content in ["**周明**\n> 写得很有意思。", "{\"replyMarkdown\":\"保留这句。\",\"trace\":1,}"] {
            XCTAssertFalse(try RemoteLLMEngine.decode(content).replyMarkdown.isEmpty)
        }
    }

    @MainActor
    func testMalformedEnvelopeKeepsMarkdownAndCannotExecute() async throws {
        let store = try modelFixtureStore("partial")
        let post = try XCTUnwrap(LocalFixtures.moments.first)
        let batch = [BatchComment(target: post.target, context: post.shortAction, text: "这篇很值得读。")]
        store.data.pendingBatch = batch
        for text in ["聊聊", "全发"] {
            store.submit(text, on: .nurture)
            await complete(store, tab: .nurture)
            let answer = try XCTUnwrap(store.entries(for: .nurture).last)
            XCTAssertEqual(answer.renderMode, .plain)
            XCTAssertEqual(answer.text, "下次见面可以聊聊**口碑**。")
            XCTAssertEqual(store.data.pendingBatch, batch)
            XCTAssertTrue(store.data.receipts.isEmpty)
        }
    }

    @MainActor
    func testDraftAndReceiptUseTheModelsQuickRepliesIncludingAnEmptyList() async throws {
        let post = try XCTUnwrap(LocalFixtures.moments.first { $0.id == "wang-fish" })
        let cases: [(String, String, RenderMode, [String])] = [
            ("single", "给王总拟评论", .draft, ["玩笑再收一点"]),
            ("batch", "给他们都拟一句", .draft, []),
            ("send", "全发", .receipt, ["聊聊那篇文章"])
        ]
        for (fixture, prompt, mode, expected) in cases {
            let store = try modelFixtureStore(fixture)
            if mode == .receipt {
                store.data.pendingBatch = [.init(target: post.target, context: post.shortAction, text: "下回再约鱼。")]
            }
            store.submit(prompt, on: .nurture)
            await complete(store, tab: .nurture)
            let answer = try XCTUnwrap(store.entries(for: .nurture).last)
            XCTAssertEqual(answer.renderMode, mode)
            XCTAssertEqual(answer.suggestedReplies, expected)
            XCTAssertEqual(store.data.receipts.count, mode == .receipt ? 1 : 0)
        }
    }

    @MainActor
    func testCardLikeQueueKeepsChatStillAndSkipsSensitivePosts() async throws {
        let service = LocalSokerService()
        service.includesEditorialSamples = true
        let store = SokerStore(service: service, persistenceKey: nil, workSeconds: 0.05)
        let ids = ["zhou-yocar", "wang-fish", "zhou-yocar", "editorial-hospital"]
        let before = store.entries(for: .nurture).map(\.id)
        store.likeReportMoments(ids, on: .nurture)
        XCTAssertEqual(store.cardLikeLabel("zhou-yocar"), "排队中…")
        XCTAssertEqual(store.cardLikeLabel("wang-fish"), "排队中…")
        XCTAssertNil(store.work[.nurture])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(store.cardLikeLabel("zhou-yocar"), "正在点赞…")
        XCTAssertEqual(store.entries(for: .nurture).map(\.id), before)
        await store.cardLikeTask?.value
        XCTAssertEqual(Set(store.data.receipts.values.map(\.target.id)), ["zhou-yocar", "wang-fish"])
        XCTAssertTrue(store.entries(for: .nurture).last?.silentlyAppended == true)
        XCTAssertEqual(store.entries(for: .nurture).count, before.count + 1)
        XCTAssertNil(store.cardLikeProgress)
    }

    @MainActor
    func testEditorialDraftCanBeWithdrawnBeforeDelivery() async throws {
        let store = makeStore()
        store.openEditorialDraft("zhou-yocar", urgent: false)
        let request = try XCTUnwrap(store.draftSheet)
        let options = await store.generateEditorialDraft(request, instruction: nil)
        XCTAssertEqual(options.count, 3)
        store.scheduleEditorialSend(request, text: "交付靠得住，客户才愿意等。", preference: "偏好更短的句子。")
        XCTAssertTrue(store.data.receipts.isEmpty)
        XCTAssertNotNil(store.pendingEditorialSend)
        store.undoEditorialSend()
        XCTAssertNil(store.pendingEditorialSend)
        XCTAssertTrue(store.data.receipts.isEmpty)
        XCTAssertTrue(store.entries(for: .nurture).last?.text.contains("已撤销") == true)
        store.scheduleEditorialSend(request, text: "交付靠得住，客户才愿意等。", preference: "偏好更短的句子。")
        XCTAssertTrue(store.data.receipts.isEmpty)
        await store.editorialSendTask?.value
        XCTAssertEqual(store.data.receipts.values.first?.kind, .comment)
        XCTAssertEqual(store.data.draftTonePreference, "偏好更短的句子。")
        XCTAssertTrue(store.entries(for: .nurture).last?.text.contains("记住了") == true)
    }

    func testSharedArticlePreservesEveryOriginalAndSensitiveAdvice() throws {
        let source = LocalFixtures.moments + LocalFixtures.editorialSamples
        let report = NurturePolicy.report(.rich, moments: source, scopeCount: 12, tone: .playful,
                                          quietStreak: 0, now: .now, focusedIDs: ["zhou", "zhao"])
        let paper = try XCTUnwrap(report.entry.report)
        let cards = paper.sections.flatMap(\.cards)
        let shared = try XCTUnwrap(cards.first { $0.id == "zhou-yocar" })
        XCTAssertEqual(Set(shared.relatedPosts?.map(\.name) ?? []), ["沈总", "何总"])
        XCTAssertEqual(shared.article?.sourceLink?.absoluteString, LocalFixtures.article.originalURL)
        XCTAssertTrue(paper.momentIDs.contains("editorial-he-share"))
        let sensitive = try XCTUnwrap(cards.first { $0.id == "editorial-hospital" })
        XCTAssertEqual(sensitive.sensitive, true)
        XCTAssertEqual(sensitive.advice, "这条别点赞也别评论，心里有数就行。")
        XCTAssertFalse(report.targets.contains { $0.id == sensitive.id })
    }

    @MainActor
    private func modelFixtureStore(_ fixture: String) throws -> SokerStore {
        let config = try XCTUnwrap(LLMConfiguration(baseURL: "https://\(fixture).invalid/v1", model: "test", apiKey: "test"))
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [ModelReplyFixture.self]
        let engine = RemoteLLMEngine(configuration: config, session: URLSession(configuration: settings), rules: "render_mode")
        return SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 0.05, engine: engine)
    }

    @MainActor
    private func makeStore() -> SokerStore {
        SokerStore(service: LocalSokerService(), persistenceKey: nil, workSeconds: 0.05)
    }

    @MainActor
    private func complete(_ store: SokerStore, tab: SokerTab) async {
        for _ in 0..<40 {
            if store.work[tab] == nil { return }
            try? await Task.sleep(for: .milliseconds(25))
        }
        XCTFail("Conversation work remained active")
    }
}

private struct UnexpectedActionEngine: SokerEngineProtocol {
    func respond(to input: SokerEngineInput) async -> SokerEngineResponse {
        .init("已帮你送出", action: .init(type: .executeComment, targets: ["周明"]))
    }
}

private struct ReadOnlyTestEngine: SokerEngineProtocol {
    func respond(to input: SokerEngineInput) async -> SokerEngineResponse {
        .init("先问问交期和质量哪一项影响更大。")
    }
}

private struct PickerReviewHost: View {
    let store: SokerStore
    let picker: CustomerPickerKind?

    var body: some View {
        SokerRoot(store: store)
            .fullScreenCover(item: .constant(picker)) { kind in
                CustomerPickerPresentation(store: store, kind: kind)
            }
    }
}

private final class ModelReplyFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let content: String
        switch request.url?.host {
        case "single.invalid":
            content = #"{"render_mode":"draft_comment","reply_markdown":"写好三句了。","draft_target_id":"wang-fish","draft_options":[{"style":"轻松","text":"这回是去海上看风的。"},{"style":"打趣","text":"风先上钩了。"},{"style":"自然","text":"下回再约鱼。"}],"suggested_replies":["玩笑再收一点"]}"#
        case "batch.invalid":
            content = #"{"render_mode":"draft_comment","reply_markdown":"每人拟了一句。","batch_drafts":[{"id":"wang-fish","text":"下回再约鱼。"},{"id":"lin-maples","text":"这片红叶真好看。"}],"suggested_replies":[]}"#
        case "send.invalid":
            content = #"{"render_mode":"action_receipt","reply_markdown":"把选好的评论送过去。","pending_action":{"type":"execute_comment"},"selected_ids":["wang-fish"],"suggested_replies":["聊聊那篇文章"]}"#
        default:
            let fence = String(repeating: "\u{0060}", count: 3)
            content = fence + "json\n" + #"{"render_mode":"action_receipt","reply_markdown":"下次见面可以聊聊**口碑**。","pending_action":{"type":"execute"#
        }
        let result = ["choices": [["message": ["content": content]]]]
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: result))
        client?.urlProtocolDidFinishLoading(self)
    }
}
