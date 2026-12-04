import XCTest

final class SokerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testThreeTabsReportReminderAndTaskSheet() {
        let app = open("default")
        let acquire = app.buttons["tab-acquisition"]
        let nurture = app.buttons["tab-nurture"]
        let tasks = app.buttons["tab-tasks"]
        XCTAssertLessThan(acquire.frame.midX, nurture.frame.midX)
        XCTAssertLessThan(nurture.frame.midX, tasks.frame.midX)
        capture("01-养客-有事早报", app)
        let trace = app.buttons["action-trace"]
        XCTAssertEqual(trace.value as? String, "已折叠")
        trace.tap()
        XCTAssertEqual(trace.value as? String, "已展开")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "把好友的回复放在最前")).firstMatch.exists)
        trace.tap()

        typeQuickPhrase("中午12点提醒我回周明", into: app)
        XCTAssertTrue(waitForText("已经放进「任务」", in: app))
        XCTAssertEqual(tasks.value as? String, "4 个进行中")
        tasks.tap()
        XCTAssertTrue(app.staticTexts["追踪"].exists)
        capture("02-任务列表", app)

        let existing = app.buttons["task-watch-zhou"]
        XCTAssertTrue(existing.exists)
        existing.tap()
        let editor = app.textViews["task-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertTrue((editor.value as? String)?.contains("特别盯紧周明") == true)
        XCTAssertTrue(app.staticTexts["task-context"].label.contains("口碑与交付"))
        capture("03-原生任务详情", app)
        app.buttons["task-more"].tap()
        app.buttons["标记完成"].tap()
        XCTAssertEqual(tasks.value as? String, "3 个进行中")
        app.swipeUp()
        XCTAssertTrue(app.buttons["recommendation-industry"].exists)
        XCTAssertTrue(app.buttons["recommendation-weather"].exists)
    }

    func testAccountAndHubHaveTheExpectedContents() {
        let app = open("default")
        app.buttons["account-button"].tap()
        XCTAssertTrue(app.staticTexts["张航"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["138****6219"].exists)
        XCTAssertTrue(app.buttons["退出登录"].exists)
        capture("04-账号", app)
        dismissSheet(app, using: app.buttons["退出登录"])

        app.buttons["mascot-button"].tap()
        XCTAssertTrue(app.buttons["动态 · 过程管控"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["连接管理"].exists)
        capture("05-Soker动态", app)
        app.buttons["连接管理"].tap()
        XCTAssertTrue(app.staticTexts["微信养客连接"].exists)
        XCTAssertTrue(app.staticTexts["抖音获客通道"].exists)
        app.buttons["改时间"].tap()
        button("晚上 · 20:00", in: app).tap()
        XCTAssertTrue(waitForText("每天 20:00", in: app))
        capture("06-Soker连接", app)
    }

    func testCustomerLeadMatchingAndMemoryFollowUp() {
        let app = open("acquisition")
        app.buttons["notebook-button"].tap()
        let firstLead = app.buttons["link-lead-chen"]
        XCTAssertTrue(firstLead.waitForExistence(timeout: 5))
        capture("07-新线索", app)
        firstLead.tap()
        let field = app.textFields["wechat-match-input"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText("wxid_chen_sz_precision")
        let match = app.buttons["confirm-lead-link"]
        if !match.isHittable { app.swipeUp() }
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.tap()

        let person = app.buttons["memory-lead-chen-wx"]
        XCTAssertTrue(person.waitForExistence(timeout: 5))
        XCTAssertTrue(person.label.contains("来自获客"))
        person.tap()
        XCTAssertTrue(app.staticTexts["初始关注点"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitForText("明年打算搬两条线去越南", in: app))
        capture("08-客户记忆", app)
        let followUp = app.buttons["给他建跟进任务"]
        for _ in 0..<4 where !followUp.isHittable { app.swipeUp() }
        followUp.tap()
        XCTAssertTrue(app.textViews["task-editor"].waitForExistence(timeout: 6))
        app.buttons["task-send"].tap()
        XCTAssertEqual(app.buttons["tab-tasks"].value as? String, "4 个进行中")
    }

    func testWeChatLoginRetryAndPushUI() {
        let app = open("first", extra: ["--soker-sync-fails-once"])
        app.buttons["wechat-begin"].tap()
        XCTAssertTrue(app.images["微信登录二维码"].waitForExistence(timeout: 5))
        XCTAssertTrue(button("分享二维码", in: app).exists)
        capture("09-微信登录码", app)
        reveal(button("已扫码，检查进度", in: app), in: app)
        button("已扫码，检查进度", in: app).tap()
        XCTAssertTrue(waitForText("确认登录", in: app))
        XCTAssertTrue(button("已在微信确认，检查进度", in: app).waitForExistence(timeout: 6))
        button("已在微信确认，检查进度", in: app).tap()
        XCTAssertTrue(button("重试同步", in: app).waitForExistence(timeout: 6))
        capture("10-微信同步重试", app)
        button("重试同步", in: app).tap()
        let scope = app.buttons["选择关注客户"]
        XCTAssertTrue(scope.waitForExistence(timeout: 7))
        scope.tap()
        XCTAssertTrue(button("制造大客户", in: app).isSelected)
        XCTAssertTrue(button("意向客户", in: app).isSelected)
        XCTAssertTrue(button("已成交老客", in: app).isSelected)
        let confirm = app.buttons["confirm-groups"]
        XCTAssertTrue(confirm.label.contains("6 位"))
        let sheet = app.descendants(matching: .any)["scope-sheet"]
        XCTAssertEqual(sheet.frame.height / app.frame.height, 0.46, accuracy: 0.01)
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(confirm.frame.height - 48) <= 1 && abs(self.button("制造大客户", in: app).frame.height - 54) <= 1
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 5), .completed)
        capture("紧凑关注抽屉", app)
        button("已成交老客", in: app).tap()
        app.buttons["confirm-groups"].tap()
        app.buttons["选择重要客户"].tap()
        let interest = app.buttons["priority-filter-interest"]
        XCTAssertTrue(interest.waitForExistence(timeout: 4))
        XCTAssertEqual(app.descendants(matching: .any)["priority-sheet"].frame.height / app.frame.height, 0.46, accuracy: 0.01)
        interest.tap()
        XCTAssertFalse(app.buttons["王总（汽配）"].exists)
        app.buttons["赵景明"].tap()
        app.buttons["priority-filter-manufacturing"].tap()
        XCTAssertFalse(app.buttons["赵景明"].exists)
        app.buttons["周明"].tap()
        app.buttons["priority-filter-all"].tap()
        XCTAssertTrue(app.buttons["赵景明"].isSelected)
        capture("重点客户按标签筛选", app)
        app.buttons["confirm-priorities"].tap()
        let custom = app.buttons["其他时间（自己输入）"]
        XCTAssertTrue(custom.waitForExistence(timeout: 4))
        XCTAssertFalse(waitForText("上班路上先扫一眼", in: app, timeout: 0.1))
        let timeBubble = app.otherElements.containing(.button, identifier: "其他时间（自己输入）").matching(NSPredicate(format: "identifier BEGINSWITH 'assistant-row-'")).firstMatch
        XCTAssertEqual(timeBubble.frame.width / 396, 0.89, accuracy: 0.01)
        XCTAssertEqual(custom.frame.height, 46, accuracy: 1)
        capture("早报时间单行选项", app)
        custom.tap()
        app.typeText("21:15")
        app.buttons["chat-send"].tap()
        XCTAssertTrue(app.images["微信 Clawbot 推送二维码"].waitForExistence(timeout: 6))
        capture("11-微信推送码", app)
        reveal(button("已扫码，检查绑定", in: app), in: app)
        button("已扫码，检查绑定", in: app).tap()
        XCTAssertTrue(waitForText("今日养客早报", in: app, timeout: 8))
    }

    func testSkipClawbotShowsHandoffBeforeFirstReport() {
        let app = open("first", extra: ["--soker-work-seconds=4"])
        app.buttons["wechat-begin"].tap()
        XCTAssertTrue(app.images["微信登录二维码"].waitForExistence(timeout: 6))
        reveal(button("已扫码，检查进度", in: app), in: app)
        button("已扫码，检查进度", in: app).tap()
        XCTAssertTrue(button("已在微信确认，检查进度", in: app).waitForExistence(timeout: 6))
        button("已在微信确认，检查进度", in: app).tap()
        XCTAssertTrue(waitForText("已经登上了！", in: app))
        XCTAssertTrue(app.buttons["选择关注客户"].waitForExistence(timeout: 9))
        app.buttons["选择关注客户"].tap()
        let group = button("制造大客户", in: app)
        XCTAssertTrue(group.waitForExistence(timeout: 9))
        XCTAssertTrue(group.isSelected)
        app.buttons["confirm-groups"].tap()
        if !button("先跳过", in: app).isHittable { app.swipeUp() }
        button("先跳过", in: app).tap()
        button("早上 · 08:00", in: app).tap()
        XCTAssertTrue(app.images["微信 Clawbot 推送二维码"].waitForExistence(timeout: 6))
        let skip = button("暂不绑定", in: app)
        if !skip.isHittable { app.swipeUp() }
        skip.tap()
        XCTAssertTrue(waitForText("在 App 内第一时间通知", in: app))
        let report = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "今日养客早报")).firstMatch
        XCTAssertFalse(report.exists)
        XCTAssertTrue(report.waitForExistence(timeout: 24))
    }

    func testOfflineAndCrossTabProgress() {
        let app = open("offline", extra: ["--soker-work-seconds=9"])
        XCTAssertTrue(button("发确认到手机微信", in: app).waitForExistence(timeout: 4))
        capture("12-掉线重连", app)
        button("发确认到手机微信", in: app).tap()
        XCTAssertTrue(button("已在微信确认，检查进度", in: app).waitForExistence(timeout: 6))
        button("已在微信确认，检查进度", in: app).tap()
        XCTAssertTrue(waitForText("原来留意", in: app))

        app.buttons["tab-acquisition"].tap()
        typeQuickPhrase("找找在看七座家用车的人", into: app)
        app.buttons["tab-tasks"].tap()
        XCTAssertTrue((app.buttons["mascot-button"].value as? String)?.contains("%") == true)
        capture("13-跨Tab接棒", app)
        let predicate = NSPredicate(format: "value CONTAINS %@", "任务中")
        let finished = XCTNSPredicateExpectation(predicate: predicate, object: app.buttons["mascot-button"])
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 14), .completed)
    }

    func testConversationDraftAndNativeWaitingScenes() {
        let app = open("default", extra: ["--soker-work-seconds=5"])
        typeMessage("给他们点个赞", into: app)
        assertWaiting("like", in: app)
        capture("14-点赞等待", app)
        app.buttons["tab-tasks"].tap()
        XCTAssertTrue((app.buttons["mascot-button"].value as? String)?.contains("点个赞") == true)
        app.buttons["tab-nurture"].tap()
        XCTAssertTrue(waitForText("点上赞了", in: app, timeout: 9))

        typeMessage("给周明拟评论", into: app)
        assertWaiting("think", in: app)
        capture("15-深读与拟稿等待", app)
        XCTAssertTrue(waitForText("你点头我才发", in: app, timeout: 8))
        capture("16-三句草稿", app)
        typeMessage("发第1句", into: app)
        assertWaiting("comment", in: app)
        capture("17-评论等待", app)
        XCTAssertTrue(waitForText("第 1 句已经发给周明了", in: app, timeout: 8))
        typeMessage("中午12点提醒我回周明", into: app)
        XCTAssertTrue(waitForText("已经放进「任务」", in: app))
        XCTAssertEqual(app.buttons["tab-tasks"].value as? String, "4 个进行中")

        app.buttons["tab-acquisition"].tap()
        typeQuickPhrase("找找在看七座家用车的人", into: app)
        assertWaiting("douyin", in: app)
        capture("18-抖音筛线索等待", app)
        XCTAssertTrue(waitForText("这 1 条线索", in: app, timeout: 8))
        app.buttons["tab-nurture"].tap()
        typeMessage("同步通讯录", into: app)
        assertWaiting("sync", in: app)
        capture("19-通讯录归档等待", app)
        XCTAssertTrue(waitForText("好友名单整理好了", in: app, timeout: 8))
    }

    func testNewReportScrollsBelowMeasuredHeaderAtDeviceWidth() {
        let app = XCUIApplication()
        app.launchArguments = ["--soker-start=default", "--soker-work-seconds=0.55"]
        app.launch()
        XCTAssertTrue(app.buttons["mascot-button"].waitForExistence(timeout: 7))
        XCTAssertEqual(app.staticTexts.matching(identifier: "今日养客早报").count, 1)
        let report = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'assistant-row-'")).firstMatch
        XCTAssertEqual(report.frame.width / app.frame.width, 0.96, accuracy: 0.01)
        typeQuickPhrase("看看今天的早报", into: app)
        let trace = app.buttons.matching(identifier: "action-trace").element(boundBy: 1)
        XCTAssertTrue(trace.waitForExistence(timeout: 8))
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            trace.isHittable && trace.frame.minY >= app.buttons["mascot-button"].frame.maxY
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
        capture("新日报安全留白", app)
    }

    func testFirstRunCanLikeAndReplyToAPostPastedIntoChat() {
        let app = open("first", extra: ["--soker-work-seconds=2.8"])
        typeMessage("许明刚发了条朋友圈：第一批样品到店了", into: app)
        let like = app.buttons["suggestion-给这条点个赞"]
        reveal(like, in: app)
        like.tap()
        assertWaiting("like", in: app)
        XCTAssertTrue(waitForText("点上赞了", in: app, timeout: 8))
        typeMessage("给这条拟评论", into: app)
        assertWaiting("think", in: app)
        XCTAssertTrue(waitForText("你点头我才发", in: app, timeout: 8))
        let send = app.buttons["suggestion-发第1句"]
        reveal(send, in: app)
        send.tap()
        assertWaiting("comment", in: app)
        XCTAssertTrue(waitForText("第 1 句已经发给许明了", in: app, timeout: 8))
        typeMessage("中午12点提醒我回许明", into: app)
        assertWaiting("fileTask", in: app)
        XCTAssertTrue(waitForText("已经放进「任务」", in: app, timeout: 8))
        XCTAssertEqual(app.buttons["tab-tasks"].value as? String, "1 个进行中")
    }

    func testLongScopeListCapsHeightAndScrollsAboveConfirm() {
        let app = open("many-tags")
        app.buttons["选择关注客户"].tap()
        let sheet = app.descendants(matching: .any)["scope-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 4))
        let confirm = app.buttons["confirm-groups"]
        let last = button("客户分组 30", in: app)
        XCTAssertEqual(sheet.frame.height / app.frame.height, 0.46, accuracy: 0.01)
        XCTAssertFalse(last.isHittable)
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(confirm.frame.height - 48) <= 1
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 5), .completed)
        let buttonY = confirm.frame.midY
        for _ in 0..<30 where !last.isHittable { sheet.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(last.isHittable)
        XCTAssertEqual(confirm.frame.midY, buttonY, accuracy: 2)
    }

    func testColdLaunchModelAnswersAnUnscriptedQuestion() throws {
        guard ProcessInfo.processInfo.environment["SOKER_VERIFY_REMOTE"] == "1" else {
            throw XCTSkip("Run with TEST_RUNNER_SOKER_VERIFY_REMOTE=1 to exercise the configured model.")
        }
        let app = XCUIApplication()
        app.launchArguments = ["--soker-start=default", "--soker-remote"]
        // On iPhone this is a new app process with no model credentials injected by the test.
        app.launch()
        XCTAssertTrue(app.buttons["tab-nurture"].waitForExistence(timeout: 8))
        let base = Int.random(in: 310...589)
        let extra = Int.random(in: 35...79)
        typeMessage("客户拿了\(base)份样品，又拿了\(extra)份，一共多少份？只回答阿拉伯数字。", into: app)
        XCTAssertTrue(waitForText(String(base + extra), in: app, timeout: 75))
        capture("冷启动自由提问", app)
        typeMessage("周明转发的文章标题是什么？只说标题。", into: app)
        XCTAssertTrue(waitForText("后AI时代最重要的问题", in: app, timeout: 75))
        typeMessage("给周明拟评论", into: app)
        XCTAssertTrue(waitForText("你点头我才发", in: app, timeout: 75))
        typeMessage("把这三句改短一点", into: app)
        XCTAssertTrue(app.descendants(matching: .any)["waiting-think"].waitForExistence(timeout: 8))
        let updated = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "你点头我才发"))
        let secondDraft = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in updated.count >= 2 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [secondDraft], timeout: 75), .completed)
        capture("真模型改口吻草稿", app)
    }

    func testAccountLogoutReturnsToFirstWelcome() {
        let app = open("default")
        app.buttons["account-button"].tap()
        app.buttons["退出登录"].tap()
        XCTAssertTrue(app.buttons["登录 Soker"].waitForExistence(timeout: 4))
        app.buttons["登录 Soker"].tap()
        XCTAssertTrue(app.staticTexts["你好，我是 Soker。"].waitForExistence(timeout: 4))
        XCTAssertTrue(waitForText("2 分钟", in: app))
        XCTAssertTrue(app.buttons["wechat-begin"].exists)
        capture("首次开场", app)
        XCTAssertFalse(app.buttons["report-article-zhou-yocar"].exists)
        XCTAssertEqual(app.buttons["tab-tasks"].value as? String, "0 个进行中")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let top = app.buttons["mascot-button"].frame.maxY
        let bottom = app.textFields["chat-input"].frame.minY
        for _ in 0..<8 {
            let y = element.exists ? element.frame.midY : bottom + 1
            if element.isHittable && y >= top && y <= bottom { return }
            let low = app.coordinate(withNormalizedOffset: .init(dx: 0.47, dy: 0.73))
            let high = app.coordinate(withNormalizedOffset: .init(dx: 0.47, dy: 0.35))
            if y < top { high.press(forDuration: 0.06, thenDragTo: low) }
            else { low.press(forDuration: 0.06, thenDragTo: high) }
        }
        XCTAssertTrue(element.isHittable, file: file, line: line)
    }

    func testArticleDrawerCreatesConfirmedConversationAndLatestSuggestions() {
        let app = open("default")
        let link = app.buttons["report-article-zhou-yocar"]
        reveal(link, in: app)
        link.tap()
        XCTAssertTrue(waitForText("文章要点", in: app))
        XCTAssertTrue(waitForText("智力第一次成了资本要素", in: app))
        XCTAssertTrue(waitForText("冯骥Yocar", in: app))
        capture("文章要点", app)
        app.buttons["article-draft"].tap()
        XCTAssertTrue(waitForText("你点头我才发", in: app, timeout: 8))
        let rewrite = app.buttons["suggestion-再随意点"]
        reveal(rewrite, in: app)
        rewrite.tap()
        XCTAssertTrue(waitForText("再随意点", in: app))
        let send = app.buttons["suggestion-发第1句"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        reveal(send, in: app)
        send.tap()
        XCTAssertTrue(waitForText("第 1 句已经发给周明了", in: app, timeout: 8))
        XCTAssertFalse(send.exists)
        XCTAssertFalse(app.buttons["suggestion-给他们点个赞"].exists)
    }

    func testSourceTitleOpensInAppBrowserAndNotesStayInChat() throws {
        let app = open("default")
        let title = app.buttons["article-title-zhou-yocar"]
        reveal(title, in: app)
        title.tap()
        let browser = app.descendants(matching: .any)["article-browser"]
        XCTAssertTrue(browser.waitForExistence(timeout: 8))
        capture("标题应用内打开微信文章", app)
        let done = app.buttons.matching(NSPredicate(format: "label IN %@", ["Done", "完成", "关闭", "Close"])).firstMatch
        if done.exists { done.tap() }
        else {
            let top = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.12))
            top.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.90)))
        }
        let notes = app.buttons["report-article-zhou-yocar"]
        reveal(notes, in: app)
        notes.tap()
        XCTAssertTrue(waitForText("文章要点", in: app))
        XCTAssertTrue(waitForText("冯骥Yocar", in: app))
    }

    func testBatchCommentSuggestionsUseTheDisplayedDrafts() {
        let app = open("default")
        typeMessage("给他们都拟一个评论我看看", into: app)
        XCTAssertTrue(waitForText("要不要全发，还是改哪一句？", in: app))
        for name in ["周明", "赵景明", "林疏影", "王总"] {
            XCTAssertTrue(waitForText(name, in: app))
        }
        let rewrite = app.buttons["suggestion-整体语气再随意一点"]
        reveal(rewrite, in: app)
        capture("多人评论与猜你想问", app)
        rewrite.tap()
        let partial = app.buttons["suggestion-只发赵景明和林疏影"]
        XCTAssertTrue(partial.waitForExistence(timeout: 10))
        reveal(partial, in: app)
        partial.tap()
        XCTAssertTrue(waitForText("这 2 条评论已送到", in: app))
        capture("只发两位客户的回执", app)
    }

    func testSingleBriefContainsOnlyOneCustomer() {
        let app = open("single")
        XCTAssertTrue(waitForText("今日养客早报 · 1 条值得看", in: app))
        XCTAssertTrue(app.buttons["report-like-lin-maples"].exists)
        XCTAssertFalse(app.buttons["report-like-zhou-yocar"].exists)
        capture("极简单事", app)
    }

    func testQuietAndVIPViewsUseTraceAndEvidence() {
        let app = open("quiet")
        XCTAssertTrue(app.buttons["action-trace"].exists)
        XCTAssertTrue(waitForText("顺带一乐", in: app))
        capture("风平浪静", app)
        app.terminate()
        let vip = open("vip")
        XCTAssertTrue(vip.buttons["action-trace"].exists)
        XCTAssertTrue(waitForText("重点客户即时提醒", in: vip))
        let article = vip.buttons["report-article-zhou-yocar"]
        reveal(article, in: vip)
        capture("重点提醒", vip)
        article.tap()
        XCTAssertTrue(waitForText("一口气看完 8000 字", in: vip))
    }

    func testEditorialCardLikesStayInPlaceAndDraftOffersUndo() {
        let app = open("editorial")
        let draft = app.buttons["report-draft-zhou-yocar"]
        reveal(draft, in: app)
        draft.tap()
        let editor = app.textViews["编辑准备发送的内容"]
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["发送"].isEnabled)
        app.buttons["发送"].tap()
        let undo = app.buttons["撤销"]
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        undo.tap()
        let like = app.buttons["report-like-zhou-yocar"]
        reveal(like, in: app)
        let position = like.frame.midY
        like.tap()
        let progress = app.descendants(matching: .any)["editorial-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 3))
        let complete = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in like.label.contains("已点赞") }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [complete], timeout: 8), .completed)
        XCTAssertEqual(like.frame.midY, position, accuracy: 3)
        capture("同文聚合点赞完成", app)
    }

    func testEditorialOverflowReplacesSummaryAndOpensPhoto() {
        let app = open("editorial")
        let overflow = app.buttons["report-overflow"]
        reveal(overflow, in: app)
        overflow.tap()
        let summary = app.buttons["report-expand-chen-photo"]
        reveal(summary, in: app)
        summary.tap()
        let collapse = app.buttons["report-collapse-chen-photo"]
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))
        XCTAssertFalse(summary.exists)
        XCTAssertTrue(waitForText("周六准备带娃去安吉露营", in: app))
        XCTAssertFalse(waitForText("帮你补课与建议", in: app, timeout: 1))
        let photo = app.buttons["report-photo-chen-photo-0"]
        reveal(photo, in: app)
        photo.tap()
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["安吉露营路线图"].exists)
        capture("露营路线大图", app)
        app.buttons["完成"].tap()
        reveal(collapse, in: app)
        collapse.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertFalse(collapse.exists)
    }

    func testNotebookStartsOnListAndSendsLeadRequestToChat() {
        let app = open("default")
        app.buttons["notebook-button"].tap()
        XCTAssertTrue(app.staticTexts["客户本"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["养客（重点客户）"].exists)
        app.buttons["memory-zhou"].tap()
        XCTAssertTrue(app.staticTexts["见面前 30 秒小抄"].waitForExistence(timeout: 5))
        capture("客户本小抄", app)
        app.buttons["notebook-back"].tap()
        app.buttons["获客（线索跟进）"].tap()
        let action = app.buttons["lead-draft-lead-chen"]
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        action.tap()
        XCTAssertTrue(waitForText("拟一条破冰私信", in: app))
        XCTAssertTrue(waitForText("你点头我才发", in: app, timeout: 10))
        XCTAssertFalse(app.buttons["获客（线索跟进）"].exists)
    }

    private func assertWaiting(_ kind: String, in app: XCUIApplication,
                               file: StaticString = #filePath, line: UInt = #line) {
        let stage = app.descendants(matching: .any)["waiting-\(kind)"]
        let mascot = app.buttons["mascot-button"]
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            if stage.exists, let value = mascot.value as? String,
               let token = value.split(separator: " ").last, token.hasSuffix("%"),
               let percent = Int(token.dropLast()), (22..<100).contains(percent) { return }
            Thread.sleep(forTimeInterval: 0.06)
        }
        XCTFail("Expected visible Soker performance for " + kind, file: file, line: line)
    }

    private func typeMessage(_ words: String, into app: XCUIApplication) {
        let field = app.textFields["chat-input"]
        field.tap()
        field.typeText(words)
        let send = app.buttons["chat-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 4))
        send.tap()
    }

    private func open(_ scenario: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--soker-start=\(scenario)", "--soker-width=396", "--soker-work-seconds=0.55"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["mascot-button"].waitForExistence(timeout: 10))
        return app
    }

    private func typeQuickPhrase(_ phrase: String, into app: XCUIApplication) {
        app.buttons["快捷输入"].tap()
        let action = app.buttons.matching(NSPredicate(format: "label == %@ AND NOT identifier BEGINSWITH %@", phrase, "suggestion-")).firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        action.tap()
        let send = app.buttons["chat-send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        send.tap()
    }

    private func waitForText(_ text: String, in app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: timeout)
    }

    private func button(_ fragment: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }

    private func dismissSheet(_ app: XCUIApplication, using button: XCUIElement) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: max(0.4, (button.frame.minY - 235) / app.frame.height)))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97))
        start.press(forDuration: 0.1, thenDragTo: end)
        if button.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)).tap()
        }
        XCTAssertTrue(app.buttons["mascot-button"].waitForExistence(timeout: 5))
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
