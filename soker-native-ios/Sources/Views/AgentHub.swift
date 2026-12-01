import SwiftUI

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

struct AgentHub: View {
    enum Page { case activity, connections }

    let store: SokerStore
    let customTime: () -> Void
    let dismiss: () -> Void
    @State private var editingTime = false
    @State private var page: Page

    init(store: SokerStore, showConnections: Bool, customTime: @escaping () -> Void, dismiss: @escaping () -> Void) {
        self.store = store
        self.customTime = customTime
        self.dismiss = dismiss
        _page = State(initialValue: showConnections ? .connections : .activity)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: D.large) {
                profile
                SegmentedPill(items: [
                    .init(id: .activity, title: "动态 · 过程管控"),
                    .init(id: .connections, title: "连接管理")
                ], selection: $page)
                if page == .activity { activityFeed }
                else { connections }
            }
            .padding(.horizontal, D.sheetGutter)
            .padding(.top, D.generous)
            .padding(.bottom, D.gutter)
        }
        .scrollIndicators(.hidden)
    }

    private var profile: some View {
        VStack(spacing: D.tight) {
            SokerAvatar(diameter: D.hubAvatar, mood: store.mood)
            VStack(spacing: D.xs) {
                Text("Soker").font(T.font(T.sheetTitle, .semibold)).accessibilityAddTraits(.isHeader)
                HStack(spacing: D.small) {
                    BreathingDot(color: weChatColor)
                    Text(store.data.weChat.phase == .active ? "运行中 · 留意 \(store.scopeCount) 位客户" : store.data.weChat.phase.status)
                        .font(T.font(T.detail))
                        .foregroundStyle(P.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var activityFeed: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if store.data.activity.isEmpty {
                Text("有新进展，我会记在这里。")
                    .font(T.font(T.secondary))
                    .foregroundStyle(P.secondary)
                    .padding(.vertical, D.gutter)
            }
            ForEach(store.data.activity) { item in
                VStack(alignment: .leading, spacing: D.tight) {
                    HStack(alignment: .firstTextBaseline, spacing: D.tight) {
                        Text(item.category).font(T.font(T.meta, .semibold))
                        Spacer(minLength: D.tight)
                        Text(DailyTime.stamp(item.date))
                            .font(T.font(T.meta)).foregroundStyle(P.tertiary)
                    }
                    Text(item.summary)
                        .font(T.font(T.secondary))
                        .foregroundStyle(P.secondary)
                        .lineSpacing(D.xs)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, D.medium)
                .sokerHairline()
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("activity-feed")
    }

    private var weChatColor: Color {
        let phase = store.data.weChat.phase
        return phase.isOffline ? P.danger : phase.hasLoginConfirmation ? P.live : P.tertiary
    }

    private var deliveryState: String {
        let state = store.data.weChat
        switch state.phase {
        case .active, .offline, .preparingRestore, .fastConfirm, .fastFailed, .preparingPush, .pushCode, .pushExpired:
            return "每天 \(store.data.reportTime.label) · \(state.pushBound ? "微信推送已开启" : "在养客里查看")"
        default:
            return state.restoring ? "每天 \(store.data.reportTime.label) · 保留原设置" : "连接引导里设置早报时间和推送"
        }
    }

    private var connections: some View {
        VStack(spacing: 0) {
            connection("抖音获客通道",
                       state: store.data.douyinAuthorized ? "已授权 · 留意新线索" : "未授权",
                       color: store.data.douyinAuthorized ? P.live : P.tertiary,
                       actionTitle: store.data.douyinAuthorized ? "重新授权" : "去授权") {
                dismiss()
                store.restartDouyinAuthorization()
            }
            connection("微信养客连接",
                       state: store.data.weChat.phase.hasLoginConfirmation ? "在线 · \(store.data.account.name)" : store.data.weChat.phase.status,
                       color: weChatColor,
                       actionTitle: store.data.weChat.phase == .active ? "重新绑定" :
                        store.data.weChat.phase.isOffline ? "去重连" : "去连接") {
                dismiss()
                store.openWeChat()
            }
            connection("微信 Clawbot 推送与早报",
                       state: deliveryState,
                       color: store.data.weChat.pushBound ? P.live : P.tertiary,
                       actionTitle: store.data.weChat.pushBound ? "重新绑定" : "去绑定") {
                dismiss()
                store.openClawbot()
            }
            if store.data.weChat.phase == .active {
                if editingTime {
                    ReportTimeOptions(choose: { time in
                        store.chooseReportTime(time)
                        editingTime = false
                    }, custom: customTime)
                } else {
                    Button("改时间") { editingTime = true }
                        .font(T.font(T.detail, .medium))
                        .frame(minHeight: D.touch)
                }
            }
        }
    }

    private func connection(_ title: String, state: String, color: Color,
                            actionTitle: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: D.medium) {
            VStack(alignment: .leading, spacing: D.xs) {
                HStack(spacing: D.small) {
                    Circle().fill(color).frame(width: D.taskDot, height: D.taskDot).accessibilityHidden(true)
                    Text(title).font(T.font(T.bubble, .medium))
                }
                Text(state)
                    .font(T.font(T.detail))
                    .foregroundStyle(P.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: action) {
                Text(actionTitle)
                    .font(T.font(T.detail, .medium))
                    .underline()
                    .frame(minHeight: D.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
        }
        .padding(.vertical, D.tight)
        .sokerHairline()
    }
}
