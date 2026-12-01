import Foundation

struct ArticleEvidence: Codable {
    let title: String
    let caption: String
    let body: String?
    let findings: String
    let icebreaker: String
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
            guard article.body != nil else {
                return "**\(name)**（文章）：转了《\(article.title)》，配文「\(article.caption)」。这篇正文没能打开。"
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

enum NurturePolicy {
    static func report(
        _ requested: ReportKind, moments: [Moment], scopeCount: Int, tone: Tone,
        quietStreak: Int, now: Date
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
        let excerpt = Array(primary.prefix(3))
        var targets = excerpt.filter { !$0.sensitive }.map(\.target)
        let updates = primary.reduce(into: [String: String]()) { result, moment in
            if let evidence = moment.article, evidence.body != nil {
                result[moment.contactID] = evidence.findings.replacingOccurrences(of: "**", with: "")
            }
        }
        let timestamp = DailyTime.calendar.dateComponents([.month, .day], from: now)
        let date = "\(timestamp.month ?? 1)月\(timestamp.day ?? 1)日"
        let text: String
        var trace: Trace?
        switch reportKind {
        case .vip:
            guard let vip = primary.first else {
                return .init(kind: .vip, entry: .assistant("重点客户这会儿挺安静。有值得接话的新动态，我再叫你。"),
                             targets: [], memories: [:])
            }
            targets = vip.sensitive ? [] : [vip.target]
            let next = vip.sensitive ? "给他留点空间，先关心一下近况就好。" :
                vip.article.flatMap { $0.body == nil ? nil : $0.icebreaker } ?? "顺着对方原话接一句，会比直接问近况自然。"
            let source = vip.article?.caption ?? vip.copy
            let quote = source.isEmpty ? "" : "\n\n> \(source)"
            text = "\(vip.name)刚发了一条\(vip.article == nil ? "动态" : "文章分享")。\(quote)\n\n\(next)"
            if let article = vip.article, article.body != nil {
                trace = .init(summary: "已看配文 · 读完 1 篇长文", steps: ["先看客户自己怎么写", "从《\(article.title)》找能聊的细节"])
            }
        case .quiet:
            let icebreaker = light.map { "- \($0.reportLine)\n" } ?? ""
            targets = light.map { [$0.target] } ?? []
            let activity = light == nil ? "今天可以把精力留给手上那几件正事。" : "想接一句，跟我说客户的名字就好。"
            text = """
            早，今天的朋友圈挺安稳。\(advertising > 0 ? "有 \(advertising) 条硬广顺手跳过了。" : "")

            \(icebreaker)- **轻松聊两句**：出门前顺口问一句最近那边天气，见面更容易打开话头。

            \(activity) 没有哪条需要赶着回。
            """
        case .dayFour, .digest:
            let historical = moments.filter { $0.visible && !$0.sensitive && $0.hoursAgo <= (reportKind == .digest ? 168 : 96) }
            let links = historical.filter { $0.level == .deepRead }
            let elapsed = reportKind == .digest ? "这几天" : "这 4 天"
            let topics = Array(Set(links.compactMap { $0.article?.title })).sorted().prefix(2).map { "《\($0)》" }.joined(separator: "、")
            targets = Array(historical.filter { $0.level == .light }.prefix(1).map(\.target))
            let replyLine = historical.first { $0.level == .reply }.map { "- \($0.reportLine)\n" } ?? ""
            text = """
            \(elapsed)几条动静放一起看，更容易找出自然的话头。

            \(replyLine)- **转发文章**：\(topics.isEmpty ? "暂时没见到集中出现的话题。" : "有人在转\(topics)，适合问问他们更在意哪一块。")
            - **久没联系的老朋友**：翻翻上次聊到一半的事，顺着原来的话题问候一句。

            \(reportKind == .digest ? "最近几份早报还没打开，我先合在一起。你也可以跟我说想在哪几天收。" : "想先找谁聊聊，告诉我名字就好。")
            """
        default:
            guard !excerpt.isEmpty else {
                return report(.quiet, moments: moments, scopeCount: scopeCount, tone: tone,
                              quietStreak: quietStreak, now: now)
            }
            let reads = excerpt.count { $0.article?.body != nil }
            let bullets = excerpt.map { "- \($0.reportLine)" }.joined(separator: "\n")
            let lead = reportKind == .welcome ? "先送你一份见面早报，回看了近 48 小时。" :
                "早，\(date)的朋友圈看完了，有 \(excerpt.count) 件事值得留意。"
            let tail = tone == .playful
                ? light.map { moment in
                    (advertising > 0 ? "跳过 \(advertising) 条硬广。顺带一乐，" : "顺带一乐，") + moment.name + moment.copy
                }
                : nil
            if tone == .playful, let light { targets.append(light.target) }
            text = """
            \(lead)

            \(bullets)\(tail.map { "\n\n" + $0 } ?? "")

            要点赞或拟评论，告诉我是哪位。忙的话，回 “中午12点提醒我回周明” 也行。
            """
            let countSummary = scopeCount > 0 ? "已看 \(scopeCount) 位客户动态" : "已看客户动态"
            trace = .init(
                summary: [countSummary, "读完 \(reads) 篇长文", "跳过 \(advertising) 条硬广"].joined(separator: " · "),
                steps: ["把好友的回复放在最前，同一个人只留最值得聊的一条"]
                    + excerpt.compactMap { moment in
                        guard let article = moment.article else { return nil }
                        return article.body == nil ? "《\(article.title)》只读到标题和配文" : "读完《\(article.title)》，对照\(moment.name)的配文找话头"
                    }
            )
        }
        return .init(kind: reportKind, entry: .assistant(text, trace: trace), targets: targets, memories: updates)
    }

    static func deepRead(_ moment: Moment) -> ChatEntry? {
        guard let article = moment.article else { return nil }
        guard article.body != nil else {
            let quote = article.caption.isEmpty ? "" : "\n\n> \(article.caption)"
            return .assistant("\(moment.name)转了《\(article.title)》，正文没能打开。\(quote)\n\n可以先问问他最关心哪一块。",
                              trace: .init(summary: "看到了标题和配文", steps: ["保留客户原话，等正文能打开再补判断"]))
        }
        return .assistant("""
        \(moment.name)转了《\(article.title)》，我看了正文。

        > （核心观点）\(article.findings)

        \(article.icebreaker)
        """, trace: .init(summary: "已读正文 · 对过客户配文",
                          steps: ["读完《\(article.title)》", "对照配文，挑出可以问到细节的地方"]))
    }
}
