import SwiftUI

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

struct ChatScreen: View {
    let store: SokerStore
    let tab: SokerTab
    let width: CGFloat
    let focusTimeInput: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var bodySize = T.bubble
    private enum ArticleDestination: Identifiable {
        case notes(ReportArticle, missingSource: Bool)
        case source(URL)
        case connection

        var id: String {
            switch self {
            case .notes(let article, _): "notes-" + article.id
            case .source(let url): url.absoluteString
            case .connection: "connection"
            }
        }
    }
    @State private var article: ArticleDestination?
    @State private var pendingArticleDraft: ReportArticle?
    @State private var lastVisibleMessageID: UUID?

    var body: some View {
        let messages = store.presentedEntries(for: tab)
        let slots = store.replySlots[tab, default: []]
        let work = store.work[tab]
        let latest = messages.last
        let latestPhase = latest?.role == .assistant ? phase(for: latest?.id, slots: slots, work: work) : .finished
        let usableWidth = max(0, width - D.gutter * 2)
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: D.bubbleInset) {
                    ForEach(messages) { message in
                        entry(message, width: usableWidth, slots: slots, work: work, latest: message.id == latest?.id)
                            .id(message.id.uuidString)
                            .transition(.opacity)
                    }
                    if let work, work.replyID == nil, store.data.weChat.phase != .syncing || tab != .nurture {
                        HStack {
                            WaitingStage(work: work)
                            Spacer(minLength: usableWidth * (1 - D.bubbleFraction))
                        }
                        .id("waiting")
                        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : DesignTokens.Motion.dissolveScale, anchor: .top)))
                    }
                    Color.clear.frame(height: D.hairline).id("chat-end")
                }
                .padding(.leading, D.gutter)
                .frame(maxWidth: width)
                .padding(.bottom, D.large)
                .frame(maxWidth: .infinity)
            }
            .contentMargins(.top, D.tight, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onAppear { lastVisibleMessageID = messages.last?.id }
            .onChange(of: latest?.id) { _, _ in
                guard store.tab == tab else { return }
                lastVisibleMessageID = messages.last?.id
                guard latest?.silentlyAppended != true else { return }
                scrollToLatest(scroll, messages: messages)
            }
            .onChange(of: latestPhase) { _, _ in
                guard store.tab == tab, latest?.silentlyAppended != true else { return }
                scrollToLatest(scroll, messages: messages)
            }
            .onChange(of: work?.id) { _, id in
                guard store.tab == tab, id != nil, work?.replyID == nil else { return }
                move(scroll, to: "chat-end", anchor: .bottom)
            }
            .onChange(of: store.data.weChat.phase) { _, phase in
                guard tab == .nurture, tab == store.tab, phase.needsInput, let id = messages.last(where: { $0.role == .weChat })?.id
                else { return }
                move(scroll, to: id.uuidString, anchor: .top)
            }
            .onChange(of: store.tab) { _, selected in
                guard selected == tab else { return }
                if let work {
                    move(scroll, to: work.replyID?.uuidString ?? "chat-end", anchor: .bottom)
                } else if lastVisibleMessageID != messages.last?.id {
                    scrollToLatest(scroll, messages: messages)
                }
                lastVisibleMessageID = messages.last?.id
                if tab == .nurture { store.markReportRead() }
            }
            .onChange(of: store.data.lastReportRead) { _, read in
                if !read && tab == .nurture && store.tab == tab { store.markReportRead() }
            }
            .animation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring, value: store.work[tab]?.id)
        }
        .sheet(item: $article, onDismiss: sendArticleDraft) { destination in
            switch destination {
            case .notes(let item, let missing):
                ReportArticleSheet(article: item, missingSource: missing) {
                    pendingArticleDraft = item
                    article = nil
                }
            case .source(let url):
                ArticleBrowser(url: url).ignoresSafeArea()
            case .connection:
                AgentHub(store: store, showConnections: true, customTime: { focusTimeInput() }) { article = nil }
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private func sendArticleDraft() {
        guard let item = pendingArticleDraft else { return }
        pendingArticleDraft = nil
        store.submit("顺着这篇给\(item.name)拟评论", on: .nurture, selectedMomentID: item.id)
    }

    private func scrollToLatest(_ scroll: ScrollViewProxy, messages: [ChatEntry]) {
        if let last = messages.last, last.role == .weChat || last.report != nil {
            move(scroll, to: last.id.uuidString, anchor: .top)
        } else {
            move(scroll, to: "chat-end", anchor: .bottom)
        }
    }

    private func move<ID: Hashable>(_ scroll: ScrollViewProxy, to id: ID, anchor: UnitPoint) {
        withAnimation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring) {
            scroll.scrollTo(id, anchor: anchor)
        }
    }

    private enum ReplyPhase: Equatable { case thinking, working, finished }

    private func phase(for id: UUID?, slots: [ChatReplySlot], work: WorkProgress?) -> ReplyPhase {
        guard let id, let slot = slots.first(where: { $0.id == id }) else { return .finished }
        if slot.canExpand, work?.replyID == id, work?.acknowledgement != nil { return .working }
        return .thinking
    }

    @ViewBuilder
    private func entry(_ message: ChatEntry, width: CGFloat, slots: [ChatReplySlot], work: WorkProgress?, latest: Bool) -> some View {
        switch message.role {
        case .time:
            Text(message.text)
                .font(T.font(T.detail))
                .monospacedDigit()
                .foregroundStyle(P.tertiary)
                .frame(maxWidth: .infinity)
                .padding(.trailing, D.gutter)
                .padding(.vertical, D.xs)
        case .user:
            HStack {
                Spacer(minLength: width * (1 - D.userBubbleFraction))
                Text(message.text)
                    .font(T.font(bodySize))
                    .foregroundStyle(P.canvas)
                    .lineSpacing(bodySize * T.userExtraLeading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, D.gutter)
                    .padding(.vertical, D.medium)
                    .background(P.user, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.bubble))
            }
            .padding(.trailing, D.gutter)
        case .assistant, .weChat:
            let phase = phase(for: message.id, slots: slots, work: work)
            // Stored messages predating render_mode use their frozen report snapshot.
            let edition = message.renderMode == nil || message.renderMode?.scene != nil ? message.report : nil
            let paper = phase == .finished && edition != nil
            let edge = paper ? (self.width * (1 - D.briefFraction) / 2) : D.gutter
            let fixedWidth: CGFloat? = {
                guard phase == .finished else { return nil }
                if edition != nil { return self.width * D.briefFraction }
                if message.role == .weChat || message.trace != nil { return self.width * D.optionFraction }
                return nil
            }()
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: D.tight) {
                    VStack(alignment: .leading, spacing: D.dockGap) {
                        switch phase {
                        case .thinking:
                            ThinkingDots()
                                .transition(.opacity)
                        case .working:
                            if let work, let acknowledgement = work.acknowledgement {
                                BubbleCopy(text: acknowledgement, size: bodySize)
                                WaitingStage(work: work, inline: true)
                                    .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : DesignTokens.Motion.dissolveScale,
                                                                               anchor: .top)))
                            }
                        case .finished:
                            if edition == nil, let trace = message.trace { TraceDisclosure(trace: trace) }
                            if message.role == .weChat {
                                WeChatBubble(store: store, focusTimeInput: focusTimeInput)
                            } else if let report = edition {
                                NurtureReportView(report: report, trace: message.trace, status: store.cardLikeLabel,
                                                  running: store.cardLikeProgress != nil, like: { store.likeReportMoments($0, on: tab) },
                                                  draft: { store.openEditorialDraft($0.id, urgent: $1) },
                                                  meeting: { store.meetingCustomerID = $0 },
                                                  reconnect: {
                                                      if store.data.weChat.phase.isOffline { store.startFastRestore() }
                                                      else { article = .connection }
                                                  }, showNotes: { item in
                                    article = .notes(item, missingSource: false)
                                }, openSource: { item in
                                    if let link = item.sourceLink { article = .source(link) }
                                    else { article = .notes(item, missingSource: true) }
                                })
                            } else {
                                BubbleCopy(text: message.text, size: bodySize, fixedAuthorization: message.isAuthorizationCopy == true)
                                    .transition(.opacity)
                            }
                        }
                    }
                    .padding(.horizontal, paper || phase == .thinking ? 0 : D.gutter)
                    .padding(.top, paper || phase == .thinking ? 0 : D.bubbleInset)
                    .padding(.bottom, paper || phase == .thinking ? 0 : D.bubbleInset)
                    .frame(width: fixedWidth, alignment: .leading)
                    .background {
                        if !paper { RoundedRectangle(cornerRadius: DesignTokens.Radius.bubble).fill(P.assistant) }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("assistant-row-\(message.id.uuidString)")
                    .frame(maxWidth: fixedWidth ?? width * D.bubbleFraction, alignment: .leading)
                    if latest, phase == .finished, let choices = message.suggestedReplies, !choices.isEmpty {
                        SuggestedRepliesView(choices: choices) { text in
                            guard store.presentedEntries(for: tab).last?.id == message.id else { return }
                            store.submit(text, on: tab)
                        }
                        .padding(.leading, D.xxs)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, edge - D.gutter)
            .animation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring, value: phase)
        }
    }
}

private struct ThinkingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: DesignTokens.Motion.frameInterval, paused: reduceMotion)) { tick in
            HStack(spacing: D.small) {
                ForEach(0..<3) { index in
                    let elapsed = max(0, tick.date.timeIntervalSince(start) - Double(index) * DesignTokens.Motion.thinkingStagger)
                    let pulse = reduceMotion ? 0.7 : wave(elapsed, period: DesignTokens.Motion.thinkingPeriod)
                    Circle().fill(P.outline)
                        .frame(width: D.thinkingDot, height: D.thinkingDot)
                        .opacity(0.25 + 0.7 * pulse)
                        .scaleEffect(reduceMotion ? 1 : 0.85 + 0.25 * pulse)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(width: D.thinkingWidth, height: D.thinkingHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Soker 正在想")
        .accessibilityIdentifier("thinking-dots")
    }
}

struct BubbleCopy: View {
    let text: String
    var size = T.bubble
    var fixedAuthorization = false
    var paragraphSpacing = D.paragraph
    @ScaledMetric(relativeTo: .body) private var instructionSize = T.group

    var body: some View {
        let blocks = (fixedAuthorization ? text : ChannelMarkdown.clean(NurturePolicy.currentArticleCopy(text))).components(separatedBy: "\n\n").filter { !$0.isEmpty }
        let groupedQuotes = blocks.filter { $0.hasPrefix("**") && $0.contains("\n> ") }.count > 1
        VStack(alignment: .leading, spacing: groupedQuotes ? D.gutter : paragraphSpacing) {
            ForEach(blocks.indices, id: \.self) { index in
                let lines = blocks[index].components(separatedBy: "\n")
                VStack(alignment: .leading, spacing: D.xs) {
                    ForEach(lines.indices, id: \.self) { lineIndex in
                        let line = lines[lineIndex]
                        if fixedAuthorization && line == "你好，我是 Soker。" {
                            Text(line).font(T.font(instructionSize, .bold))
                                .padding(.bottom, size * T.bubbleLeading * 2 - D.paragraph)
                        } else if line.hasPrefix("> ") {
                            ReportQuote(text: String(line.dropFirst(2)))
                        } else if let marker = line.range(of: #"^(?:- |[0-9]+\. )"#, options: .regularExpression) {
                            HStack(alignment: .firstTextBaseline, spacing: D.small) {
                                Text(line.hasPrefix("- ") ? "•" : String(line[marker]).trimmingCharacters(in: .whitespaces))
                                Text(Self.emphasis(String(line[marker.upperBound...])))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(fixedAuthorization && line.hasPrefix("1. 把下面") ? T.font(instructionSize, .bold) : T.font(size))
                        } else {
                            Text(Self.emphasis(line)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .font(T.font(size))
        .lineSpacing(size * (T.bubbleLeading - T.systemBodyLeading))
        .foregroundStyle(P.ink)
        .accessibilityIdentifier("assistant-copy")
    }

    private static func emphasis(_ line: String) -> AttributedString {
        let marks = line.components(separatedBy: "**")
        guard marks.count % 2 == 1 else { return AttributedString(line) }
        return marks.enumerated().reduce(into: AttributedString()) { result, part in
            var fragment = AttributedString(part.element)
            if part.offset % 2 == 1 {
                fragment.inlinePresentationIntent = .stronglyEmphasized
            } else {
                let value = part.element
                var cursor = value.startIndex
                while let note = value.range(of: #"（[^（）\n]{1,14}）"#, options: .regularExpression, range: cursor..<value.endIndex) {
                    if let range = Range(note, in: fragment) { fragment[range].foregroundColor = P.secondary }
                    cursor = note.upperBound
                }
            }
            result += fragment
        }
    }
}

private struct TraceDisclosure: View {
    let trace: Trace
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        VStack(alignment: .leading, spacing: D.tight) {
            Button {
                withAnimation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring) { open.toggle() }
            } label: {
                HStack(spacing: D.small) {
                    Text(trace.summary)
                        .lineLimit(dynamicType.isAccessibilitySize ? nil : 1)
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(T.font(T.tiny, .medium))
                }
                .font(T.font(T.meta))
                .foregroundStyle(P.reportMeta)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, D.xs)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "已展开" : "已折叠")
            .accessibilityIdentifier("action-trace")

            if open {
                VStack(alignment: .leading, spacing: D.xs) {
                    ForEach(trace.steps, id: \.self) { step in
                        HStack(alignment: .firstTextBaseline, spacing: D.small) {
                            Image(systemName: "checkmark")
                                .font(T.font(T.tiny, .medium))
                                .foregroundStyle(P.live)
                                .accessibilityHidden(true)
                            Text(step).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(T.font(T.detail))
                .foregroundStyle(P.secondary)
            }
            Rectangle().fill(P.separator).frame(height: D.hairline).accessibilityHidden(true)
        }
    }
}
