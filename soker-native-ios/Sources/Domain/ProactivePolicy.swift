import Foundation

enum ProactiveKind: Int, Codable {
    case reply, recurringSignal, progress, socialWindow
}

struct ProactiveEvent: Codable {
    let id: String
    let kind: ProactiveKind
    let body: String
    var createdAt: Date = .now
}

struct ProactiveState: Codable {
    var sent: [String: Date] = [:]
    var pending: [ProactiveEvent] = []
    var unacknowledged = 0

    mutating func enqueue(_ event: ProactiveEvent) {
        guard sent[event.id] == nil, !pending.contains(where: { $0.id == event.id }) else { return }
        pending.append(event)
    }

    mutating func acknowledge() { unacknowledged = 0 }

    mutating func next(at now: Date, suppress: Bool) -> ProactiveEvent? {
        guard !suppress, !DailyTime.isQuiet(at: now) else { return nil }
        pending.removeAll { now.timeIntervalSince($0.createdAt) > ($0.kind == .socialWindow ? 4 * 3600 : 7 * 86400) }
        let today = sent.values.filter { DailyTime.calendar.isDate($0, inSameDayAs: now) }.count
        guard today < 2 else { return nil }
        if unacknowledged >= 2, let last = sent.values.max() {
            let days = min(7, unacknowledged == 2 ? 3 : 7)
            guard now.timeIntervalSince(last) >= Double(days) * 86400 else { return nil }
        }
        guard let index = pending.indices.min(by: {
            let a = pending[$0], b = pending[$1]
            return a.kind == b.kind ? a.createdAt < b.createdAt : a.kind.rawValue < b.kind.rawValue
        }) else { return nil }
        let event = pending.remove(at: index)
        sent[event.id] = now
        unacknowledged += 1
        return event
    }
}

enum ChannelMarkdown {
    static func clean(_ markdown: String, plainOnly: Bool = false) -> String {
        let rules: [(String, String)] = [
            (#"(?ms)^[ \t]*(?:\x60{3}|~~~)[^\n]*\n.*?(?:\n?[ \t]*(?:\x60{3}|~~~)[ \t]*$|\z)"#, ""),
            (#"(?m)^[ \t]*(?:[-*_][ \t]*){3,}$"#, ""),
            (#"(?m)^[ \t]*\|.*$|^[ \t]*[^\n|]+\|[^\n]*\|[^\n]*$"#, ""),
            (#"(?m)^[ \t]*#{1,6}[ \t]+"#, ""),
            (#"!?\[([^\]\n]*)\]\([^\n)]*\)"#, "$1"),
            (#"</?[A-Za-z][^>\n]*>"#, ""),
            (#"(?m)^[ \t]*(?:>[ \t]*)+(?=\S)"#, "> "),
            (#"(?m)^[ \t]*(?:(?:[-+*]|[0-9]+[.)])[ \t]+)+(?=(?:[-+*]|[0-9]+[.)])[ \t]+)"#, ""),
            (#"(?m)^[ \t]*[-+*][ \t]+"#, "- "),
            (#"(?m)^[ \t]*([0-9]+)[.)][ \t]+"#, "$1. "),
            (#"(?m)^(> )[ \t]*(?:[-+*]|[0-9]+[.)])[ \t]+"#, "$1"),
        ]
        var copy = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        for (pattern, replacement) in rules {
            copy = copy.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        copy = String(copy.filter { character in
            !character.unicodeScalars.contains {
                $0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value == 0x20E3 ||
                    (0x2600...0x27BF).contains($0.value)
            }
        })
        let lines = copy.components(separatedBy: "\n").map { line in
            let literalQuote = line.hasPrefix("> ")
            let fragments = line.components(separatedBy: "**")
            let inline = fragments.enumerated().map { index, fragment in
                let text = fragment.replacingOccurrences(of: #"[*~\x60]|(?<!\w)_(?=\S)|(?<=\S)_(?!\w)"#,
                                                         with: "", options: .regularExpression)
                if !plainOnly, !literalQuote, index % 2 == 1, index < fragments.count - 1,
                   (2...8).contains(text.count),
                   text.range(of: #"[。！？!?，,；;：:]|^\s|\s$"#, options: .regularExpression) == nil {
                    return "**" + text + "**"
                }
                return text
            }.joined()
            return plainOnly
                ? inline.replacingOccurrences(of: #"^(?:> |- |[0-9]+\. )"#, with: "", options: .regularExpression)
                : inline
        }
        return lines.joined(separator: "\n")
            .replacingOccurrences(of: #"(?m)^[ \t]+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func plainText(_ markdown: String, supportsBold: Bool = false) -> String {
        let copy = clean(markdown)
            .replacingOccurrences(of: #"(?m)^> "#, with: "▏ ", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^- "#, with: "• ", options: .regularExpression)
        return supportsBold ? copy : copy.replacingOccurrences(of: #"\*\*([^*]+)\*\*"#,
                                                                with: "「$1」", options: .regularExpression)
    }
}

extension SokerStore {
    func processProactive() {
        let source = visibleMoments().filter { $0.visible && !$0.sensitive }
        var state = data.proactive ?? ProactiveState()
        for moment in source where moment.signal == .reply && moment.interactionID != nil && moment.hoursAgo <= 72 {
            state.enqueue(.init(id: moment.id, kind: .reply,
                                body: "**\(moment.name)** 回了你，\(moment.copy)", createdAt: now()))
        }
        let focused = Set(watchedPeople.filter(\.focused).map(\.id))
        let links = source.filter { $0.signal == .link && $0.hoursAgo <= 168 && !focused.contains($0.contactID) }
        let groups = Dictionary(grouping: links) { "\($0.contactID):\($0.article?.title ?? $0.copy)" }
        for (topic, rows) in groups where Set(rows.map(\.id)).count >= 2 {
            guard let moment = rows.first else { continue }
            state.enqueue(.init(id: topic, kind: .recurringSignal,
                                body: "**\(moment.name)** 这周两次转了同一话题。你可以看看要不要把这位列进重点。",
                                createdAt: now()))
        }
        let event = state.next(at: now(), suppress: data.digestMode)
        data.proactive = state
        guard let event else { return }
        let copy = event.kind == .reply ? event.body : "顺便跟你说个发现…\n\n\(event.body) 空了再看就行。"
        let message = ChannelMarkdown.clean(copy, plainOnly: true)
        tell(message, in: .nurture)
        if data.weChat.pushBound { _ = service.sendWeChatNotice(ChannelMarkdown.plainText(message)) }
    }
}
