import SwiftUI

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

enum NotebookSection { case leads, people }

struct CustomerNotebook: View {
    enum Page: Hashable { case notebook, link(String), person(String) }

    let store: SokerStore
    let dismiss: () -> Void
    let sendLeadRequest: (String) -> Void
    let followUp: (String) -> Void
    @State private var section: NotebookSection
    @State private var page = Page.notebook
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: SokerStore, section: NotebookSection, dismiss: @escaping () -> Void,
         sendLeadRequest: @escaping (String) -> Void, followUp: @escaping (String) -> Void) {
        self.store = store
        self.dismiss = dismiss
        self.followUp = followUp
        self.sendLeadRequest = sendLeadRequest
        _section = State(initialValue: section)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: D.gutter) {
                switch page {
                case .notebook: notebook
                case .link(let id):
                    if let lead = store.activeLeads.first(where: { $0.id == id }) {
                        LinkLeadView(store: store, lead: lead, back: { show(.notebook) }) { linked in
                            if linked { section = .people }
                            show(.notebook)
                        }
                    }
                case .person(let id):
                    if let person = store.watchedPeople.first(where: { $0.id == id }) { memory(person) }
                }
            }
            .id(page)
            .padding(.horizontal, D.sheetGutter)
            .padding(.top, D.generous)
            .padding(.bottom, D.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)

    }

    private var notebook: some View {
        VStack(alignment: .leading, spacing: D.gutter) {
            SheetTitle(title: "客户本")
            SegmentedPill(items: [
                .init(id: .people, title: "养客（重点客户）"),
                .init(id: .leads, title: "获客（线索跟进）")
            ], selection: $section)
            LazyVStack(spacing: 0) {
                switch section {
                case .leads:
                    if store.activeLeads.isEmpty { empty("新线索都处理好了。") }
                    ForEach(store.activeLeads) { lead in leadRow(lead) }
                case .people:
                    if store.watchedPeople.isEmpty { empty("还没有要留意的客户。") }
                    ForEach(store.watchedPeople.filter(\.focused) + store.watchedPeople.filter { !$0.focused }) { customer in
                        personRow(customer)
                    }
                }
            }
            .accessibilityIdentifier(section == .leads ? "lead-list" : "customer-list")
        }
    }

    private func leadRow(_ lead: Lead) -> some View {
        HStack(alignment: .top, spacing: D.tight) {
            VStack(alignment: .leading, spacing: D.small) {
                Text(lead.name).font(T.font(T.bubble, .semibold)).fixedSize(horizontal: false, vertical: true)
                Text((lead.source ?? "抖音") + " · " + (lead.status == .pending ? "等通讯录更新" : "待加微信"))
                    .font(T.font(T.meta, .medium))
                    .foregroundStyle(P.secondary)
                Text("「\(lead.quote)」").font(T.font(T.detail)).foregroundStyle(P.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 0) {
                Button("拟破冰消息") { sendLeadRequest("给\(lead.name)拟一条破冰私信") }
                    .accessibilityIdentifier("lead-draft-" + lead.id)
                Button("记入待办") { sendLeadRequest("帮我建个任务，跟进\(lead.name)的线索") }
                    .accessibilityIdentifier("lead-task-" + lead.id)
                PillAction(title: lead.status == .pending ? "改微信号" : "已加微信", style: .soft, fullWidth: false) {
                    show(.link(lead.id))
                }
                .accessibilityIdentifier("link-\(lead.id)")
                Button("忽略") { store.ignoreLead(lead.id) }
                    .font(T.font(T.meta))
                    .foregroundStyle(P.secondary)
                    .frame(minWidth: D.touch, minHeight: D.touch)
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("ignore-\(lead.id)")
            }
            .font(T.font(T.meta, .medium)).buttonStyle(PressStyle())
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.vertical, D.medium)
        .sokerHairline()
    }

    private func personRow(_ person: CustomerMemory) -> some View {
        let recent = store.visibleMoments().filter { $0.contactID == person.id && $0.visible && $0.level != .discard }
            .min { $0.hoursAgo < $1.hoursAgo }
        let status = recent?.sensitive == true ? "暂不打扰" :
            recent?.shortAction.hasPrefix("老客回暖") == true ? "关系回暖" :
            recent?.article != nil ? "今早热点" : person.fromLead ? "刚通过好友" : nil
        return Button { show(.person(person.id)) } label: {
            HStack(alignment: .center, spacing: D.tight) {
                Text(String(person.contact.name.prefix(1))).font(T.font(T.detail, .semibold))
                    .frame(width: DesignTokens.Editorial.avatarSide, height: DesignTokens.Editorial.avatarSide)
                    .background(P.assistant, in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: D.xs) {
                    personName(person, size: T.row)
                    Text([person.contact.role ?? (person.focused ? "重点客户" : "养客客户"), status]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(T.font(T.meta)).foregroundStyle(P.secondary)
                    if let detail = recent?.headline ?? (person.focus.isEmpty ? person.initialInterest : person.focus) {
                        Text(detail).font(T.font(T.detail))
                            .foregroundStyle(P.secondary).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(T.font(T.meta, .medium))
                    .foregroundStyle(P.tertiary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, D.medium)
            .frame(minHeight: D.touch)
        }
        .buttonStyle(PressStyle())
        .sokerHairline()
        .accessibilityIdentifier("memory-\(person.id)")
    }

    private func personName(_ person: CustomerMemory, size: CGFloat) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: D.small) {
                Text(person.contact.displayName).font(T.font(size, .semibold)).fixedSize()
                badges(person)
            }
            VStack(alignment: .leading, spacing: D.xs) {
                Text(person.contact.displayName).font(T.font(size, .semibold))
                badges(person)
            }
        }
    }

    private func badges(_ person: CustomerMemory) -> some View {
        HStack(spacing: D.small) {
            if person.focused {
                Text("重点")
                    .font(T.font(T.tiny, .medium))
                    .padding(.horizontal, D.small)
                    .padding(.vertical, D.xxs)
                    .foregroundStyle(P.canvas)
                    .background(P.ink, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.badge))
            }
            if person.fromLead { SourceBadge() }
        }
    }

    private func memory(_ person: CustomerMemory) -> some View {
        VStack(alignment: .leading, spacing: D.gutter) {
            HStack {
                notebookBack("返回客户本") { show(.notebook) }
                    .accessibilityIdentifier("notebook-back")
                Spacer()
                PillAction(title: person.focused ? "重点关注中" : "设为重点关注",
                           style: .soft, fullWidth: false, symbol: person.focused ? "star.fill" : "star") {
                    store.togglePriority(person.id)
                }
            }
            SheetTitle(title: "见面前 30 秒小抄")
            VStack(alignment: .leading, spacing: D.xs) {
                personName(person, size: T.sheetTitle)
                Text("微信号 \(person.contact.handle)")
                    .font(T.font(T.detail)).foregroundStyle(P.secondary)
            }
            MeetingNotesContent(store: store, customerID: person.id)
            if !person.focus.isEmpty || person.initialInterest == nil {
                memoryBlock("最近在关注", text: person.focus.isEmpty ? "有新动态，我会记在这里。" : person.focus, color: P.assistant)
            }
            if let interest = person.initialInterest {
                memoryBlock("初始关注点", text: interest, color: P.paper)
            }
            memoryBlock("最近互动", text: person.lastTouch.isEmpty ? "暂时还没有互动。" : person.lastTouch, color: P.paper)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: D.tight) { memoryActions(person, fullWidth: false) }
                VStack(spacing: D.tight) { memoryActions(person, fullWidth: true) }
            }
            .frame(maxWidth: .infinity)
            PillAction(title: "不再留意这位客户", style: .text) {
                store.stopWatching(person.id)
                show(.notebook)
            }
        }
    }

    @ViewBuilder
    private func memoryActions(_ person: CustomerMemory, fullWidth: Bool) -> some View {
        PillAction(title: "去养客聊聊他", fullWidth: fullWidth) {
            dismiss()
            store.chatAbout(person.id)
        }
        PillAction(title: "给他建跟进任务", style: .soft, fullWidth: fullWidth) {
            followUp(person.id)
        }
    }

    private func memoryBlock(_ title: String, text: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: D.small) {
            Text(title).font(T.font(T.meta)).foregroundStyle(P.secondary)
            Text(text).font(T.font(T.bubble)).lineSpacing(D.xs).fixedSize(horizontal: false, vertical: true)
        }
        .padding(D.bubbleInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.panel))
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(T.font(T.secondary)).foregroundStyle(P.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, D.section)
    }

    private func show(_ destination: Page) {
        withAnimation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring) {
            page = destination
        }
    }
}

private struct LinkLeadView: View {
    let store: SokerStore
    let lead: Lead
    let back: () -> Void
    let completed: (Bool) -> Void

    @State private var query = ""
    @State private var matchChoiceID: String?

    var body: some View {
        let match = store.matchContact(query)
        VStack(alignment: .leading, spacing: D.gutter) {
            notebookBack("新线索", action: back)
            SheetTitle(title: "把 \(lead.name) 转入在养着",
                       caption: "输入刚加到的微信号或微信备注，对上通讯录后就能把原评论一起带过去。")
            TextField("输入微信号或微信备注名", text: $query)
                .font(T.font(T.bubble))
                .keyboardType(.default)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, D.bubbleInset)
                .frame(minHeight: D.touch)
                .background(P.assistant, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.panel))
                .accessibilityIdentifier("wechat-match-input")
                .onChange(of: query) { _, _ in matchChoiceID = nil }

            switch match {
            case .empty:
                Text("微信号匹配得更准。")
                    .font(T.font(T.detail)).foregroundStyle(P.secondary)
            case .waiting:
                Text("通讯录里还没找到。先记下，等下次读到好友会自动关联。")
                    .font(T.font(T.detail)).foregroundStyle(P.secondary)
                PillAction(title: "先记下，等下次关联") {
                    if store.rememberLead(lead.id, handle: query) { completed(false) }
                }
            case .unique(let contact):
                Label("已在通讯录匹配到好友：\(contact.displayName)", systemImage: "checkmark")
                    .font(T.font(T.detail, .medium))
                    .foregroundStyle(P.live)
                    .fixedSize(horizontal: false, vertical: true)
                confirmButton(contact)
            case .ambiguous(let contacts):
                Text("有同名好友。选对微信号再关联。")
                    .font(T.font(T.detail)).foregroundStyle(P.secondary)
                ForEach(contacts) { contact in
                    Button {
                        matchChoiceID = contact.id
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: D.xs) {
                                Text(contact.displayName).font(T.font(T.secondary, .medium))
                                Text(contact.handle).font(T.font(T.meta)).foregroundStyle(P.secondary)
                            }
                            Spacer()
                            Image(systemName: matchChoiceID == contact.id ? "checkmark.circle.fill" : "circle")
                        }
                        .frame(minHeight: D.touch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .sokerHairline()
                }
                if let chosen = contacts.first(where: { $0.id == matchChoiceID }) { confirmButton(chosen) }
            }
        }
        .onAppear { query = lead.pendingHandle ?? "" }
    }

    private func confirmButton(_ contact: Contact) -> some View {
        PillAction(title: "确认关联并转入在养着") {
            if store.linkLead(lead.id, to: contact) { completed(true) }
        }
        .accessibilityIdentifier("confirm-lead-link")
    }
}

private func notebookBack(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Label(title, systemImage: "chevron.left")
            .font(T.font(T.secondary, .medium))
            .foregroundStyle(P.secondary)
            .frame(minHeight: D.touch)
            .contentShape(Rectangle())
    }
    .buttonStyle(PressStyle())
}
