import SwiftUI

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

struct WaitingStage: View {
    let work: WorkProgress
    var inline = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let phase = reduceMotion ? 0.65 : work.fraction
        VStack(spacing: D.tight) {
            ZStack {
                switch work.kind {
                case .like: like(phase)
                case .comment: comment(phase)
                case .think: think(phase)
                case .douyin: douyin(phase)
                case .sync: sync(phase)
                }
            }
            .frame(width: D.stageWidth, height: D.stage)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(P.separator)
                    Capsule()
                        .fill(LinearGradient(stops: [
                            .init(color: P.ink.opacity(0.68), location: 0),
                            .init(color: P.ink, location: 0.76),
                            .init(color: P.warmSoft, location: 0.92),
                            .init(color: P.earWhite, location: 1)
                        ], startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * work.fraction)
                }
            }
            .frame(height: D.progressHeight)
            .accessibilityHidden(true)

            HStack(spacing: D.tight) {
                Text(work.caption)
                    .lineLimit(1)
                    .accessibilityIdentifier("work-caption")
                Spacer(minLength: D.tight)
                Text("\(work.percent)%")
                    .monospacedDigit()
            }
            .font(T.font(T.meta))
            .foregroundStyle(P.secondary)
        }
        .padding(D.bubbleInset)
        .background(inline ? P.canvas : P.assistant,
                    in: RoundedRectangle(cornerRadius: inline ? DesignTokens.Radius.inner : DesignTokens.Radius.bubble))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("waiting-\(work.kind.rawValue)")
    }

    private func like(_ phase: Double) -> some View {
        let filled = phase >= 0.47
        let reach = min(1, max(0, phase * 5 - 1.4))
        let ripple = max(0, (phase - 0.47) / 0.53)
        return ZStack {
            MascotFigure(mood: .normal, time: phase * 4)
                .frame(width: 39, height: 39)
                .position(x: 65, y: 20)
            Ellipse()
                .fill(RadialGradient(colors: [P.vinylLight, P.vinylDark], center: .topLeading, startRadius: 0, endRadius: 8))
                .frame(width: 9, height: 7)
                .position(x: 78 + 13 * reach, y: 28 - 8 * reach)
            plate(width: 54, height: 30)
                .overlay {
                    Image(systemName: filled ? "heart.fill" : "heart")
                        .font(T.font(13, .medium))
                        .foregroundStyle(P.ink)
                        .contentTransition(.symbolEffect(.replace))
                    if filled {
                        Circle().strokeBorder(P.warmSoft.opacity((1 - ripple) * 0.74), lineWidth: 1)
                            .frame(width: 15 + 32 * ripple)
                    }
                }
                .position(x: 119, y: 20)
        }
    }

    private func comment(_ phase: Double) -> some View {
        ZStack {
            PortraitCrop(portrait: .tablet)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .position(x: 47, y: 20)
            Capsule().fill(P.stroke).frame(width: 74, height: 0.75)
                .position(x: 100, y: 20)
            plate(width: 52, height: 27)
                .overlay(editorialLines(lit: phase > 0.75))
                .position(x: 151, y: 20)
            if phase < 0.89 {
                Capsule()
                    .fill(LinearGradient(colors: [P.earWhite, P.warmSoft, P.silver], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 19, height: 6)
                    .shadow(color: P.warm.opacity(0.28), radius: 4)
                    .position(x: 68 + min(phase * 92, 81), y: 20)
            }
        }
    }

    private func think(_ phase: Double) -> some View {
        let tap = sin(phase * .pi * 5)
        return ZStack {
            PortraitCrop(portrait: .laptop)
                .frame(width: 39, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .position(x: 63, y: 20)
            ForEach(0..<2) { index in
                Ellipse()
                    .fill(RadialGradient(colors: [P.vinylLight, P.vinylDark], center: .topLeading, startRadius: 0, endRadius: 5))
                    .frame(width: 5, height: 3.8)
                    .position(x: 65 + CGFloat(index) * 5, y: 31 + (index == 0 ? tap : -tap))
            }
            plate(width: 73, height: 30)
                .overlay {
                    editorialLines(lit: false)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [.clear, P.warmSoft.opacity(0.26), .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: 17, height: 25)
                        .offset(x: 56 * phase - 28)
                }
                .position(x: 129, y: 20)
        }
    }

    private func douyin(_ phase: Double) -> some View {
        ZStack {
            MascotFigure(mood: .magnifier, time: phase * 4)
                .frame(width: 36, height: 36)
                .position(x: 57, y: 20)
            ForEach(0..<2) { index in
                let radius = 11 + CGFloat(index * 7) + phase * 5
                Path { path in
                    path.addArc(center: CGPoint(x: 66, y: 20), radius: radius,
                                startAngle: .degrees(-47), endAngle: .degrees(47), clockwise: false)
                }
                .stroke(P.warm.opacity((1 - phase) * 0.45 + 0.12), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
            }
            ForEach(0..<3) { index in
                let selected = index == 1 && phase > 0.49
                plate(width: selected ? 63 : 55, height: 8.5)
                    .overlay(alignment: .leading) {
                        Capsule().fill(selected ? P.warmSoft : P.silver).frame(width: selected ? 31 : 21, height: 1.3)
                            .padding(.leading, 5)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(selected ? P.warmSoft : .clear, lineWidth: 0.7))
                    .position(x: selected ? 126 : 130, y: 9 + CGFloat(index * 11) - (selected ? 1.4 : 0))
            }
        }
    }

    private func sync(_ phase: Double) -> some View {
        ZStack {
            plate(width: 56, height: 21)
                .overlay(alignment: .bottom) {
                    Capsule().fill(P.silver).frame(width: 22, height: 1.25).padding(.bottom, 3)
                }
                .position(x: 113, y: 27)
            ForEach(0..<3) { index in
                let relative = min(1, max(0, phase * 1.85 - CGFloat(index) * 0.40))
                let travel = relative * relative * (3 - 2 * relative)
                plate(width: 43, height: 21)
                    .overlay(alignment: .topLeading) {
                        Capsule().fill(index == 2 ? P.warmSoft : P.silver).frame(width: 17, height: 1.4)
                            .padding(6)
                    }
                    .position(x: 83 + 30 * travel, y: 10 + 13 * travel - CGFloat(index * 3))
                    .opacity(min(1, 0.44 + relative))
            }
        }
    }

    private func plate(width: CGFloat, height: CGFloat) -> some View {
        let corner: CGFloat = min(8, height / 2)
        let shape = RoundedRectangle(cornerRadius: corner)
        return shape.fill(LinearGradient(colors: [P.canvas, P.paper], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(P.stroke, lineWidth: D.hairline))
            .shadow(color: P.shade, radius: 2, y: 1)
            .frame(width: width, height: height)
    }

    private func editorialLines(lit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Capsule().fill(lit ? P.warmSoft : P.silver).frame(width: 19, height: 2)
            Capsule().fill(P.silver).frame(width: 31, height: 1.5)
            Capsule().fill(P.silver.opacity(0.7)).frame(width: 26, height: 1.5)
        }
    }
}
