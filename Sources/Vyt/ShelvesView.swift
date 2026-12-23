import SwiftUI
import Client

/// Rows of videos from topic channels under a hero carousel, the way the TV app lays out its pages.
struct ShelvesView: View {
    let topics: [Topic]
    /// How many of each topic's rows to show; nil for all.
    var rowsPerTopic: Int?
    @Environment(AppModel.self) private var model
    @AppStorage(Pref.heroBanners) private var heroBanners = true
    @State private var rows: [Row] = []
    @State private var loaded = false
    @State private var error: String?

    struct Row: Identifiable {
        let caption: String
        let shelf: Shelf
        var id: String { caption + "/" + shelf.title }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                // The first video of each row: a mix of every topic on Home.
                let hero = rows.compactMap { $0.shelf.items.first { $0.kind == .video && !$0.isLive } }.prefix(6)
                if heroBanners, !hero.isEmpty {
                    HeroCarousel(items: Array(hero))
                }
                ForEach(rows) { row in
                    ShelfRow(caption: topics.count > 1 ? row.caption : nil, title: row.shelf.title, items: row.shelf.items)
                }
            }
            .padding(.bottom, 40)
        }
        .ignoresSafeArea(edges: heroBanners ? .top : [])
        .pageBackground()
        .overlay {
            if !loaded {
                ProgressView()
            } else if rows.isEmpty {
                ContentUnavailableView("Couldn't load this page", systemImage: "wifi.exclamationmark",
                                       description: Text(error ?? "There was nothing to show."))
            }
        }
        // Cleared here, not in load(), which also runs on the way back from a video.
        .onChange(of: model.reloads) {
            rows = []
            loaded = false
            error = nil
        }
        .task(id: model.reloads) { await load() }
    }

    /// Every topic at once; rows keep the topics' order.
    private func load() async {
        let client = model.client
        var byTopic: [Int: [Shelf]] = [:]
        var lastError: Error?
        await withTaskGroup(of: (Int, Result<[Shelf], Error>).self) { group in
            for (i, topic) in topics.enumerated() {
                group.addTask {
                    do { return (i, .success(try await client.shelves(.topic(topic.id, title: topic.name)))) } catch {
                        return (i, .failure(error))
                    }
                }
            }
            for await (i, result) in group {
                switch result {
                case .success(let shelves): byTopic[i] = shelves
                case .failure(let failure): lastError = failure
                }
            }
        }
        guard !Task.isCancelled else { return }
        rows = topics.indices.flatMap { i in
            let shelves = byTopic[i] ?? []
            return (rowsPerTopic.map { Array(shelves.prefix($0)) } ?? shelves).map { Row(caption: topics[i].name, shelf: $0) }
        }
        if rows.isEmpty, let lastError { error = await model.handle(lastError) }
        loaded = true
    }
}

/// A titled row that scrolls sideways.
struct ShelfRow: View {
    var caption: String?
    let title: String
    let items: [Item]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                if let caption {
                    Text(caption.uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .kerning(0.5)
                        .foregroundStyle(Theme.secondary)
                }
                Text(title).font(.system(size: 21, weight: .bold)).lineLimit(1)
            }
            .padding(.horizontal, Theme.margin)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 22) {
                    ForEach(items) { item in
                        NavigationLink(value: Route(item)) { ItemCard(item: item).frame(width: 300) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 16)
            }
            .scrollClipDisabled()
        }
    }
}

/// The big picture at the top of a page: one video at a time, moving on every 8 seconds.
struct HeroCarousel: View {
    let items: [Item]
    @Environment(AppModel.self) private var model
    @State private var index = 0
    @State private var width: CGFloat = 1100

    /// A 2.2:1 banner for the page's width, between 420 and 640 points tall.
    private var height: CGFloat { min(max(width / 2.2, 420), 640) }

    var body: some View {
        let item = items[min(index, items.count - 1)]
        ZStack(alignment: .bottomLeading) {
            // Fades out rather than into a colour: the page under it is see-through.
            HeroImage(item: item)
                .id(item.id)
                .transition(.opacity)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.45), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .leading, endPoint: .center)

            VStack(alignment: .leading, spacing: 12) {
                if !item.channel.isEmpty {
                    Text(item.channel.uppercased())
                        .font(.system(size: 12, weight: .semibold))
                        .kerning(0.6)
                        .foregroundStyle(Theme.secondary)
                }
                Text(item.title)
                    .font(.system(size: 38, weight: .bold))
                    .lineLimit(2)
                    .frame(maxWidth: 640, alignment: .leading)
                    .shadow(color: .black.opacity(0.4), radius: 10)
                if !item.detail.isEmpty {
                    Text(item.detail).font(.system(size: 14)).foregroundStyle(Theme.secondary)
                }
                HStack(spacing: 12) {
                    NavigationLink(value: Route.watch(item)) {
                        Label("Play", systemImage: "play.fill").padding(.horizontal, 10)
                    }
                    .buttonStyle(PillButtonStyle(kind: .filled))
                    if model.isSignedIn {
                        Button {
                            Task { try? await model.client.setInWatchLater(item.id, true) }
                        } label: {
                            Label("Watch Later", systemImage: "plus")
                        }
                        .buttonStyle(PillButtonStyle(kind: .quiet))
                    }
                    Spacer()
                    if items.count > 1 {
                        HStack(spacing: 7) {
                            ForEach(items.indices, id: \.self) { i in
                                Button("Show \(i + 1) of \(items.count)") { withAnimation(.easeInOut(duration: 0.6)) { index = i } }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(Dot(selected: i == index))
                            }
                        }
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .task(id: index) {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.8)) { index = (index + 1) % items.count }
        }
    }

    private struct Dot: ButtonStyle {
        let selected: Bool
        func makeBody(configuration: Configuration) -> some View {
            Capsule()
                .fill(.white.opacity(selected ? 0.9 : 0.35))
                .frame(width: selected ? 22 : 8, height: 8)
                .contentShape(.rect.inset(by: -4))
                .animation(.snappy, value: selected)
        }
    }
}

/// The video's largest picture (`maxresdefault`), its listed thumbnail where it has none.
struct HeroImage: View {
    let item: Item

    var body: some View {
        // The picture fills whatever size the banner is, never sets it: a fill-scaled image is as wide as its
        // aspect needs, and pushed the banner's text and buttons out past the page's edges.
        Color.clear
            .overlay {
                AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(item.id)/maxresdefault.jpg")) { phase in
                    switch phase {
                    case .success(let image): image.resizable().aspectRatio(contentMode: .fill)
                    case .failure:
                        AsyncImage(url: item.thumbnail) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: {
                            Theme.background
                        }
                    default: Theme.background
                    }
                }
            }
            .clipped()
        .accessibilityHidden(true)
    }
}
