import Foundation

struct ArticleEvidence: Codable {
    let title: String
    let caption: String
    let body: String?
    let findings: String
    let icebreaker: String
    var publisher: String? = nil
    var isOfficialAccount: Bool? = nil
    var originalURL: String? = nil

    var readableBody: String? { ChannelMarkdown.evidence(body) }
}

struct Moment: Identifiable, Codable {
    enum Signal: String, Codable { case advertising, everyday, question, reply, link, image, empty, like }
    enum Level: Int { case discard, light, opportunity, deepRead, reply }

    let id: String
    let contactID: String
    let name: String
    let signal: Signal
    let shortAction: String
    let copy: String
    var hoursAgo: Double
    var sensitive = false
    var visible = true
    var article: ArticleEvidence? = nil
    var imageObservation: String? = nil
    var interactionID: String? = nil
    var openingAdvice: String? = nil
    var situation: String? = nil
    var postedAt: Date? = nil

    var target: InteractionTarget {
        .init(id: interactionID ?? id, name: name, tab: .nurture, isSensitive: sensitive, customerID: contactID)
    }

    var level: Level {
        switch signal {
        case .advertising, .empty, .like: .discard
        case .everyday: sensitive ? .opportunity : .light
        case .question: .opportunity
        case .reply: .reply
        case .link: .deepRead
        case .image: imageObservation == nil ? .discard : .opportunity
        }
    }

    var reportLine: String {
        if let article {
            guard article.readableBody != nil else {
                return "**\(name)**（文章）：转了《\(article.title)》，配文「\(article.caption)」。暂未读到正文，可按标题切入。"
            }
            return "**\(name)**（\(shortAction)）：配文\(article.caption)，正文卡在\(article.findings)。"
        }
        return "**\(name)**（\(shortAction)）：\(imageObservation ?? copy)"
    }
}

enum ReportKind: String {
    case automatic, rich, quiet, dayFour, vip, welcome, digest
}

struct Report {
    let kind: ReportKind
    let entry: ChatEntry
    let targets: [InteractionTarget]
    let memories: [String: String]
}

// A report freezes the evidence at publication time so reopening an old card shows the same article.
struct ReportArticle: Identifiable, Codable {
    let id: String
    let name: String
    let title: String
    let caption: String?
    let excerpt: String?
    let findings: String?
    let icebreaker: String?
    let sensitive: Bool
    var publisher: String? = nil
    var isOfficialAccount: Bool? = nil
    var originalURL: String? = nil

    var sourceLink: URL? { Self.weChatLink(originalURL) }

    static func weChatLink(_ raw: String?) -> URL? {
        guard let raw, let url = URLComponents(string: raw), url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "mp.weixin.qq.com", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return nil }
        let query = url.queryItems ?? []
        let signedArticle = url.path == "/s" && ["__biz", "mid", "idx"].allSatisfy { key in
            query.contains { $0.name == key && !($0.value ?? "").isEmpty }
        }
        guard signedArticle || url.path.range(of: #"^/s/[A-Za-z0-9_-]+/?$"#, options: .regularExpression) != nil
        else { return nil }
        return url.url
    }
}

struct ReportCard: Identifiable, Codable {
    let id: String
    let title: String
    let context: String
    let quote: String?
    let fact: String?
    let advice: String?
    let article: ReportArticle?
    var timeLabel: String? = nil
    var isImportant: Bool? = nil

    var displayFact: String? {
        if let article, article.excerpt == nil { return NurturePolicy.unreadArticle }
        return fact
    }

    var markdown: String {
        var parts = ["- **\(title)**（\(context)）"]
        if let quote { parts.append("> " + quote) }
        if let article { parts.append("《\(article.title)》") }
        if let displayFact { parts.append(displayFact) }
        if let advice { parts.append("**建议**：" + advice) }
        return parts.joined(separator: "\n")
    }
}

struct ReportSection: Codable {
    let title: String
    var cards: [ReportCard]

    var displayTitle: String {
        title == "重点先看" && cards.contains { $0.isImportant != false } ? "重点先看 · 重要客户" : title
    }
}

struct ReportLayout: Codable {
    var overview: String
    let sections: [ReportSection]
    let adNote: String?
    var relatedTask: String? = nil
    let closing: String

    init(overview: String, sections: [ReportSection], adNote: String?, relatedTask: String? = nil, closing: String) {
        self.overview = NurturePolicy.currentArticleCopy(overview)
        self.adNote = adNote
        self.relatedTask = relatedTask
        self.closing = closing
        var buckets: [String: [ReportCard]] = [:]
        var seen = Set<String>()
        for section in sections {
            let heading = section.title.hasPrefix("重点先看") ? "重点先看" : section.title.hasPrefix("顺带一乐") ? "顺带一乐" : "顺手推进"
            buckets[heading, default: []] += section.cards.filter { seen.insert($0.id).inserted }
        }
        self.sections = ["重点先看", "顺手推进", "顺带一乐"].compactMap { title in
            guard let cards = buckets[title], !cards.isEmpty else { return nil }
            return ReportSection(title: title, cards: cards)
        }
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(overview: fields.decode(String.self, forKey: .overview),
                      sections: fields.decode([ReportSection].self, forKey: .sections),
                      adNote: fields.decodeIfPresent(String.self, forKey: .adNote),
                      relatedTask: fields.decodeIfPresent(String.self, forKey: .relatedTask),
                      closing: fields.decode(String.self, forKey: .closing))
    }

    var markdown: String {
        var parts = [overview]
        for section in sections where section.title != "顺带一乐" {
            parts.append(section.displayTitle)
            parts.append(contentsOf: section.cards.map(\.markdown))
        }
        if let lightNote { parts.append("**顺带一乐**：" + lightNote) }
        if let relatedTask { parts.append("关联任务 · " + relatedTask) }
        parts.append(closing)
        return parts.joined(separator: "\n\n")
    }

    var lightNote: String? {
        var facts = [adNote].compactMap { $0 }
        for item in sections.first(where: { $0.title == "顺带一乐" })?.cards ?? [] {
            if let quote = item.quote { facts.append("\(item.title)说「\(quote)」") }
            else if let fact = item.displayFact { facts.append(fact) }
        }
        return facts.isEmpty ? nil : facts.joined(separator: " ")
    }
}

extension Moment {
    var card: ReportCard {
        let name = ChannelMarkdown.evidence(self.name) ?? "这位客户"
        let preview = article.map { article in
            let body = article.readableBody
            return ReportArticle(id: id, name: name, title: ChannelMarkdown.evidence(article.title) ?? "转发的文章",
                                 caption: ChannelMarkdown.evidence(article.caption), excerpt: body.map { String($0.prefix(450)) },
                                 findings: body == nil ? nil : ChannelMarkdown.evidence(article.findings),
                                 icebreaker: body == nil ? nil : ChannelMarkdown.evidence(article.icebreaker),
                                 sensitive: sensitive, publisher: ChannelMarkdown.evidence(article.publisher),
                                 isOfficialAccount: article.isOfficialAccount, originalURL: ReportArticle.weChatLink(article.originalURL)?.absoluteString)
        }
        let advice: String?
        if sensitive { advice = "给他留点空间，先关心一下近况就好。" }
        else if let preview { advice = preview.icebreaker ?? "可以先问问他最在意哪一块。" }
        else if let specific = ChannelMarkdown.evidence(openingAdvice) { advice = specific }
        else {
            advice = switch signal {
            case .reply: "对方已经主动接话了，可以先回这句，把下一步约具体。"
            case .question: "顺着这个问题问一句细节，能给出更具体的帮忙。"
            case .everyday: "从这件小事聊起，比一句「最近忙吗」更自然。"
            default: nil
            }
        }
        let fact = ChannelMarkdown.evidence(situation) ?? preview?.findings ?? ChannelMarkdown.evidence(imageObservation)
            ?? (signal == .reply ? "对方已经主动接了话，现在约定下一步会更自然。" :
                    signal == .question ? "对方有一个正在考虑的问题，可以先帮忙把它弄清楚。" : nil)
        return .init(id: id, title: name, context: ChannelMarkdown.evidence(shortAction) ?? "朋友圈",
                     quote: preview?.caption ?? ChannelMarkdown.evidence(copy), fact: fact, advice: advice, article: preview)
    }
}

enum NurturePolicy {
    static let unreadArticle = "暂未读到正文，可按标题切入。"

    // Previously delivered summaries keep their facts and verbatim quotations.
    static func currentArticleCopy(_ text: String) -> String {
        guard text.contains("正文没能打开") else { return text }
        return text.components(separatedBy: "\n").map { line in
            guard !line.hasPrefix("> ") else { return line }
            return line.replacingOccurrences(of: "这篇正文没能打开。", with: unreadArticle)
                .replacingOccurrences(of: "的正文没能打开。", with: "暂未读到正文，可按标题切入。")
                .replacingOccurrences(of: "正文没能打开。", with: unreadArticle)
        }.joined(separator: "\n")
    }

    static func report(
        _ requested: ReportKind, moments: [Moment], scopeCount: Int, tone: Tone,
        quietStreak: Int, now: Date, focusedIDs: Set<String> = []
    ) -> Report {
        let window: Double = switch requested {
        case .welcome: 48
        case .dayFour: 96
        case .digest: 168
        default: 24
        }
        let recent = moments.filter { $0.visible && $0.hoursAgo <= window }
        let ranked = recent.sorted {
            if $0.level == $1.level { return $0.hoursAgo < $1.hoursAgo }
            return $0.level.rawValue > $1.level.rawValue
        }
        var people: Set<String> = []
        let primary = ranked.filter { $0.level.rawValue >= Moment.Level.opportunity.rawValue }
            .filter { people.insert($0.contactID).inserted }
        let light = ranked.first { $0.level == .light && !people.contains($0.contactID) }
        let advertising = recent.count { $0.signal == .advertising }
        let reportKind: ReportKind = requested == .automatic
            ? (primary.isEmpty ? (quietStreak >= 3 ? .dayFour : .quiet) : .rich) : requested
        if requested == .automatic && reportKind == .dayFour {
            return report(.dayFour, moments: moments, scopeCount: scopeCount, tone: tone,
                          quietStreak: quietStreak, now: now, focusedIDs: focusedIDs)
        }
        let excerpt = Array(primary.prefix(3))
        var targets: [InteractionTarget]
        let updates = primary.reduce(into: [String: String]()) { result, moment in
            if let evidence = moment.article, evidence.readableBody != nil {
                result[moment.contactID] = evidence.findings.replacingOccurrences(of: "**", with: "")
            }
        }
        let timestamp = DailyTime.calendar.dateComponents([.month, .day], from: now)
        let date = "\(timestamp.month ?? 1)月\(timestamp.day ?? 1)日"
        var kind = reportKind
        if kind == .rich && excerpt.isEmpty { kind = .quiet }
        let items = kind == .vip ? Array(excerpt.prefix(1)) : (kind == .quiet ? [] : excerpt)
        let includeLight = kind != .vip && (tone == .playful || kind == .quiet)
        let lightItem = includeLight ? light : nil
        targets = (items + [lightItem].compactMap { $0 }).filter { !$0.sensitive }.map(\.target)
        let reads = items.filter { $0.card.article?.excerpt != nil }.count
        let first = items.first
        let firstAction = first?.signal == .reply ? "回复" : "动态"
        let overview: String
        switch kind {
        case .vip:
            overview = first.map { "重点客户\($0.card.title)有条新动态，值得单独看一眼。" } ?? "重点客户这会儿挺安静。"
        case .dayFour, .digest:
            let span = kind == .dayFour ? "最近四天" : "最近一周"
            overview = first.map { "\(span)有 \(items.count) 件值得接话的事，可以先看\($0.name)的\(firstAction)。" }
                ?? "\(span)客户这边挺安稳，可以从近况聊起。"
        case .quiet:
            overview = "早，今天的朋友圈挺安稳，没有需要赶着回的事。"
        default:
            let greeting = kind == .welcome ? "见面早报，过去 48 小时" : "早，\(date)"
            overview = greeting + (first.map { "有 \(items.count) 件事值得留意，先看看**\($0.card.title)**的\(firstAction)。" } ?? "没有需要赶着回的事。")
        }

        var sections = items.map { moment in
            let priority = kind == .vip || focusedIDs.contains(moment.contactID)
            var card = moment.card
            card.isImportant = priority
            let posted = now.addingTimeInterval(-moment.hoursAgo * 3600)
            let calendar = DailyTime.calendar
            let day = calendar.isDate(posted, inSameDayAs: now) ? "今天" :
                calendar.dateComponents([.day], from: calendar.startOfDay(for: posted), to: calendar.startOfDay(for: now)).day == 1 ? "昨天" :
                "\(calendar.component(.month, from: posted))月\(calendar.component(.day, from: posted))日"
            card.timeLabel = String(format: "%@ %02d:%02d", day, calendar.component(.hour, from: posted), calendar.component(.minute, from: posted))
            return ReportSection(title: priority ? "重点先看" : "顺手推进", cards: [card])
        }
        if includeLight {
            var cards = [lightItem?.card].compactMap { $0 }
            if kind == .quiet {
                let weather = Set(recent.filter { !$0.sensitive && $0.level == .light && $0.copy.containsAny(["降温", "冷空气", "天气"]) }.map(\.contactID))
                if !weather.isEmpty {
                    cards.append(.init(id: "opening-weather", title: "天气聊两句", context: "见面谈资",
                                       quote: nil, fact: "有 \(weather.count) 位客户提到了天气变化。", advice: nil, article: nil))
                }
            }
            if !cards.isEmpty { sections.append(.init(title: "顺带一乐", cards: cards)) }
        }

        let next = targets.first
        let closing: String
        if first?.sensitive == true && kind == .vip { closing = "这条先留给你看看，方便时轻声问候就好。" }
        else if kind == .digest { closing = "最近几份早报合在这里了。想改成每周哪几天收，告诉我就好。" }
        else if let next {
            closing = "想先给\(next.name)接句话吗？我可以先拟三句。忙的话，也可以让我中午提醒你。"
        } else { closing = "今天先忙手上的事，有值得跟进的消息我再叫你。" }
        let layout = ReportLayout(overview: overview, sections: sections,
                                  adNote: advertising > 0 ? "另外跳过了 \(advertising) 条硬广。" : nil, closing: closing)
        let trace = Trace(summary: kind == .vip ? "已筛过重点动态 · 读完 \(reads) 篇长文" :
                            "已看 \(scopeCount) 位客户动态 · 读完 \(reads) 篇长文 · 跳过 \(advertising) 条硬广",
                          steps: ["把好友的回复放在最前，同一个人只留最值得聊的一条"]
                            + items.compactMap { $0.card.article }.map {
                                $0.excerpt == nil ? "《\($0.title)》只读到标题和配文" : "读过《\($0.title)》，对照客户配文找话头"
                            } + ["跳过 \(advertising) 条硬广"])
        var suggestions: [String] = []
        if let next {
            let name = next.name
            let source = items.first { $0.article != nil && !$0.sensitive }
            let draft = source.map { "给\($0.name)拟评论" } ?? "给\(name)拟\(first?.signal == .reply ? "私信" : "评论")"
            suggestions = [draft,
                           targets.count > 1 ? "给他们点个赞" : "给\(name)点个赞",
                           "中午12点提醒我回\(name)"]
        }
        var entry = ChatEntry.assistant(layout.markdown, trace: trace, suggestions: suggestions)
        entry.report = layout
        return .init(kind: kind, entry: entry, targets: targets, memories: updates)
    }

    static func deepRead(_ moment: Moment) -> ChatEntry? {
        guard moment.article != nil else { return nil }
        let preview = moment.card
        let quote = preview.quote.map { "\n\n> " + $0 } ?? ""
        guard let detail = preview.article, detail.excerpt != nil else {
            return .assistant("\(preview.title)转了《\(preview.article?.title ?? "文章")》，暂未读到正文，可按标题切入。\(quote)\n\n可以先问问他最关心哪一块。",
                              trace: .init(summary: "看到了标题和配文", steps: ["保留客户原话，等正文能打开再补判断"]))
        }
        let insight = [detail.findings, detail.icebreaker].compactMap { $0 }.joined(separator: "\n\n")
        return .assistant("\(preview.title)转了《\(detail.title)》，我看了正文。\(quote)\n\n\(insight)",
                          trace: .init(summary: "已读正文 · 对过客户配文",
                                       steps: ["读完《\(detail.title)》", "对照配文，挑出可以问到细节的地方"]))
    }
}
