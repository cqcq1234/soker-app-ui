import Foundation

extension SokerStore {
    func matchContact(_ input: String) -> ContactMatch {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return .empty }
        guard data.weChat.phase == .active || canPracticeBeforeBinding else { return .waiting }
        let byHandle = conversationDirectory.filter { $0.handle.lowercased() == query || $0.id.lowercased() == query }
        let matches = byHandle.isEmpty ? conversationDirectory.filter {
            $0.remark.lowercased() == query || $0.name.lowercased() == query
        } : byHandle
        switch matches.count {
        case 0: return .waiting
        case 1: return .unique(matches[0])
        default: return .ambiguous(matches)
        }
    }

    func ignoreLead(_ id: String) {
        guard let index = data.leads.firstIndex(where: { $0.id == id }),
              activeLeads.contains(where: { $0.id == id }) else { return }
        let topic = data.leads[index].topic
        data.leads[index].status = .ignored
        data.mutedTopics[topic, default: 0] += 1
        if data.pendingDrafts[.acquisition]?.target.id == id { data.pendingDrafts[.acquisition] = nil }
        log("抖音获客", "已忽略 \(data.leads[index].name)，会减少同类线索。")
    }

    @discardableResult
    func rememberLead(_ leadID: String, handle: String) -> Bool {
        guard let index = data.leads.firstIndex(where: { $0.id == leadID }),
              activeLeads.contains(where: { $0.id == leadID }) else { return false }
        let handle = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !handle.isEmpty else { return false }
        data.leads[index].status = .pending
        data.leads[index].pendingHandle = handle
        log("客户流转", "已为 \(data.leads[index].name) 记下微信信息，读到好友后会自动关联。")
        return true
    }

    @discardableResult
    func linkLead(_ leadID: String, to contact: Contact, recordFeedback: Bool = true) -> Bool {
        guard data.weChat.phase == .active || canPracticeBeforeBinding,
              let index = data.leads.firstIndex(where: { $0.id == leadID }),
              activeLeads.contains(where: { $0.id == leadID }),
              conversationDirectory.contains(where: { $0.id == contact.id }) else { return false }
        let lead = data.leads[index]
        let initial = "「\(lead.quote)」"
        if let person = data.people.firstIndex(where: { $0.id == contact.id }) {
            let previous = data.people[person].initialInterest
            data.people[person].watched = true
            data.people[person].initialInterest = [previous, initial].compactMap { $0 }.joined(separator: "\n")
            data.people[person].lastTouch = "刚通过微信号关联转入养客"
        } else {
            data.people.insert(.init(contact: contact, focused: true, focus: "", initialInterest: initial,
                                     lastTouch: "刚通过微信号关联转入养客"), at: 0)
        }
        pushSettings()
        data.leads[index].status = .linked
        data.leads[index].pendingHandle = nil
        if data.pendingDrafts[.acquisition]?.target.id == leadID { data.pendingDrafts[.acquisition] = nil }
        if recordFeedback {
            log("客户流转 · 获客 → 养客", "\(lead.name) 已关联微信好友「\(contact.displayName)」，已保留原评论并标记「来自获客」。")
            pulse(.celebrate, "已关联到在养着")
        }
        return true
    }

    func resolvePendingLeads() {
        let pending = data.leads.filter { $0.status == .pending }
        for lead in pending {
            if let handle = lead.pendingHandle, case .unique(let contact) = matchContact(handle) {
                linkLead(lead.id, to: contact)
            }
        }
    }

    func togglePriority(_ id: String) {
        guard let index = data.people.firstIndex(where: { $0.id == id }) else { return }
        data.people[index].focused.toggle()
        pushSettings()
    }

    func stopWatching(_ id: String) {
        guard let index = data.people.firstIndex(where: { $0.id == id }) else { return }
        data.people[index].watched = false
        data.people[index].focused = false
        pushSettings()
    }

    func chatAbout(_ id: String) {
        guard let person = data.people.first(where: { $0.id == id }) else { return }
        select(.nurture)
        conversationCustomerID = id
        if work[.nurture] != nil {
            tell("等我把手上这件做完，就能接着聊 \(person.contact.displayName)。", in: .nurture)
            return
        }
        submit("帮我看看怎么跟 \(person.contact.displayName) 聊两句", on: .nurture)
    }

    var recommendations: [RecommendedTask] {
        LocalFixtures.recommendations.filter { rec in !data.tasks.contains { $0.recommendationID == rec.id } }
    }

    func task(_ id: String) -> SalesTask? { data.tasks.first { $0.id == id } }

    func saveTask(_ route: TaskEditorRoute, instruction: String) {
        let instruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty else { return }
        switch route {
        case .task(let id):
            guard let existing = task(id),
                  let index = data.tasks.firstIndex(where: { $0.id == id }) else { return }
            if existing.kind == .reminder,
               let time = DailyTime.parse(instruction), let due = time.next(after: now()) {
                data.tasks[index].due = due
                data.tasks[index].cadence = DailyTime.stamp(due, relativeTo: now())
            }
            data.tasks[index].instruction = instruction
            if instruction != existing.instruction {
                data.tasks[index].title = instruction
                data.tasks[index].nextStep = "已按你的新要求更新"
            }
            if existing.status == .done { data.tasks[index].status = .active }
            log("任务 · 更新", instruction)
            announceTask("任务已更新")
        case .recommendation(let id):
            guard let candidate = recommendations.first(where: { $0.id == id }) else { return }
            createTask(instruction, kind: candidate.kind, title: candidate.title, context: candidate.context,
                       cadence: candidate.cadence, customerID: candidate.customerID, recommendationID: id)
        case .followUp(let id):
            guard let person = data.people.first(where: { $0.id == id }) else { return }
            createTask(instruction, kind: .followUp, title: "跟进 \(person.contact.displayName)",
                       context: person.focus.isEmpty ? person.initialInterest ?? "" : person.focus, cadence: "有动态时提醒", customerID: id)
        case .new:
            _ = addFreeformTask(instruction)
        }
    }

    func changeTask(_ id: String, to status: SalesTask.Status) {
        guard let index = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        data.tasks[index].status = status
        let name = switch status {
        case .active: "已恢复"
        case .paused: "已暂停"
        case .done: "已完成"
        }
        log("任务 · \(name)", data.tasks[index].title)
        announceTask("任务\(name)")
    }

    func deleteTask(_ id: String) {
        guard let existing = task(id) else { return }
        data.tasks.removeAll { $0.id == id }
        log("任务 · 已删除", existing.title)
        announceTask("任务已删除")
    }

    @discardableResult
    func addFreeformTask(_ text: String, recordFeedback: Bool = true) -> String {
        if text.contains("提醒"), let time = DailyTime.parse(text), let due = time.next(after: now()) {
            let subject = text.range(of: "提醒我").map { String(text[$0.upperBound...]) } ?? text
            let cadence = DailyTime.stamp(due, relativeTo: now())
            let id = watchedPeople.first(where: { text.contains($0.contact.displayName) })?.id
            createTask(text, kind: .reminder, title: "提醒你\(subject)", context: text, cadence: cadence, customerID: id, due: due, recordFeedback: recordFeedback)
            return "记好了，**\(cadence)** 提醒你\(subject)。已经放进「任务」。"
        }
        createTask(text, kind: .general, title: text, context: "按你交代的这句话跟进，有需要可以在这里调整。", cadence: "待跟进", recordFeedback: recordFeedback)
        return "记好了，已经放进「任务」。"
    }

    private func createTask(_ instruction: String, kind: TaskKind, title: String, context: String,
                            cadence: String, customerID: String? = nil, recommendationID: String? = nil,
                            due: Date? = nil, recordFeedback: Bool = true) {
        let task = SalesTask(kind: kind, title: title, nextStep: context, cadence: cadence, context: context,
                             instruction: instruction, customerID: customerID, recommendationID: recommendationID, due: due)
        data.tasks.insert(task, at: 0)
        if recordFeedback {
            log("任务 · 新建", instruction)
            announceTask("任务已建立")
            pulse(.celebrate, "任务已建立")
        } else {
            announceTask("任务已建立")
        }
    }

    func processReminders() {
        let due = data.tasks.filter { $0.status == .active && ($0.due ?? .distantFuture) <= now() }
        for task in due {
            tell("到点了。**\(task.title)**。", in: .nurture)
            changeTask(task.id, to: .done)
        }
    }
}
