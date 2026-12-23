import AppKit
import SwiftUI

/// Every setting's `UserDefaults` key and its default. Views read them with `@AppStorage(Pref.x)`; the model
/// reads `Pref.bool(_:)` and friends, which fall back to the same defaults.
enum Pref {
    // General
    static let startPage = "startPage"
    static let heroBanners = "heroBanners"
    static let hoverAnimation = "hoverAnimation"
    static let liquidGlass = "liquidGlass"
    static let checkForUpdates = "checkForUpdates"
    // Sidebar
    static let sidebarExplore = "sidebarExplore"
    static let sidebarLibrary = "sidebarLibrary"
    static let sidebarSubscriptions = "sidebarSubscriptions"
    static let sidebarSubscriptionCount = "sidebarSubscriptionCount"
    // Watch page
    static let upNextColumn = "upNextColumn"
    static let autoplay = "autoplay"
    static let autoplayCountdown = "autoplayCountdown"
    static let showDescription = "showDescription"
    static let showComments = "showComments"
    // Player
    static let controlsHideDelay = "controlsHideDelay"
    static let showQualityButton = "showQualityButton"
    static let showAirPlayButton = "showAirPlayButton"
    static let showPictureInPictureButton = "showPictureInPictureButton"
    static let showSpeedButton = "showSpeedButton"
    // Search
    static let searchSuggestions = "searchSuggestions"
    static let searchVideoPreviews = "searchVideoPreviews"
    static let searchHistory = "searchHistory"
    static let recentSearches = "recentSearches"

    static var defaults: [String: Any] { [
        startPage: StartPage.home.rawValue,
        heroBanners: true,
        hoverAnimation: true,
        liquidGlass: true,
        checkForUpdates: true,
        sidebarExplore: true,
        sidebarLibrary: true,
        sidebarSubscriptions: true,
        sidebarSubscriptionCount: 8,
        upNextColumn: true,
        autoplay: true,
        autoplayCountdown: 5,
        showDescription: true,
        showComments: true,
        controlsHideDelay: 2.5,
        showQualityButton: true,
        showAirPlayButton: true,
        showPictureInPictureButton: true,
        showSpeedButton: true,
        searchSuggestions: true,
        searchVideoPreviews: true,
        searchHistory: true,
    ] }

    /// So `@AppStorage` and `UserDefaults` agree on values never set.
    static func register() { UserDefaults.standard.register(defaults: defaults) }

    static func bool(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
    static func int(_ key: String) -> Int { UserDefaults.standard.integer(forKey: key) }
    static func double(_ key: String) -> Double { UserDefaults.standard.double(forKey: key) }
}

/// Where the app opens.
enum StartPage: String, CaseIterable, Identifiable {
    case home, subscriptions, watchLater, music, sports, news, learning

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .subscriptions: "Subscriptions"
        case .watchLater: "Watch Later"
        case .music: "Music"
        case .sports: "Sports"
        case .news: "News"
        case .learning: "Learning"
        }
    }

    var destination: Destination {
        switch self {
        case .home: .home
        case .subscriptions: .subscriptions
        case .watchLater: .watchLater
        case .music: .topic(Topic.all[0])
        case .sports: .topic(Topic.all[1])
        case .news: .topic(Topic.all[2])
        case .learning: .topic(Topic.all[3])
        }
    }
}

// MARK: - Shortcuts

/// Everything a shortcut can do. The menus list them; Settings › Shortcuts records them.
enum ShortcutAction: String, CaseIterable, Identifiable, Codable {
    case search, back, reload
    case goHome, goSubscriptions, goWatchLater, goLiked, goHistory, goDownloads
    case playPause, seekBack, seekForward, volumeUp, volumeDown, mute, faster, slower
    case fullScreen, pictureInPicture, miniPlayer, download

    var id: String { rawValue }

    var title: String {
        switch self {
        case .search: "Search"
        case .back: "Back"
        case .reload: "Reload Page"
        case .goHome: "Home"
        case .goSubscriptions: "Subscriptions"
        case .goWatchLater: "Watch Later"
        case .goLiked: "Liked Videos"
        case .goHistory: "History"
        case .goDownloads: "Downloads"
        case .playPause: "Play / Pause"
        case .seekBack: "Back 10 Seconds"
        case .seekForward: "Forward 10 Seconds"
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .mute: "Mute"
        case .faster: "Faster"
        case .slower: "Slower"
        case .fullScreen: "Full Screen Video"
        case .pictureInPicture: "Picture in Picture"
        case .miniPlayer: "Mini Player"
        case .download: "Download Video"
        }
    }

    var icon: String {
        switch self {
        case .search: "magnifyingglass"
        case .back: "chevron.left"
        case .reload: "arrow.clockwise"
        case .goHome: "house"
        case .goSubscriptions: "play.square.stack"
        case .goWatchLater: "clock"
        case .goLiked: "heart"
        case .goHistory: "clock.arrow.circlepath"
        case .goDownloads: "arrow.down.circle"
        case .playPause: "playpause"
        case .seekBack: "gobackward.10"
        case .seekForward: "goforward.10"
        case .volumeUp: "speaker.plus"
        case .volumeDown: "speaker.minus"
        case .mute: "speaker.slash"
        case .faster: "hare"
        case .slower: "tortoise"
        case .fullScreen: "arrow.up.left.and.arrow.down.right"
        case .pictureInPicture: "pip.enter"
        case .miniPlayer: "rectangle.on.rectangle"
        case .download: "arrow.down.circle"
        }
    }

    enum Group: String, CaseIterable { case navigation = "Navigation", playback = "Playback", window = "Video" }

    var group: Group {
        switch self {
        case .search, .back, .reload, .goHome, .goSubscriptions, .goWatchLater, .goLiked, .goHistory,
             .goDownloads: .navigation
        case .playPause, .seekBack, .seekForward, .volumeUp, .volumeDown, .mute, .faster, .slower: .playback
        case .fullScreen, .pictureInPicture, .miniPlayer, .download: .window
        }
    }

    /// Each needs ⌘, ⌥ or ⌃: a bare key would fire while typing in a text field.
    var defaultShortcut: Shortcut? {
        switch self {
        case .search: Shortcut("k", [.command])
        case .back: Shortcut("[", [.command])
        case .reload: Shortcut("r", [.command])
        case .goHome: Shortcut("1", [.command])
        case .goSubscriptions: Shortcut("2", [.command])
        case .goWatchLater: Shortcut("3", [.command])
        case .goLiked: Shortcut("4", [.command])
        case .goHistory: Shortcut("5", [.command])
        case .goDownloads: Shortcut("6", [.command])
        case .playPause: Shortcut("p", [.command])
        case .seekBack: Shortcut(Shortcut.left, [.command, .option])
        case .seekForward: Shortcut(Shortcut.right, [.command, .option])
        case .volumeUp: Shortcut(Shortcut.up, [.command, .option])
        case .volumeDown: Shortcut(Shortcut.down, [.command, .option])
        case .mute: Shortcut("0", [.command, .option])
        case .faster: Shortcut(".", [.command, .shift])
        case .slower: Shortcut(",", [.command, .shift])
        case .fullScreen: Shortcut("f", [.command, .shift])
        case .pictureInPicture: Shortcut("p", [.command, .option])
        case .miniPlayer: Shortcut("m", [.command, .option])
        case .download: Shortcut("d", [.command, .shift])
        }
    }
}

/// A key with its modifiers, as stored: the key is a lowercased character or one of the named keys below.
struct Shortcut: Codable, Hashable {
    static let left = "left", right = "right", up = "up", down = "down", space = "space", `return` = "return"

    var key: String
    var modifiers: Int

    init(_ key: String, _ modifiers: EventModifiers) {
        self.key = key
        self.modifiers = modifiers.rawValue
    }

    var eventModifiers: EventModifiers { EventModifiers(rawValue: modifiers) }

    var keyEquivalent: KeyEquivalent {
        switch key {
        case Self.left: .leftArrow
        case Self.right: .rightArrow
        case Self.up: .upArrow
        case Self.down: .downArrow
        case Self.space: .space
        case Self.return: .return
        default: KeyEquivalent(Character(key))
        }
    }

    var keyboardShortcut: KeyboardShortcut { KeyboardShortcut(keyEquivalent, modifiers: eventModifiers) }

    /// "⌥⌘←", in the order macOS menus write them.
    var display: String {
        let m = eventModifiers
        let symbols = (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "")
            + (m.contains(.shift) ? "⇧" : "") + (m.contains(.command) ? "⌘" : "")
        let keyName = switch key {
        case Self.left: "←"
        case Self.right: "→"
        case Self.up: "↑"
        case Self.down: "↓"
        case Self.space: "Space"
        case Self.return: "↩"
        default: key.uppercased()
        }
        return symbols + keyName
    }

    /// The shortcut a key press makes, or why it can't be one.
    static func from(_ event: NSEvent) -> Result<Shortcut, RecordingProblem> {
        var modifiers: EventModifiers = []
        let flags = event.modifierFlags
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        guard let key = key(of: event) else { return .failure(.unsupportedKey) }
        guard !modifiers.isDisjoint(with: [.command, .option, .control]) else { return .failure(.needsModifier) }
        return .success(Shortcut(key, modifiers))
    }

    /// The key itself, without ⌘, ⌥ and ⌃ (Shift still makes "," a "<").
    static func key(of event: NSEvent) -> String? {
        let named: [UInt16: String] = [123: left, 124: right, 126: up, 125: down, 49: space, 36: `return`]
        return named[event.keyCode] ?? event.charactersIgnoringModifiers?.lowercased().first.map(String.init)
    }

    enum RecordingProblem: Error {
        case needsModifier, unsupportedKey

        var message: String {
            switch self {
            case .needsModifier: "Hold ⌘, ⌥ or ⌃ too, so it won't fire while you type."
            case .unsupportedKey: "That key can't be used."
            }
        }
    }
}

/// The user's shortcuts, saved as JSON: a recorded shortcut, or none for an action they cleared.
@Observable @MainActor
final class ShortcutStore {
    private static let key = "shortcuts"
    /// Only what differs from the defaults; `.some(nil)` is a cleared shortcut.
    private var overrides: [ShortcutAction: Shortcut?]

    init() {
        let saved = (UserDefaults.standard.data(forKey: Self.key))
            .flatMap { try? JSONDecoder().decode([String: Shortcut?].self, from: $0) } ?? [:]
        overrides = Dictionary(uniqueKeysWithValues: saved.compactMap { key, value in
            ShortcutAction(rawValue: key).map { ($0, value) }
        })
    }

    func shortcut(for action: ShortcutAction) -> Shortcut? {
        if let override = overrides[action] { return override }
        return action.defaultShortcut
    }

    /// The other action already on `shortcut`, if any.
    func conflict(with shortcut: Shortcut, for action: ShortcutAction) -> ShortcutAction? {
        ShortcutAction.allCases.first { $0 != action && self.shortcut(for: $0) == shortcut }
    }

    /// Sets `shortcut` (nil clears it), taking it away from any action that had it.
    func set(_ shortcut: Shortcut?, for action: ShortcutAction) {
        if let shortcut, let other = conflict(with: shortcut, for: action) { overrides[other] = .some(nil) }
        overrides[action] = shortcut == action.defaultShortcut ? nil : .some(shortcut)
        save()
    }

    var isCustomized: Bool { !overrides.isEmpty }

    func resetAll() {
        overrides = [:]
        save()
    }

    private func save() {
        let encodable = Dictionary(uniqueKeysWithValues: overrides.map { ($0.key.rawValue, $0.value) })
        UserDefaults.standard.set(try? JSONEncoder().encode(encodable), forKey: Self.key)
    }
}
