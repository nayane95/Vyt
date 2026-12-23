import Foundation

/// Reading InnerTube's answers. The service's web client sends lists as `videoRenderer`s (search, feeds) or
/// `lockupViewModel`s (playlists, channels, related videos, as of Dec 2026), so both are read everywhere.
enum Parse {
    static let videoKeys = ["videoRenderer", "gridVideoRenderer", "playlistVideoRenderer", "compactVideoRenderer"]
    static let playlistKeys = ["playlistRenderer", "gridPlaylistRenderer"]
    static let continuationKeys = ["continuationItemRenderer", "continuationItemViewModel"]

    // MARK: Lists

    /// Every video and playlist under `json`, in order, each once.
    static func items(in json: Any) -> [Item] {
        var found: [Item] = []
        var seen = Set<String>()
        walk(json) { dict in
            guard let item = item(dict), seen.insert(item.id).inserted else { return true }
            found.append(item)
            return false
        }
        return found
    }

    /// The list's continuation: the one beside its items, else the one beside their section (search's).
    static func nextToken(in json: Any) -> String? {
        var best: (rank: Int, token: String)?
        func visit(_ node: Any) {
            if let list = node as? [Any] {
                if let last = list.last as? [String: Any],
                   let cont = continuationKeys.lazy.compactMap({ last[$0] }).first,
                   let token = token(in: cont) {
                    let dicts = list.compactMap { $0 as? [String: Any] }
                    let rank = dicts.contains { item($0) != nil || $0["richItemRenderer"] != nil } ? 2
                        : dicts.contains { $0["itemSectionRenderer"] != nil } ? 1 : 0
                    if rank > 0, rank >= (best?.rank ?? 0) { best = (rank, token) }
                }
                list.forEach(visit)
            } else if let dict = node as? [String: Any] {
                dict.values.forEach(visit)
            }
        }
        visit(json)
        return best?.token
    }

    /// A front page's rows, each with at least two cards. Untitled rows and duplicate titles are left out.
    static func shelves(in json: Any) -> [Shelf] {
        var shelves: [Shelf] = []
        walk(json) { dict in
            guard let shelf = (dict["richShelfRenderer"] ?? dict["shelfRenderer"]) as? [String: Any] else { return true }
            let title = text(shelf["title"])
            let items = items(in: shelf["contents"] ?? shelf["content"] ?? [])
            if !title.isEmpty, items.count >= 2, !shelves.contains(where: { $0.title == title }) {
                shelves.append(Shelf(title: title, items: items))
            }
            return false
        }
        return shelves
    }

    /// The list's filters: the classic `chipCloudChipRenderer` (home, search) or `chipViewModel` (channels).
    /// Only those that load something (a continuation), and the selected one.
    static func chips(in json: Any) -> [Chip] {
        var chips: [Chip] = []
        walk(json) { dict in
            if let c = dict["chipCloudChipRenderer"] as? [String: Any] {
                chips.append(Chip(title: text(c["text"]), token: c["navigationEndpoint"].flatMap(token(in:)),
                                  selected: c["isSelected"] as? Bool ?? false))
            } else if let c = dict["chipViewModel"] as? [String: Any] {
                chips.append(Chip(title: c["text"] as? String ?? "", token: c["tapCommand"].flatMap(token(in:)),
                                  selected: c["selected"] as? Bool ?? false))
            } else {
                return true
            }
            return false
        }
        chips = chips.filter { !$0.title.isEmpty && ($0.token != nil || $0.selected) }
        return chips.count > 1 ? chips : []
    }

    static func item(_ dict: [String: Any]) -> Item? {
        if let r = videoKeys.lazy.compactMap({ dict[$0] as? [String: Any] }).first { return video(r) }
        if let r = playlistKeys.lazy.compactMap({ dict[$0] as? [String: Any] }).first { return playlist(r) }
        if let r = dict["lockupViewModel"] as? [String: Any] { return lockup(r) }
        return nil
    }

    static func video(_ r: [String: Any]) -> Item? {
        guard let id = r["videoId"] as? String else { return nil }
        var badge = text(r["lengthText"])
        if badge.isEmpty, let overlay = first("thumbnailOverlayTimeStatusRenderer", in: r["thumbnailOverlays"] ?? []) {
            badge = text((overlay as? [String: Any])?["text"])
        }
        let detail = r["videoInfo"] != nil ? text(r["videoInfo"])
            : [text(r["shortViewCountText"] ?? r["viewCountText"]), text(r["publishedTimeText"])]
                .filter { !$0.isEmpty }.joined(separator: " • ")
        return Item(kind: .video, id: id, title: text(r["title"]),
                    channel: text(r["ownerText"] ?? r["longBylineText"] ?? r["shortBylineText"]),
                    detail: detail, badge: badge.uppercased() == "LIVE" ? "LIVE" : badge,
                    thumbnail: lastURL(dig(r, "thumbnail", "thumbnails")),
                    avatar: lastURL(dig(r, "channelThumbnailSupportedRenderers", "channelThumbnailWithLinkRenderer",
                                        "thumbnail", "thumbnails")),
                    channelID: first("browseId", in: r["ownerText"] ?? r["longBylineText"] ?? r["shortBylineText"] ?? [:])
                        as? String,
                    watched: watched(dig(first("thumbnailOverlayResumePlaybackRenderer", in: r["thumbnailOverlays"] ?? []),
                                         "percentDurationWatched")))
    }

    static func playlist(_ r: [String: Any]) -> Item? {
        guard let id = r["playlistId"] as? String else { return nil }
        var badge = text(r["videoCountText"] ?? r["videoCountShortText"])
        if badge.isEmpty, let count = r["videoCount"] as? String { badge = "\(count) videos" }
        let thumbs = dig(r, "thumbnail", "thumbnails") ?? (dig(r, "thumbnails") as? [Any])?.first.flatMap {
            dig($0, "thumbnails")
        }
        return Item(kind: .playlist, id: id, title: text(r["title"]),
                    channel: text(r["shortBylineText"] ?? r["longBylineText"]), badge: badge,
                    thumbnail: lastURL(thumbs))
    }

    static func lockup(_ r: [String: Any]) -> Item? {
        guard let id = r["contentId"] as? String else { return nil }
        let kind: Item.Kind
        switch r["contentType"] as? String {
        case "LOCKUP_CONTENT_TYPE_VIDEO": kind = .video
        case "LOCKUP_CONTENT_TYPE_PLAYLIST", "LOCKUP_CONTENT_TYPE_PODCAST", "LOCKUP_CONTENT_TYPE_STATION": kind = .playlist
        default: return nil
        }
        let meta = dig(r, "metadata", "lockupMetadataViewModel")
        let rows = (dig(meta, "metadata", "contentMetadataViewModel", "metadataRows") as? [[String: Any]] ?? [])
            .map { ($0["metadataParts"] as? [Any] ?? []).map { dig($0, "text", "content") as? String ?? "" } }
        let image = first("thumbnailViewModel", in: r["contentImage"] ?? [:])
        let badge = (first("thumbnailBadgeViewModel", in: r["contentImage"] ?? [:]) as? [String: Any])?["text"]
        return Item(kind: kind, id: id, title: dig(meta, "title", "content") as? String ?? "",
                    channel: rows.first?.first ?? "",
                    detail: rows.dropFirst().joined().filter { !$0.isEmpty }.joined(separator: " • "),
                    badge: badge as? String ?? "",
                    thumbnail: lastURL(dig(image, "image", "sources")),
                    avatar: lastURL(dig(first("avatarViewModel", in: dig(meta, "image") ?? [:]), "image", "sources")),
                    channelID: first("browseId", in: dig(meta, "metadata") ?? [:]) as? String,
                    watched: watched(dig(first("thumbnailOverlayProgressBarViewModel", in: r["contentImage"] ?? [:]),
                                         "startPercent")))
    }

    /// A thumbnail's red bar, 0 to 100, as a fraction; nil for an empty one.
    static func watched(_ percent: Any?) -> Double? {
        guard let percent = percent as? Int, percent > 0 else { return nil }
        return min(Double(percent) / 100, 1)
    }

    // MARK: Watch page

    static func watchPage(_ json: [String: Any]) -> WatchPage {
        let watch = dig(json, "contents", "twoColumnWatchNextResults") ?? [:]
        let primary = first("videoPrimaryInfoRenderer", in: watch)
        let secondary = first("videoSecondaryInfoRenderer", in: watch)
        let owner = dig(secondary, "owner", "videoOwnerRenderer")
        let channel = (first("browseId", in: dig(owner, "title") ?? [:]) as? String).map {
            Channel(id: $0, name: text(dig(owner, "title")), avatar: lastURL(dig(owner, "thumbnail", "thumbnails")),
                    subscribers: text(dig(owner, "subscriberCountText")))
        }
        var commentsToken: String?
        walk(watch) { dict in
            guard let section = dict["itemSectionRenderer"] as? [String: Any],
                  section["sectionIdentifier"] as? String == "comment-item-section" else { return true }
            commentsToken = token(in: section)
            return false
        }
        return WatchPage(
            title: text(dig(primary, "title")),
            views: text(dig(primary, "viewCount", "videoViewCountRenderer", "viewCount")),
            published: text(dig(primary, "dateText")),
            description: dig(secondary, "attributedDescription", "content") as? String
                ?? text(dig(secondary, "description")),
            channel: channel,
            related: items(in: dig(watch, "secondaryResults") ?? []),
            commentsToken: commentsToken,
            likes: dig(first("segmentedLikeDislikeButtonViewModel", in: primary ?? [:]), "likeButtonViewModel",
                       "likeButtonViewModel", "toggleButtonViewModel", "toggleButtonViewModel",
                       "defaultButtonViewModel", "buttonViewModel", "title") as? String ?? "",
            liked: dig(first("likeStatusEntity", in: primary ?? [:]), "likeStatus") as? String == "LIKE",
            subscribed: dig(secondary, "subscribeButton", "subscribeButtonRenderer", "subscribed") as? Bool
                ?? (dig(first("subscriptionStateEntity", in: json), "subscribed") as? Bool ?? false)
        )
    }

    // MARK: Comments

    /// A page of top-level comments (from `frameworkUpdates`, where the service keeps their text now) and the
    /// token for the next.
    // shortcut: replies aren't loaded (only counted); add their `commentRepliesRenderer` continuation when wanted.
    static func comments(_ json: [String: Any]) -> Page<Comment> {
        let mutations = dig(json, "frameworkUpdates", "entityBatchUpdate", "mutations") as? [Any] ?? []
        let comments: [Comment] = mutations.compactMap { mutation in
            guard let c = dig(mutation, "payload", "commentEntityPayload"),
                  let id = dig(c, "properties", "commentId") as? String,
                  (dig(c, "properties", "replyLevel") as? Int ?? 0) == 0 else { return nil }
            return Comment(id: id,
                           author: dig(c, "author", "displayName") as? String ?? "",
                           avatar: (dig(c, "author", "avatarThumbnailUrl") as? String).flatMap(URL.init(string:)),
                           text: dig(c, "properties", "content", "content") as? String ?? "",
                           published: dig(c, "properties", "publishedTime") as? String ?? "",
                           likes: dig(c, "toolbar", "likeCountNotliked") as? String ?? "",
                           replies: dig(c, "toolbar", "replyCount") as? String ?? "")
        }
        var next: String?
        for endpoint in json["onResponseReceivedEndpoints"] as? [Any] ?? [] {
            let items = (dig(endpoint, "reloadContinuationItemsCommand", "continuationItems")
                ?? dig(endpoint, "appendContinuationItemsAction", "continuationItems")) as? [Any]
            if let last = items?.last as? [String: Any], let cont = last["continuationItemRenderer"] {
                next = token(in: cont) ?? next
            }
        }
        return Page(items: comments, next: next)
    }

    /// The channels in the sidebar's Subscriptions (the `guide` endpoint), as the service orders them.
    static func subscriptions(_ json: [String: Any]) -> [Channel] {
        guard let section = first("guideSubscriptionsSectionRenderer", in: json) else { return [] }
        var channels: [Channel] = []
        walk(section) { dict in
            guard let entry = dict["guideEntryRenderer"] as? [String: Any] else { return true }
            if let id = dig(entry, "navigationEndpoint", "browseEndpoint", "browseId") as? String, id.hasPrefix("UC") {
                channels.append(Channel(
                    id: id, name: text(entry["formattedTitle"]).isEmpty ? (entry["title"] as? String ?? "")
                        : text(entry["formattedTitle"]),
                    avatar: lastURL(dig(entry, "thumbnail", "thumbnails")),
                    isLive: dig(entry, "badges", "liveBroadcasting") as? Bool ?? false,
                    hasNew: (entry["presentationStyle"] as? String ?? "").contains("NEW_CONTENT")))
            }
            return false
        }
        return channels
    }

    /// `["query", ["suggestion", …], …]`.
    static func suggestions(_ data: Data) -> [String] {
        guard let answer = try? JSONSerialization.jsonObject(with: data) as? [Any], answer.count > 1 else { return [] }
        return answer[1] as? [String] ?? []
    }

    // MARK: Player, page config, account

    static func hlsURL(_ player: [String: Any]) -> Result<URL, ClientError> {
        let playability = player["playabilityStatus"] as? [String: Any]
        guard playability?["status"] as? String == "OK" else {
            return .failure(.unplayable(playability?["reason"] as? String ?? "unknown reason"))
        }
        guard let url = (dig(player, "streamingData", "hlsManifestUrl") as? String).flatMap(URL.init(string:)) else {
            return .failure(.noStream)
        }
        return .success(url)
    }

    /// `INNERTUBE_CLIENT_VERSION` and `VISITOR_DATA` from the site's page's `ytcfg`.
    static func webConfig(_ html: String) -> (version: String, visitorData: String)? {
        func value(_ key: String) -> String? {
            guard let start = html.range(of: "\"\(key)\":\"") else { return nil }
            let rest = html[start.upperBound...]
            return rest.firstIndex(of: "\"").map { String(rest[..<$0]) }
        }
        guard let version = value("INNERTUBE_CLIENT_VERSION") else { return nil }
        return (version, value("VISITOR_DATA") ?? "")
    }

    static func account(_ json: [String: Any]) -> AccountInfo? {
        guard let header = first("activeAccountHeaderRenderer", in: json) else { return nil }
        return AccountInfo(name: text(dig(header, "accountName")), handle: text(dig(header, "channelHandle")),
                           photo: lastURL(dig(header, "accountPhoto", "thumbnails")))
    }

    /// A signed request answered as no one: Google no longer takes the session.
    static func isLoggedOut(_ json: [String: Any]) -> Bool {
        let services = dig(json, "responseContext", "serviceTrackingParams") as? [Any] ?? []
        return services.contains { service in
            (dig(service, "params") as? [[String: Any]] ?? []).contains {
                $0["key"] as? String == "logged_in" && $0["value"] as? String == "0"
            }
        }
    }

    // MARK: Helpers

    /// Depth first, arrays in order; `visit` returns false to skip a dictionary's children.
    static func walk(_ node: Any, _ visit: ([String: Any]) -> Bool) {
        if let list = node as? [Any] {
            for element in list { walk(element, visit) }
        } else if let dict = node as? [String: Any], visit(dict) {
            for value in dict.values { walk(value, visit) }
        }
    }

    static func first(_ key: String, in node: Any) -> Any? {
        var found: Any?
        walk(node) { dict in
            guard found == nil else { return false }
            found = dict[key]
            return found == nil
        }
        return found
    }

    static func dig(_ node: Any?, _ path: String...) -> Any? {
        path.reduce(node) { ($0 as? [String: Any])?[$1] }
    }

    /// The first `continuationCommand.token` under `node`.
    static func token(in node: Any) -> String? {
        var token: String?
        walk(node) { dict in
            guard token == nil else { return false }
            token = dig(dict, "continuationCommand", "token") as? String
            return token == nil
        }
        return token
    }

    static func lastURL(_ thumbnails: Any?) -> URL? {
        guard let url = ((thumbnails as? [Any])?.last as? [String: Any])?["url"] as? String else { return nil }
        return URL(string: url.hasPrefix("//") ? "https:" + url : url)
    }
}

/// InnerTube's text: `{simpleText}` or `{runs: [{text}]}`.
func text(_ node: Any?) -> String {
    guard let dict = node as? [String: Any] else { return "" }
    if let simple = dict["simpleText"] as? String { return simple }
    return (dict["runs"] as? [[String: Any]])?.compactMap { $0["text"] as? String }.joined() ?? ""
}
