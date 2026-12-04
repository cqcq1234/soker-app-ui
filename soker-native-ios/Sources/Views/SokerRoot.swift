import SwiftUI
import UIKit

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

private enum Surface: Identifiable {
    case account, hub(Bool), notebook(NotebookSection), task(TaskEditorRoute)

    var id: String {
        switch self {
        case .account: "account"
        case .hub: "hub"
        case .notebook: "notebook"
        case .task(let route): route.id
        }
    }
}

struct SokerRoot: View {
    let store: SokerStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var surface: Surface?
    @State private var queuedTask: TaskEditorRoute?
    @State private var focusTimeAfterDismiss = false
    @State private var drafts: [SokerTab: String] = [:]
    @State private var voiceFeedback: String?
    @StateObject private var dictation = OnDeviceDictation()
    @FocusState private var composerFocused: Bool
    @Namespace private var tabSelection

    var body: some View {
        GeometryReader { proxy in
            let usableWidth = min(contentWidthLimit, proxy.size.width)
            VStack(spacing: 0) {
                header(width: usableWidth)
                    .padding(.bottom, D.medium)
                    .frame(maxWidth: .infinity)
                    .background(alignment: .bottom) { topVeil.offset(y: D.tight) }
                    .zIndex(1)
                pages(contentWidth: usableWidth)
                    .clipped()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { dock(width: usableWidth) }
            .background(P.canvas.ignoresSafeArea())
            .sheet(item: $surface, onDismiss: openQueuedTask) { destination in
                sheet(destination, availableHeight: proxy.size.height + proxy.safeAreaInsets.bottom)
                    .presentationBackground(P.canvas)
                    .presentationCornerRadius(DesignTokens.Radius.sheet)
                    .presentationDragIndicator(.visible)
                    .foregroundStyle(P.ink)
            }
        }
        .foregroundStyle(P.ink)
        .task {
            while !Task.isCancelled {
                if scenePhase == .active { store.tick() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.tick() }
            if phase != .active { dictation.stop() }
        }
        .sheet(item: Binding(get: { store.draftSheet }, set: { store.draftSheet = $0 })) { request in
            EditorialDraftSheet(store: store, request: request)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: Binding(get: { store.meetingCustomerID != nil }, set: { if !$0 { store.meetingCustomerID = nil } })) {
            MeetingNotesView(store: store)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onDisappear { dictation.stop() }
        .onChange(of: store.awaitingReportTime) { _, awaiting in
            if awaiting && store.tab == .nurture { composerFocused = true }
        }
    }

    private var contentWidthLimit: CGFloat {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--soker-width=396") { return 396 }
        #endif
        return D.rootWidth
    }

    private func pages(contentWidth: CGFloat) -> some View {
        ZStack {
            ForEach([SokerTab.acquisition, .nurture]) { tab in
                ChatScreen(store: store, tab: tab, width: contentWidth,
                           focusTimeInput: focusReportTime)
                    .opacity(store.tab == tab ? 1 : 0)
                    .allowsHitTesting(store.tab == tab)
                    .accessibilityHidden(store.tab != tab)
            }
            TasksScreen(store: store, topPadding: D.tight) { route in
                present(.task(route))
            }
            .frame(maxWidth: contentWidth)
            .opacity(store.tab == .tasks ? 1 : 0)
            .allowsHitTesting(store.tab == .tasks)
            .accessibilityHidden(store.tab != .tasks)
        }
    }

    private var topVeil: some View {
        Rectangle()
            .fill(reduceTransparency ? AnyShapeStyle(P.canvas) : AnyShapeStyle(DesignTokens.glass))
            .overlay(P.canvas.opacity(D.veilWhiteOpacity))
            .frame(height: D.topVeil)
            .mask(DesignTokens.veilMask)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func header(width: CGFloat) -> some View {
        ZStack(alignment: .top) {
            HStack {
                RoundControl(glyph: .menu, label: "账号") { present(.account) }
                    .accessibilityIdentifier("account-button")
                Spacer()
                RoundControl(glyph: .symbol("person.2"), label: "客户本") {
                    present(.notebook(store.tab == .acquisition ? .leads : .people))
                }
                .accessibilityIdentifier("notebook-button")
            }
            .padding(.top, D.xs)

            Button {
                if store.data.weChat.phase.isOffline {
                    switchTab(.nurture)
                    store.showWeChatStep(bump: true)
                } else {
                    present(.hub(false))
                }
            } label: {
                VStack(spacing: -D.tight) {
                    SokerAvatar(mood: store.mood, progress: store.relay?.fraction)
                        .animation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring, value: store.relay == nil)
                    VStack(spacing: D.xxs) {
                        Text("Soker")
                            .font(T.font(T.meta, .medium))
                        HStack(spacing: D.xs) {
                            BreathingDot(color: statusColor, active: store.relay == nil)
                            Text(store.statusText)
                                .font(T.font(T.tiny))
                                .foregroundStyle(P.secondary)
                                .lineLimit(1)
                                .monospacedDigit()
                        }
                    }
                    .padding(.vertical, D.xs)
                    .padding(.horizontal, D.medium)
                    .frame(maxWidth: D.statusMaxWidth)
                    .fixedSize(horizontal: true, vertical: false)
                    .sokerGlass(in: Capsule())
                }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Soker")
            .accessibilityValue(store.statusText)
            .accessibilityIdentifier("mascot-button")
            .accessibilityAction(named: Text("打开过程管控与连接管理")) { present(.hub(store.data.weChat.phase.isOffline)) }
            .contextMenu {
                if store.data.weChat.phase.isOffline {
                    Button("过程管控与连接管理") { present(.hub(true)) }
                }
            }
        }
        .padding(.horizontal, D.gutter)
        .frame(maxWidth: width)
    }

    private var statusColor: Color {
        if store.data.weChat.phase.isOffline { return P.danger }
        if store.relay != nil || store.work[store.tab] != nil || store.cardLikeProgress != nil { return DesignTokens.Editorial.amber }
        if store.tab == .tasks { return P.info }
        if store.tab == .acquisition { return store.data.douyinAuthorized ? P.live : P.tertiary }
        return store.data.weChat.phase.hasLoginConfirmation ? DesignTokens.Editorial.amber : P.tertiary
    }

    private func dock(width: CGFloat) -> some View {
        VStack(spacing: D.dockGap) {
            if let voiceFeedback {
                dockNote(voiceFeedback)
            } else if store.tab == .tasks, let feedback = store.taskFeedback {
                dockNote(feedback)
            }
            composer
                .overlay(alignment: .top) {
                    editorialProgress.offset(y: -D.touch - D.tight)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            tabs
        }
        .animation(reduceMotion ? nil : DesignTokens.Motion.spring, value: store.cardLikeProgress != nil)
        .animation(reduceMotion ? nil : DesignTokens.Motion.spring, value: store.pendingEditorialSend?.id)
        .padding(.horizontal, D.gutter)
        .padding(.top, D.tight)
        .padding(.bottom, D.xs)
        .frame(maxWidth: width)
        .frame(maxWidth: .infinity)
        .background {
            DesignTokens.dockGradient
                .padding(.top, -D.dockFade)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var editorialProgress: some View {
        if let send = store.pendingEditorialSend {
            TimelineView(.periodic(from: .now, by: 0.1)) { tick in
                let remaining = max(0, send.deadline.timeIntervalSince(tick.date))
                progressPill("即将发给\(send.request.moment.name) · \(Int(ceil(remaining))) 秒", fraction: remaining / 4) {
                    Button("撤销") { store.undoEditorialSend() }.buttonStyle(.plain).font(T.font(T.meta, .semibold))
                        .frame(minWidth: D.touch, minHeight: D.touch)
                }
            }
        } else if let progress = store.cardLikeProgress {
            let label = store.cardLikeActive.map { "按自然间隔给\($0.name)点赞" } ?? "按自然间隔顺手点个赞"
            progressPill(progress >= 1 ? "✓ 点赞已处理" : label, fraction: progress) {
                Text("\(store.cardLikeCompleted)/\(store.cardLikeTotal)").monospacedDigit().font(T.font(T.meta))
            }
        }
    }

    private func progressPill<Trailing: View>(_ title: String, fraction: Double,
                                              @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: D.tight) {
            SokerAvatar(diameter: DesignTokens.Editorial.miniAvatar, mood: fraction >= 1 ? .celebrate : .normal)
            VStack(alignment: .leading, spacing: D.xs) {
                Text(title).font(T.font(T.meta, .medium))
                GeometryReader { geometry in
                    Capsule().fill(DesignTokens.Editorial.likedFill).overlay(alignment: .leading) {
                        Capsule().fill(LinearGradient(colors: [DesignTokens.Editorial.strongInk, DesignTokens.Editorial.amber],
                                                       startPoint: .leading, endPoint: .trailing))
                            .frame(width: geometry.size.width * min(1, max(0, fraction)))
                    }
                }.frame(height: DesignTokens.Editorial.progressHeight)
            }
            trailing()
        }
        .padding(.horizontal, D.medium).frame(minHeight: D.touch)
        .background(P.canvas, in: Capsule()).shadow(color: P.shade, radius: D.tight, y: D.xs)
        .accessibilityIdentifier("editorial-progress")
    }

    private func dockNote(_ text: String) -> some View {
        Text(text)
            .font(T.font(T.detail, .medium))
            .foregroundStyle(P.secondary)
            .padding(.horizontal, D.medium)
            .padding(.vertical, D.tight)
            .background(P.canvas, in: Capsule())
            .accessibilityIdentifier("dock-feedback")
    }

    private var composer: some View {
        let tab = store.tab
        let binding = Binding(get: { drafts[tab, default: ""] }, set: { drafts[tab] = $0 })
        let hasDraft = !binding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: D.xxs) {
            Menu {
                if tab == .tasks {
                    Button("新建任务", systemImage: "square.and.pencil") { present(.task(.new)) }
                } else {
                    ForEach(quickPhrases(for: tab), id: \.self) { phrase in
                        Button(phrase) {
                            binding.wrappedValue = phrase
                            composerFocused = true
                        }
                    }
                }
            } label: {
                Image(systemName: "plus")
                    .font(T.font(D.glyph, .medium))
                    .frame(width: D.touch, height: D.touch)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("快捷输入")

            TextField("", text: binding, prompt: Text(store.awaitingReportTime && tab == .nurture ? "输入每天几点收早报，如晚上 8 点半" : tab.placeholder).foregroundStyle(P.placeholder))
                .font(T.font(T.bubble))
                .textFieldStyle(.plain)
                .focused($composerFocused)
                .submitLabel(.send)
                .onSubmit(sendDraft)
                .accessibilityLabel("发消息")
                .accessibilityIdentifier("chat-input")

            if hasDraft && dictation.phase == .idle {
                Button(action: sendDraft) {
                    Text("发送")
                        .font(T.font(T.secondary, .medium))
                        .foregroundStyle(P.canvas)
                        .padding(.horizontal, D.medium)
                        .padding(.vertical, D.small)
                        .background(P.ink, in: Capsule())
                        .frame(minWidth: D.touch, minHeight: D.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .padding(.trailing, D.small)
                .accessibilityIdentifier("chat-send")
            } else {
                Button {
                    if dictation.phase != .idle {
                        dictation.stop()
                    } else {
                        let draft = binding.wrappedValue
                        voiceFeedback = nil
                        Task {
                            await dictation.start { words in
                                binding.wrappedValue = draft.isEmpty ? words : "\(draft) \(words)"
                            } feedback: { message in
                                voiceFeedback = message
                            }
                        }
                    }
                } label: {
                    Group {
                        if dictation.phase == .idle {
                            HStack(spacing: D.xxs) {
                                ForEach(DesignTokens.Editorial.voiceWave, id: \.self) { height in
                                    Capsule().frame(width: D.quoteRule, height: height)
                                }
                            }
                        } else {
                            Image(systemName: "stop.fill").font(T.font(T.meta))
                        }
                    }
                    .foregroundStyle(P.canvas)
                    .frame(width: D.tabHeight, height: D.tabHeight)
                    .background(DesignTokens.Editorial.strongInk, in: Circle())
                    .frame(width: D.touch, height: D.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(dictation.phase == .idle ? "语音输入" : "停止听写")
            }
        }
        .frame(minHeight: D.composerHeight)
        .sokerGlass(in: Capsule())
    }

    private var tabs: some View {
        HStack(spacing: D.xs) {
            ForEach(SokerTab.allCases) { tab in
                let selected = tab == store.tab
                Button { switchTab(tab) } label: {
                    HStack(spacing: D.small) {
                        Image(systemName: tab.symbol)
                            .font(T.font(D.tabGlyph, .medium))
                            .accessibilityHidden(true)
                        Text(tab.title)
                            .font(T.font(T.secondary, selected ? .semibold : .medium))
                            .fixedSize()
                        if tab == .acquisition && store.data.hasNewLeads {
                            Circle().fill(P.warm).frame(width: D.statusDot, height: D.statusDot)
                                .accessibilityHidden(true)
                        } else if tab == .tasks && store.activeTaskCount > 0 {
                            Text(store.activeTaskCount, format: .number)
                                .font(T.font(T.tiny, .semibold))
                                .monospacedDigit()
                                .foregroundStyle(P.canvas)
                                .padding(.horizontal, D.small)
                                .padding(.vertical, D.xxs)
                                .background(P.ink, in: Capsule())
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(selected ? P.ink : P.secondary)
                    .frame(maxWidth: .infinity, minHeight: D.tabHeight)
                    .background {
                        if selected {
                            Capsule().fill(P.assistant)
                                .matchedGeometryEffect(id: "selected-tab", in: tabSelection)
                        }
                    }
                    .frame(minHeight: D.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityValue(tab == .tasks ? "\(store.activeTaskCount) 个进行中" :
                                    tab == .acquisition && store.data.hasNewLeads ? "有新线索" : "")
                .accessibilityIdentifier("tab-\(tab.rawValue)")
            }
        }
        .padding(.horizontal, D.xs)
        .padding(.vertical, D.xxs)
        .sokerGlass(in: Capsule())
        .animation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring, value: store.tab)
    }

    private func focusReportTime() {
        switchTab(.nurture)
        store.awaitingReportTime = true
        composerFocused = true
    }

    private func sendDraft() {
        let tab = store.tab
        let draft = drafts[tab, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.isEmpty else { return }
        dictation.stop()
        drafts[tab] = ""
        composerFocused = false
        voiceFeedback = nil
        store.submit(draft, on: tab)
    }

    private func switchTab(_ tab: SokerTab) {
        guard tab != store.tab else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dictation.stop()
        voiceFeedback = nil
        composerFocused = false
        store.select(tab)
    }

    private func quickPhrases(for tab: SokerTab) -> [String] {
        switch tab {
        case .acquisition:
            return store.data.douyinAuthorized ? ["找找江浙沪制造业老板", "找找在看七座家用车的人"] : ["连接抖音"]
        case .nurture: return ["看看今天的早报", "读一下周明那篇长文", "中午12点提醒我回周明"]
        case .tasks: return []
        }
    }

    private func present(_ destination: Surface) {
        composerFocused = false
        dictation.stop()
        surface = destination
    }

    private func openQueuedTask() {
        if focusTimeAfterDismiss {
            focusTimeAfterDismiss = false
            focusReportTime()
        }
        if let route = queuedTask {
            queuedTask = nil
            switchTab(.tasks)
            surface = .task(route)
        }
    }

    @ViewBuilder
    private func sheet(_ destination: Surface, availableHeight: CGFloat) -> some View {
        switch destination {
        case .account:
            AccountSheet(account: store.data.account) {
                surface = nil
                store.signOut()
            }
            .presentationDetents([.height(D.compactSheet)])
        case .hub(let showConnections):
            AgentHub(store: store, showConnections: showConnections, customTime: {
                focusTimeAfterDismiss = true
                surface = nil
            }) { surface = nil }
                .presentationDetents([.fraction(D.hubDetent), .large])
        case .notebook(let selection):
            CustomerNotebook(store: store, section: selection, dismiss: { surface = nil }, sendLeadRequest: { text in
                surface = nil
                switchTab(.acquisition)
                store.submit(text, on: .acquisition)
            }) { id in
                queuedTask = .followUp(id)
                surface = nil
            }
            .presentationDetents([.fraction(D.notebookDetent), .large])
        case .task(let route):
            TaskEditorSheet(store: store, route: route, screenHeight: availableHeight) { surface = nil }
        }
    }
}

private struct AccountSheet: View {
    let account: Account
    let logout: () -> Void

    var body: some View {
        VStack(spacing: D.medium) {
            Spacer(minLength: D.tight)
            Text(String(account.name.prefix(1)))
                .font(T.font(T.account, .semibold))
                .foregroundStyle(P.canvas)
                .frame(width: D.accountAvatar, height: D.accountAvatar)
                .background(P.user, in: Circle())
                .sokerPortraitShadow()
                .accessibilityHidden(true)
            VStack(spacing: D.xs) {
                Text(account.name).font(T.font(D.glyph, .semibold))
                Text(account.mobile).font(T.font(T.detail)).foregroundStyle(P.secondary)
            }
            Spacer(minLength: D.large)
            Button(role: .destructive, action: logout) {
                Text("退出登录")
                    .font(T.font(T.bubble, .medium))
                    .foregroundStyle(P.danger)
                    .frame(maxWidth: .infinity, minHeight: D.touch)
                    .background(P.portrait, in: Capsule())
            }
            .buttonStyle(PressStyle())
        }
        .padding(D.sheetGutter)
    }
}

struct SignedOutView: View {
    let store: SokerStore

    var body: some View {
        VStack(spacing: D.gutter) {
            SokerAvatar(diameter: D.hubAvatar, mood: .normal)
            Text("Soker")
                .font(T.font(T.pageTitle, .semibold))
            PillAction(title: "登录 Soker", fullWidth: false) { store.data.signedIn = true }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(P.ink)
        .background(P.canvas.ignoresSafeArea())
    }
}
