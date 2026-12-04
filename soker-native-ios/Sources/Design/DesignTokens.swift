import SwiftUI

enum DesignTokens {
    enum Editorial {
        static let quickLikeName: CGFloat = 14.5
        static let quickLikeDetail: CGFloat = 12.5
        static let quickLikeInk = Color(hex: 0x6B7280)
        static let photoSide: CGFloat = 88
        static let singlePhotoHeight: CGFloat = 156
        static let miniAvatar: CGFloat = 32
        static let progressHeight: CGFloat = 3
        static let voiceWave: [CGFloat] = [6, 12, 9, 5]
        static let moment = Color(hex: 0xF7F7F9)
        static let media = Color(hex: 0xF1F1F5)
        static let action = Color(hex: 0xF5F5F8)
        static let momentStroke = Color(hex: 0x111114).opacity(0.065)
        static let editorialRule = Color(hex: 0xE2E2E8)
        static let readingInk = Color(hex: 0x3A3A42)
        static let strongInk = Color(hex: 0x111114)
        static let amber = Color(hex: 0xC68B3C)
        static let amberFill = Color(hex: 0xFDF5E8)
        static let adviceInk = Color(hex: 0xC68B3C)
        static let adviceFill = Color(hex: 0xFDF5E8)
        static let likedInk = Color(hex: 0x8E8E93)
        static let likedFill = Color(hex: 0xEFEFF3)
        static let block: CGFloat = 14
        static let separation: CGFloat = 22
        static let actionRadius: CGFloat = 11
        static let avatarSide: CGFloat = 28
        static let photoHeight: CGFloat = 56
        static let badgeSide: CGFloat = 19
        static let authorSize: CGFloat = 14.5
        static let captionSize: CGFloat = 13.8
        static let readingSize: CGFloat = 14.2
        static let adviceLeadSize: CGFloat = 14.5
        static let adviceFollowSize: CGFloat = 14
        static let bylineSize: CGFloat = 12.5
        static let tracking: CGFloat = 0.2
        static let radius: CGFloat = 24
        static let insetX: CGFloat = 20
        static let insetTop: CGFloat = 24
        static let insetBottom: CGFloat = 24
        static let headGap: CGFloat = 18
        static let title: CGFloat = 17.5
        static let headline: CGFloat = 15.5
        static let leading: CGFloat = 7
        static let inside: CGFloat = 13
        static let between: CGFloat = 26
        static let bodyInk = Color(hex: 0x3F3F46)
        static let prose: CGFloat = 13.8
        static let rule = Color(hex: 0xD4D4D8)
        static let done = Color(hex: 0x16A34A)
        static let alert = Color(hex: 0xD97706)
        static let article = Color(hex: 0xF6F6F8)
        static let stroke = Color(hex: 0x111114).opacity(0.09)
        static let divider = Color(hex: 0x111114).opacity(0.06)
    }

    enum Palette {
        static let canvas = Color(hex: 0xFFFFFF)
        static let ink = Color(hex: 0x111111)
        static let quoteRule = Color(hex: 0xC7C7CC)
        static let quoteInk = Color(hex: 0x4A4A52)
        static let suggestion = Color(hex: 0xF4F4F6)
        static let reportMeta = Color(hex: 0x737373)
        static let reportBody = Color(hex: 0x27272A)
        static let reportSecondary = Color(hex: 0x52525B)
        static let timestamp = Color(hex: 0x8E8E93)
        static let chevron = Color(hex: 0xA1A1AA)
        static let articleLink = Color(hex: 0x1D4ED8)
        static let scanGold = Color(hex: 0xC88A3B)
        static let finder = Color(hex: 0xF7F7F9)
        static let lightNote = canvas.opacity(0.62)
        static let assistant = Color(hex: 0xEFEFF1)
        static let user = Color(hex: 0x1C1C1E)
        static let outline = Color(hex: 0x18181B)
        static let secondary = Color(hex: 0x636368)
        static let tertiary = Color(hex: 0x74747B)
        static let placeholder = Color(hex: 0x73737A)
        static let icon = Color(hex: 0xF3F3F5)
        static let portrait = Color(hex: 0xF5F5F7)
        static let paper = Color(hex: 0xFAFAFB)
        static let separator = ink.opacity(0.09)
        static let stroke = ink.opacity(0.07)
        static let shade = ink.opacity(0.06)
        static let live = Color(hex: 0x169B72)
        static let info = Color(hex: 0x2563EB)
        static let infoWash = Color(hex: 0xEBF3FF)
        static let danger = Color(hex: 0xBE3454)
        static let warm = Color(hex: 0xF59E0B)
        static let warmSoft = Color(hex: 0xFBBF24)
        static let sourceWash = Color(hex: 0xFFFBEB)
        static let sourceText = Color(hex: 0x92400E)
        static let vinylLight = Color(hex: 0x47474E)
        static let vinylMid = Color(hex: 0x202024)
        static let vinylDark = Color(hex: 0x0D0D0F)
        static let earWhite = Color(hex: 0xFFFDF7)
        static let earMid = Color(hex: 0xFEF3C7)
        static let earGold = Color(hex: 0xFDE68A)
        static let silver = Color(hex: 0xE4E4E7)
    }

    enum Space {
        static let hairline: CGFloat = 0.5
        static let quoteRule: CGFloat = 2
        static let quoteIndent: CGFloat = 10
        static let traceRule: CGFloat = 2
        static let outline: CGFloat = 1.5
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let small: CGFloat = 6
        static let tight: CGFloat = 8
        static let dockGap: CGFloat = 10
        static let medium: CGFloat = 12
        static let paragraph: CGFloat = 9
        static let bubbleInset: CGFloat = 14
        static let thinkingWidth: CGFloat = 56
        static let thinkingHeight: CGFloat = 34
        static let thinkingDot: CGFloat = 6
        static let gutter: CGFloat = 16
        static let large: CGFloat = 20
        static let sheetGutter: CGFloat = 24
        static let section: CGFloat = 28
        static let generous: CGFloat = 32
        static let rowIcon: CGFloat = 32
        static let smallGlyph: CGFloat = 14
        static let glyph: CGFloat = 18
        static let tabGlyph: CGFloat = 16
        static let touch: CGFloat = 44
        static let composerHeight: CGFloat = 46
        static let tabHeight: CGFloat = 40
        static let avatar: CGFloat = 54
        static let hubAvatar: CGFloat = 68
        static let accountAvatar: CGFloat = 64
        static let relay: CGFloat = 62
        static let relayInset: CGFloat = 3
        static let relayStroke: CGFloat = 2.4
        static let progressHeight: CGFloat = 3
        static let stagePortrait: CGFloat = 56
        static let sortCardWidth: CGFloat = 112
        static let briefFraction: CGFloat = 0.96
        static let optionFraction: CGFloat = 0.89
        static let cardPaddingX: CGFloat = 13
        static let sheetRow: CGFloat = 54
        static let sheetButton: CGFloat = 48
        static let pickerGutter: CGFloat = 22
        static let pickerBottom: CGFloat = 30
        static let pickerHandleGap: CGFloat = 18
        static let handleWidth: CGFloat = 38
        static let optionHeight: CGFloat = 46
        static let statusDot: CGFloat = 6
        static let taskDot: CGFloat = 8
        static let topVeil: CGFloat = 118
        static let topFadeStart: CGFloat = 0.64
        static let veilWhiteOpacity: Double = 0.48
        static let dockFade: CGFloat = 24
        static let statusMaxWidth: CGFloat = 168
        static let rootWidth: CGFloat = 540
        static let minOppositeGutter: CGFloat = 32
        static let bubbleFraction: CGFloat = 0.90
        static let userBubbleFraction: CGFloat = 0.82
        static let pinCode: CGFloat = 146
        static let editorHeight: CGFloat = 94
        static let compactSheet: CGFloat = 310
        static let initialTaskSheet: CGFloat = 480
        static let sheetSafeReserve: CGFloat = 42
        static let scopeSheetFraction: CGFloat = 0.46
        static let hubDetent: CGFloat = 0.66
        static let notebookDetent: CGFloat = 0.69
    }

    enum Radius {
        static let bubble: CGFloat = 20
        static let inner: CGFloat = 15
        static let editor: CGFloat = 20
        static let panel: CGFloat = 16
        static let badge: CGFloat = 5
        static let option: CGFloat = 13
        static let article: CGFloat = 11
        static let sheet: CGFloat = 27
    }

    enum TypeSize {
        static let tiny: CGFloat = 10
        static let meta: CGFloat = 11.5
        static let detail: CGFloat = 12.5
        static let secondary: CGFloat = 13
        static let control: CGFloat = 13.5
        static let bubble: CGFloat = 14.5
        static let row: CGFloat = 15
        static let group: CGFloat = 16
        static let sheetTitle: CGFloat = 19
        static let pickerTitle: CGFloat = 18
        static let pickerRow: CGFloat = 15.5
        static let reportBody: CGFloat = 13.6
        static let stageMeta: CGFloat = 12
        static let reportIntro: CGFloat = 14.2
        static let account: CGFloat = 22
        static let pageTitle: CGFloat = 24
        static let bubbleLeading: CGFloat = 1.6
        static let systemBodyLeading: CGFloat = 1.32
        static let userExtraLeading: CGFloat = 0.24
        static let editorLineHeightFactor: CGFloat = 4.3
        static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight)
        }
    }

    enum Motion {
        static let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)
        static let thinkingPeriod = 1.25
        static let thinkingStagger = 0.18
        static let blink = 5.8
        static let breathe = 5.0
        static let ear = 2.6
        static let scan = 3.4
        static let status = 2.8
        static let celebrate = 2.4
        static let maxDisplacement: CGFloat = 3
        static let pupil: CGFloat = 1.5
        static let float: CGFloat = 1.8
        static let pressedScale: CGFloat = 0.975
        static let dissolveScale: CGFloat = 0.986
        static let frameInterval: Double = 1 / 30
        static let successHold: Double = 0.28
        static let reduced = Animation.easeOut(duration: 0.16)
    }

    static var glass: Material { .ultraThinMaterial }
    static var veilMask: LinearGradient {
        LinearGradient(stops: [.init(color: Palette.ink, location: Space.topFadeStart),
                               .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
    }
    static var dockGradient: LinearGradient {
        LinearGradient(colors: [.clear, Palette.canvas.opacity(0.96), Palette.canvas],
                       startPoint: .top, endPoint: .bottom)
    }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension View {
    func sokerGlass<S: InsettableShape>(in shape: S) -> some View {
        background {
            shape.fill(DesignTokens.glass)
                .overlay(shape.fill(DesignTokens.Palette.canvas.opacity(0.76)))
                .shadow(color: DesignTokens.Palette.shade, radius: 12, x: 0, y: 2)
                .overlay(shape.strokeBorder(DesignTokens.Palette.stroke, lineWidth: DesignTokens.Space.hairline))
        }
    }

    func sokerEditorSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: DesignTokens.Radius.editor)
        return background {
            shape.fill(DesignTokens.Palette.canvas)
                .shadow(color: DesignTokens.Palette.shade, radius: 8, x: 0, y: 3)
                .overlay(shape.strokeBorder(DesignTokens.Palette.outline, lineWidth: DesignTokens.Space.outline))
        }
    }

    func sokerCardSurface(radius: CGFloat = DesignTokens.Radius.inner) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return background {
            shape.fill(DesignTokens.Palette.canvas)
                .shadow(color: DesignTokens.Palette.ink.opacity(0.04), radius: 2, y: 1)
                .overlay(shape.strokeBorder(DesignTokens.Palette.ink.opacity(0.05), lineWidth: DesignTokens.Space.hairline))
        }
    }

    func sokerPortraitShadow() -> some View {
        shadow(color: DesignTokens.Palette.ink.opacity(0.12), radius: 8, x: 0, y: 5)
    }

    func sokerHairline() -> some View {
        overlay(alignment: .bottom) {
            Rectangle().fill(DesignTokens.Palette.separator).frame(height: DesignTokens.Space.hairline)
        }
    }
}
