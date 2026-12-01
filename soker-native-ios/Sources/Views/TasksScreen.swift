import SwiftUI
import UIKit

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

struct TasksScreen: View {
    let store: SokerStore
    let topPadding: CGFloat
    let open: (TaskEditorRoute) -> Void
    @ScaledMetric(relativeTo: .body) private var rowSize = T.row

    var body: some View {
        let pending = store.data.tasks.filter { $0.status != .done }
        let completed = store.data.tasks.filter { $0.status == .done }
        ScrollView {
            VStack(alignment: .leading, spacing: D.large) {
                VStack(alignment: .leading, spacing: D.medium) {
                    Text("任务")
                        .font(T.font(T.pageTitle, .semibold))
                        .accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: D.xs) {
                        Text("追踪").font(T.font(T.control, .medium))
                        Text(store.activeTaskCount > 0 ? "Soker 正在持续跟进 \(store.activeTaskCount) 项任务" : "还没有正在追踪的任务")
                            .font(T.font(T.control)).foregroundStyle(P.secondary)
                    }
                }
                .padding(.horizontal, D.xs)

                if !pending.isEmpty {
                    divider
                    VStack(alignment: .leading, spacing: 0) {
                        Label {
                            Text(pending.contains { $0.status == .paused } ? "跟进任务" : "进行中").font(T.font(T.control, .medium))
                        } icon: {
                            Circle().fill(P.infoWash)
                                .frame(width: D.tabGlyph, height: D.tabGlyph)
                                .overlay(Circle().fill(P.info).frame(width: D.statusDot, height: D.statusDot))
                        }
                        .foregroundStyle(P.info)
                        .padding(.horizontal, D.xs)
                        .padding(.bottom, D.xs)
                        ForEach(pending) { task in taskRow(task) }
                    }
                }

                if !store.recommendations.isEmpty {
                    if pending.isEmpty { divider }
                    recommendations
                }

                if !completed.isEmpty {
                    Text("已完成")
                        .font(T.font(T.group, .semibold))
                        .padding(.horizontal, D.xs)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(completed) { task in taskRow(task) }
                    }
                }
            }
            .padding(.horizontal, D.gutter)
            .padding(.top, topPadding)
            .padding(.bottom, D.section)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("tasks-page")
    }

    private var divider: some View {
        Rectangle().fill(P.separator).frame(height: D.hairline).accessibilityHidden(true)
    }

    private func taskRow(_ task: SalesTask) -> some View {
        Button { open(.task(task.id)) } label: {
            HStack(alignment: .top, spacing: D.medium) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: task.kind.symbol)
                        .font(T.font(T.row, .medium))
                        .frame(width: D.rowIcon, height: D.rowIcon)
                        .background(P.icon, in: Circle())
                    if task.status != .done {
                        BreathingDot(color: task.status == .paused ? P.tertiary : dotColor(task.kind),
                                     size: D.taskDot, active: task.status == .active)
                            .padding(D.xxs)
                            .background(P.canvas, in: Circle())
                            .offset(x: D.xxs, y: -D.xxs)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: D.xs) {
                    Text(task.title)
                        .font(T.font(rowSize, .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    if task.status == .paused {
                        Text("已暂停").font(T.font(T.meta, .medium)).foregroundStyle(P.secondary)
                    }
                    if task.status != .done {
                        Text(task.nextStep)
                            .font(T.font(T.detail))
                            .foregroundStyle(P.secondary)
                            .lineLimit(2)
                            .lineSpacing(D.xxs)
                        Text(task.cadence)
                            .font(T.font(T.meta)).foregroundStyle(P.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(T.font(T.meta, .medium)).foregroundStyle(P.tertiary)
                    .padding(.top, D.tight)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, D.xs)
            .padding(.vertical, D.dockGap)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(P.ink)
        .sokerHairline()
        .accessibilityIdentifier("task-\(task.id)")
    }

    private var recommendations: some View {
        VStack(alignment: .leading, spacing: D.xs) {
            Text("推荐任务")
                .font(T.font(T.group, .semibold))
                .padding(.horizontal, D.xs)
                .padding(.bottom, D.tight)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(store.recommendations) { recommendation in
                    Button { open(.recommendation(recommendation.id)) } label: {
                        HStack(spacing: D.medium) {
                            Image(systemName: recommendation.kind.symbol)
                                .font(T.font(D.glyph)).foregroundStyle(P.tertiary)
                                .frame(width: D.glyph)
                                .accessibilityHidden(true)
                            Text(recommendation.title)
                                .font(T.font(rowSize))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "plus")
                                .font(T.font(D.glyph)).foregroundStyle(P.tertiary)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: D.touch)
                        .padding(.horizontal, D.xs)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle())
                    .sokerHairline()
                    .accessibilityIdentifier("recommendation-\(recommendation.id)")
                }
            }
        }
    }

    private func dotColor(_ kind: TaskKind) -> Color {
        switch kind {
        case .vip: P.warm
        case .news: P.live
        default: P.info
        }
    }
}

struct TaskEditorSheet: View {
    let store: SokerStore
    let route: TaskEditorRoute
    let screenHeight: CGFloat
    let close: () -> Void

    @State private var draft = ""
    @State private var measured = D.initialTaskSheet
    @State private var positionedCaret = false
    @State private var deleteRequested = false
    @Environment(\.dynamicTypeSize) private var dynamicType
    @ScaledMetric(relativeTo: .body) private var editorFont = T.row
    @FocusState private var editorFocused: Bool

    var body: some View {
        let details = details()
        ScrollView {
            VStack(alignment: .leading, spacing: D.gutter) {
                header(details)
                HStack(alignment: .top, spacing: D.medium) {
                    Text(details.context)
                        .font(T.font(T.secondary))
                        .foregroundStyle(P.secondary)
                        .lineSpacing(D.xs)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, D.medium)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(P.separator).frame(width: D.traceRule).accessibilityHidden(true)
                        }
                        .accessibilityIdentifier("task-context")
                }
                editor(customerID: details.customerID)
            }
            .padding(.horizontal, D.sheetGutter)
            .padding(.top, D.section)
            .padding(.bottom, D.gutter)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: TaskSheetHeight.self, value: proxy.size.height)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onPreferenceChange(TaskSheetHeight.self) { height in
            if height > 0 { measured = height.rounded(.up) }
        }
        .presentationDetents(detents)
        .presentationContentInteraction(.scrolls)
        .onAppear { draft = details.prefill }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidBeginEditingNotification)) { notice in
            guard !positionedCaret, let textView = notice.object as? UITextView, textView.text == draft else { return }
            positionedCaret = true
            DispatchQueue.main.async {
                textView.selectedRange = NSRange(location: textView.text.utf16.count, length: 0)
            }
        }
        .confirmationDialog("删除这个任务？", isPresented: $deleteRequested, titleVisibility: .visible) {
            if case .task(let id) = route {
                Button("删除任务", role: .destructive) { perform { store.deleteTask(id) } }
            }
        }
    }

    private var detents: Set<PresentationDetent> {
        let limit = screenHeight - D.sheetSafeReserve
        if measured >= limit || dynamicType.isAccessibilitySize { return [.large] }
        return [.height(max(D.compactSheet, measured)), .large]
    }

    @ViewBuilder
    private func header(_ details: Details) -> some View {
        HStack(alignment: .center, spacing: D.tight) {
            Text(details.title)
                .font(T.font(T.row, .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                if case .task(let id) = route, let task = store.task(id) {
                    if task.status != .done {
                        Button("标记完成", systemImage: "checkmark") { perform { store.changeTask(id, to: .done) } }
                    }
                    Button(task.status == .active ? "暂停任务" : "恢复任务",
                           systemImage: task.status == .active ? "pause" : "play") {
                        perform { store.changeTask(id, to: task.status == .active ? .paused : .active) }
                    }
                    Button("删除任务", systemImage: "trash", role: .destructive) { deleteRequested = true }
                } else {
                    Button("关闭", systemImage: "xmark", action: close)
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(T.font(T.group, .semibold))
                    .frame(width: D.rowIcon, height: D.rowIcon)
                    .background(P.portrait, in: Circle())
                    .frame(width: D.touch, height: D.touch)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("任务操作")
            .accessibilityIdentifier("task-more")
        }
    }

    private func editor(customerID: String?) -> some View {
        VStack(spacing: D.xs) {
            TextEditor(text: $draft)
                .font(T.font(editorFont, .medium))
                .lineSpacing(D.xxs)
                .focused($editorFocused)
                .scrollContentBackground(.hidden)
                .frame(height: max(D.editorHeight, editorFont * T.editorLineHeightFactor))
                .accessibilityLabel("任务要求")
                .accessibilityIdentifier("task-editor")
            HStack(spacing: D.tight) {
                if let customerID {
                    Button {
                        perform { store.chatAbout(customerID) }
                    } label: {
                        Text("直接去养客推进 →")
                            .font(T.font(T.detail, .medium))
                            .foregroundStyle(P.secondary)
                            .underline()
                            .frame(minHeight: D.touch)
                    }
                    .buttonStyle(PressStyle())
                }
                Spacer(minLength: D.tight)
                PillAction(title: "发送", fullWidth: false) { perform { store.saveTask(route, instruction: draft) } }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("task-send")
            }
        }
        .padding(D.medium)
        .sokerEditorSurface()
    }

    private func perform(_ action: () -> Void) {
        editorFocused = false
        action()
        close()
    }

    private struct Details {
        let title: String
        let context: String
        let prefill: String
        var customerID: String? = nil
    }

    private func details() -> Details {
        switch route {
        case .task(let id):
            if let task = store.task(id) {
                return .init(title: task.kind.title, context: task.context, prefill: task.instruction, customerID: task.customerID)
            }
        case .recommendation(let id):
            if let rec = store.recommendations.first(where: { $0.id == id }) {
                return .init(title: rec.title, context: rec.context, prefill: rec.instruction, customerID: rec.customerID)
            }
        case .followUp(let id):
            if let person = store.watchedPeople.first(where: { $0.id == id }) {
                return .init(title: "跟进 \(person.contact.displayName)",
                             context: person.focus.isEmpty ? person.initialInterest ?? "有值得接话的新动态时，给你留一句自然的开场白。" : person.focus,
                             prefill: "留意 \(person.contact.displayName) 的新动态，有值得接话的事就提醒我",
                             customerID: id)
            }
        case .new: break
        }
        return .init(title: "新建任务", context: "说一句你想我帮你记住或持续跟进的事。", prefill: "")
    }
}

private struct TaskSheetHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
