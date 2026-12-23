import Foundation
import Testing
@testable import Client

/// Real answers from the site (Dec 2026), saved under Fixtures.
func fixture(_ name: String) throws -> [String: Any] {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
}

@Test func searchReadsVideoRenderersAndItsContinuation() throws {
    let json = try fixture("search")
    let items = Parse.items(in: json)
    #expect(items.count == 20)
    #expect(items[0] == Item(kind: .video, id: "Myq6hZUyTLs", title: "Learn SwiftUI in 3 Minutes",
                             channel: "Flo writes Code", detail: items[0].detail, badge: "2:54",
                             thumbnail: items[0].thumbnail, avatar: items[0].avatar,
                             channelID: items[0].channelID))
    #expect(items[0].detail.contains("views"))
    #expect(items[0].thumbnail?.host() == "i.ytimg.com")
    #expect(Parse.nextToken(in: json) != nil)
}

@Test func watchedShareFromBothKindsOfCard() throws {
    #expect(Parse.items(in: try fixture("search")).compactMap(\.watched) == [0.18])
    let card: [String: Any] = ["contentId": "x", "contentType": "LOCKUP_CONTENT_TYPE_VIDEO", "contentImage": [
        "thumbnailViewModel": ["overlays": [["thumbnailBottomOverlayViewModel": ["progressBar": [
            "thumbnailOverlayProgressBarViewModel": ["startPercent": 40]]]]]]]]
    #expect(Parse.lockup(card)?.watched == 0.4)
}

@Test func upNextCardsSayWhenTheyWereUploaded() throws {
    let related = Parse.watchPage(try fixture("next")).related.filter { $0.kind == .video && !$0.isLive }
    #expect(related.first?.detail == "210M • 17y ago")
}

@Test func playlistReadsLockupsAndTheTokenBesideThem() throws {
    let json = try fixture("playlist")
    let items = Parse.items(in: json)
    #expect(items.count == 100)
    #expect(items[0].id == "fOT0BUpITw8")
    #expect(items[0].title == "BELLAKEO (Video Oficial) - Peso Pluma, Anitta")
    #expect(items[0].badge == "3:55")
    #expect(!items[0].channel.isEmpty)
    #expect(items.allSatisfy { $0.kind == .video && $0.thumbnail != nil })
    let token = try #require(Parse.nextToken(in: json))
    // The one at the end of the 100 items, not the section list's own.
    let list = try #require(Parse.dig(Parse.first("itemSectionRenderer", in: json), "contents") as? [Any])
    #expect(Parse.token(in: try #require(list.last)) == token)
}

@Test func topicChannelRows() throws {
    let shelves = Parse.shelves(in: try fixture("topic"))
    #expect(shelves.count >= 8)
    #expect(shelves.contains { $0.title == "Today's Biggest Hits" })
    #expect(shelves.allSatisfy { $0.items.count >= 2 && $0.items.allSatisfy { $0.thumbnail != nil } })
}

@Test func channelVideosTab() throws {
    let json = try fixture("channel")
    #expect(Parse.items(in: json).count == 30)
    #expect(Parse.nextToken(in: json) != nil)
}

@Test func watchPage() throws {
    let page = Parse.watchPage(try fixture("next"))
    #expect(page.title == "Rick Astley - Never Gonna Give You Up (Official Video) (4K Remaster)")
    #expect(page.views.hasSuffix("views"))
    #expect(!page.published.isEmpty)
    #expect(!page.description.isEmpty)
    #expect(page.channel?.id == "UCuAXFkgsw1L7xaCfnd5JJOw")
    #expect(page.channel?.name == "Rick Astley")
    #expect(page.channel?.subscribers.hasSuffix("subscribers") == true)
    #expect(page.related.count >= 10)
    #expect(page.related.allSatisfy { $0.id != "dQw4w9WgXcQ" || $0.kind == .playlist })
    #expect(page.commentsToken?.isEmpty == false)
    #expect(page.likes == "19M")
    #expect(!page.liked)
    #expect(!page.subscribed)
}

@Test func cardsCarryTheChannelsAvatarAndID() throws {
    let video = try #require(Parse.items(in: try fixture("search")).first)
    #expect(video.avatar?.host() == "yt3.ggpht.com")
    #expect(video.channelID?.hasPrefix("UC") == true)
    let lockup = try #require(Parse.items(in: try fixture("playlist")).first)
    #expect(lockup.avatar?.host() == "yt3.ggpht.com")
    #expect(lockup.channelID?.hasPrefix("UC") == true)
}

@Test func chipsThatLoadSomething() throws {
    let chips = Parse.chips(in: try fixture("channel"))
    #expect(chips.map(\.title) == ["Latest", "Popular", "Oldest"])
    #expect(chips.allSatisfy { $0.token != nil })
    #expect(chips.first?.selected == true)
    // The watch page's "Transcript" chip runs a command, not a list.
    #expect(Parse.chips(in: try fixture("next")).isEmpty)
}

@Test func sidebarSubscriptions() {
    func entry(_ id: String, _ title: String, style: String = "", live: Bool = false) -> [String: Any] {
        ["guideEntryRenderer": ["navigationEndpoint": ["browseEndpoint": ["browseId": id]],
                                "formattedTitle": ["simpleText": title], "presentationStyle": style,
                                "badges": ["liveBroadcasting": live],
                                "thumbnail": ["thumbnails": [["url": "https://yt3.ggpht.com/\(id)"]]]]]
    }
    let guide: [String: Any] = ["items": [["guideSubscriptionsSectionRenderer": ["items": [
        entry("UC1", "One", live: true),
        ["guideCollapsibleEntryRenderer": ["expandableItems": [entry("UC2", "Two", style: "GUIDE_ENTRY_PRESENTATION_STYLE_NEW_CONTENT"),
                                                               entry("FEchannels", "All subscriptions")]]],
    ]]]]]
    let channels = Parse.subscriptions(guide)
    #expect(channels.map(\.id) == ["UC1", "UC2"])
    #expect(channels[0].isLive && !channels[0].hasNew)
    #expect(channels[1].hasNew && !channels[1].isLive)
}

@Test func commentsFromFrameworkUpdates() throws {
    let page = Parse.comments(try fixture("comments"))
    #expect(page.items.count == 20)
    #expect(page.items[0].author == "@LK-ht7qz")
    #expect(page.items[0].text == "Let’s put the meme aside, this is actually a banging song.")
    #expect(page.items[0].likes == "225K")
    #expect(page.next != nil)
}

@Test func playerAnswerGivesHLSOrTheReason() throws {
    #expect(try Parse.hlsURL(["playabilityStatus": ["status": "OK"],
                              "streamingData": ["hlsManifestUrl": "https://m.example/x.m3u8"]]).get()
            == URL(string: "https://m.example/x.m3u8"))
    #expect(throws: ClientError.unplayable("Private video")) {
        try Parse.hlsURL(["playabilityStatus": ["status": "LOGIN_REQUIRED", "reason": "Private video"]]).get()
    }
    #expect(throws: ClientError.noStream) { try Parse.hlsURL(["playabilityStatus": ["status": "OK"]]).get() }
}

@Test func sessionSigningAndSignOutDetection() throws {
    let jar = Client.parseCookies("SID=x; SAPISID=abc/def; HSID=y")
    #expect(jar.map(\.name) == ["SID", "SAPISID", "HSID"])
    #expect(try Client.authorization(cookies: jar, origin: Service.origin,
                                      at: Date(timeIntervalSince1970: 1_700_000_000))
            == "SAPISIDHASH 1700000000_747622f274182ecf105054645d6a0093199ab03d")
    #expect(throws: ClientError.signedOut) {
        try Client.authorization(cookies: [("SID", "x")], origin: "o", at: Date())
    }
    #expect(Parse.isLoggedOut(["responseContext": ["serviceTrackingParams": [
        ["params": [["key": "logged_in", "value": "0"]]]]]]))
    // The fixtures were fetched anonymously, so they read as no one.
    #expect(Parse.isLoggedOut(try fixture("search")))
}

@Test func searchSuggestions() {
    let answer = #"["swift ui",["swiftui","swiftui tutorial"],[],{"google:suggestsubtypes":[[512]]}]"#
    #expect(Parse.suggestions(Data(answer.utf8)) == ["swiftui", "swiftui tutorial"])
    #expect(Parse.suggestions(Data("<html>".utf8)).isEmpty)
}

@Test func pageConfigAndAccountMenu() {
    let config = Parse.webConfig(#"ytcfg.set({"INNERTUBE_CLIENT_VERSION":"2.2026","VISITOR_DATA":"Cgt4"})"#)
    #expect(config?.version == "2.2026")
    #expect(config?.visitorData == "Cgt4")
    #expect(Parse.webConfig("<html>") == nil)
    let account = Parse.account(["actions": [["openPopupAction": ["popup": ["multiPageMenuRenderer": [
        "header": ["activeAccountHeaderRenderer": [
            "accountName": ["simpleText": "Ada"], "channelHandle": ["simpleText": "@ada"],
            "accountPhoto": ["thumbnails": [["url": "https://yt3.ggpht.com/a"]]]]]]]]]]])
    #expect(account == AccountInfo(name: "Ada", handle: "@ada", photo: URL(string: "https://yt3.ggpht.com/a")))
}

/// Hits the service: `VYT_LIVE=1 swift test`.
@Test(.enabled(if: ProcessInfo.processInfo.environment["VYT_LIVE"] != nil))
func live() async throws {
    let client = Client()
    #expect(try await !client.suggestions(for: "swift ui").isEmpty)
    let rows = try await client.shelves(.topic("UC-9-kyTW8ZkZNDHQJ6FgpwQ", title: "Music"))
    #expect(rows.count >= 3)
    let first = try await client.page(.search("swiftui tutorial"))
    #expect(!first.items.isEmpty)
    let second = try await client.page(.search("swiftui tutorial"), continuation: try #require(first.next))
    #expect(!second.items.isEmpty)
    let watch = try await client.watch(try #require(first.items.first).id)
    #expect(!watch.related.isEmpty)
    let comments = try await client.comments(try #require(watch.commentsToken))
    #expect(!comments.items.isEmpty)
    let url = try await client.streamURL(try #require(first.items.first).id)
    #expect(url.host()?.hasSuffix("googlevideo.com") == true)
}

