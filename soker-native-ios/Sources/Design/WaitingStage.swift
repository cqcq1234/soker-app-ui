import SwiftUI

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize
private typealias M = DesignTokens.Motion

struct WaitingStage: View {
    let work: WorkProgress
    var inline = false
    var sortingTags = false

    var body: some View {
        let scene: PerformanceScene = switch work.kind {
        case .like: .like
        case .comment: .comment
        case .think: .think
        case .douyin: .douyin
        case .sync: sortingTags ? .tags : .archive
        case .fileTask, .fileCustomer: .archive
        }
        PerformanceStage(scene: scene, fraction: work.fraction, caption: work.caption, inline: inline)
            .accessibilityIdentifier("waiting-\(work.kind.rawValue)")
    }
}

extension WeChatPhase {
    var showsConnectionWait: Bool {
        switch self {
        case .preparingLogin, .preparingPush, .preparingRestore, .verifyingLogin, .loginSucceeded: true
        default: false
        }
    }
}

struct ConnectionWait: View {
    let phase: WeChatPhase
    let duration: Double
    let start: Date
    let ready: Bool

    var body: some View {
        TimelineView(.periodic(from: start, by: 0.08)) { tick in
            // The provider returns a challenge, never a byte count. Reserve completion for its reply.
            let elapsed = max(0, tick.date.timeIntervalSince(start))
            let progress = ready ? 1 : min(0.94, elapsed / max(0.01, duration) * 0.86)
            PerformanceStage(scene: phase == .loginSucceeded ? .tags : .qr,
                             fraction: progress, caption: caption(progress), inline: true)
        }
        .accessibilityIdentifier("waiting-authorization")
    }

    private func caption(_ fraction: Double) -> String {
        switch phase {
        case .preparingLogin: fraction < 0.45 ? "正在准备你的登录码" : "把登录码放到这里"
        case .preparingPush: fraction < 0.45 ? "正在准备微信推送码" : "把推送码放到这里"
        case .preparingRestore: "等手机微信收到确认"
        case .verifyingLogin: "正在核对微信确认"
        default: "接下来整理联系人和标签"
        }
    }
}

private enum PerformanceScene {
    case qr, tags, like, comment, think, douyin, archive

    var portrait: OfficialPortrait {
        switch self {
        case .qr, .think: .laptop
        case .tags, .like, .douyin: .analyze
        case .comment, .archive: .tablet
        }
    }
}

private struct PerformanceStage: View {
    let scene: PerformanceScene
    let fraction: Double
    let caption: String
    let inline: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        VStack(spacing: D.tight) {
            TimelineView(.animation(minimumInterval: M.frameInterval, paused: reduceMotion)) { frame in
                let time = frame.date.timeIntervalSince(start)
                let breath = reduceMotion ? 0.45 : wave(time, period: M.ear)
                let cycle = reduceMotion ? 0.5 : wave(time, period: scene == .qr ? 1.9 : 2.4)
                HStack(spacing: D.bubbleInset) {
                    portrait(breath)
                    performance(cycle: cycle)
                        .frame(maxWidth: .infinity).frame(height: D.stagePortrait)
                }
                .padding(.horizontal, D.xs).padding(.top, D.small).padding(.bottom, D.xs)
            }
            .accessibilityHidden(true)
            GeometryReader { proxy in
                Capsule().fill(P.shade)
                    .overlay(alignment: .leading) {
                        Capsule().fill(LinearGradient(colors: [DesignTokens.Editorial.strongInk, DesignTokens.Editorial.amber], startPoint: .leading, endPoint: .trailing))
                            .frame(width: proxy.size.width * fraction)
                    }
            }
            .frame(height: D.progressHeight).accessibilityHidden(true)
            HStack(spacing: D.tight) {
                Text(caption).lineLimit(1).minimumScaleFactor(0.85).accessibilityIdentifier("work-caption")
                Spacer(minLength: 0)
                Text("\(Int((fraction * 100).rounded(.down)))%").monospacedDigit()
            }
            .font(T.font(T.stageMeta)).foregroundStyle(P.reportSecondary)
        }
        .padding(D.bubbleInset)
        .background(inline ? P.canvas : P.assistant,
                    in: RoundedRectangle(cornerRadius: inline ? DesignTokens.Radius.inner : DesignTokens.Radius.bubble))
        .accessibilityElement(children: .combine)
    }

    private func portrait(_ breath: Double) -> some View {
        PortraitCrop(portrait: scene.portrait)
            .frame(width: D.stagePortrait, height: D.stagePortrait)
            .overlay {
                if scene == .think {
                    // Small alternating paws sit on the keyboard in the official laptop portrait.
                    TimelineView(.animation(minimumInterval: M.frameInterval, paused: reduceMotion)) { frame in
                        let tap = reduceMotion ? 0 : sin(frame.date.timeIntervalSince(start) * .pi * 3)
                        ForEach(0..<2) { index in
                            Ellipse().fill(LinearGradient(colors: [P.vinylLight, P.vinylDark],
                                                         startPoint: .top, endPoint: .bottom))
                                .frame(width: 5, height: 3)
                                .offset(x: CGFloat(index * 5) - 2, y: 15 + (index == 0 ? tap : -tap))
                        }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Circle().fill(RadialGradient(colors: [P.earMid, P.warmSoft.opacity(0.55), .clear],
                                             center: .center, startRadius: 0, endRadius: D.small))
                    .frame(width: D.medium, height: D.medium)
                    .opacity(0.35 + 0.6 * breath)
                    .padding(.top, D.pickerHandleGap).padding(.trailing, D.xs)
            }
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.panel))
            .sokerPortraitShadow()
            .offset(y: reduceMotion ? 0 : -M.maxDisplacement * breath)
    }

    @ViewBuilder
    private func performance(cycle: Double) -> some View {
        switch scene {
        case .qr:
            ZStack {
                RoundedRectangle(cornerRadius: D.medium).fill(P.finder)
                RoundedRectangle(cornerRadius: D.medium)
                    .strokeBorder(P.ink.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                Grid(horizontalSpacing: D.xs, verticalSpacing: D.xs) {
                    ForEach(0..<3) { row in GridRow {
                        ForEach(0..<3) { column in
                            RoundedRectangle(cornerRadius: D.xxs)
                                .fill(row == 1 && column == 1 ? P.scanGold : P.outline.opacity(0.45))
                                .frame(width: D.dockGap, height: D.dockGap)
                        }
                    } }
                }
                Rectangle().fill(LinearGradient(colors: [.clear, P.scanGold, .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(height: D.quoteRule).shadow(color: P.scanGold.opacity(0.65), radius: D.xs)
                    .offset(y: (cycle - 0.5) * (D.stagePortrait - D.gutter))
            }
        case .tags:
            ZStack {
                tag("微信标签", color: P.outline)
                    .rotationEffect(.degrees(-2 + 2 * cycle)).offset(x: -12 + 18 * cycle, y: -8 + 12 * cycle)
                    .zIndex(cycle)
                tag("合并重复好友", color: P.scanGold)
                    .rotationEffect(.degrees(1.5 - 3 * cycle)).offset(x: 10 - 20 * cycle, y: 8 - 14 * cycle)
                    .zIndex(1 - cycle)
            }
        case .like:
            let filled = fraction >= 0.47
            let ripple = max(0, (fraction - 0.47) / 0.53)
            ZStack {
                plate(85, 40)
                Image(systemName: filled ? "heart.fill" : "heart").font(T.font(T.pickerTitle, .medium))
                if filled {
                    Circle().strokeBorder(P.scanGold.opacity(1 - ripple), lineWidth: 1)
                        .frame(width: 22 + 21 * ripple)
                }
                Capsule().fill(LinearGradient(colors: [P.vinylLight, P.vinylDark], startPoint: .top, endPoint: .bottom))
                    .frame(width: 13, height: 10).rotationEffect(.degrees(-18))
                    .offset(x: -36 + 23 * (reduceMotion ? 0.5 : sin(min(1, fraction / 0.93) * .pi)), y: 7)
            }
        case .comment:
            ZStack {
                Capsule().fill(P.stroke).frame(width: 95, height: 1)
                plate(54, 32).overlay(lines).offset(x: 32)
                Capsule().fill(LinearGradient(colors: [P.silver, P.earMid, P.scanGold], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 24, height: 7)
                    .offset(x: reduceMotion ? 0 : -43 + 77 * fraction)
                    .opacity(fraction >= 0.94 ? 0 : 1)
            }
        case .think:
            plate(90, 37).overlay(lines).overlay {
                Rectangle().fill(LinearGradient(colors: [.clear, P.scanGold.opacity(0.34), .clear],
                                                startPoint: .leading, endPoint: .trailing))
                    .frame(width: 16, height: 31).offset(x: (cycle - 0.5) * 68)
            }
        case .douyin:
            HStack(spacing: D.small) {
                Image(systemName: "wave.3.right").foregroundStyle(P.scanGold.opacity(0.3 + cycle * 0.7))
                VStack(spacing: D.xs) { ForEach(0..<3) { index in
                    plate(72, 11).overlay {
                        Capsule().fill(index == 1 ? P.scanGold : P.silver).frame(width: 37, height: 2)
                    }
                    .offset(y: index == 1 ? -cycle * 2 : 0)
                } }
            }
        case .archive:
            ZStack {
                ForEach(0..<3) { index in
                    let step = min(1, max(0, fraction * 2 - Double(index) * 0.4))
                    plate(70, 27).overlay(lines)
                        .offset(x: reduceMotion ? 0 : -28 + 40 * step, y: CGFloat(index) * 4 - 6 * (1 - step))
                }
            }
        }
    }

    private func plate(_ width: CGFloat, _ height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(8, height / 2)).fill(P.canvas)
            .sokerCardSurface(radius: min(8, height / 2)).frame(width: width, height: height)
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: D.xs) {
            Capsule().fill(P.silver).frame(width: 26, height: 2)
            Capsule().fill(P.silver).frame(width: 35, height: 2)
        }
    }

    private func tag(_ text: String, color: Color) -> some View {
        HStack(spacing: D.small) {
            Circle().fill(color).frame(width: D.statusDot, height: D.statusDot)
            Text(text).font(T.font(T.meta, .medium)).foregroundStyle(P.reportSecondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, D.paragraph).frame(width: D.sortCardWidth, height: D.pickerBottom)
        .sokerCardSurface(radius: D.paragraph)
    }
}
