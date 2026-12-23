import AVKit
import Security
import SwiftUI
import Client

/// The app's state: the account, what's playing, and downloads.
@Observable @MainActor
final class AppModel {
    let client = Client()
    let downloads = Downloads()
    let updater = Updater()
    let shortcuts = ShortcutStore()
    let watchProgress = WatchProgress()

    // MARK: Navigation (here, so menu commands and shortcuts can drive it)

    /// A new page starts with nothing pushed on it.
    var destination: Destination? = (StartPage(rawValue: UserDefaults.standard.string(forKey: Pref.startPage) ?? "")
        ?? .home).destination {
        didSet { if destination != oldValue { path = NavigationPath() } }
    }
    var path = NavigationPath()
    var showsSearch = false
    /// Goes up to make the page load again.
    private(set) var reloads = 0
    var showsSidebar = true
    private(set) var recentSearches = UserDefaults.standard.stringArray(forKey: Pref.recentSearches) ?? []

    func search(_ query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        if Pref.bool(Pref.searchHistory) {
            recentSearches = Array(([query] + recentSearches.filter { $0.caseInsensitiveCompare(query) != .orderedSame })
                .prefix(12))
            UserDefaults.standard.set(recentSearches, forKey: Pref.recentSearches)
        }
        destination = .search(query)
    }

    func forgetSearch(_ query: String?) {
        recentSearches = query.map { query in recentSearches.filter { $0 != query } } ?? []
        UserDefaults.standard.set(recentSearches, forKey: Pref.recentSearches)
    }

    func open(_ route: Route) {
        path.append(route)
    }

    private(set) var isSignedIn = false
    private(set) var account: AccountInfo?
    private(set) var subscriptions: [Channel] = []

    /// One player for the whole app, so the mini player shows what the watch page plays.
    private(set) var player: AVPlayer?
    private(set) var nowPlaying: Item?
    private(set) var playError: String?
    var miniPlayerOpen = false
    /// The video that last played to its end, for autoplay to move on from.
    private(set) var finishedID: String?
    /// The heights (shorter side) the stream offers, highest first; empty for a downloaded file.
    private(set) var qualities: [Int] = []
    /// The height playing now, as the stream adapts.
    private(set) var playingHeight: Int?
    /// The highest quality to play, kept for every video; nil lets the stream choose (Auto).
    var quality = UserDefaults.standard.object(forKey: "quality") as? Int {
        didSet {
            UserDefaults.standard.set(quality, forKey: "quality")
            applyQuality()
        }
    }
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    var volume: Float = 1 {
        didSet { player?.volume = volume }
    }
    var isMuted = false {
        didSet { player?.isMuted = isMuted }
    }
    /// Playback speed for every video; pitch stays natural.
    var speed: Float = 1 {
        didSet {
            player?.defaultRate = speed
            if let player, player.rate != 0 { player.rate = speed }
        }
    }
    static let speeds: [Float] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]

    func changeSpeed(by steps: Int) {
        let index = Self.speeds.firstIndex(of: speed) ?? Self.speeds.firstIndex(of: 1)!
        speed = Self.speeds[min(max(index + steps, 0), Self.speeds.count - 1)]
    }

    /// The player's clock, for the controls: read twice a second.
    private(set) var currentTime: Double = 0
    /// NaN until the stream says; infinite when live.
    private(set) var duration: Double = .nan
    private(set) var isPlaying = false
    /// Where the last recorded progress was: every 5 seconds is enough for the thumbnails' bars.
    @ObservationIgnored private var recordedTime: Double = 0
    @ObservationIgnored private var timeObserver: (player: AVPlayer, token: Any)?
    /// Picture in Picture, run from the watch page's video layer.
    @ObservationIgnored var pictureInPicture: AVPictureInPictureController?
    var isPictureInPictureActive = false
    /// The running controller's delegate: the controller holds it weakly, and its page may be gone.
    @ObservationIgnored var pictureInPictureDelegate: AnyObject?
    /// The video fills the whole window (and the window the screen).
    var videoFullScreen = false
    /// Counts player keys pressed, so the controls show what each one did.
    var playerKeyPresses = 0

    init() {
        Pref.register()
        Task { await updater.checkDaily() }
        if let cookies = Keychain.session {
            Task { await useSession(cookies) }
        }
    }

    // MARK: Account

    func signIn(cookies: String) async {
        Keychain.session = cookies
        await useSession(cookies)
    }

    func signOut() async {
        Keychain.session = nil
        await client.signOut()
        isSignedIn = false
        account = nil
        subscriptions = []
    }

    private func useSession(_ cookies: String) async {
        // Every cookie Google rotates in is saved at once, so the saved copy never goes stale.
        await client.signIn(cookies: cookies) { Keychain.session = $0 }
        isSignedIn = true
        do {
            account = try await client.account()
            subscriptions = try await client.subscriptions()
        } catch ClientError.signedOut {
            await signOut()
        } catch {}
    }

    func refreshSubscriptions() async {
        if let fresh = try? await client.subscriptions() { subscriptions = fresh }
    }

    /// Anything a signed request threw: a session Google no longer takes signs the app out.
    func handle(_ error: Error) async -> String {
        if case ClientError.signedOut = error, isSignedIn { await signOut() }
        return error.localizedDescription
    }

    // MARK: Playback

    func play(_ item: Item) async {
        guard nowPlaying?.id != item.id || (player == nil && playError == nil) else { return }
        // Picture in Picture shows the old player; a new video plays on its own page.
        if isPictureInPictureActive {
            pictureInPicture?.stopPictureInPicture()
            isPictureInPictureActive = false
            pictureInPictureDelegate = nil
        }
        player?.pause()
        nowPlaying = item
        player = nil
        playError = nil
        do {
            let url: URL
            if let local = downloads.localURL(item.id) {
                url = local
            } else {
                url = try await client.streamURL(item.id)
            }
            let asset = AVURLAsset(url: url)
            var resume: Double?
            if !item.isLive, let watched = watched(item) {
                let duration = try? await asset.load(.duration).seconds
                resume = WatchProgress.resumePoint(watched, of: duration ?? .nan)
            }
            guard !Task.isCancelled, nowPlaying?.id == item.id else { return }
            let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
            player.volume = volume
            player.isMuted = isMuted
            player.defaultRate = speed
            self.player = player
            qualities = []
            applyQuality()
            observeClock(of: player)
            if let resume { seek(to: resume) }
            Task { await loadQualities(of: asset, for: item.id) }
            if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
            endObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.watchProgress.record(item.id, at: 1, of: 1)
                    self?.finishedID = item.id
                }
            }
            player.play()
        } catch {
            if nowPlaying?.id == item.id, !error.isCancellation { playError = await handle(error) }
        }
    }

    /// Leaving a watch page stops its video, unless the mini player or Picture in Picture is showing it.
    func left(_ item: Item) {
        guard nowPlaying?.id == item.id, !miniPlayerOpen, !isPictureInPictureActive else { return }
        player?.pause()
    }

    /// How much of `item` was watched: here if it played here, else what the service says.
    func watched(_ item: Item) -> Double? { watchProgress.fractions[item.id] ?? item.watched }

    // MARK: Shortcuts

    /// What a shortcut or its menu item does. `openWindow` opens the mini player.
    func perform(_ action: ShortcutAction, openWindow: OpenWindowAction) {
        switch action {
        case .search: showsSearch.toggle()
        case .back: if !path.isEmpty { path.removeLast() }
        case .reload: reload()
        case .goHome: destination = .home
        case .goSubscriptions: destination = .subscriptions
        case .goWatchLater: destination = .watchLater
        case .goLiked: destination = .liked
        case .goHistory: destination = .history
        case .goDownloads: destination = .downloads
        case .playPause: togglePlay()
        case .seekBack: skip(by: -10)
        case .seekForward: skip(by: 10)
        case .volumeUp: isMuted = false; volume = min(volume + 0.1, 1)
        case .volumeDown: volume = max(volume - 0.1, 0)
        case .mute: isMuted.toggle()
        case .faster: changeSpeed(by: 1)
        case .slower: changeSpeed(by: -1)
        case .fullScreen: setVideoFullScreen(!videoFullScreen)
        case .pictureInPicture: togglePictureInPicture()
        case .miniPlayer: openWindow(id: "mini")
        case .download:
            if let nowPlaying { Task { await downloads.start(nowPlaying, client: client) } }
        }
    }

    /// Whether `action` can run now: playback needs a video.
    func canPerform(_ action: ShortcutAction) -> Bool {
        switch action.group {
        case .navigation:
            switch action {
            case .back: !path.isEmpty
            case .reload: canReload
            default: true
            }
        case .playback: player != nil
        case .window: action == .miniPlayer || player != nil
        }
    }

    // MARK: Controls

    /// The sidebar's pages load from the service, all but Downloads. A page opened from one is loaded as it opens.
    var canReload: Bool { path.isEmpty && destination != .downloads }

    func reload() { reloads += 1 }

    func toggleSidebar() {
        withAnimation(.spring(duration: 0.4, bounce: 0.15)) { showsSidebar.toggle() }
    }

    func togglePlay() {
        guard let player else { return }
        if player.timeControlStatus == .paused {
            // At the end, play from the start again.
            if duration.isFinite, currentTime >= duration - 0.5 { seek(to: 0) }
            player.play()
        } else {
            player.pause()
        }
        tick()
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        let upper = duration.isFinite ? duration : seconds
        let target = min(max(seconds, 0), upper)
        currentTime = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(by seconds: Double) { seek(to: currentTime + seconds) }

    func togglePictureInPicture() {
        guard let pictureInPicture else { return }
        if pictureInPicture.isPictureInPictureActive {
            pictureInPicture.stopPictureInPicture()
        } else {
            if videoFullScreen { setVideoFullScreen(false) }
            pictureInPicture.startPictureInPicture()
        }
    }

    /// The video over the whole window, and the window over the whole screen.
    func setVideoFullScreen(_ on: Bool) {
        videoFullScreen = on
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true })
            ?? NSApp.mainWindow else { return }
        if window.styleMask.contains(.fullScreen) != on { window.toggleFullScreen(nil) }
    }

    /// The HLS variants' heights. The shorter side, so a portrait video's 720p is 720 too.
    private func loadQualities(of asset: AVURLAsset, for id: String) async {
        guard let variants = try? await asset.load(.variants), nowPlaying?.id == id else { return }
        let heights = variants.compactMap { $0.videoAttributes?.presentationSize }
            .map { Int(min($0.width, $0.height)) }
            .filter { $0 > 0 }
        qualities = Array(Set(heights)).sorted(by: >)
    }

    /// AVPlayer can't be told one quality, only the most it may use: the stream still adapts below it.
    /// The cap is square so a portrait video's own 720p fits under 720p too.
    private func applyQuality() {
        guard let item = player?.currentItem else { return }
        if let quality {
            let side = (CGFloat(quality) * 16 / 9).rounded(.up) + 1
            item.preferredMaximumResolution = CGSize(width: side, height: side)
        } else {
            item.preferredMaximumResolution = .zero
        }
    }

    private func observeClock(of player: AVPlayer) {
        if let timeObserver { timeObserver.player.removeTimeObserver(timeObserver.token) }
        currentTime = 0
        recordedTime = 0
        duration = .nan
        let token = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
                                                   queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timeObserver = (player, token)
    }

    private func tick() {
        guard let player else { return }
        currentTime = player.currentTime().seconds.isFinite ? player.currentTime().seconds : 0
        duration = player.currentItem?.duration.seconds ?? .nan
        isPlaying = player.timeControlStatus != .paused
        if let nowPlaying, !nowPlaying.isLive, abs(currentTime - recordedTime) >= 5 {
            recordedTime = currentTime
            watchProgress.record(nowPlaying.id, at: currentTime, of: duration)
        }
        let size = player.currentItem?.presentationSize ?? .zero
        playingHeight = size == .zero ? nil : Int(min(size.width, size.height))
    }
}

/// The session's cookies, one generic-password item for this app.
enum Keychain {
    private static let service = Bundle.main.bundleIdentifier ?? "local.vyt"
    private static var item: [String: Any] { [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: service,
        kSecAttrAccount as String: "session",
    ] }

    nonisolated static var session: String? {
        get {
            var query = item
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            SecItemDelete(item as CFDictionary)
            guard let newValue else { return }
            var add = item
            add[kSecValueData as String] = Data(newValue.utf8)
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}
