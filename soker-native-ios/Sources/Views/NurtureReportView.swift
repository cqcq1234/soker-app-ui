import SwiftUI
import SafariServices

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
private typealias E = DesignTokens.Editorial
private typealias T = DesignTokens.TypeSize

struct ReportQuote: View {
    let text: String
    var color = P.quoteInk
    var body: some View {
        Text(text)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, D.quoteIndent)
            .overlay(alignment: .leading) {
                Rectangle().fill(P.quoteRule).frame(width: D.quoteRule).accessibilityHidden(true)
            }
    }
}

struct NurtureReportView: View {
    let report: ReportLayout
    let trace: Trace?
    let status: (String) -> String?
    let running: Bool
    let like: ([String]) -> Void
    let draft: (ReportCard, Bool) -> Void
    let meeting: (String) -> Void
    let reconnect: () -> Void
    let showNotes: (ReportArticle) -> Void
    let openSource: (ReportArticle) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric private var readingSize = E.readingSize
    @ScaledMetric private var captionSize = E.captionSize
    @State private var traceOpen = false
    @State private var overflowOpen = false
    @State private var selectedPhoto: MomentPhoto?
    @State private var expanded: Set<String> = []
    @State private var excluded: Set<String> = []

    private func liked(_ id: String) -> Bool { status(id) == "✓ 已点赞" }

    private var scene: EditorialScene { report.presentation }
    private var entries: [ReportCard] { report.sections.filter { $0.title != "顺带一乐" }.flatMap(\.cards) }
    private var light: [ReportCard] { report.sections.filter { $0.title == "顺带一乐" }.flatMap(\.cards) }
    private var overflow: [ReportCard] { Array(entries.dropFirst(4)) }
    private var title: String {
        switch scene {
        case .rich: "今日养客早报"
        case .single: "今日养客早报 · 1 条值得看"
        case .quiet: "今日一切安稳"
        case .vip: "重点客户即时提醒"
        case .offline: "微信连接断开了"
        case .weekly: "每周温度小结"
        }
    }

    var body: some View {
        VStack(spacing: D.bubbleInset) {
            VStack(alignment: .leading, spacing: E.separation) {
                header
                if scene == .offline || scene == .weekly {
                    ReportQuote(text: report.overview).font(T.font(readingSize)).lineSpacing(E.leading)
                    if scene == .offline { PillAction(title: "重新连接微信（约 1 分钟）", action: reconnect) }
                } else if scene == .quiet {
                    ReportQuote(text: report.overview).font(T.font(readingSize)).lineSpacing(E.leading)
                    if let item = light.first { warmNote(item) }
                } else {
                    ForEach(Array(entries.prefix(scene == .rich ? 4 : 1))) { item in
                        if item.id != entries.first?.id { divider }
                        detail(item)
                    }
                    if scene == .single, let footer = report.editorialFooter ?? report.adNote {
                        Text(footer).font(T.font(T.meta)).foregroundStyle(P.timestamp)
                    }
                    if let task = report.relatedTask {
                        Label("关联目标 · " + task, systemImage: "scope").font(T.font(T.meta, .medium))
                    }
                }
            }
            .padding(.horizontal, E.insetX).padding(.vertical, E.insetTop)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(paper)
            if scene == .rich {
                if !overflow.isEmpty { overflowCard }
                if !light.isEmpty { quickLikes }
            }
        }
        .foregroundStyle(P.ink)
        .fixedSize(horizontal: false, vertical: true)
        .fullScreenCover(item: $selectedPhoto) { photo in
            MomentPhotoViewer(photo: photo)
        }
    }

    private var paper: some View {
        RoundedRectangle(cornerRadius: E.radius).fill(P.canvas)
            .shadow(color: P.shade, radius: D.tight, y: D.xs)
            .overlay(RoundedRectangle(cornerRadius: E.radius).strokeBorder(E.stroke, lineWidth: D.hairline))
    }
    private var divider: some View { Rectangle().fill(E.divider).frame(height: D.hairline).accessibilityHidden(true) }

    private var header: some View {
        VStack(spacing: D.small) {
            Image(systemName: scene == .quiet ? "cloud" : scene == .vip ? "bell" : scene == .offline ? "wifi.slash" : scene == .weekly ? "calendar" : "sun.max")
                .font(T.font(D.sheetGutter, .light)).foregroundStyle(scene == .vip ? E.amber : P.ink)
                .accessibilityHidden(true)
            Text(title).font(T.font(E.title, .bold)).accessibilityAddTraits(.isHeader)
            if let trace {
                Button { animate { traceOpen.toggle() } } label: {
                    Label(trace.summary, systemImage: traceOpen ? "chevron.up" : "chevron.down")
                        .font(T.font(T.meta)).foregroundStyle(P.timestamp).frame(minHeight: D.touch)
                }.buttonStyle(.plain).accessibilityIdentifier("action-trace").accessibilityValue(traceOpen ? "已展开" : "已折叠")
                if traceOpen {
                    ForEach(Array(trace.steps.enumerated()), id: \.offset) { _, step in
                        Text(step).font(T.font(T.meta)).foregroundStyle(P.secondary)
                    }
                }
            }
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }

    private func detail(_ item: ReportCard, collapse: (() -> Void)? = nil) -> some View {
        VStack(alignment: .leading, spacing: E.block) {
            VStack(alignment: .leading, spacing: D.tight) {
                ViewThatFits(in: .horizontal) {
                    HStack { author(item); Spacer(minLength: D.xs); timestamp(item, collapse: collapse) }
                    VStack(alignment: .leading, spacing: D.small) {
                        author(item)
                        timestamp(item, collapse: collapse).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                if let echo = item.interactionEcho {
                    Label(echo, systemImage: "arrow.clockwise").font(T.font(T.meta))
                        .padding(D.small).frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(E.strongInk).background(E.amberFill, in: RoundedRectangle(cornerRadius: D.small))
                }
                Text(item.quote ?? "这条动态没有附配文。").font(T.font(captionSize)).lineSpacing(E.leading).foregroundStyle(P.quoteInk)
                ForEach(item.relatedPosts ?? []) { share in
                    Button(share.name) { meeting(share.customerID) }.buttonStyle(.plain).font(T.font(E.bylineSize, .semibold))
                    if let quote = share.quote { ReportQuote(text: quote).font(T.font(captionSize)).lineSpacing(E.leading) }
                }
                if let article = item.article { articleRow(article) }
                photoGrid(item)
            }
            .padding(.horizontal, E.block).padding(.vertical, D.medium)
            .background(E.moment, in: RoundedRectangle(cornerRadius: E.block))

            editorial(item)
            if item.sensitive != true { actions(item) }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("report-card-" + item.id)
    }

    private func author(_ item: ReportCard) -> some View {
        HStack(spacing: D.small) {
            HStack(spacing: -D.small) {
                ForEach(Array(([item.title] + (item.relatedPosts ?? []).map(\.name)).enumerated()), id: \.offset) { _, name in
                    Text(String(name.prefix(1))).font(T.font(T.meta, .semibold))
                        .frame(width: E.avatarSide, height: E.avatarSide).background(E.media, in: Circle())
                        .overlay(Circle().strokeBorder(E.moment, lineWidth: D.hairline))
                }
            }.accessibilityHidden(true)
            Button(item.title) { meeting(item.customerID ?? item.id) }.buttonStyle(.plain).font(T.font(E.authorSize, .semibold))
            Text(item.relatedPosts?.isEmpty == false ? "\((item.relatedPosts?.count ?? 0) + 1) 位转了同一篇" : item.isImportant == true || scene == .vip ? "重要客户" : item.context.hasPrefix("老客回暖") ? item.context : "重点推进")
                .font(T.font(T.meta)).foregroundStyle(scene == .vip ? E.amber : P.secondary)
                .padding(.horizontal, D.small).padding(.vertical, D.xxs)
                .background(scene == .vip || item.relatedPosts?.isEmpty == false ? E.amberFill : E.media, in: Capsule())
        }
    }
    private func timestamp(_ item: ReportCard, collapse: (() -> Void)?) -> some View {
        HStack(spacing: D.xs) {
            if let time = item.timeLabel {
                Text(time).monospacedDigit()
            }
            if let collapse {
                Button(action: collapse) {
                    HStack(spacing: D.xxs) {
                        if item.timeLabel != nil { Text("·").accessibilityHidden(true) }
                        Text("收起")
                        Image(systemName: "chevron.up").accessibilityHidden(true)
                    }
                    .frame(minHeight: D.touch)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("report-collapse-" + item.id)
            }
        }
        .font(T.font(T.meta)).foregroundStyle(P.timestamp).fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func photoGrid(_ item: ReportCard) -> some View {
        let photos = MomentPhoto.attachments(for: item)
        if !photos.isEmpty {
            let columns = min(3, photos.count)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: D.small), count: columns), spacing: D.small) {
                ForEach(photos) { photo in
                    Button { selectedPhoto = photo } label: {
                        GeometryReader { proxy in
                            photo.picture(fill: true)
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .clipped()
                        }
                        .frame(height: photos.count == 1 ? E.singlePhotoHeight : E.photoSide)
                        .clipShape(RoundedRectangle(cornerRadius: E.actionRadius))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看大图，" + photo.label)
                    .accessibilityIdentifier("report-photo-\(item.id)-\(photo.id)")
                }
            }
        }
    }

    private func editorial(_ item: ReportCard) -> some View {
        let reasoning = (item.analysisParagraphs?.isEmpty == false ? item.analysisParagraphs ?? [] : [item.fact].compactMap { $0 })
            + [item.followUp].compactMap { $0 }
        var seen = Set([item.advice, item.quote].compactMap { $0 })
        let explanation = reasoning.filter { seen.insert($0).inserted }.joined(separator: "\n")
        return VStack(alignment: .leading, spacing: D.small) {
            HStack(alignment: .top, spacing: D.small) {
                Image("SokerAnalyze").resizable().scaledToFill()
                    .frame(width: E.badgeSide, height: E.badgeSide).clipShape(Circle()).accessibilityHidden(true)
                Text("建议：" + (item.advice ?? "先留意这条近况，等有合适的话头再接。"))
                    .font(T.font(E.adviceLeadSize, .semibold)).foregroundStyle(E.strongInk).lineSpacing(E.leading)
            }
            if !explanation.isEmpty { editorialReason(explanation) }
            ForEach(item.relatedPosts ?? []) { share in
                if let angle = share.angle { editorialReason(share.name + " · " + angle) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, E.block)
            .overlay(alignment: .leading) { Rectangle().fill(E.editorialRule).frame(width: D.quoteRule).accessibilityHidden(true) }
    }

    private func editorialReason(_ text: String) -> some View {
        Text(ChannelMarkdown.clean(text, plainOnly: true))
            .font(T.font(E.adviceFollowSize)).foregroundStyle(P.quoteInk).lineSpacing(E.leading)
    }

    private func actions(_ item: ReportCard) -> some View {
        let ids = [item.id] + (item.relatedPosts ?? []).map(\.id)
        let current = ids.compactMap(status)
        let complete = current.count == ids.count && current.allSatisfy { $0 == "✓ 已点赞" }
        let label = complete ? "✓ 已点赞" : current.first { $0 == "正在点赞…" || $0 == "排队中…" }
            ?? (ids.count > 1 ? "同时赞这几位" : "赞一下")
        return VStack(spacing: 0) {
            divider
            HStack(spacing: 0) {
                Button { like(ids) } label: {
                    HStack(spacing: D.xs) {
                        if label == "正在点赞…" { BreathingDot(color: E.amber) }
                        Text(label)
                    }.frame(maxWidth: .infinity, minHeight: D.touch)
                        .foregroundStyle(complete ? E.likedInk : P.ink)
                        .background(complete ? E.likedFill : Color.clear, in: Capsule())
                }.disabled(complete || current.contains { $0 != "✓ 已点赞" })
                    .accessibilityIdentifier("report-like-" + item.id)
                Rectangle().fill(E.editorialRule).frame(width: D.hairline, height: D.medium).accessibilityHidden(true)
                Button { draft(item, scene == .vip) } label: {
                    Text(scene == .vip ? "拟一条私信" : "拟一句评论").frame(maxWidth: .infinity, minHeight: D.touch)
                }.accessibilityIdentifier("report-draft-" + item.id)
            }.buttonStyle(.plain).font(T.font(E.bylineSize, .semibold))
        }
    }

    private var overflowCard: some View {
        VStack(alignment: .leading, spacing: D.tight) {
            Button { animate { overflowOpen.toggle() } } label: {
                VStack(alignment: .leading, spacing: D.small) {
                    HStack {
                        Text("其余客户动态").font(T.font(E.authorSize, .semibold))
                        Text("\(overflow.count) 位已折叠").font(T.font(T.meta)).padding(.horizontal, D.small)
                            .background(E.media, in: Capsule())
                        Spacer()
                        Label(overflowOpen ? "收起" : "展开", systemImage: overflowOpen ? "chevron.up" : "chevron.down")
                            .font(T.font(T.meta)).foregroundStyle(P.secondary)
                    }
                    if !overflowOpen {
                        Text(overflow.prefix(3).map(\.title).joined(separator: "、")).font(T.font(T.meta)).foregroundStyle(P.timestamp)
                    }
                }.frame(maxWidth: .infinity, minHeight: D.touch, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("report-overflow").accessibilityValue(overflowOpen ? "已展开" : "已折叠")
            if overflowOpen {
                ForEach(overflow) { item in
                    if expanded.contains(item.id) {
                        detail(item) { animate { _ = expanded.remove(item.id) } }
                    } else {
                        Button {
                            animate { _ = expanded.insert(item.id) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: D.xxs) {
                                    Text(item.title).font(T.font(E.authorSize, .semibold))
                                    Text(item.headline ?? item.context).font(T.font(T.meta)).foregroundStyle(P.secondary)
                                }
                                Spacer()
                                if let current = status(item.id) {
                                    Text(liked(item.id) ? "✓ 已赞" : current).foregroundStyle(E.likedInk).font(T.font(T.meta))
                                }
                                Image(systemName: "chevron.down").foregroundStyle(P.timestamp)
                            }.padding(.horizontal, D.tight).frame(minHeight: D.touch)
                                .background(E.moment, in: RoundedRectangle(cornerRadius: E.actionRadius))
                        }.buttonStyle(.plain).accessibilityIdentifier("report-expand-" + item.id)
                    }
                }
            }
        }.padding(E.block).background(paper)
    }

    private var quickLikes: some View {
        let candidates = Array(light.filter { $0.sensitive != true }.prefix(5))
        let selected = candidates.filter { !excluded.contains($0.id) }
        let remaining = selected.filter { !liked($0.id) }
        let done = !selected.isEmpty && remaining.isEmpty && !running
        return VStack(alignment: .leading, spacing: D.tight) {
            Text("值得顺手点赞").font(T.font(E.authorSize, .semibold))
            ForEach(candidates) { item in
                Button {
                    if !excluded.insert(item.id).inserted { excluded.remove(item.id) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: D.xxs) {
                            Text(item.title).font(T.font(E.quickLikeName, .semibold)).foregroundStyle(E.strongInk)
                            Text(status(item.id) ?? item.fact ?? item.context).font(T.font(E.quickLikeDetail)).foregroundStyle(E.quickLikeInk)
                        }
                        Spacer()
                        Image(systemName: liked(item.id) || !excluded.contains(item.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(liked(item.id) ? E.likedInk : P.ink)
                    }.frame(minHeight: D.touch).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(running || liked(item.id))
                    .accessibilityIdentifier("report-select-" + item.id)
                    .accessibilityValue(liked(item.id) ? "已点赞" : excluded.contains(item.id) ? "未选中" : "已选中")
            }
            Button { like(remaining.map(\.id)) } label: {
                Text(done ? "✓ 已按自然间隔全部点好赞" : "一键给这 \(remaining.count) 位点上赞")
                    .font(T.font(T.secondary, .semibold)).frame(maxWidth: .infinity, minHeight: D.touch)
                    .foregroundStyle(done ? E.likedInk : P.canvas)
                    .background(done ? E.likedFill : remaining.isEmpty ? P.secondary : P.ink, in: Capsule())
            }.buttonStyle(.plain).disabled(remaining.isEmpty || running).accessibilityIdentifier("report-quick-like")
        }.padding(E.block).background(paper)
    }

    private func warmNote(_ item: ReportCard) -> some View {
        VStack(alignment: .leading, spacing: D.tight) {
            Text("✦ 顺带一乐").font(T.font(T.secondary, .semibold))
            Text(item.quote ?? item.fact ?? item.context).font(T.font(readingSize)).lineSpacing(E.leading).foregroundStyle(E.readingInk)
            if item.sensitive != true {
                Button { like([item.id]) } label: {
                    Text(status(item.id) ?? "顺手给\(item.title)点个赞")
                        .font(T.font(T.secondary, .semibold)).frame(maxWidth: .infinity, minHeight: D.touch)
                        .foregroundStyle(liked(item.id) ? E.likedInk : P.ink)
                        .background(liked(item.id) ? E.likedFill : E.action, in: Capsule())
                }.buttonStyle(.plain).disabled(running || liked(item.id))
            }
        }.padding(E.block).frame(maxWidth: .infinity, alignment: .leading).background(E.moment, in: RoundedRectangle(cornerRadius: E.block))
    }

    private func articleRow(_ article: ReportArticle) -> some View {
        HStack(spacing: D.dockGap) {
            VStack(alignment: .leading, spacing: D.xxs) {
                Text(article.publisher.map { "公众号 · " + $0 } ?? "公众号文章").font(T.font(T.meta)).foregroundStyle(P.reportMeta)
                Button { openSource(article) } label: {
                    Text("《\(article.title)》 ↗").font(T.font(T.reportBody, .semibold)).foregroundStyle(P.articleLink)
                        .fixedSize(horizontal: false, vertical: true)
                }.buttonStyle(.plain).accessibilityIdentifier("article-title-" + article.id)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button("要点") { showNotes(article) }.font(T.font(T.meta, .medium)).foregroundStyle(P.reportSecondary)
                .frame(minHeight: D.touch).buttonStyle(.plain).accessibilityIdentifier("report-article-" + article.id)
        }.padding(.horizontal, D.dockGap).background(E.media, in: RoundedRectangle(cornerRadius: E.actionRadius))
    }

    private func animate(_ update: () -> Void) {
        withAnimation(reduceMotion ? nil : DesignTokens.Motion.spring, update)
    }
}

private struct MomentPhoto: Identifiable {
    let id: Int
    let label: String
    let asset: String?
    let url: URL?

    static func attachments(for item: ReportCard) -> [Self] {
        let labels = item.photoLabels ?? []
        let assets = item.photoAssets ?? []
        if let urls = item.photoURLs, !urls.isEmpty {
            return urls.prefix(9).enumerated().map { index, url in
                .init(id: index, label: labels.indices.contains(index) ? labels[index] : "照片 \(index + 1)", asset: nil, url: url)
            }
        }
        return assets.prefix(9).enumerated().map { index, asset in
            .init(id: index, label: labels.indices.contains(index) ? labels[index] : "照片 \(index + 1)", asset: asset, url: nil)
        }
    }

    @ViewBuilder
    func picture(fill: Bool) -> some View {
        if let asset {
            Image(asset).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
        } else if let url {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image): image.resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                case .failure: Image(systemName: "photo.badge.exclamationmark").foregroundStyle(P.timestamp)
                default: ProgressView()
                }
            }
        }
    }
}

private struct MomentPhotoViewer: View {
    let photo: MomentPhoto
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: D.tight) {
            HStack {
                Text(photo.label).font(T.font(T.secondary))
                Spacer()
                Button("完成") { dismiss() }
                    .frame(minWidth: D.touch, minHeight: D.touch)
            }.padding(.horizontal, D.gutter)
            GeometryReader { geometry in
                photo.picture(fill: false)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .scaleEffect(scale)
                    .gesture(MagnifyGesture().onChanged { scale = min(4, max(1, $0.magnification)) })
                    .onTapGesture(count: 2) { scale = scale == 1 ? 2 : 1 }
                    .clipped()
            }
        }
        .background(E.strongInk.ignoresSafeArea()).foregroundStyle(P.canvas)
        .accessibilityIdentifier("report-photo-viewer")
    }
}

struct ArticleBrowser: UIViewControllerRepresentable {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    init(url: URL) { self.url = url }

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let close: () -> Void
        init(close: @escaping () -> Void) { self.close = close }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { close() }
    }

    func makeCoordinator() -> Coordinator { Coordinator { dismiss() } }
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let browser = SFSafariViewController(url: url)
        browser.delegate = context.coordinator
        browser.view.accessibilityIdentifier = "article-browser"
        return browser
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

struct ReportArticleSheet: View {
    let article: ReportArticle
    var missingSource = false
    let draft: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var browsing = false
    @ScaledMetric(relativeTo: .body) private var size = T.bubble

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: D.large) {
                HStack {
                    SheetTitle(title: "文章要点")
                    Spacer()
                    if article.sourceLink != nil { Button("看原文 ↗") { browsing = true }.font(T.font(T.secondary, .medium)) }
                    Button("完成") { dismiss() }.font(T.font(T.secondary, .medium))
                }
                Text(article.title).font(T.font(T.sheetTitle, .semibold))
                if missingSource { Text("这条转发没有附上原文地址，读到的内容在下面。").font(T.font(T.secondary)).foregroundStyle(P.secondary) }
                if let source = article.publisher { Text("公众号 · " + source).font(T.font(T.detail)).foregroundStyle(P.secondary) }
                if let caption = article.caption {
                    Text("\(article.name)转发时说").font(T.font(T.secondary)).foregroundStyle(P.secondary)
                    ReportQuote(text: caption)
                }
                if let points = article.readingPoints, !points.isEmpty {
                    ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                        Text("\(index + 1). \(point)").foregroundStyle(E.bodyInk)
                    }
                    if let direction = article.icebreaker { Text(direction).fontWeight(.semibold) }
                } else if let excerpt = article.excerpt {
                    Text("正文摘录").font(T.font(T.meta, .semibold)).foregroundStyle(P.secondary)
                    Text(excerpt).foregroundStyle(P.quoteInk)
                    if let findings = article.findings { Text(findings).font(T.font(size, .medium)) }
                    if let opening = article.icebreaker { Text(opening) }
                } else {
                    Text(NurturePolicy.unreadArticle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(D.sheetGutter)
        }
        .font(T.font(size)).lineSpacing(E.leading)
        .safeAreaInset(edge: .bottom) {
            if !article.sensitive {
                PillAction(title: "顺着这篇给\(article.name)拟评论", action: draft)
                    .padding(.horizontal, D.sheetGutter).padding(.vertical, D.tight)
                    .background(P.canvas)
                    .accessibilityIdentifier("article-draft")
            }
        }
        .sheet(isPresented: $browsing) {
            if let url = article.sourceLink { ArticleBrowser(url: url).ignoresSafeArea() }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(P.canvas)
        .presentationDragIndicator(.visible)
    }
}

struct SuggestedRepliesView: View {
    let choices: [String]
    let send: (String) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var size = T.secondary

    var body: some View {
        VStack(alignment: .leading, spacing: D.small) {
            ForEach(choices.prefix(3), id: \.self) { choice in
                Button { send(choice) } label: {
                    HStack(spacing: D.small) {
                        Text(choice).font(T.font(size)).foregroundStyle(P.quoteInk)
                        Image(systemName: "arrow.up.right").font(T.font(T.meta)).foregroundStyle(P.chevron)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, D.medium).padding(.vertical, D.small)
                    .background(P.suggestion, in: Capsule())
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle()).accessibilityLabel(choice)
                .accessibilityIdentifier("suggestion-" + choice)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("猜你想问")
    }
}

struct EditorialDraftSheet: View {
    let store: SokerStore
    let request: EditorialDraftRequest
    @State private var options: [DraftOption] = []
    @State private var text = ""
    @State private var instruction: String?
    @State private var revision = 0
    @State private var loading = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: D.medium) {
                HStack {
                    SheetTitle(title: "给\(request.moment.name)拟\(request.kind.title)")
                    Spacer()
                    Button("完成") { dismiss() }.font(T.font(T.secondary))
                }
                if loading {
                    TimelineView(.periodic(from: .now, by: 0.1)) { tick in
                        let work = WorkProgress(tab: .nurture, kind: .think, fraction: tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4)
                        WaitingStage(work: work)
                    }
                } else if options.isEmpty && text.isEmpty {
                    Text("这次没写出合适的一句。你可以再试一次，或直接写。")
                    Button("再试一次") { revision += 1 }
                }
                ForEach(options.indices, id: \.self) { index in
                    Button {
                        text = options[index].text
                    } label: {
                        VStack(alignment: .leading, spacing: D.xs) {
                            Text(options[index].style + "：").fontWeight(.semibold)
                            ReportQuote(text: options[index].text)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain)
                }
                TextEditor(text: $text).frame(minHeight: 70).scrollContentBackground(.hidden)
                    .padding(D.small).background(E.moment, in: RoundedRectangle(cornerRadius: E.block))
                    .accessibilityLabel("编辑准备发送的内容")
                HStack {
                    Button("短一点") { instruction = "偏好更短的句子。"; revision += 1 }
                    Button("去掉感叹号") {
                        instruction = "偏好不用感叹号。"
                        text = text.replacingOccurrences(of: "！", with: "。").replacingOccurrences(of: "!", with: ".")
                    }
                }.font(T.font(T.secondary)).buttonStyle(.bordered).disabled(loading)
                PillAction(title: "发送") {
                    store.scheduleEditorialSend(request, text: text, preference: instruction)
                }.disabled(loading || ChannelMarkdown.evidence(text) == nil || store.pendingEditorialSend != nil)
            }.padding(D.sheetGutter)
        }.task(id: revision) {
            loading = true
            let generated = await store.generateEditorialDraft(request, instruction: instruction)
            guard !Task.isCancelled else { return }
            options = generated
            if let first = generated.first { text = first.text }
            loading = false
        }
    }
}

struct MeetingNotesView: View {
    let store: SokerStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: D.large) {
                HStack {
                    SheetTitle(title: "见面前 30 秒小抄")
                    Spacer()
                    Button("完成") { dismiss() }.font(T.font(T.secondary))
                }
                if let id = store.meetingCustomerID {
                    let name = store.conversationDirectory.first { $0.id == id }?.displayName
                        ?? store.visibleMoments().first { $0.contactID == id || $0.id == id }?.name
                    if let name { Text(name).font(T.font(E.title, .semibold)) }
                    MeetingNotesContent(store: store, customerID: id)
                }
            }.padding(D.sheetGutter)
        }
    }
}

struct MeetingNotesContent: View {
    let store: SokerStore
    let customerID: String

    var body: some View {
        let moments = store.visibleMoments().filter {
            ($0.contactID == customerID || $0.id == customerID) && $0.visible && $0.level != .discard
        }.sorted { $0.hoursAgo < $1.hoursAgo }
        VStack(alignment: .leading, spacing: D.medium) {
            if moments.isEmpty {
                Text("暂时没有记下这位客户的近况。").foregroundStyle(P.secondary)
            }
            ForEach(moments.prefix(3)) { moment in
                VStack(alignment: .leading, spacing: D.tight) {
                    Text(moment.shortAction).font(T.font(T.secondary, .semibold)).foregroundStyle(E.adviceInk)
                    if let quote = moment.card.quote { ReportQuote(text: quote) }
                    if let direction = moment.card.advice { Text(direction) }
                }
                .padding(E.block).frame(maxWidth: .infinity, alignment: .leading)
                .background(E.moment, in: RoundedRectangle(cornerRadius: E.block))
            }
        }.font(T.font(T.bubble)).lineSpacing(E.leading)
    }
}
