import CoreImage.CIFilterBuiltins
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

struct WeChatBubble: View {
    let store: SokerStore
    @ScaledMetric(relativeTo: .body) private var bodySize = T.bubble

    var body: some View {
        let phase = store.data.weChat.phase
        VStack(alignment: .leading, spacing: D.medium) {
            BubbleCopy(text: WeChatCopy.text(phase, account: store.data.account.name, reportTime: store.data.reportTime.label), size: bodySize)
            VStack(alignment: .leading, spacing: D.tight) {
                module(phase)
            }
            .padding(.horizontal, D.medium)
            .padding(.vertical, D.tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(P.canvas, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.inner))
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
        case .preparingLogin, .verifyingLogin, .loginSucceeded, .preparingPush:
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: D.touch)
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
        case .syncing:
            if let work = store.work[.nurture] { WaitingStage(work: work, inline: true) }
            else { HStack(spacing: D.tight) {
                ProgressView().controlSize(.small)
                Text("正在读好友和分组").font(T.font(T.secondary)).foregroundStyle(P.secondary)
            }
            .frame(minHeight: D.touch) }
        case .syncFailed:
            moduleAction("重试同步", icon: "arrow.clockwise", action: store.syncWeChatContacts)
        case .scope:
            ScopeModule(store: store)
        case .priority:
            PriorityModule(store: store)
        case .time:
            HStack {
                Text("每天几点收早报？").font(T.font(T.secondary, .medium))
                Spacer(minLength: 0)
                Image(systemName: "clock").foregroundStyle(P.secondary).accessibilityHidden(true)
            }
            .frame(minHeight: D.touch)
            moduleAction("每天 08:30", icon: "arrow.right") { store.chooseReportTime(.init(hour: 8, minute: 30)) }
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

private struct ScopeModule: View {
    let store: SokerStore
    @State private var selection: Set<String> = []

    var body: some View {
        let groups = store.groups
        let count = Set(groups.filter { selection.contains($0.id) }.flatMap(\.memberIDs))
            .union(store.data.directory.filter { !$0.tags.isDisjoint(with: selection) }.map(\.id)).count
        VStack(spacing: D.xs) {
            ForEach(groups) { group in
                selectionRow(group.name, detail: "\(group.memberIDs.count) 位", selected: selection.contains(group.id)) {
                    if selection.contains(group.id) { selection.remove(group.id) }
                    else { selection.insert(group.id) }
                }
            }
            PillAction(title: count == 0 ? "确认分组" : "先留意这 \(count) 位") { store.setScope(selection) }
                .disabled(selection.isEmpty)
                .accessibilityIdentifier("confirm-groups")
        }
        .onAppear { selection = store.data.weChat.scope }
    }
}

private struct PriorityModule: View {
    let store: SokerStore
    @State private var selection: Set<String> = []

    var body: some View {
        VStack(spacing: D.xs) {
            ForEach(store.watchedPeople) { customer in
                selectionRow(customer.contact.displayName, detail: nil, selected: selection.contains(customer.id)) {
                    if selection.contains(customer.id) { selection.remove(customer.id) }
                    else { selection.insert(customer.id) }
                }
            }
            PillAction(title: "确认重点") { store.setPriorities(selection) }
                .disabled(selection.isEmpty)
            PillAction(title: "先跳过", style: .text) { store.setPriorities([]) }
        }
        .onAppear { selection = Set(store.watchedPeople.filter(\.focused).map(\.id)) }
    }
}

private func selectionRow(_ title: String, detail: String?, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: D.small) {
            Text(title).font(T.font(T.secondary, .medium)).foregroundStyle(P.ink)
            Spacer(minLength: D.small)
            if let detail {
                Text(detail).font(T.font(T.meta)).foregroundStyle(P.secondary)
            }
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(T.font(D.glyph, .medium))
                .foregroundStyle(selected ? P.ink : P.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: D.touch)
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
