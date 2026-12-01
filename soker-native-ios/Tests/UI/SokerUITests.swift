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
        XCTAssertTrue(app.staticTexts["task-context"].label.contains("本地税务审计"))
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
        XCTAssertTrue(waitForText("每天 09:00", in: app))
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
        app.buttons["给他建跟进任务"].tap()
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
        button("已扫码，检查进度", in: app).tap()
        XCTAssertTrue(waitForText("确认登录", in: app))
        button("已在微信确认，检查进度", in: app).tap()
        XCTAssertTrue(button("重试同步", in: app).waitForExistence(timeout: 6))
        capture("10-微信同步重试", app)
        button("重试同步", in: app).tap()
        XCTAssertTrue(button("制造大客户", in: app).waitForExistence(timeout: 6))
        button("制造大客户", in: app).tap()
        button("意向客户", in: app).tap()
        app.buttons["confirm-groups"].tap()
        if !button("先跳过", in: app).isHittable { app.swipeUp() }
        button("先跳过", in: app).tap()
        button("每天 08:30", in: app).tap()
        XCTAssertTrue(app.images["微信 Clawbot 推送二维码"].waitForExistence(timeout: 6))
        capture("11-微信推送码", app)
        button("已扫码，检查绑定", in: app).tap()
        XCTAssertTrue(waitForText("见面早报", in: app, timeout: 8))
    }

    func testSkipClawbotShowsHandoffBeforeFirstReport() {
        let app = open("first", extra: ["--soker-work-seconds=4"])
        app.buttons["wechat-begin"].tap()
        XCTAssertTrue(app.images["微信登录二维码"].waitForExistence(timeout: 6))
        button("已扫码，检查进度", in: app).tap()
        button("已在微信确认，检查进度", in: app).tap()
        XCTAssertTrue(waitForText("已经登上了！", in: app))
        let group = button("制造大客户", in: app)
        XCTAssertTrue(group.waitForExistence(timeout: 9))
        group.tap()
        app.buttons["confirm-groups"].tap()
        if !button("先跳过", in: app).isHittable { app.swipeUp() }
        button("先跳过", in: app).tap()
        button("每天 08:30", in: app).tap()
        XCTAssertTrue(app.images["微信 Clawbot 推送二维码"].waitForExistence(timeout: 6))
        let skip = button("暂不绑定", in: app)
        if !skip.isHittable { app.swipeUp() }
        skip.tap()
        XCTAssertTrue(waitForText("在 App 内第一时间通知", in: app))
        let report = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "见面早报")).firstMatch
        XCTAssertFalse(report.exists)
        XCTAssertTrue(report.waitForExistence(timeout: 24))
    }

    func testOfflineAndCrossTabProgress() {
        let app = open("offline", extra: ["--soker-work-seconds=9"])
        XCTAssertTrue(button("发确认到手机微信", in: app).waitForExistence(timeout: 4))
        capture("12-掉线重连", app)
        button("发确认到手机微信", in: app).tap()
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
        let live = ProcessInfo.processInfo.environment["SOKER_VERIFY_REMOTE"] == "1"
        let extras = ["--soker-work-seconds=5"] + (live ? ["--soker-remote"] : [])
        let app = open("default", extra: extras)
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
        XCTAssertTrue(waitForText("你点头我才发", in: app, timeout: live ? 28 : 8))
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

    private func assertWaiting(_ kind: String, in app: XCUIApplication,
                               file: StaticString = #filePath, line: UInt = #line) {
        let stage = app.descendants(matching: .any)["waiting-\(kind)"]
        let deadline = Date().addingTimeInterval(2)
        while !stage.exists && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.06)
        }
        XCTAssertTrue(stage.exists, app.debugDescription, file: file, line: line)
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
        let action = app.buttons[phrase]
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
