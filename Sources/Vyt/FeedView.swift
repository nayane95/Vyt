import SwiftUI
import Client

/// A grid of videos and playlists with its filter chips, loading the next page as its end scrolls into view.
struct FeedView: View {
    let feed: Feed
    /// Set for a channel's page: its header.
    var channel: Channel?
    /// The first videos as a hero carousel above the grid (Home).
    var hero = false
    @Environment(AppModel.self) private var model
    @AppStorage(Pref.heroBanners) private var heroBanners = true
    @State private var items: [Item] = []
    @State private var chips: [Chip] = []
    @State private var next: String?
    @State private var loaded = false
    @State private var error: String?

    private static let heroCount = 5

    private var heroItems: [Item] {
        hero && heroBanners ? Array(items.filter { $0.kind == .video }.prefix(Self.heroCount)) : []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !heroItems.isEmpty {
                    HeroCarousel(items: heroItems)
                } else {
                    header.padding(.horizontal, Theme.margin).padding(.top, 8)
                }
                if !chips.isEmpty { chipBar }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 22, alignment: .top)],
                          alignment: .leading, spacing: 32) {
                    let shown = Set(heroItems.map(\.id))
                    ForEach(items.filter { !shown.contains($0.id) }) { item in
                        NavigationLink(value: Route(item)) { ItemCard(item: item) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Theme.margin)
                if let next {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding()
                        .task(id: next) { await load(from: next) }
                }
            }
            .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: heroItems.isEmpty ? [] : .top)
        .pageBackground()
        .overlay { emptyState }
        .task(id: [model.isSignedIn ? 1 : 0, model.reloads]) {
            items = []
            chips = []
            next = nil
            loaded = false
            await load(from: nil)
        }
    }

    @ViewBuilder private var header: some View {
        if let channel {
            HStack(spacing: 18) {
                Avatar(url: channel.avatar, size: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(channel.name).font(.system(size: 30, weight: .bold))
                    if !channel.subscribers.isEmpty {
                        Text(channel.subscribers).foregroundStyle(Theme.secondary)
                    }
                }
            }
        } else {
            Text(feed.title).font(.system(size: 30, weight: .bold)).lineLimit(1)
        }
    }

    private var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(chips, id: \.title) { chip in
                    Button(chip.title) { Task { await select(chip) } }
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 16)
                        .frame(height: 32)
                        .foregroundStyle(chip.selected ? .black : .white)
                        .background { if chip.selected { Capsule().fill(.white) } }
                        .glass(in: Capsule(), interactive: true)
                        .contentShape(.capsule)
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(chip.selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, Theme.margin)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder private var emptyState: some View {
        if !loaded {
            ProgressView()
        } else if items.isEmpty {
            if feed.needsSignIn, !model.isSignedIn {
                ContentUnavailableView {
                    Label("Sign in to see \(feed.title)", systemImage: "person.crop.circle")
                } actions: {
                    SignInButton()
                }
            } else if feed == .home, error == nil {
                // An account with its watch history off gets no home feed: the topic rows instead.
                ShelvesView(topics: Topic.all, rowsPerTopic: 2)
            } else if let error {
                ContentUnavailableView("Couldn't load \(feed.title)", systemImage: "wifi.exclamationmark",
                                       description: Text(error))
            } else {
                ContentUnavailableView("Nothing here yet", systemImage: "play.rectangle")
            }
        }
    }

    private func select(_ chip: Chip) async {
        guard !chip.selected else { return }
        for i in chips.indices { chips[i].selected = chips[i].title == chip.title }
        items = []
        next = nil
        loaded = false
        await load(from: chip.token, keepChips: true)
    }

    /// `token` nil: the feed's first page. A reload cancels the load before it, which then changes nothing.
    private func load(from token: String?, keepChips: Bool = false) async {
        if feed.needsSignIn, !model.isSignedIn {
            loaded = true
            return
        }
        do {
            let page = try await model.client.page(feed, continuation: token)
            guard !Task.isCancelled else { return }
            if !keepChips, !page.chips.isEmpty { chips = page.chips }
            let seen = Set(items.map(\.id))
            items += page.items.filter { !seen.contains($0.id) }
            // A page with nothing new would ask for the same again, forever.
            next = page.items.isEmpty ? nil : page.next
            error = nil
        } catch {
            guard !Task.isCancelled, !error.isCancellation else { return }
            next = nil
            self.error = await model.handle(error)
        }
        loaded = true
    }
}

extension Error {
    var isCancellation: Bool {
        self is CancellationError || (self as? URLError)?.code == .cancelled
    }
}

/// A landscape poster with its title and channel under it, as the TV app's rows show them.
struct ItemCard: View {
    let item: Item
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Thumbnail(item: item).hoverLift()
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text([item.channel, item.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
        }
        .contentShape(.rect)
        .contextMenu {
            if item.kind == .video, !item.isLive {
                Button("Download", systemImage: "arrow.down.circle") {
                    Task { await model.downloads.start(item, client: model.client) }
                }
                if model.isSignedIn {
                    Button("Save to Watch Later", systemImage: "clock") {
                        Task { try? await model.client.setInWatchLater(item.id, true) }
                    }
                }
            }
            Button("Copy Link", systemImage: "link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.link.absoluteString, forType: .string)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct Thumbnail: View {
    let item: Item
    var cornerRadius: CGFloat = 12
    @Environment(AppModel.self) private var model

    var body: some View {
        AsyncImage(url: item.thumbnail) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            Rectangle().fill(Theme.surface)
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .overlay(alignment: .bottom) {
            if item.kind == .video, !item.isLive, let watched = model.watched(item), watched > 0 {
                Rectangle().fill(.white.opacity(0.3))
                    .overlay {
                        Rectangle().fill(Theme.live).scaleEffect(x: watched, anchor: .leading)
                    }
                    .frame(height: 4)
                    .accessibilityElement()
                    .accessibilityLabel("\(Int((watched * 100).rounded()))% watched")
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius))
        .overlay(alignment: .bottomTrailing) {
            if !item.badge.isEmpty {
                HStack(spacing: 4) {
                    if item.isLive { Image(systemName: "dot.radiowaves.left.and.right") }
                    if item.kind == .playlist { Image(systemName: "list.bullet") }
                    Text(item.badge)
                }
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(item.isLive ? AnyShapeStyle(Theme.live) : AnyShapeStyle(.ultraThinMaterial),
                            in: .rect(cornerRadius: 5))
                .foregroundStyle(.white)
                .padding(8)
            }
        }
    }
}

extension Item {
    var link: URL {
        URL(string: kind == .video ? "\(Service.origin)/watch?v=\(id)"
            : "\(Service.origin)/playlist?list=\(id)")!
    }
}

struct DownloadsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let downloads = model.downloads
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Downloads").font(.system(size: 30, weight: .bold)).padding(.bottom, 8)
                ForEach(downloads.entries) { entry in
                    HStack(spacing: 16) {
                        NavigationLink(value: Route.watch(entry.item)) {
                            HStack(spacing: 16) {
                                Thumbnail(item: entry.item, cornerRadius: 10).frame(width: 180)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(entry.item.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                                    Text(entry.item.channel).font(.system(size: 12.5)).foregroundStyle(Theme.secondary)
                                    if let progress = downloads.progress[entry.id] {
                                        ProgressView(value: progress).frame(maxWidth: 240)
                                    } else if let error = entry.error {
                                        Text(error).foregroundStyle(Theme.live).font(.callout)
                                    } else if entry.done {
                                        Label("Available offline", systemImage: "checkmark.circle.fill")
                                            .foregroundStyle(Theme.secondary).font(.callout)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(!entry.done)
                        if entry.error != nil {
                            Button("Retry") { Task { await downloads.start(entry.item, client: model.client) } }
                                .buttonStyle(PillButtonStyle())
                        }
                        Button(downloads.progress[entry.id] == nil ? "Delete" : "Cancel", systemImage: "trash") {
                            downloads.cancel(entry.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.secondary)
                    }
                    .padding(12)
                    .background(Theme.surface, in: .rect(cornerRadius: 14))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, 16)
        }
        .pageBackground()
        .overlay {
            if downloads.entries.isEmpty {
                ContentUnavailableView("No downloads", systemImage: "arrow.down.circle",
                                       description: Text("Right-click a video and choose Download to watch it offline."))
            }
        }
    }
}
