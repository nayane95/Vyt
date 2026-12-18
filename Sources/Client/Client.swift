import CryptoKit
import Foundation

/// The service's InnerTube API, as the site's web client (signed with the account's cookies when there is
/// one) for lists and pages, and as app clients for streams.
///
/// Streams are resolved as ytms does: the visionOS client's HLS manifest has no cipher and needs no PO token,
/// and AVPlayer plays it as is. It's asked anonymously first, with a visitor ID from the site's own page;
/// when the service wants a sign-in, again as the signed-in account; then as iOS Producer, which plays the
/// "Made for Kids" videos visionOS refuses.
public actor Client {
    // shortcut: app client versions are hard-coded (yt-dlp's INNERTUBE_CLIENTS, Dec 2026); bump them from
    // there when the service refuses them. The web client's version is read live from the site.
    struct Profile {
        let name: String
        let id: Int
        let version: String
        let userAgent: String
        var device: [String: String] = [:]
    }

    static let safariUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/26.0 Safari/605.1.15"
    static let web = Profile(name: "WEB", id: 1, version: "2.20260708.00.00", userAgent: safariUA)
    static let visionOS = Profile(
        name: "VISIONOS", id: 101, version: "1.02",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 "
            + "(KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        device: ["deviceMake": "Apple", "deviceModel": "RealityDevice17,1",
                 "osName": "visionOS", "osVersion": "26.5.23O471"])
    static let iosProducer = Profile(
        name: "IOS_PRODUCER", id: 92, version: "0.147.945",
        userAgent: Service.producerAgent,
        device: ["deviceMake": "Apple", "deviceModel": "iPhone16,2",
                 "osName": "iPhone", "osVersion": "18.3.2.22D82"])

    static let origin = Service.origin
    /// Accepts cookie consent, so EU requests get content, not a consent page.
    static let consentCookie = "SOCS=CAISAiAD"
    /// How long a scraped version and visitor ID are trusted.
    static let configTTL: TimeInterval = 24 * 3600
    /// How often an open browser tab rotates its cookies.
    static let rotationInterval: Duration = .seconds(10 * 60)

    private let urlSession: URLSession
    private var jar: [(name: String, value: String)] = []
    private var onCookiesChanged: (@Sendable (String) -> Void)?
    private var rotation: Task<Void, Never>?
    /// The page config as the account sees it, and as no one does (for the anonymous player).
    private var signedConfig: WebConfig?
    private var anonymousConfig: WebConfig?

    struct WebConfig {
        var version: String
        var visitorData: String
        var fetchedAt: Date
    }

    public init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
    }

    // MARK: Session

    public var isSignedIn: Bool { !jar.isEmpty }

    /// Use a signed-in session: the `Cookie` header the sign-in web view collected. Google replaces some of its
    /// cookies as it's used and treats a copy that never takes the new ones as stolen, so every change (each
    /// signed response's `Set-Cookie`, and a rotation every 10 minutes as an open tab does) goes to
    /// `onCookiesChanged` to be saved.
    public func signIn(cookies: String, onCookiesChanged: @escaping @Sendable (String) -> Void) {
        jar = Self.parseCookies(cookies)
        self.onCookiesChanged = onCookiesChanged
        signedConfig = nil
        rotation?.cancel()
        rotation = Task { [weak self] in
            while !Task.isCancelled {
                do { try await self?.rotateCookies() } catch ClientError.signedOut { return } catch {}
                try? await Task.sleep(for: Self.rotationInterval)
            }
        }
    }

    public func signOut() {
        rotation?.cancel()
        rotation = nil
        jar = []
        onCookiesChanged = nil
        signedConfig = nil
    }

    var cookieHeader: String { jar.map { "\($0.name)=\($0.value)" }.joined(separator: "; ") }

    func rotateCookies() async throws {
        var request = URLRequest(url: URL(string: "https://\(Service.accountsHost)/RotateCookies")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue(Self.safariUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://\(Service.accountsHost)", forHTTPHeaderField: "Origin")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        // The body a browser tab sends.
        request.httpBody = Data(#"[000,"-0000000000000000000"]"#.utf8)
        let (_, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == 401 { throw ClientError.signedOut }
        merge(http)
    }

    /// Take in the site-wide cookies a signed response set; deletions are left out (a revoked session
    /// shows as `logged_in=0` instead).
    private func merge(_ response: HTTPURLResponse) {
        guard !jar.isEmpty, let url = response.url else { return }
        var fields: [String: String] = [:]
        for case let (name as String, value as String) in response.allHeaderFields { fields[name] = value }
        var changed = false
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url) {
            let wide = cookie.domain == "." + Service.domain || cookie.domain == Service.domain
            let deleted = cookie.value.isEmpty || cookie.expiresDate.map { $0 <= Date() } == true
            guard wide, !deleted else { continue }
            if let i = jar.firstIndex(where: { $0.name == cookie.name }) {
                guard jar[i].value != cookie.value else { continue }
                jar[i].value = cookie.value
            } else {
                jar.append((cookie.name, cookie.value))
            }
            changed = true
        }
        if changed { onCookiesChanged?(cookieHeader) }
    }

    static func parseCookies(_ header: String) -> [(name: String, value: String)] {
        header.split(separator: ";").compactMap { pair in
            let parts = pair.trimmingCharacters(in: .whitespaces).split(separator: "=", maxSplits: 1)
            guard parts.count == 2, !parts[0].isEmpty else { return nil }
            return (String(parts[0]), String(parts[1]))
        }
    }

    /// `SAPISIDHASH {ts}_{sha1("{ts} {SAPISID} {origin}")}`, with the 1P and 3P variants, as the web client
    /// signs its requests.
    static func authorization(cookies: [(name: String, value: String)], origin: String, at date: Date) throws -> String {
        let ts = Int(date.timeIntervalSince1970)
        let schemes = [("SAPISIDHASH", "SAPISID"), ("SAPISID1PHASH", "__Secure-1PAPISID"),
                       ("SAPISID3PHASH", "__Secure-3PAPISID")]
        let parts = schemes.compactMap { scheme, cookie -> String? in
            guard let sid = cookies.first(where: { $0.name == cookie })?.value else { return nil }
            let hash = Insecure.SHA1.hash(data: Data("\(ts) \(sid) \(origin)".utf8))
            return "\(scheme) \(ts)_" + hash.map { String(format: "%02x", $0) }.joined()
        }
        guard !parts.isEmpty else { throw ClientError.signedOut }
        return parts.joined(separator: " ")
    }

    // MARK: Public API

    public func page(_ feed: Feed, continuation: String? = nil) async throws -> Page<Item> {
        if feed.needsSignIn, !isSignedIn { throw ClientError.signedOut }
        let body: [String: Any] = continuation.map { ["continuation": $0] } ?? feed.body
        let json = try await call(feed.endpoint, body)
        return Page(items: Parse.items(in: json), next: Parse.nextToken(in: json),
                    chips: continuation == nil ? Parse.chips(in: json) : [])
    }

    public func shelves(_ feed: Feed) async throws -> [Shelf] {
        Parse.shelves(in: try await call(feed.endpoint, feed.body))
    }

    /// What the service's search box would suggest for `query`, best first. Anonymous: no cookies are sent.
    public func suggestions(for query: String) async throws -> [String] {
        var components = URLComponents(string: "https://suggestqueries.google.com/complete/search")!
        components.queryItems = [
            .init(name: "client", value: "firefox"), .init(name: "ds", value: "yt"),
            .init(name: "oe", value: "utf-8"), .init(name: "q", value: query),
            .init(name: "hl", value: Locale.current.language.languageCode?.identifier ?? "en"),
            .init(name: "gl", value: Locale.current.region?.identifier ?? "US"),
        ]
        var request = URLRequest(url: components.url!, timeoutInterval: 8)
        request.httpShouldHandleCookies = false
        request.setValue(Self.safariUA, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await urlSession.data(for: request)
        return Parse.suggestions(data)
    }

    public func watch(_ videoID: String) async throws -> WatchPage {
        Parse.watchPage(try await call("next", ["videoId": videoID]))
    }

    public func comments(_ token: String) async throws -> Page<Comment> {
        Parse.comments(try await call("next", ["continuation": token]))
    }

    public func account() async throws -> AccountInfo? {
        guard isSignedIn else { return nil }
        return Parse.account(try await call("account/account_menu", [:]))
    }

    /// The signed-in account's subscriptions, as the sidebar lists them.
    public func subscriptions() async throws -> [Channel] {
        guard isSignedIn else { return [] }
        return Parse.subscriptions(try await call("guide", [:]))
    }

    public func setLiked(_ videoID: String, _ liked: Bool) async throws {
        _ = try await call(liked ? "like/like" : "like/removelike", ["target": ["videoId": videoID]])
    }

    public func setSubscribed(_ channelID: String, _ subscribed: Bool) async throws {
        _ = try await call(subscribed ? "subscription/subscribe" : "subscription/unsubscribe",
                           ["channelIds": [channelID]])
    }

    public func setInWatchLater(_ videoID: String, _ saved: Bool) async throws {
        let action: [String: Any] = saved ? ["action": "ACTION_ADD_VIDEO", "addedVideoId": videoID]
            : ["action": "ACTION_REMOVE_VIDEO_BY_VIDEO_ID", "removedVideoId": videoID]
        _ = try await call("browse/edit_playlist", ["playlistId": "WL", "actions": [action]])
    }

    public func streamURL(_ videoID: String) async throws -> URL {
        let anonymous = await config(signed: false).visitorData
        var attempts: [(Profile, Bool)] = [(Self.visionOS, false)]
        if isSignedIn { attempts.append((Self.visionOS, true)) }
        attempts.append((Self.iosProducer, false))
        var firstError: Error?
        for (client, signed) in attempts {
            do {
                let visitor = signed ? await config(signed: true).visitorData : anonymous
                return try Parse.hlsURL(try await player(videoID, as: client, signed: signed, visitorData: visitor)).get()
            } catch ClientError.signedOut {
                throw ClientError.signedOut
            } catch {
                firstError = firstError ?? error
            }
        }
        throw firstError ?? ClientError.noStream
    }

    // MARK: Transport

    /// POST to the API's `{endpoint}` as the web client, signed when there's a session.
    func call(_ endpoint: String, _ body: [String: Any]) async throws -> [String: Any] {
        let config = await config(signed: isSignedIn)
        let client = Profile(name: Self.web.name, id: Self.web.id, version: config.version, userAgent: Self.safariUA)
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let request = try request(endpoint, body, client: client, hl: language, visitorData: config.visitorData,
                                  signed: isSignedIn)
        let json = try await send(request, signed: isSignedIn)
        if isSignedIn, Parse.isLoggedOut(json) { throw ClientError.signedOut }
        return json
    }

    func player(_ videoID: String, as client: Profile, signed: Bool, visitorData: String) async throws -> [String: Any] {
        // English: refusal reasons are shown as the service words them.
        let request = try request("player", ["videoId": videoID, "contentCheckOk": true, "racyCheckOk": true],
                                  client: client, hl: "en", visitorData: visitorData, signed: signed)
        return try await send(request, signed: signed)
    }

    private func request(_ endpoint: String, _ body: [String: Any], client: Profile, hl: String,
                         visitorData: String, signed: Bool) throws -> URLRequest {
        var context: [String: Any] = client.device
        context["clientName"] = client.name
        context["clientVersion"] = client.version
        context["userAgent"] = client.userAgent
        context["hl"] = hl
        context["gl"] = Locale.current.region?.identifier ?? "US"
        if !visitorData.isEmpty { context["visitorData"] = visitorData }
        var payload = body
        payload["context"] = ["client": context]

        var request = URLRequest(url: URL(string: "\(Self.origin)\(Service.apiPath)\(endpoint)?prettyPrint=false")!,
                                 timeoutInterval: 15)
        request.httpMethod = "POST"
        // Never let the service's cookies into URLSession's shared store: the jar is the only copy.
        request.httpShouldHandleCookies = false
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(String(client.id), forHTTPHeaderField: Service.clientNameHeader)
        request.setValue(client.version, forHTTPHeaderField: Service.clientVersionHeader)
        request.setValue(Self.origin, forHTTPHeaderField: "Origin")
        request.setValue(Self.origin, forHTTPHeaderField: "X-Origin")
        if !visitorData.isEmpty { request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        if signed {
            request.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
            request.setValue(try Self.authorization(cookies: jar, origin: Self.origin, at: Date()),
                             forHTTPHeaderField: "Authorization")
            request.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")
        } else {
            request.setValue(Self.consentCookie, forHTTPHeaderField: "Cookie")
        }
        return request
    }

    private func send(_ request: URLRequest, signed: Bool) async throws -> [String: Any] {
        let (data, response) = try await urlSession.data(for: request)
        let http = response as? HTTPURLResponse
        if signed, let http { merge(http) }
        if signed, http?.statusCode == 401 { throw ClientError.signedOut }
        guard http?.statusCode == 200 else { throw ClientError.http(http?.statusCode ?? 0) }
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    /// The web client's live version and a visitor ID, read from the site's page; the hard-coded version
    /// and no visitor ID when it can't be read (tried again in a minute).
    private func config(signed: Bool) async -> WebConfig {
        if let cached = signed ? signedConfig : anonymousConfig,
           Date().timeIntervalSince(cached.fetchedAt) < Self.configTTL {
            return cached
        }
        var request = URLRequest(url: URL(string: Self.origin)!, timeoutInterval: 15)
        request.httpShouldHandleCookies = false
        request.setValue(Self.safariUA, forHTTPHeaderField: "User-Agent")
        request.setValue(signed ? cookieHeader : Self.consentCookie, forHTTPHeaderField: "Cookie")
        var config = WebConfig(version: Self.web.version, visitorData: "",
                               fetchedAt: Date().addingTimeInterval(60 - Self.configTTL))
        if let (data, response) = try? await urlSession.data(for: request),
           let parsed = Parse.webConfig(String(decoding: data, as: UTF8.self)) {
            config = WebConfig(version: parsed.version, visitorData: parsed.visitorData, fetchedAt: Date())
            if signed, let http = response as? HTTPURLResponse { merge(http) }
        }
        if signed { signedConfig = config } else { anonymousConfig = config }
        return config
    }
}
