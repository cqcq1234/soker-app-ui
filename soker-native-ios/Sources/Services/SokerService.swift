import Foundation

enum ChannelEvent {
    case scanned, confirmed, pending, rejected
}

@MainActor
protocol SokerService: AnyObject {
    var groups: [ScopeTag] { get }
    func resetSession()
    func issueChallenge(_ kind: ChallengeKind, now: Date) -> WeChatChallenge
    func checkChallenge(_ challenge: WeChatChallenge, userChecked: Bool, waitingForPhone: Bool, now: Date) -> ChannelEvent
    func syncContacts() -> [Contact]?
    func authorizeDouyin() -> Bool
    func findLeads(query: String) -> [Lead]
    func moments(now: Date, watches: [ReplyWatch]) -> [Moment]
    func send(key: String, target: InteractionTarget, kind: ActionKind, text: String?) -> InteractionReceipt.Outcome
    func sendWeChatNotice(_ text: String) -> Bool
}

@MainActor
final class LocalSokerService: SokerService {
    var groups: [ScopeTag] { LocalFixtures.tags }
    var codeOffset: TimeInterval = 0
    var failNextSync = false
    var failFastRestore = false
    var offlineDelivery = false
    var includeNewContact = false
    var scenario: ReportKind = .automatic
    var extraMoments: [Moment] = []

    private var deliveries = Set<String>()
    private var notices = [String]()

    func resetSession() {
        deliveries.removeAll()
        notices.removeAll()
    }

    func issueChallenge(_ kind: ChallengeKind, now: Date) -> WeChatChallenge {
        let id = UUID()
        return WeChatChallenge(id: id, kind: kind, payload: "https://soker.local.invalid/\(kind.rawValue)/\(id)",
                               expires: now.addingTimeInterval(kind.lifetime + codeOffset))
    }

    func checkChallenge(_ challenge: WeChatChallenge, userChecked: Bool, waitingForPhone: Bool, now: Date) -> ChannelEvent {
        guard challenge.secondsRemaining(at: now) > 0 else { return .rejected }
        guard userChecked else { return .pending }
        switch challenge.kind {
        case .login: return waitingForPhone ? .confirmed : .scanned
        case .fastRestore: return failFastRestore ? .rejected : .confirmed
        case .push: return .confirmed
        }
    }

    func syncContacts() -> [Contact]? {
        if failNextSync {
            failNextSync = false
            return nil
        }
        return LocalFixtures.directory + (includeNewContact
            ? [.init(id: "lead-li-wx", handle: "li_autoparts", name: "老李", remark: "老李做汽配", tags: ["new"])]
            : [])
    }

    func authorizeDouyin() -> Bool { true }

    func findLeads(query: String) -> [Lead] {
        if query.contains("七座") || query.contains("露营") || query.contains("带娃") {
            return LocalFixtures.leads.filter { $0.topic == "family" }
        }
        if query.contains("制造") || query.contains("出海") || query.contains("建厂") || query.contains("汽配") {
            return LocalFixtures.leads.filter { $0.topic == "manufacturing" }
        }
        return LocalFixtures.leads
    }

    func moments(now: Date, watches: [ReplyWatch]) -> [Moment] {
        let fixture = LocalFixtures.moments
        if scenario == .quiet { return fixture.filter { $0.level == .light || $0.level == .discard } }
        if scenario == .dayFour { return fixture.filter { $0.hoursAgo > 24 || $0.level == .light } }
        if scenario == .vip { return fixture.filter { $0.id == "zhou-article" } }
        let replies = watches.filter { $0.expires > now && $0.target.id == "zhou-article" }.map { watch in
            Moment(id: "reply-\(watch.target.id)", contactID: "zhou", name: "周明", signal: .reply, shortAction: "回了你的评论",
                   copy: "说最近最想先把厂房电费算清楚。", hoursAgo: 1, interactionID: watch.target.id)
        }
        return replies + extraMoments + fixture
    }

    func send(key: String, target: InteractionTarget, kind: ActionKind, text: String?) -> InteractionReceipt.Outcome {
        guard !offlineDelivery else { return .rejected }
        guard kind == .like || text?.isEmpty == false else { return .rejected }
        if target.tab == .nurture, let moment = LocalFixtures.moments.first(where: { $0.id == target.id }) {
            guard moment.visible else { return .unavailable }
            guard !moment.sensitive else { return .rejected }
        }
        return deliveries.insert(key).inserted ? .delivered : .duplicate
    }

    func sendWeChatNotice(_ text: String) -> Bool {
        notices.append(text)
        return true
    }
}
