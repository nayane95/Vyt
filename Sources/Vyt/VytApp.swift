import SwiftUI
import Client

@main
struct VytApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup(id: "main") {
            RootView()
                .environment(model)
                // Room for the sidebar card (266) and a page of at least three cards across.
                .frame(minWidth: 1100, minHeight: 640)
                .modifier(WindowGlass())
                .preferredColorScheme(.dark)
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .windowResizability(.contentMinSize)
        .commands { AppCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
                .preferredColorScheme(.dark)
        }

        Window("Mini Player", id: "mini") {
            MiniPlayerView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
        .windowLevel(.floating)
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 480, height: 270)
        .windowResizability(.contentMinSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Under `swift run` there's no bundle: without this the window has no Dock icon and never comes forward.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
}

/// Where a link in the main column goes.
enum Route: Hashable {
    case watch(Item)
    case feed(Feed)
    case channel(Channel)

    init(_ item: Item) {
        self = item.kind == .video ? .watch(item) : .feed(.playlist(item.id, title: item.title))
    }
}

/// The service's own topic channels: anyone can browse them, signed in or not.
struct Topic: Hashable, Identifiable {
    let id: String
    let name: String
    let icon: String

    static let all = [
        Topic(id: "UC-9-kyTW8ZkZNDHQJ6FgpwQ", name: "Music", icon: "music.note"),
        Topic(id: "UCEgdi0XIXXZ-qJOFPf4JSKw", name: "Sports", icon: "sportscourt"),
        Topic(id: "UCYfdidRxbB8Qhf0Nx7ioOYw", name: "News", icon: "newspaper"),
        Topic(id: "UCtFRv9O2AHqOZjjynzrv-xg", name: "Learning", icon: "lightbulb"),
        Topic(id: "UCrpQ4p1Ql_hG8rKXIKM1MOQ", name: "Fashion & Beauty", icon: "sparkles"),
    ]
}

/// What the sidebar or the search field shows at the root of the main column.
enum Destination: Hashable {
    case home, subscriptions, history, watchLater, liked, playlists, downloads
    case topic(Topic)
    case channel(Channel)
    case search(String)
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        // As ytms lays it out: the sidebar a glass card inset from the window's edges, holding the window's
        // buttons; the page beside it under a bar of its own (Back; Settings and Account at the right).
        HStack(spacing: 0) {
            if model.showsSidebar {
                Sidebar(destination: $model.destination)
                    .frame(width: 250)
                    .padding([.leading, .top, .bottom], 8)
                    .layoutPriority(1)   // its width first; the page takes what's left
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            NavigationStack(path: $model.path) {
                root
                    .navigationBarBackButtonHidden()
                    .navigationDestination(for: Route.self) { route in
                        Group {
                            switch route {
                            case .watch(let item): WatchView(item: item)
                            case .feed(let feed): FeedView(feed: feed).id(feed)
                            case .channel(let channel):
                                FeedView(feed: .channel(channel.id, title: channel.name), channel: channel)
                                    .id(channel.id)
                            }
                        }
                        .navigationBarBackButtonHidden()
                    }
            }
            .topBar { TopBar() }
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipped()
        }
        .ignoresSafeArea()
        .toolbar {
            // A 1×1 item keeps the tall toolbar title bar, so the window's buttons sit down inside the sidebar card.
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                .sharedBackgroundHidden()
        }
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .overlay {
            if model.videoFullScreen {
                FullScreenPlayer().transition(.opacity)
            }
        }
        .overlay {
            if model.showsSearch {
                SearchPalette()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.videoFullScreen)
        .animation(.spring(duration: 0.3, bounce: 0.2), value: model.showsSearch)
    }

    @ViewBuilder private var root: some View {
        let destination = model.destination ?? .home
        switch destination {
        case .home:
            // Signed out, the service has no home feed: the topic channels' rows stand in for it.
            if model.isSignedIn {
                FeedView(feed: .home, hero: true).id("home-signed-in")
            } else {
                ShelvesView(topics: Topic.all, rowsPerTopic: 2).id("home")
            }
        case .subscriptions: FeedView(feed: .subscriptions).id(destination)
        case .history: FeedView(feed: .history).id(destination)
        case .watchLater: FeedView(feed: .watchLater).id(destination)
        case .liked: FeedView(feed: .liked).id(destination)
        case .playlists: FeedView(feed: .playlists).id(destination)
        case .downloads: DownloadsView()
        case .topic(let topic): ShelvesView(topics: [topic]).id(destination)
        case .channel(let channel):
            FeedView(feed: .channel(channel.id, title: channel.name), channel: channel).id(destination)
        case .search(let query): FeedView(feed: .search(query)).id(destination)
        }
    }
}

// MARK: - Sidebar

/// The system's translucent source list, as the TV app has it.
struct SignInButton: View {
    @Environment(AppModel.self) private var model
    @State private var signingIn = false

    var body: some View {
        Button { signingIn = true } label: {
            Label("Sign In", systemImage: "person.crop.circle")
        }
        .buttonStyle(PillButtonStyle(kind: .filled))
        .sheet(isPresented: $signingIn) {
            SignInView { cookies in Task { await model.signIn(cookies: cookies) } }
        }
    }
}

extension ToolbarContent {
    /// No glass of its own under the item (macOS 26 gives every toolbar item one).
    @ToolbarContentBuilder func sharedBackgroundHidden() -> some ToolbarContent {
        if #available(macOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}
