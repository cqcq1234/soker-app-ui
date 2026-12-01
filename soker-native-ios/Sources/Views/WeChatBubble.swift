import CoreImage.CIFilterBuiltins
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

struct WeChatBubble: View {
    let store: SokerStore
    let focusTimeInput: () -> Void
    @State private var picker: CustomerPickerKind?
    @ScaledMetric(relativeTo: .body) private var bodySize = T.bubble

    var body: some View {
        let phase = store.data.weChat.phase
        VStack(alignment: .leading, spacing: D.cardPaddingX) {
            BubbleCopy(text: WeChatCopy.text(phase, store: store), size: bodySize, fixedAuthorization: true)
            if phase == .time {
                ReportTimeOptions(choose: { store.chooseReportTime($0) }, custom: focusTimeInput)
            } else if phase == .syncing, let work = store.work[.nurture] {
                WaitingStage(work: work, inline: true, sortingTags: true)
            } else if phase.showsConnectionWait {
                ConnectionWait(phase: phase, duration: store.authorizationDuration, start: store.authorizationStart,
                               ready: store.authorizationReady)
            } else {
                VStack(alignment: .leading, spacing: D.tight) { module(phase) }
                    .padding(.horizontal, D.medium).padding(.vertical, D.tight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sokerCardSurface()
            }
        }
        .fullScreenCover(item: $picker) { kind in
            CustomerPickerPresentation(store: store, kind: kind)
        }
    }

    @ViewBuilder
    private func module(_ state: WeChatPhase) -> some View {
        switch state {
        case .unbound:
            if store.data.weChat.hasAccount {
                moduleAction("用之前的微信", sub: store.data.account.name, icon: "arrow.right", action: store.reuseWeChatAccount)
                moduleAction("扫码连接另一个微信", action: store.startWeChatLogin)
            } else {
                moduleAction("连接微信", sub: "把码发给身边人或电脑，扫一扫", icon: "arrow.right", action: store.startWeChatLogin)
                    .accessibilityIdentifier("wechat-begin")
            }
        case .preparingLogin, .preparingRestore, .verifyingLogin, .loginSucceeded, .preparingPush, .syncing, .time:
            EmptyView()
        case .loginCode(let code):
            QRModule(code: code, clock: store.now, confirmedLabel: store.isLiveChannel ? nil : "已扫码，检查进度") {
                store.checkWeChatCode()
            } expire: {
                store.expireWeChatCode()
            }
        case .loginExpired:
            moduleAction("重新取登录码", icon: "arrow.clockwise", action: store.startWeChatLogin)
        case .phoneConfirmation(let code):
            Countdown(code: code, clock: store.now, expire: store.expireWeChatCode)
            if !store.isLiveChannel {
                moduleAction("已在微信确认，检查进度", icon: "arrow.right") { store.checkWeChatCode() }
            }
        case .reviewAccount:
            HStack(spacing: D.dockGap) {
                Text(String(store.data.account.name.prefix(1)))
                    .font(T.font(T.row, .semibold))
                    .foregroundStyle(P.canvas)
                    .frame(width: D.touch, height: D.touch)
                    .background(P.user, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: D.xs) {
                    Text(store.data.account.name).font(T.font(T.row, .semibold))
                    Text(store.data.account.weChatID).font(T.font(T.detail)).foregroundStyle(P.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, D.small)
            moduleAction("是这个微信", icon: "arrow.right", action: store.syncWeChatContacts)
            moduleAction("换一个微信", action: store.startWeChatLogin)
        case .syncFailed:
            moduleAction("重试同步", icon: "arrow.clockwise", action: store.syncWeChatContacts)
        case .scope:
            moduleAction("选择关注客户", icon: "chevron.right") { picker = .scope }
        case .priority:
            moduleAction("选择重要客户", icon: "chevron.right") { picker = .priority }
            moduleAction("先跳过") { store.setPriorities([]) }
        case .pushCode(let code):
            QRModule(code: code, clock: store.now, confirmedLabel: store.isLiveChannel ? nil : "已扫码，检查绑定") {
                store.checkWeChatCode()
            } expire: {
                store.expireWeChatCode()
            }
            moduleAction("暂不绑定，先在 App 里收") { store.finishWeChatSetup(pushBound: false) }
        case .pushExpired:
            moduleAction("换一张推送码", icon: "arrow.clockwise", action: store.issuePushCode)
            moduleAction("暂不绑定，先在 App 里收") { store.finishWeChatSetup(pushBound: false) }
        case .offline, .fastFailed:
            moduleAction("发确认到手机微信", sub: "在微信点一下确认，免扫码恢复", icon: "arrow.right",
                         action: store.startFastRestore)
            moduleAction("重新扫码", sub: "把码发给身边人或电脑", icon: "qrcode", action: store.startWeChatLogin)
        case .fastConfirm(let code):
            Countdown(code: code, clock: store.now, expire: store.expireWeChatCode)
            if !store.isLiveChannel {
                moduleAction("已在微信确认，检查进度", icon: "arrow.right") { store.checkWeChatCode() }
            }
            moduleAction("改用扫码", icon: "qrcode", action: store.startWeChatLogin)
        case .active:
            EmptyView()
        }
    }


}

enum CustomerPickerKind: String, Identifiable {
    case scope, priority
    var id: Self { self }
}

struct CustomerPickerPresentation: View {
    let store: SokerStore
    let kind: CustomerPickerKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { screen in
            ZStack(alignment: .bottom) {
                P.ink.opacity(0.26)
                    .onTapGesture { dismiss() }
                    .accessibilityHidden(true)
                CustomerPicker(store: store, kind: kind)
                    .frame(height: screen.size.height * D.scopeSheetFraction)
                    .background(P.canvas, in: UnevenRoundedRectangle(topLeadingRadius: DesignTokens.Radius.sheet,
                                                                     topTrailingRadius: DesignTokens.Radius.sheet))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(kind == .scope ? "scope-sheet" : "priority-sheet")
                    .accessibilityAction(.escape) { dismiss() }
            }
        }
        .ignoresSafeArea(.container)
        .presentationBackground(.clear)
    }
}

struct CustomerPicker: View {
    let store: SokerStore
    let kind: CustomerPickerKind
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String>
    @State private var tag: String?

    init(store: SokerStore, kind: CustomerPickerKind) {
        self.store = store
        self.kind = kind
        _selection = State(initialValue: kind == .scope ? store.initialScopeSelection : Set(store.watchedPeople.filter(\.focused).map(\.id)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(P.silver).frame(width: D.handleWidth, height: D.xs)
                .frame(maxWidth: .infinity).padding(.bottom, D.pickerHandleGap)
                .contentShape(Rectangle())
                .gesture(DragGesture().onEnded { drag in
                    if drag.predictedEndTranslation.height > D.touch { dismiss() }
                })
                .accessibilityHidden(true)
            Text(kind == .scope ? "选择关注客户" : "挑选重要客户")
                .font(T.font(T.pickerTitle, .semibold)).accessibilityAddTraits(.isHeader)
            Text(kind == .scope ? "多标签重叠的好友会自动去重，随时可改" : "只在有值得跟进的动态时提醒，硬广会跳过")
                .font(T.font(T.detail)).foregroundStyle(P.timestamp)
                .padding(.top, D.xs)
            if kind == .priority {
                ScrollView(.horizontal) {
                    HStack(spacing: D.tight) {
                        filterChip("全部", id: nil)
                        ForEach(store.groups.filter { store.data.weChat.scope.contains($0.id) }) { group in
                            filterChip(group.name, id: group.id)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, D.medium)
            }
            ScrollView {
                if kind == .scope {
                    VStack(spacing: 0) {
                        if store.groups.isEmpty {
                            Text("这次没有读到微信标签，可以先继续。").font(T.font(T.secondary)).foregroundStyle(P.secondary)
                        }
                        ForEach(store.groups) { group in
                            selectionRow(group.name, detail: "\(store.memberIDs(in: group).count) 位", selected: selection.contains(group.id)) {
                                toggle(group.id)
                            }.sokerHairline()
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredPeople) { person in
                            selectionRow(person.contact.displayName, detail: nil, selected: selection.contains(person.id)) {
                                toggle(person.id)
                            }.sokerHairline()
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .overlay(alignment: .top) { Rectangle().fill(P.stroke).frame(height: D.hairline) }
            .padding(.top, kind == .scope ? D.gutter : D.medium)
            Button {
                dismiss()
                if kind == .scope { store.setScope(selection) } else { store.setPriorities(selection) }
            } label: {
                Text(kind == .scope ? scopeActionTitle : "确认这 \(selection.count) 位重要客户")
                    .font(T.font(T.row, .semibold)).foregroundStyle(P.canvas)
                    .frame(maxWidth: .infinity, minHeight: D.sheetButton)
                    .background(P.ink, in: Capsule())
            }
            .buttonStyle(PressStyle())
            .padding(.top, D.large)
            .disabled(kind == .scope && selectedCount == 0 && store.groups.contains { !store.memberIDs(in: $0).isEmpty })
            .accessibilityIdentifier(kind == .scope ? "confirm-groups" : "confirm-priorities")
        }
        .padding(.horizontal, D.pickerGutter)
        .padding(.top, D.medium)
        .padding(.bottom, D.pickerBottom)

    }

    private var scopeActionTitle: String {
        if selectedCount > 0 { return "确认关注（\(selectedCount) 位）" }
        return store.groups.contains { !store.memberIDs(in: $0).isEmpty } ? "请选择客户标签" : "继续"
    }

    private var selectedCount: Int {
        store.groups.filter { selection.contains($0.id) }.reduce(into: Set<String>()) { $0.formUnion(store.memberIDs(in: $1)) }.count
    }

    private var filteredPeople: [CustomerMemory] {
        guard let tag, let group = store.groups.first(where: { $0.id == tag }) else { return store.watchedPeople }
        let ids = store.memberIDs(in: group)
        return store.watchedPeople.filter { ids.contains($0.id) }
    }

    private func toggle(_ id: String) {
        if !selection.insert(id).inserted { selection.remove(id) }
    }

    private func filterChip(_ title: String, id: String?) -> some View {
        Button { tag = id } label: {
            Text(title).font(T.font(T.secondary, .medium))
                .foregroundStyle(tag == id ? P.canvas : P.secondary)
                .padding(.horizontal, D.medium).padding(.vertical, D.tight)
                .background(tag == id ? P.user : P.icon, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tag == id ? [.isSelected] : [])
        .accessibilityIdentifier("priority-filter-" + (id ?? "all"))
    }
}

struct ReportTimeOptions: View {
    let choose: (DailyTime) -> Void
    let custom: () -> Void

    var body: some View {
        VStack(spacing: D.tight) {
            option("早上 · 08:00") { choose(.init(hour: 8, minute: 0)) }
            option("晚上 · 20:00") { choose(.init(hour: 20, minute: 0)) }
            option("其他时间（自己输入）", action: custom)
        }
    }

    private func option(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(T.font(T.bubble, .medium)).foregroundStyle(P.ink)
                Spacer(minLength: D.small)
                Image(systemName: "chevron.right").font(T.font(T.detail, .light))
                    .foregroundStyle(P.chevron).accessibilityHidden(true)
            }
            .padding(.horizontal, D.gutter)
            .frame(height: D.optionHeight)
            .sokerCardSurface(radius: DesignTokens.Radius.option)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

private func selectionRow(_ title: String, detail: String?, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: D.small) {
            Text(title).font(T.font(T.pickerRow, .medium)).foregroundStyle(P.ink)
            Spacer(minLength: D.small)
            if let detail {
                Text(detail).font(T.font(T.secondary)).foregroundStyle(P.secondary)
            }
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(T.font(D.glyph, .medium))
                .foregroundStyle(selected ? P.ink : P.tertiary)
                .accessibilityHidden(true)
        }
        .frame(height: D.sheetRow)
        .contentShape(Rectangle())
    }
    .buttonStyle(PressStyle())
    .accessibilityAddTraits(selected ? [.isSelected] : [])
}

private func moduleAction(_ title: String, sub: String? = nil, icon: String? = nil,
                          action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: D.medium) {
            VStack(alignment: .leading, spacing: D.xs) {
                Text(title).font(T.font(T.secondary, .medium))
                if let sub {
                    Text(sub).font(T.font(T.meta)).foregroundStyle(P.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let icon { Image(systemName: icon).font(T.font(D.smallGlyph)).accessibilityHidden(true) }
        }
        .foregroundStyle(P.ink)
        .frame(minHeight: D.touch)
        .contentShape(Rectangle())
    }
    .buttonStyle(PressStyle())
}

private struct Countdown: View {
    let code: WeChatChallenge
    let clock: () -> Date
    let expire: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let seconds = code.secondsRemaining(at: clock())
            Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                .font(T.font(T.control, .semibold))
                .monospacedDigit()
                .foregroundStyle(seconds <= 15 ? P.danger : P.secondary)
                .accessibilityLabel("有效时间还剩 \(seconds) 秒")
                .accessibilityIdentifier("qr-countdown")
                .onChange(of: seconds, initial: true) { _, value in
                    if value == 0 { expire() }
                }
        }
    }
}

private struct QRModule: View {
    let code: WeChatChallenge
    let clock: () -> Date
    let confirmedLabel: String?
    let confirm: () -> Void
    let expire: () -> Void
    @State private var imageData: Data?

    var body: some View {
        VStack(spacing: D.tight) {
            if let imageData, let qr = UIImage(data: imageData) {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: D.pinCode, height: D.pinCode)
                    .accessibilityLabel(code.kind == .push ? "微信 Clawbot 推送二维码" : "微信登录二维码")
            }
            Countdown(code: code, clock: clock, expire: expire)
            if let imageData {
                ShareLink(item: SharedQR(data: imageData), preview: SharePreview("Soker 微信二维码")) {
                    Label("分享二维码", systemImage: "square.and.arrow.up")
                        .font(T.font(T.secondary, .medium))
                        .frame(maxWidth: .infinity, minHeight: D.touch)
                }
            }
            if let confirmedLabel { moduleAction(confirmedLabel, icon: "arrow.right", action: confirm) }
        }
        .frame(maxWidth: .infinity)
        .task(id: code.id) { imageData = qrImage(code.payload) }
    }

    private func qrImage(_ payload: String) -> Data? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let raster = filter.outputImage else { return nil }
        let quiet = raster.extent.insetBy(dx: -4, dy: -4)
        let padded = raster.composited(over: CIImage(color: .white)).cropped(to: quiet)
        let output = padded.transformed(by: CGAffineTransform(scaleX: 9, y: 9))
        guard let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image).pngData()
    }
}

private struct SharedQR: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.data }
    }
}
