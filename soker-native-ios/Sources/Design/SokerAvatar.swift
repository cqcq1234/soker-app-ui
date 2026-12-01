import SwiftUI

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias M = DesignTokens.Motion

enum OfficialPortrait: String {
    case analyze = "SokerAnalyze"
    case laptop = "SokerLaptop"
    case tablet = "SokerPortraitSheet"

    var crop: CGRect {
        switch self {
        case .analyze: CGRect(x: 0.18, y: 0.12, width: 0.75, height: 0.79)
        case .laptop: CGRect(x: 0.115, y: 0.135, width: 0.795, height: 0.79)
        case .tablet: CGRect(x: 0.432, y: 0.08, width: 0.42, height: 0.51)
        }
    }
}

struct PortraitCrop: View {
    let portrait: OfficialPortrait

    var body: some View {
        GeometryReader { proxy in
            let crop = portrait.crop
            let width = proxy.size.width / crop.width
            let height = proxy.size.height / crop.height
            Image(portrait.rawValue)
                .resizable()
                .frame(width: width, height: height)
                .offset(x: -crop.minX * width, y: -crop.minY * height)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

struct SokerAvatar: View {
    var diameter: CGFloat = D.avatar
    var mood: MascotMood
    var progress: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expressionStart = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: M.frameInterval, paused: reduceMotion)) { timeline in
            let time = max(0, timeline.date.timeIntervalSince(expressionStart))
            let bob = reduceMotion ? 0 : displacement(at: time)
            ZStack {
                if mood == .magnifier || mood == .starry {
                    Circle().strokeBorder(mood == .starry ? P.warmSoft : P.ink,
                                          lineWidth: D.hairline * 2)
                        .frame(width: diameter + D.xs, height: diameter + D.xs)
                        .opacity(mood == .starry ? 0.36 : 0.09 + wave(time, period: M.scan) * 0.08)
                }
                ZStack {
                    Circle().fill(P.portrait)
                    if mood == .curious {
                        PortraitCrop(portrait: .analyze)
                            .scaleEffect(0.91)
                            .opacity(0.98)
                            .offset(y: bob)
                    } else {
                        MascotFigure(mood: mood, time: time, still: reduceMotion)
                            .rotationEffect(.degrees(tilt(at: time)))
                            .offset(y: bob)
                    }
                }
                .frame(width: diameter, height: diameter)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(P.canvas, lineWidth: D.hairline * 2))
                .sokerPortraitShadow()
                if let progress {
                    Circle()
                        .inset(by: D.relayInset)
                        .stroke(P.stroke, lineWidth: D.relayStroke)
                        .frame(width: D.relay, height: D.relay)
                    Circle()
                        .inset(by: D.relayInset)
                        .trim(from: 0, to: progress)
                        .stroke(P.ink, style: StrokeStyle(lineWidth: D.relayStroke, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: D.relay, height: D.relay)
                        .accessibilityIdentifier("relay-ring")
                }
            }
            .frame(width: diameter, height: diameter)
        }
        .onChange(of: mood) { _, _ in expressionStart = .now }
        .accessibilityHidden(true)
    }

    private func displacement(at time: TimeInterval) -> CGFloat {
        switch mood {
        case .normal: -M.float * wave(time, period: M.breathe)
        case .celebrate, .laugh: -M.maxDisplacement * CGFloat(sin(.pi * min(time / M.celebrate, 1))) * CGFloat(exp(-time))
        case .curious: -0.8 * wave(time, period: M.breathe)
        default: 0
        }
    }

    private func tilt(at time: TimeInterval) -> Double {
        guard !reduceMotion else { return 0 }
        switch mood {
        case .facepalm: return -2.5 * wave(time, period: M.breathe)
        case .sweat: return 2.2 * wave(time, period: M.breathe)
        default: return 0
        }
    }
}

func wave(_ time: Double, period: Double) -> Double {
    (1 - cos(2 * .pi * time / period)) / 2
}

private struct SmileEye: Shape {
    var lift: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY + lift))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY + lift),
                              control: CGPoint(x: rect.midX, y: rect.minY))
        }
    }
}

struct MascotFigure: View {
    var mood: MascotMood
    var time: TimeInterval
    var still = false

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width, proxy.size.height) / 64
            let eyeHeight: CGFloat = switch mood {
            case .sweat: 10.5
            case .facepalm: 13.5
            default: 15.4
            }
            ZStack(alignment: .topLeading) {
                vinyl(width: 21, height: 19, unit: unit)
                    .position(x: 30 * unit, y: 52.5 * unit)
                ear(unit: unit)
                    .position(x: 50 * unit, y: 30.5 * unit)
                vinyl(width: 41, height: 37, unit: unit)
                    .rotationEffect(.degrees(7))
                    .position(x: 29.6 * unit, y: 29.9 * unit)
                ForEach(0..<2) { index in
                    Group {
                        if mood == .celebrate || mood == .laugh {
                            SmileEye(lift: mood == .laugh ? 0.8 : 0.3)
                                .stroke(P.canvas, style: StrokeStyle(lineWidth: 2.55 * unit, lineCap: .round))
                                .frame(width: (mood == .laugh ? 10 : 8.8) * unit, height: 10 * unit)
                        } else {
                            eye(unit: unit, width: index == 0 ? 12 : 13, height: eyeHeight, index: index)
                        }
                    }
                    .rotationEffect(.degrees(index == 0 ? 10 : 3))
                    .position(x: (index == 0 ? 22.1 : 35.1) * unit, y: (index == 0 ? 29.6 : 31) * unit)
                }
                if mood == .facepalm {
                    paw(unit: unit, x: 23.5, y: 39, angle: -22)
                    paw(unit: unit, x: 36, y: 40, angle: 22)
                } else if mood == .curious {
                    paw(unit: unit, x: 24, y: 43, angle: -18)
                }
            }
            .frame(width: 64 * unit, height: 64 * unit)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    private func vinyl(width: CGFloat, height: CGFloat, unit: CGFloat) -> some View {
        Ellipse().fill(RadialGradient(stops: [
            .init(color: P.vinylLight, location: 0),
            .init(color: P.vinylMid, location: 0.56),
            .init(color: P.vinylDark, location: 1)
        ], center: UnitPoint(x: 0.35, y: 0.20), startRadius: 0, endRadius: width * unit * 0.86))
        .overlay(Ellipse().strokeBorder(P.vinylLight.opacity(0.28), lineWidth: 0.55 * unit))
        .frame(width: width * unit, height: height * unit)
    }

    private func paw(unit: CGFloat, x: CGFloat, y: CGFloat, angle: Double) -> some View {
        vinyl(width: 10.5, height: 12, unit: unit)
            .rotationEffect(.degrees(angle))
            .position(x: x * unit, y: y * unit)
    }

    private func ear(unit: CGFloat) -> some View {
        let breathing = still ? 0.6 : wave(time, period: M.ear)
        return ZStack {
            vinyl(width: 9.7, height: 15, unit: unit)
            Capsule()
                .fill(LinearGradient(colors: [P.earWhite, P.earMid, P.earGold], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 4.7 * unit, height: 10.2 * unit)
                .shadow(color: P.earGold.opacity(0.32 + 0.4 * breathing), radius: (1 + 2 * breathing) * unit)
                .offset(x: 0.6 * unit)
                .opacity(0.76 + 0.24 * breathing)
        }
        .rotationEffect(.degrees(22))
    }

    private func eye(unit: CGFloat, width: CGFloat, height: CGFloat, index: Int) -> some View {
        let sweep = !still && mood == .magnifier ? sin(time * 2 * .pi / M.scan) * M.pupil : 0
        let beat = time.truncatingRemainder(dividingBy: M.blink)
        let blink = still || mood != .normal || beat < M.blink - 0.27
            ? 1 : 1 - 0.91 * sin((beat - (M.blink - 0.27)) * .pi / 0.27)
        let radius = mood == .starry ? 5.9 : 5.35
        let y: CGFloat = mood == .curious ? -1.7 : mood == .facepalm ? 1.7 : 0.55
        return Ellipse()
            .fill(LinearGradient(colors: [P.canvas, P.silver], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Circle()
                    .fill(P.vinylDark)
                    .frame(width: radius * unit, height: radius * unit)
                    .overlay(alignment: .topLeading) {
                        if mood == .starry || mood == .magnifier {
                            Circle().fill(mood == .starry ? P.earGold : P.canvas.opacity(0.72))
                                .frame(width: 1.65 * unit, height: 1.65 * unit)
                                .offset(x: unit, y: unit)
                        }
                    }
                    .offset(x: (index == 0 ? 0.45 : -0.2) * unit + sweep, y: y * unit)
            }
            .frame(width: width * unit, height: height * unit)
            .scaleEffect(x: 1, y: blink)
    }
}

struct BreathingDot: View {
    let color: Color
    var size = D.statusDot
    var active = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: reduceMotion || !active)) { timeline in
            let fraction = reduceMotion || !active ? 1 : wave(timeline.date.timeIntervalSinceReferenceDate, period: M.status)
            Circle().fill(color).opacity(0.49 + 0.51 * fraction)
                .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}
