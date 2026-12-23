import AVKit
import SwiftUI
import Client

/// The video, its details and comments, with Autoplay and related videos in a column beside them.
struct WatchView: View {
    @State private var item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var page: WatchPage?
    @State private var pageError: String?
    @State private var comments: [Comment] = []
    @State private var commentsNext: String?
    @State private var showsFullDescription = false
    @State private var liked = false
    @State private var subscribed = false
    @State private var saved = false
    /// Counting down to it over the finished video.
    @State private var upNext: Item?
    @AppStorage(Pref.upNextColumn) private var showsUpNext = true
    @AppStorage(Pref.autoplay) private var autoplay = true
    @AppStorage(Pref.autoplayCountdown) private var countdown = 5
    @AppStorage(Pref.showDescription) private var showsDescription = true
    @AppStorage(Pref.showComments) private var showsComments = true

    init(item: Item) {
        _item = State(initialValue: item)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlayerSurface(item: item)
                        .overlay {
                            if let upNext {
                                UpNextOverlay(next: upNext, seconds: countdown) {
                                    item = upNext
                                    self.upNext = nil
                                } cancel: {
                                    self.upNext = nil
                                }
                                .transition(.opacity)
                            }
                        }
                        .animation(.easeInOut(duration: 0.3), value: upNext)
                    titleRow
                    divider
                    if let page {
                        channelRow(page)
                        if showsDescription { description(page) }
                        if showsComments {
                            divider
                            commentsSection
                        }
                    } else if let pageError {
                        Text(pageError).foregroundStyle(Theme.secondary)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 16)
                .padding(.leading, Theme.margin)
                .padding(.trailing, showsUpNext ? 0 : Theme.margin)
            }
            .scrollIndicators(.never)

            if showsUpNext {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Up Next").font(.system(size: 20, weight: .bold))

                    LazyVStack(alignment: .leading, spacing: 24) {
                        ForEach(page?.related ?? []) { related in
                            NavigationLink(value: Route(related)) {
                                RelatedCard(item: related, isNext: autoplay && related.id == nextVideo?.id)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 16)
                .padding(.trailing, Theme.margin)
            }
            .frame(width: 330)
            .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showsUpNext)
        .pageBackground()
        .playerKeys()
        .task(id: item.id) { await model.play(item) }
        .task(id: item.id) { await loadPage() }
        .onChange(of: model.finishedID) { _, finished in
            guard finished == item.id, autoplay, let nextVideo else { return }
            if countdown == 0 {
                item = nextVideo
                return
            }
            if model.videoFullScreen { model.setVideoFullScreen(false) }
            upNext = nextVideo
        }
        .onDisappear { model.left(item) }
    }

    /// What autoplay plays next: the first related video.
    private var nextVideo: Item? {
        page?.related.first { $0.kind == .video && !$0.isLive }
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    // MARK: Title and actions

    private var titleRow: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(page?.title ?? item.title)
                    .font(.system(size: 20, weight: .semibold))
                    .textSelection(.enabled)
                Text([page?.views ?? "", page?.published ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 13.5))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 12)
            HStack(spacing: 18) {
                actionButton(saved ? "Saved" : "Save", saved ? "checkmark.rectangle.stack" : "rectangle.stack.badge.plus",
                             tint: .white) {
                    await toggle($saved) { try await model.client.setInWatchLater(item.id, $0) }
                }
                .disabled(!model.isSignedIn)
                .help(model.isSignedIn ? "Save to Watch Later" : "Sign in to save")
                downloadButton
                actionButton("Mini Player", "rectangle.on.rectangle", iconOnly: true) { openWindow(id: "mini") }
                    .help("Mini Player" + (model.shortcuts.shortcut(for: .miniPlayer).map { " (\($0.display))" } ?? ""))
                actionButton(page?.likes.isEmpty == false ? page!.likes : "Like", liked ? "heart.fill" : "heart",
                             tint: liked ? Theme.like : .white) {
                    await toggle($liked) { try await model.client.setLiked(item.id, $0) }
                }
                .disabled(!model.isSignedIn)
                .help(model.isSignedIn ? (liked ? "Remove like" : "Like") : "Sign in to like")
            }
        }
    }

    private func actionButton(_ title: String, _ icon: String, tint: Color = .white, iconOnly: Bool = false,
                              action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Label(title, systemImage: icon)
                .labelStyle(ActionLabelStyle(iconOnly: iconOnly, tint: tint))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var downloadButton: some View {
        let downloads = model.downloads
        if !item.isLive {
            if downloads.localURL(item.id) != nil {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.secondary).help("Available offline")
            } else if let progress = downloads.progress[item.id] {
                ProgressView(value: progress).progressViewStyle(.circular).controlSize(.small).help("Downloading")
            } else {
                actionButton("Download", "arrow.down.circle", iconOnly: true) {
                    await downloads.start(item, client: model.client)
                }
                .help("Download")
            }
        }
    }

    /// Flip `state` at once and send it; put it back if the service refuses.
    private func toggle(_ state: Binding<Bool>, _ send: (Bool) async throws -> Void) async {
        state.wrappedValue.toggle()
        do {
            try await send(state.wrappedValue)
        } catch {
            state.wrappedValue.toggle()
            _ = await model.handle(error)
        }
    }

    // MARK: Channel and description

    @ViewBuilder private func channelRow(_ page: WatchPage) -> some View {
        if let channel = page.channel {
            HStack(spacing: 14) {
                NavigationLink(value: Route.channel(channel)) {
                    HStack(spacing: 14) {
                        Avatar(url: channel.avatar, size: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(channel.name).font(.system(size: 15, weight: .semibold))
                            Text(channel.subscribers).font(.system(size: 12.5)).foregroundStyle(Theme.secondary)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Open channel")
                Spacer()
                if model.isSignedIn {
                    Button(subscribed ? "Subscribed" : "Subscribe") {
                        Task {
                            await toggle($subscribed) { try await model.client.setSubscribed(channel.id, $0) }
                            await model.refreshSubscriptions()
                        }
                    }
                    .buttonStyle(PillButtonStyle(kind: subscribed ? .quiet : .filled))
                }
            }
        }
    }

    @ViewBuilder private func description(_ page: WatchPage) -> some View {
        if !page.description.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(page.description)
                    .font(.system(size: 14))
                    .lineSpacing(5)
                    .lineLimit(showsFullDescription ? nil : 3)
                    .textSelection(.enabled)
                if page.description.count > 200 || page.description.filter({ $0 == "\n" }).count > 2 {
                    Button(showsFullDescription ? "SHOW LESS" : "SHOW MORE") { showsFullDescription.toggle() }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Comments

    @ViewBuilder private var commentsSection: some View {
        if page?.commentsToken != nil {
            Text("Comments").font(.system(size: 17, weight: .semibold))
            LazyVStack(alignment: .leading, spacing: 26) {
                ForEach(comments) { CommentRow(comment: $0) }
                if let commentsNext {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                        .task(id: commentsNext) { await loadComments(commentsNext) }
                }
            }
        }
    }

    private func loadPage() async {
        page = nil
        pageError = nil
        upNext = nil
        comments = []
        commentsNext = nil
        showsFullDescription = false
        saved = false
        do {
            let page = try await model.client.watch(item.id)
            self.page = page
            liked = page.liked
            subscribed = page.subscribed
            commentsNext = page.commentsToken
        } catch {
            guard !Task.isCancelled, !error.isCancellation else { return }
            pageError = await model.handle(error)
        }
    }

    private func loadComments(_ token: String) async {
        do {
            let page = try await model.client.comments(token)
            let seen = Set(comments.map(\.id))
            comments += page.items.filter { !seen.contains($0.id) }
            commentsNext = page.items.isEmpty ? nil : page.next
        } catch {
            commentsNext = nil
        }
    }
}

/// An icon with its text beside it, the icon tinted.
struct ActionLabelStyle: LabelStyle {
    var iconOnly = false
    var tint: Color = .white

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon.foregroundStyle(tint).font(.system(size: 16, weight: .medium))
            if !iconOnly {
                configuration.title.font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint == .white ? .white : tint)
            }
        }
        .frame(minHeight: 32)
        .contentShape(.rect)
    }
}

struct RelatedCard: View {
    let item: Item
    /// Autoplay's next video: marked on its picture.
    var isNext = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Thumbnail(item: item)
                .overlay(alignment: .topLeading) {
                    if isNext {
                        Label("Next", systemImage: "infinity")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .glass(in: Capsule())
                            .padding(8)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(.spring(duration: 0.3), value: isNext)
                .hoverLift()
            Text(item.title)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 8) {
                if item.avatar != nil { Avatar(url: item.avatar, size: 22) }
                Text(item.channel).lineLimit(1)
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.secondary)
            // "210M • 17y ago": how often it was watched and when it was uploaded.
            if !item.detail.isEmpty {
                Text(item.detail).lineLimit(1).font(.system(size: 12)).foregroundStyle(Theme.secondary)
            }
        }
        .contentShape(.rect)
    }
}

struct CommentRow: View {
    let comment: Comment

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Avatar(url: comment.avatar, size: 44)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(comment.author).font(.system(size: 14, weight: .semibold))
                    Text(comment.published).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
                Text(comment.text).font(.system(size: 13.5)).lineSpacing(5).textSelection(.enabled)
                HStack(spacing: 22) {
                    if !comment.likes.isEmpty {
                        Label(comment.likes, systemImage: "heart").foregroundStyle(Theme.secondary)
                    }
                    if !comment.replies.isEmpty {
                        Label("\(comment.replies) replies", systemImage: "bubble.left").foregroundStyle(Theme.secondary)
                    }
                }
                .font(.system(size: 12.5, weight: .medium))
            }
        }
    }
}
