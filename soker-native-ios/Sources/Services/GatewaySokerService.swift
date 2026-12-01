import Foundation

/// The authenticated Soker backend owns provider sessions and keeps their credentials off the phone.
@MainActor
final class GatewaySokerService: SokerService {
    struct Directory: Codable {
        let contacts: [Contact]
        let groups: [ScopeTag]
    }

    struct Snapshot: Decodable {
        let connected: Bool
        let moments: [Moment]
        let reports: [DeliveredReport]?
        let clawbotBound: Bool?
        let douyinAuthorized: Bool?
        let leads: [Lead]?
    }

    struct DeliveredReport: Decodable {
        let id: String
        let body: String
        let trace: Trace?
        let pushed: Bool
        let report: ReportLayout?
        let targets: [InteractionTarget]?
        let suggestedReplies: [String]?
        let kind: String?

        enum CodingKeys: String, CodingKey {
            case id, body, trace, pushed, report, targets, kind
            case suggestedReplies = "suggested_replies"
        }
    }

    struct Settings: Encodable {
        let scope: [String]
        let scopeCount: Int
        let watchedIDs: [String]
        let priority: [String]
        let reportTime: String
        let pushBound: Bool
        let quietHours: Bool
        let tone: Tone
    }

    struct Job: Decodable { let id: String }
    struct Check: Decodable { let status: String }
    struct Receipt: Decodable { let status: String }
    private struct Action: Encodable {
        let key: String
        let target: InteractionTarget
        let kind: ActionKind
        let text: String?
    }

    private let base: URL?
    private let accessToken: String?
    private let session: URLSession
    private var directory: Directory?
    private var snapshot: Snapshot?
    private var installation = UUID().uuidString
    var groups: [ScopeTag] { directory?.groups ?? [] }

    init(environment: [String: String]) {
        if let raw = environment["SOKER_GATEWAY_URL"], let url = URL(string: raw),
           url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
           url.query == nil, url.fragment == nil {
            base = url
        } else { base = nil }
        accessToken = environment["SOKER_GATEWAY_TOKEN"].flatMap { $0.isEmpty ? nil : $0 }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        session = URLSession(configuration: configuration, delegate: RejectGatewayRedirects(), delegateQueue: nil)
    }

    var configured: Bool { base != nil && accessToken != nil }

    func restoreInstallation(_ id: String?) {
        if let id { installation = id }
    }

    var installationID: String { installation }

    func resetSession() {
        if configured {
            let previous = installation
            Task { let _: Job? = try? await request("reset", body: [String: String](), installationID: previous) }
        }
        installation = UUID().uuidString
        directory = nil
        snapshot = nil
    }

    func challenge(_ kind: ChallengeKind, now: Date) async throws -> WeChatChallenge {
        let code: WeChatChallenge = try await request("challenges", body: ["kind": kind.rawValue])
        guard code.kind == kind, code.secondsRemaining(at: now) > 0 else { throw URLError(.badServerResponse) }
        return code
    }

    func check(_ id: UUID) async throws -> ChannelEvent {
        let result: Check = try await request("challenges/\(id.uuidString)")
        switch result.status {
        case "scanned": return .scanned
        case "confirmed": return .confirmed
        case "expired", "rejected": return .rejected
        default: return .pending
        }
    }

    func loadDirectory() async throws -> [Contact] {
        let id = installation
        let result: Directory = try await request("directory")
        try Task.checkCancellation()
        guard id == installation else { throw CancellationError() }
        directory = result
        return result.contacts
    }

    func restoreDirectory(_ contacts: [Contact], groups: [ScopeTag]) {
        directory = .init(contacts: contacts, groups: groups)
    }

    func settings(_ settings: Settings, firstLook: Bool) async throws -> Job {
        try await request(firstLook ? "first-look" : "settings", body: settings)
    }

    func refresh() async throws -> Snapshot {
        let id = installation
        let result: Snapshot = try await request("snapshot")
        try Task.checkCancellation()
        guard id == installation else { throw CancellationError() }
        snapshot = result
        return result
    }

    func execute(key: String, target: InteractionTarget, kind: ActionKind, text: String?) async -> InteractionReceipt.Outcome {
        do {
            let result: Receipt = try await request("interactions", body: Action(key: key, target: target, kind: kind, text: text))
            switch result.status {
            case "delivered": return .delivered
            case "duplicate": return .duplicate
            case "unavailable": return .unavailable
            default: return .rejected
            }
        } catch { return .rejected }
    }

    func douyinLogin() async throws -> Bool {
        let result: Check = try await request("douyin", body: [String: String]())
        return result.status == "confirmed"
    }

    func issueChallenge(_ kind: ChallengeKind, now: Date) -> WeChatChallenge {
        .init(id: UUID(), kind: kind, payload: "", expires: now)
    }
    func checkChallenge(_ challenge: WeChatChallenge, userChecked: Bool, waitingForPhone: Bool, now: Date) -> ChannelEvent { .pending }
    func syncContacts() -> [Contact]? { directory?.contacts }
    func authorizeDouyin() -> Bool { snapshot?.douyinAuthorized == true }
    func findLeads(query: String) -> [Lead] { snapshot?.leads ?? [] }
    func moments(now: Date, watches: [ReplyWatch]) -> [Moment] { snapshot?.moments ?? [] }
    func send(key: String, target: InteractionTarget, kind: ActionKind, text: String?) -> InteractionReceipt.Outcome { .rejected }
    func sendWeChatNotice(_ text: String) -> Bool { false }

    func markRead() async { let _: Job? = try? await request("read", body: [String: String]()) }

    private func request<Result: Decodable>(_ path: String, body: (any Encodable)? = nil,
                                            installationID: String? = nil) async throws -> Result {
        guard let base, let accessToken else { throw URLError(.userAuthenticationRequired) }
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(installationID ?? installation, forHTTPHeaderField: "X-Soker-Installation")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Result.self, from: data)
    }
}

private final class RejectGatewayRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
