import XCTest
@testable import Soker

final class SokerEngineTests: XCTestCase {
    func testSemanticMarkdownCleanupAndClawbotCapabilities() {
        let source = "# 一条消息\n---\n- **周明**（文章）：有更新✨\n> 客户原话\n| 表 | 格 |\n\u{60}\u{60}\u{60}swift\nprint(1)\n\u{60}\u{60}\u{60}\n**这段文字太长不能全部加粗**"
        let expected = "一条消息\n\n• 「周明」（文章）：有更新\n▏ 客户原话\n\n这段文字太长不能全部加粗"
        XCTAssertEqual(ChannelMarkdown.plainText(source), expected)
        XCTAssertEqual(ChannelMarkdown.plainText(source, supportsBold: true),
                       expected.replacingOccurrences(of: "「周明」", with: "**周明**"))
        XCTAssertEqual(ChannelMarkdown.clean("1. （专业共鸣）\n> 草稿正文"), "1. （专业共鸣）\n> 草稿正文")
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
        XCTAssertTrue(store.data.receipts.values.contains { $0.target.id == "zhao-visit" })

        let empty = makeStore()
        empty.data.reportTargets = []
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
    func testTransferAndTaskCanContinueWithShortReplies() {
        let store = makeStore()
        store.submit("陈厂长已加微信", on: .acquisition)
        XCTAssertTrue(store.watchedPeople.contains { $0.id == "lead-chen-wx" && $0.fromLead })
        XCTAssertEqual(store.data.activity.first?.category, "客户流转 · 获客 → 养客")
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
