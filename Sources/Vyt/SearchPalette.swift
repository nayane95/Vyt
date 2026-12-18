import SwiftUI
import Client

/// ⌘K: a Spotlight-style panel over the window. As you type it shows the service's suggestions (your words dimmed,
/// the rest bright), the first videos for what you've typed, and pages to go to; with nothing typed, your recent
/// searches and the topics. ↑↓ move, ⇥ completes a suggestion, ↩ opens, esc closes.
struct SearchPalette: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @AppStorage(Pref.searchSuggestions) private var showsSuggestions = true
    @AppStorage(Pref.searchVideoPreviews) private var showsVideos = true
    @AppStorage(Pref.searchHistory) private var keepsHistory = true
    @State private var query = ""
    @State private var suggestions: [String] = []
    @State private var videos: [Item] = []
    @State private var loadingVideos = false
    @State private var selection = 0
    @FocusState private var focused: Bool

    enum Row: Hashable, Identifiable {
        case search(String), recent(String), suggestion(String), video(Item), go(ShortcutAction)

        var id: String {
            switch self {
            case .search(let q): "search/" + q
            case .recent(let q): "recent/" + q
            case .suggestion(let q): "suggestion/" + q
            case .video(let item): "video/" + item.id
            case .go(let action): "go/" + action.rawValue
            }
        }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    private static let pages: [ShortcutAction] = [.goHome, .goSubscriptions, .goWatchLater, .goLiked, .goHistory,
                                                  .goDownloads]

    private var sections: [(title: String?, rows: [Row])] {
        if trimmed.isEmpty {
            return [
                ("Recent", keepsHistory ? model.recentSearches.prefix(6).map(Row.recent) : []),
                ("Go to", Self.pages.map(Row.go)),
            ].filter { !$0.rows.isEmpty }
        }
        let typed = trimmed.lowercased()
        let pages = Self.pages.filter { $0.title.lowercased().contains(typed) }.map(Row.go)
        return [
            (nil, [Row.search(trimmed)]),
            ("Suggestions", showsSuggestions
                ? suggestions.filter { $0.lowercased() != typed }.prefix(6).map(Row.suggestion) : []),
            ("Videos", showsVideos ? videos.prefix(4).map(Row.video) : []),
            ("Go to", pages),
        ].filter { !$0.rows.isEmpty }
    }

    private var rows: [Row] { sections.flatMap(\.rows) }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture { close() }
            panel
                .padding(.top, 90)
                .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.97)))
        }
        .task(id: trimmed) { await loadSuggestions() }
        .task(id: trimmed) { await loadVideos() }
        .onChange(of: trimmed) { selection = 0 }
    }

    private var panel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .medium)).foregroundStyle(Theme.secondary)
                TextField("Search videos", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 21, weight: .regular))
                    .focused($focused)
                    .onSubmit { activate(at: selection) }
                    .onKeyPress(.downArrow) { move(1); return .handled }
                    .onKeyPress(.upArrow) { move(-1); return .handled }
                    .onKeyPress(.tab) { complete(); return .handled }
                    .onKeyPress(.escape) { close(); return .handled }
                if loadingVideos { ProgressView().controlSize(.small) }
                KeyHint("esc")
            }
            .padding(.horizontal, 20)
            .frame(height: 62)

            if !rows.isEmpty {
                Divider().overlay(Theme.hairline)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            if trimmed.isEmpty { topics }
                            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                                if let title = section.title { header(title) }
                                ForEach(section.rows) { row in
                                    rowView(row).id(row.id)
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: 460)
                    .onChange(of: selection) { _, index in
                        if rows.indices.contains(index) {
                            withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(rows[index].id) }
                        }
                    }
                }
            }

            Divider().overlay(Theme.hairline)
            HStack(spacing: 16) {
                hint(["↑", "↓"], "move")
                hint(["⇥"], "complete")
                hint(["↩"], "open")
                Spacer()
                if let shortcut = model.shortcuts.shortcut(for: .search) {
                    Text("\(shortcut.display) to close").font(.system(size: 11)).foregroundStyle(Theme.secondary)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 34)
        }
        .frame(width: 660)
        .glass(in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.5), radius: 40, y: 20)
        .onAppear { focused = true }
    }

    // MARK: Rows

    private var topics: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Explore")
            HStack(spacing: 8) {
                ForEach(Topic.all) { topic in
                    Button {
                        model.destination = .topic(topic)
                        close()
                    } label: {
                        Label(topic.name, systemImage: topic.icon)
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background(Theme.surface, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
        }
    }

    private func header(_ title: String) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .kerning(0.6)
                .foregroundStyle(Theme.secondary)
            Spacer()
            if title == "Recent" {
                Button("Clear") { model.forgetSearch(nil) }
                    .font(.system(size: 11, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private func rowView(_ row: Row) -> some View {
        let index = rows.firstIndex(of: row) ?? 0
        let selected = index == selection
        return HStack(spacing: 12) {
            content(row)
            Spacer(minLength: 8)
            trailing(row, selected: selected)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 40)
        .background(selected ? Theme.surfaceHover : .clear, in: .rect(cornerRadius: 10))
        .contentShape(.rect)
        .onHover { if $0 { selection = index } }
        .onTapGesture { activate(at: index) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private func content(_ row: Row) -> some View {
        switch row {
        case .search(let q):
            icon("magnifyingglass")
            Text("Search for ").foregroundStyle(Theme.secondary) + Text("“\(q)”").bold()
        case .recent(let q):
            icon("clock.arrow.circlepath")
            Text(q)
        case .suggestion(let s):
            icon("sparkle.magnifyingglass")
            highlighted(s)
        case .video(let item):
            Thumbnail(item: item, cornerRadius: 6).frame(width: 96)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text([item.channel, item.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 11.5)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
        case .go(let action):
            icon(action.icon)
            Text(action.title)
        }
    }

    @ViewBuilder private func trailing(_ row: Row, selected: Bool) -> some View {
        switch row {
        case .recent(let q):
            if selected {
                Button("Remove", systemImage: "xmark") { model.forgetSearch(q) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondary)
                    .help("Remove from recent searches")
            }
        case .suggestion:
            if selected {
                Button { complete() } label: { Image(systemName: "arrow.up.left") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.secondary)
                    .help("Complete (⇥)")
                    .accessibilityLabel("Complete")
            }
        case .go(let action):
            if let shortcut = model.shortcuts.shortcut(for: action) { KeyHint(shortcut.display) }
        case .video, .search:
            if selected { KeyHint("↩") }
        }
    }

    /// The part already typed dimmed, the rest of the suggestion bright: what you'd add stands out.
    private func highlighted(_ suggestion: String) -> Text {
        guard let range = suggestion.range(of: trimmed, options: [.caseInsensitive, .anchored]) else {
            return Text(suggestion)
        }
        return Text(suggestion[range]).foregroundStyle(Theme.secondary)
            + Text(suggestion[range.upperBound...]).fontWeight(.semibold)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 14)).foregroundStyle(Theme.secondary).frame(width: 22)
    }

    private func hint(_ keys: [String], _ label: String) -> some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { KeyHint($0) }
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.secondary)
        }
    }

    // MARK: Actions

    private func move(_ step: Int) {
        guard !rows.isEmpty else { return }
        selection = (selection + step + rows.count) % rows.count
    }

    /// ⇥: the selected suggestion or recent search into the field, to keep typing from it.
    private func complete() {
        guard rows.indices.contains(selection) else { return }
        switch rows[selection] {
        case .suggestion(let text), .recent(let text): query = text + " "
        default: break
        }
    }

    private func activate(at index: Int) {
        guard rows.indices.contains(index) else {
            if !trimmed.isEmpty { model.search(trimmed); close() }
            return
        }
        switch rows[index] {
        case .search(let q), .recent(let q), .suggestion(let q):
            model.search(q)
        case .video(let item):
            // The results stay behind the video, for Back.
            model.search(trimmed)
            model.open(.watch(item))
        case .go(let action):
            model.perform(action, openWindow: openWindow)
        }
        close()
    }

    private func close() {
        withAnimation(.spring(duration: 0.25)) { model.showsSearch = false }
    }

    // MARK: Loading

    private func loadSuggestions() async {
        guard showsSuggestions, !trimmed.isEmpty else { suggestions = []; return }
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled, let fresh = try? await model.client.suggestions(for: trimmed),
              !Task.isCancelled else { return }
        suggestions = fresh
    }

    private func loadVideos() async {
        guard showsVideos, trimmed.count >= 2 else { videos = []; return }
        try? await Task.sleep(for: .milliseconds(380))
        guard !Task.isCancelled else { return }
        loadingVideos = true
        defer { loadingVideos = false }
        guard let page = try? await model.client.page(.search(trimmed)), !Task.isCancelled else { return }
        videos = page.items.filter { $0.kind == .video }
    }
}

/// A key cap: "⌘K", "esc".
struct KeyHint: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 20)
            .background(Theme.surface, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.1)))
    }
}
