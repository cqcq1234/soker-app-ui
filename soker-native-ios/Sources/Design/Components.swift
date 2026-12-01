import SwiftUI

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias T = DesignTokens.TypeSize

struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? DesignTokens.Motion.pressedScale : 1)
            .opacity(configuration.isPressed ? 0.73 : 1)
            .animation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring, value: configuration.isPressed)
    }
}

struct RoundControl: View {
    enum Glyph {
        case menu
        case symbol(String)
    }

    let glyph: Glyph
    let label: String
    var glass = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                switch glyph {
                case .menu:
                    VStack(spacing: D.small) {
                        Capsule().frame(width: D.tabGlyph, height: D.xxs)
                        Capsule().frame(width: D.tabGlyph, height: D.xxs)
                    }
                case .symbol(let name):
                    Image(systemName: name).font(T.font(D.glyph, .medium))
                }
            }
            .foregroundStyle(P.ink)
            .frame(width: D.touch, height: D.touch)
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .background {
            if glass { Color.clear.sokerGlass(in: Circle()) }
            else { Circle().fill(P.portrait) }
        }
        .accessibilityLabel(label)
    }
}

struct PillAction: View {
    enum Style { case primary, soft, text }
    let title: String
    var style: Style = .primary
    var fullWidth = true
    var symbol: String? = nil
    var action: () -> Void

    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: D.small) {
                if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Text(title).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .font(T.font(T.secondary, .medium))
            .padding(.horizontal, D.medium)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: D.touch)
            .foregroundStyle(style == .primary ? P.canvas : P.ink)
            .background(style == .primary ? P.ink : style == .soft ? P.assistant : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .opacity(enabled ? 1 : 0.45)
    }
}

struct SegmentedPill<Value: Hashable>: View {
    struct Item: Identifiable {
        let id: Value
        let title: String
    }

    let items: [Item]
    @Binding var selection: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var focus

    var body: some View {
        HStack(spacing: D.xs) {
            ForEach(items) { item in
                let selected = selection == item.id
                Button {
                    withAnimation(reduceMotion ? DesignTokens.Motion.reduced : DesignTokens.Motion.spring) {
                        selection = item.id
                    }
                } label: {
                    Text(item.title)
                        .font(T.font(T.secondary, selected ? .semibold : .medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: D.touch)
                        .foregroundStyle(selected ? P.ink : P.secondary)
                        .background {
                            if selected {
                                Capsule().fill(P.canvas)
                                    .matchedGeometryEffect(id: "selection", in: focus)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(D.xs)
        .background(P.assistant, in: Capsule())
    }
}

struct SourceBadge: View {
    var body: some View {
        Text("来自获客")
            .font(T.font(T.tiny, .medium))
            .foregroundStyle(P.sourceText)
            .padding(.horizontal, D.small)
            .padding(.vertical, D.xxs)
            .background(P.sourceWash, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.badge))
            .fixedSize()
    }
}

struct SheetTitle: View {
    let title: String
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: D.xs) {
            Text(title)
                .font(T.font(T.sheetTitle, .semibold))
                .accessibilityAddTraits(.isHeader)
            if let caption {
                Text(caption)
                    .font(T.font(T.detail))
                    .foregroundStyle(P.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
