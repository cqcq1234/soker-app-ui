import SwiftUI
import SafariServices

private typealias P = DesignTokens.Palette
private typealias D = DesignTokens.Space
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
    let showNotes: (ReportArticle) -> Void
    let openSource: (ReportArticle) -> Void
    @ScaledMetric private var introSize = T.reportIntro
    @ScaledMetric private var bodySize = T.reportBody
    @ScaledMetric private var quoteSize = T.control
    @ScaledMetric private var nameSize = T.row
    @ScaledMetric private var adviceSize = T.secondary

    var body: some View {
        VStack(alignment: .leading, spacing: D.medium) {
            BubbleCopy(text: report.overview, size: introSize)
            ForEach(report.sections.filter { $0.title != "顺带一乐" }, id: \.title) { section in
                VStack(alignment: .leading, spacing: D.tight) {
                    Text(section.displayTitle)
                        .font(T.font(T.meta, .semibold)).foregroundStyle(P.reportMeta)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(section.cards) { card in
                        customerCard(card, important: card.isImportant ?? (section.title == "重点先看"))
                    }
                }
            }
            if let note = report.lightNote {
                (Text("顺带一乐：").fontWeight(.semibold) + Text(note))
                    .font(T.font(quoteSize)).foregroundStyle(P.reportBody)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, D.medium).padding(.vertical, D.dockGap)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(P.lightNote, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.option))
            }
            if let task = report.relatedTask {
                Text("关联任务 · " + task).font(T.font(adviceSize)).foregroundStyle(P.reportMeta)
            }
            BubbleCopy(text: report.closing, size: introSize)
        }
        .lineSpacing(D.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func customerCard(_ item: ReportCard, important: Bool) -> some View {
        VStack(alignment: .leading, spacing: D.tight) {
            HStack(spacing: D.small) {
                Text(item.title).font(T.font(nameSize, .semibold)).foregroundStyle(P.ink)
                if important {
                    Text("重要").font(T.font(T.tiny, .semibold)).foregroundStyle(P.canvas)
                        .padding(.vertical, D.xxs).padding(.horizontal, D.small)
                        .background(P.outline, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.badge))
                }
                Spacer(minLength: 0)
                Text(item.timeLabel ?? item.context).font(T.font(T.meta)).foregroundStyle(P.timestamp)
            }
            if let quote = item.quote {
                ReportQuote(text: quote, color: P.reportSecondary).font(T.font(quoteSize))
            }
            if let fact = item.displayFact {
                Text(fact).font(T.font(bodySize)).foregroundStyle(P.reportBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let article = item.article {
                if article.isOfficialAccount ?? (article.publisher != nil || article.sourceLink != nil) {
                    articleRow(article)
                } else {
                    Text("《\(article.title)》").font(T.font(bodySize))
                }
            }
            if let advice = item.advice {
                (Text("建议").fontWeight(.semibold).foregroundColor(P.ink) + Text("：" + advice))
                    .font(T.font(adviceSize)).foregroundStyle(P.reportSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, D.cardPaddingX).padding(.vertical, D.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sokerCardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("report-card-" + item.id)
    }

    private func articleRow(_ article: ReportArticle) -> some View {
        HStack(spacing: D.dockGap) {
            VStack(alignment: .leading, spacing: D.xxs) {
                Text(article.publisher.map { "公众号 · " + $0 } ?? "公众号文章")
                    .font(T.font(T.meta)).foregroundStyle(P.reportMeta)
                    .allowsHitTesting(false)
                Button { openSource(article) } label: {
                    Text("《\(article.title)》 ↗")
                        .font(T.font(adviceSize, .semibold)).foregroundStyle(P.articleLink)
                        .underline(color: P.articleLink.opacity(0.28))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(article.title)
                .accessibilityIdentifier("article-title-" + article.id)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("要点") { showNotes(article) }
                .font(T.font(T.meta, .medium)).foregroundStyle(P.reportSecondary)
                .padding(.vertical, D.tight).buttonStyle(.plain)
                .accessibilityLabel("读要点，" + article.title)
                .accessibilityIdentifier("report-article-" + article.id)
        }
        .padding(.horizontal, D.dockGap).padding(.vertical, D.tight)
        .background {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.article).fill(P.portrait)
                .onTapGesture { showNotes(article) }.accessibilityHidden(true)
        }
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

struct SampleArticleReader: View {
    let article: ReportArticle
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric private var size = T.row

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: D.large) {
                    Text(article.title).font(T.font(T.pageTitle, .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text([article.publisher, "模拟原文"].compactMap { $0 }.joined(separator: " · "))
                        .font(T.font(T.secondary)).foregroundStyle(P.reportMeta)
                    ForEach(LocalFixtures.sampleArticleBody.components(separatedBy: "\n\n"), id: \.self) { paragraph in
                        Text(paragraph).font(T.font(size)).lineSpacing(D.small)
                    }
                }
                .foregroundStyle(P.ink).frame(maxWidth: .infinity, alignment: .leading)
                .padding(D.sheetGutter)
            }
            .background(P.canvas)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

struct ReportArticleSheet: View {
    let article: ReportArticle
    var missingSource = false
    let draft: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var size = T.bubble

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: D.large) {
                HStack {
                    SheetTitle(title: "文章要点")
                    Button("完成") { dismiss() }.font(T.font(T.secondary, .medium))
                }
                Text(article.title).font(T.font(T.sheetTitle, .semibold))
                if missingSource { Text("这条转发没有附上原文地址，读到的内容在下面。").font(T.font(T.secondary)).foregroundStyle(P.secondary) }
                if let source = article.publisher { Text("公众号 · " + source).font(T.font(T.detail)).foregroundStyle(P.secondary) }
                if let caption = article.caption {
                    Text("\(article.name)转发时说").font(T.font(T.secondary)).foregroundStyle(P.secondary)
                    ReportQuote(text: caption)
                }
                if let excerpt = article.excerpt {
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
        .font(T.font(size))
        .safeAreaInset(edge: .bottom) {
            if !article.sensitive {
                PillAction(title: "顺着这篇给\(article.name)拟评论", action: draft)
                    .padding(.horizontal, D.sheetGutter).padding(.vertical, D.tight)
                    .background(P.canvas)
                    .accessibilityIdentifier("article-draft")
            }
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
