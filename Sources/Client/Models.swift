import Foundation

/// A video or a playlist, as a card in a list.
public struct Item: Identifiable, Hashable, Sendable, Codable {
    public enum Kind: String, Sendable, Codable { case video, playlist }

    public var kind: Kind
    /// The video ID, or the playlist ID (without "VL").
    public var id: String
    public var title: String
    public var channel: String
    /// "1.2M views • 3 years ago", or what a playlist says under its channel.
    public var detail: String
    /// What sits on the thumbnail: "3:55", "LIVE", "12 videos".
    public var badge: String
    public var thumbnail: URL?
    public var avatar: URL?
    public var channelID: String?
    /// How much of it the signed-in account has watched, 0...1; nil when the service doesn't say.
    public var watched: Double?

    public init(kind: Kind, id: String, title: String, channel: String = "", detail: String = "",
                badge: String = "", thumbnail: URL? = nil, avatar: URL? = nil, channelID: String? = nil,
                watched: Double? = nil) {
        self.kind = kind
        self.id = id
        self.title = title
        self.channel = channel
        self.detail = detail
        self.badge = badge
        self.thumbnail = thumbnail
        self.avatar = avatar
        self.channelID = channelID
        self.watched = watched
    }

    public var isLive: Bool { kind == .video && badge == "LIVE" }
}

public struct Page<Element: Sendable>: Sendable {
    public var items: [Element]
    /// The continuation token for the next page; nil on the last one.
    public var next: String?
    /// The filters above the list ("All", "Music", "Latest", …), on a first page that has them.
    public var chips: [Chip] = []
}

public struct Chip: Hashable, Sendable {
    public var title: String
    /// Loads the list as filtered; nil for the unfiltered list itself.
    public var token: String?
    public var selected: Bool
}

/// A list of items the service pages through: a search, or a browse page (feed, playlist, channel).
public struct Feed: Hashable, Sendable {
    public var title: String
    /// The endpoint its continuations go to as well.
    let endpoint: String
    let body: [String: String]
    /// Only a signed-in account has one.
    public var needsSignIn = false

    public static func search(_ query: String) -> Feed {
        // "EgIQAQ==" is the "Videos" filter: no shorts shelves, channels or playlists.
        Feed(title: query, endpoint: "search", body: ["query": query, "params": "EgIQAQ=="])
    }

    static func browse(_ id: String, _ title: String, params: String? = nil, signedIn: Bool = false) -> Feed {
        var body = ["browseId": id]
        body["params"] = params
        return Feed(title: title, endpoint: "browse", body: body, needsSignIn: signedIn)
    }

    public static let home = browse("FEwhat_to_watch", "Home")
    public static let subscriptions = browse("FEsubscriptions", "Subscriptions", signedIn: true)
    public static let history = browse("FEhistory", "History", signedIn: true)
    public static let watchLater = browse("VLWL", "Watch Later", signedIn: true)
    public static let liked = browse("VLLL", "Liked Videos", signedIn: true)
    public static let playlists = browse("FEplaylist_aggregation", "Playlists", signedIn: true)

    public static func playlist(_ id: String, title: String) -> Feed {
        browse(id.hasPrefix("VL") ? id : "VL" + id, title)
    }

    /// A channel's front page, as rows (`shelves`): Client's topic channels (Music, Sports, …) are these.
    public static func topic(_ id: String, title: String) -> Feed {
        browse(id, title)
    }

    /// The channel's Videos tab.
    public static func channel(_ id: String, title: String) -> Feed {
        browse(id, title, params: "EgZ2aWRlb3PyBgQKAjoA")
    }
}

/// A titled row of videos on a channel's front page.
public struct Shelf: Identifiable, Sendable {
    public var title: String
    public var items: [Item]
    public var id: String { title }
}

public struct Channel: Hashable, Sendable {
    public var id: String
    public var name: String
    public var avatar: URL?
    public var subscribers = ""
    /// In the sidebar's subscriptions: live now, or with videos not yet watched.
    public var isLive = false
    public var hasNew = false

    public init(id: String, name: String, avatar: URL? = nil, subscribers: String = "",
                isLive: Bool = false, hasNew: Bool = false) {
        self.id = id
        self.name = name
        self.avatar = avatar
        self.subscribers = subscribers
        self.isLive = isLive
        self.hasNew = hasNew
    }
}

/// The watch page's details, without the stream.
public struct WatchPage: Sendable {
    public var title: String
    public var views: String
    public var published: String
    public var description: String
    public var channel: Channel?
    public var related: [Item]
    /// The first page of comments; nil when they're off.
    public var commentsToken: String?
    public var likes: String
    public var liked: Bool
    public var subscribed: Bool
}

public struct Comment: Identifiable, Hashable, Sendable {
    public var id: String
    public var author: String
    public var avatar: URL?
    public var text: String
    public var published: String
    public var likes: String
    public var replies: String
}

/// Who's signed in, as the service's account menu shows it.
public struct AccountInfo: Hashable, Sendable {
    public var name: String
    public var handle: String
    public var photo: URL?
}

/// Messages never name the service: the app doesn't show it anywhere.
public enum ClientError: LocalizedError, Equatable {
    case http(Int)
    case unplayable(String)
    case noStream
    /// Google no longer takes the saved session: sign in again.
    case signedOut

    /// The server's own refusal reasons, which name it ("…the <name> account associated with…"), without its name.
    static func unbranded(_ reason: String) -> String {
        reason.replacingOccurrences(of: Service.selfName + " ", with: "")
            .replacingOccurrences(of: Service.selfName, with: "the service")
    }

    public var errorDescription: String? {
        switch self {
        case .http(let status): "The server answered HTTP \(status)."
        case .unplayable(let reason): "This video can't be played: \(Self.unbranded(reason))"
        case .noStream: "No playable stream was offered for this video."
        case .signedOut: "You're signed out. Sign in again."
        }
    }
}
