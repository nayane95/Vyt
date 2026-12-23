import SwiftUI
import Client

/// The sidebar: rows on the window's glass, the chosen one on a teal glass pill that slides to the next choice.
struct Sidebar: View {
    @Binding var destination: Destination?
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection
    @State private var showsAllSubscriptions = false
    /// One hovered row for the whole sidebar, so a highlight never lingers on a row the pointer has left.
    @State private var hovered: Destination?
    @AppStorage(Pref.sidebarExplore) private var showsExplore = true
    @AppStorage(Pref.sidebarLibrary) private var showsLibrary = true
    @AppStorage(Pref.sidebarSubscriptions) private var showsSubscriptions = true
    @AppStorage(Pref.sidebarSubscriptionCount) private var subscriptionCount = 8

    var body: some View {
        // The search field sits above the scroll view, not in its inset: an inset got the toolbar's height added again.
        VStack(spacing: 8) {
            // The window's close, minimise and zoom buttons sit at the left of this strip; it drags the window.
            HStack {
                Spacer()
                Button("Hide Sidebar", systemImage: "sidebar.left") { model.toggleSidebar() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(GlassCircleButtonStyle(size: 28))
                    .help("Hide Sidebar (⌃⌘S)")
            }
            .frame(height: 32)   // centred on the window's buttons, 24 points down from the window's top
            .padding(.horizontal, 10)
            .background {
                Color.clear.contentShape(.rect).gesture(WindowDragGesture()).allowsWindowActivationEvents(true)
            }
            SearchButton().padding(.horizontal, 10)
            list
        }
        // A wash of the icon's colours from the top, so the glass reads as ours.
        .background(alignment: .top) {
            LinearGradient(colors: [Theme.deepBlue.opacity(0.32), Theme.teal.opacity(0.06), .clear],
                           startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
        .clipShape(.rect(cornerRadius: 20))
        .glass(in: .rect(cornerRadius: 20))
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.22), value: destination)
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                row(.home, "Home", "house")
                row(.subscriptions, "Subscriptions", "play.square.stack")

                if showsExplore {
                    header("Explore")
                    ForEach(Topic.all) { row(.topic($0), $0.name, $0.icon) }
                }

                if showsLibrary {
                    header("Library")
                    row(.playlists, "Playlists", "rectangle.stack")
                    row(.history, "History", "clock.arrow.circlepath")
                    row(.watchLater, "Watch Later", "clock")
                    row(.liked, "Liked Videos", "heart")
                    row(.downloads, "Downloads", "arrow.down.circle")
                }

                if showsSubscriptions, !model.subscriptions.isEmpty {
                    header("Subscriptions")
                    let shown = showsAllSubscriptions ? model.subscriptions
                        : Array(model.subscriptions.prefix(subscriptionCount))
                    ForEach(shown, id: \.id) { channel in
                        SidebarRow(title: channel.name, selected: destination == .channel(channel),
                                   hovered: hovered == .channel(channel), onHover: hover(.channel(channel)),
                                   namespace: selection) {
                            channelBadge(channel)
                        } icon: { _ in
                            ChannelAvatar(channel: channel)
                        } action: { destination = .channel(channel) }
                    }
                    if model.subscriptions.count > subscriptionCount {
                        Button {
                            withAnimation(.snappy) { showsAllSubscriptions.toggle() }
                        } label: {
                            Label(showsAllSubscriptions ? "Show Less" : "Show More",
                                  systemImage: showsAllSubscriptions ? "chevron.up" : "chevron.down")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.never)
        .onContinuousHover { if case .ended = $0 { hovered = nil } }
    }

    private func hover(_ target: Destination) -> (Bool) -> Void {
        { inside in
            if inside { hovered = target } else if hovered == target { hovered = nil }
        }
    }

    private func row(_ target: Destination, _ title: String, _ symbol: String) -> some View {
        SidebarRow(title: title, selected: destination == target, hovered: hovered == target, onHover: hover(target),
                   namespace: selection) {
            EmptyView()
        } icon: { selected in
            Image(systemName: symbol)
                .foregroundStyle(selected ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(.white.opacity(0.7)))
                .symbolEffect(.bounce, value: selected)
        } action: { destination = target }
    }

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .kerning(1.1)
            .foregroundStyle(.white.opacity(0.38))
            .padding(.leading, 12)
            .padding(.top, 20)
            .padding(.bottom, 5)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func channelBadge(_ channel: Channel) -> some View {
        if channel.isLive {
            Text("LIVE")
                .font(.system(size: 8.5, weight: .heavy))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Theme.live, in: .capsule)
        } else if channel.hasNew {
            Circle().fill(Theme.teal).frame(width: 6, height: 6)
                .shadow(color: Theme.teal, radius: 4)
                .accessibilityLabel("New videos")
        }
    }
}

/// One sidebar row. The chosen row sits on the shared glass pill; others brighten under the pointer.
struct SidebarRow<Trailing: View, Icon: View>: View {
    let title: String
    let selected: Bool
    let hovered: Bool
    let onHover: (Bool) -> Void
    let namespace: Namespace.ID
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var icon: (Bool) -> Icon
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon(selected)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 22, height: 22)
                    .scaleEffect(hovered && !selected ? 1.12 : 1)
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected || hovered ? .white : .white.opacity(0.8))
                    .lineLimit(1)
                Spacer(minLength: 4)
                trailing()
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background {
                if selected {
                    Color.clear
                        .glass(in: .rect(cornerRadius: 11), interactive: true, tint: Theme.teal.opacity(0.22))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Theme.brand).frame(width: 3, height: 16).padding(.leading, 3)
                        }
                        .matchedGeometryEffect(id: "selection", in: namespace)
                } else if hovered {
                    RoundedRectangle(cornerRadius: 11)
                        .fill(.white.opacity(0.09))
                        .strokeBorder(.white.opacity(0.1))
                }
            }
            .animation(.easeOut(duration: 0.12), value: hovered)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover(perform: onHover)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A subscription's avatar, ringed in red while it's live.
private struct ChannelAvatar: View {
    let channel: Channel

    var body: some View {
        Avatar(url: channel.avatar, size: 20)
            .overlay {
                if channel.isLive { Circle().strokeBorder(Theme.live, lineWidth: 1.5).padding(-2.5) }
            }
    }
}

/// The sidebar's way into search: a glass field that opens the ⌘K palette.
struct SearchButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.showsSearch = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.brand)
                Text("Search")
                Spacer(minLength: 0)
                if let shortcut = model.shortcuts.shortcut(for: .search) {
                    Text(shortcut.display)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.white.opacity(0.08), in: .rect(cornerRadius: 5))
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(.white.opacity(0.65))
            .padding(.horizontal, 12)
            .frame(height: 34)
            .contentShape(.capsule)
            .glass(in: Capsule(), interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search")
    }
}

/// Top right of the window: the account's avatar in a ring of the icon's colours, with their first name;
/// it opens a card with who's signed in. Signed out, a Sign In button.
struct AccountButton: View {
    @Environment(AppModel.self) private var model
    @State private var showsCard = false
    @State private var signingIn = false
    @State private var hovering = false

    var body: some View {
        if model.isSignedIn {
            Button { showsCard.toggle() } label: {
                RingedAvatar(url: model.account?.photo, size: 36, glowing: hovering || showsCard)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(model.account?.name ?? "Account")
            .accessibilityLabel("Account, \(model.account?.name ?? "signed in")")
            .popover(isPresented: $showsCard, arrowEdge: .bottom) { AccountCard { showsCard = false } }
        } else {
            Button("Sign In", systemImage: "person.crop.circle") { signingIn = true }
                .labelStyle(.iconOnly)
                .buttonStyle(GlassCircleButtonStyle())
                .help("Sign In")
                .sheet(isPresented: $signingIn) {
                    SignInView { cookies in Task { await model.signIn(cookies: cookies) } }
                }
        }
    }
}

/// An avatar inside a ring of the icon's teal and blue; the ring glows while `glowing`.
struct RingedAvatar: View {
    let url: URL?
    let size: CGFloat
    var glowing = false

    var body: some View {
        // `size` is the whole thing, ring included, so it lines up with the glass circles beside it.
        Avatar(url: url, size: size * 0.82)
            .padding(size * 0.09)
            .overlay {
                Circle()
                    .strokeBorder(AngularGradient(colors: [Theme.teal, Theme.deepBlue, Theme.teal], center: .center),
                                  lineWidth: max(1.5, size * 0.06))
            }
            .shadow(color: Theme.teal.opacity(glowing ? 0.7 : 0), radius: glowing ? 8 : 0)
            .scaleEffect(glowing ? 1.06 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.3), value: glowing)
    }
}

/// Who's signed in: a big ringed avatar over a wash of the icon's colours, then the account's actions.
private struct AccountCard: View {
    let dismiss: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                RingedAvatar(url: model.account?.photo, size: 72, glowing: true)
                VStack(spacing: 3) {
                    Text(model.account?.name ?? "Signed in").font(.system(size: 16, weight: .semibold))
                    if let handle = model.account?.handle, !handle.isEmpty {
                        Text(handle).font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 26)
            .padding(.bottom, 18)
            .background {
                LinearGradient(colors: [Theme.deepBlue.opacity(0.55), Theme.teal.opacity(0.15), .clear],
                               startPoint: .top, endPoint: .bottom)
            }

            VStack(spacing: 4) {
                Button {
                    dismiss()
                    Task { await model.signOut() }
                } label: {
                    cardLabel("Sign Out", "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.plain)
            }
            .padding(10)
        }
        .frame(width: 260)
    }

    private func cardLabel(_ title: String, _ symbol: String) -> some View {
        CardRow(title: title, symbol: symbol)
    }
}

private struct CardRow: View {
    let title: String
    let symbol: String
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 20)
            Text(title)
            Spacer()
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(.white.opacity(hovering ? 0.1 : 0), in: .rect(cornerRadius: 8))
        .contentShape(.rect)
        .onHover { hovering = $0 }
    }
}

/// Above the page: Back (and, with the sidebar hidden, its Show button) and Reload at the left; Settings and
/// Account as glass circles at the right. Its empty middle drags the window, as a title bar would.
struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            if !model.showsSidebar {
                Color.clear.frame(width: 66)   // the window's buttons
                Button("Show Sidebar", systemImage: "sidebar.left") { model.toggleSidebar() }
                    .buttonStyle(GlassCircleButtonStyle())
                    .help("Show Sidebar (⌃⌘S)")
            }
            Button("Back", systemImage: "chevron.left") { model.path.removeLast() }
                .buttonStyle(GlassCircleButtonStyle())
                .disabled(model.path.isEmpty)
                .help("Back")
            if model.canReload {
                Button("Reload", systemImage: "arrow.clockwise") { model.reload() }
                    .buttonStyle(GlassCircleButtonStyle())
                    .help("Reload" + (model.shortcuts.shortcut(for: .reload).map { " (\($0.display))" } ?? ""))
            }
            Spacer(minLength: 10)
            if let release = model.updater.available {
                UpdateButton(version: release.version, installing: model.updater.installing) { model.updater.offer() }
                    .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
            }
            SettingsLink { Label("Settings", systemImage: "gearshape") }
                .buttonStyle(GlassCircleButtonStyle())
                .help("Settings")
            AccountButton().padding(.leading, 2)
        }
        .labelStyle(.iconOnly)
        .padding(.leading, 16)
        .padding(.trailing, 28)
        .frame(height: 52)
        .background {
            Color.clear.contentShape(.rect).gesture(WindowDragGesture()).allowsWindowActivationEvents(true)
        }
        .animation(.spring(duration: 0.5, bounce: 0.35), value: model.updater.available)
    }
}

/// Shown only when there's a newer release: a glass capsule in the account ring's teal and blue, its arrow
/// dropping now and then. The ring runs round it under the pointer and while the update installs.
struct UpdateButton: View {
    let version: String
    let installing: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lit: Bool { hovering || installing }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce.down, options: .repeat(.periodic(delay: 4)), isActive: !reduceMotion)
                    .frame(width: 22, height: 22)
                    .background(Theme.brand, in: .circle)
                Text(installing ? "Updating…" : "Update").font(.system(size: 13, weight: .semibold))
                if !installing {
                    Text(version)
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.teal)
                }
            }
            .padding(.leading, 7)
            .padding(.trailing, 14)
            .frame(height: 36)
            .foregroundStyle(.white)
            .fixedSize()
            .glass(in: Capsule(), interactive: true, tint: Theme.deepBlue.opacity(0.35))
            .overlay { ring }
            .shadow(color: Theme.teal.opacity(lit ? 0.6 : 0.2), radius: lit ? 10 : 5)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!installing)   // not disabled: that would dim it
        .onHover { hovering = $0 }
        .animation(.spring(duration: 0.3, bounce: 0.3), value: lit)
        .help(installing ? "Updating Vyt" : "Vyt \(version) is available")
        .accessibilityLabel(installing ? "Updating Vyt" : "Update to Vyt \(version)")
    }

    private var ring: some View {
        TimelineView(.animation(paused: !lit || reduceMotion)) { timeline in
            let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
            Capsule().strokeBorder(
                AngularGradient(colors: [Theme.teal, Theme.deepBlue, Theme.teal], center: .center,
                                angle: .degrees(turn * 360)),
                lineWidth: 2)
        }
        .allowsHitTesting(false)
    }
}

/// A round glass button for a glyph (Back, Settings, Account): brighter under the pointer, smaller while pressed.
struct GlassCircleButtonStyle: ButtonStyle {
    var size: CGFloat = 36

    func makeBody(configuration: Configuration) -> some View {
        Glyph(configuration: configuration, size: size)
    }

    private struct Glyph: View {
        let configuration: Configuration
        let size: CGFloat
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 14, weight: .medium))
                .frame(width: size, height: size)
                .background(.white.opacity(hovering && isEnabled ? 0.1 : 0), in: .circle)
                .glass(in: Circle(), interactive: true)
                .opacity(isEnabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed ? 0.92 : 1)
                .animation(.spring(duration: 0.3, bounce: 0.5), value: configuration.isPressed)
                .contentShape(.circle)
                .onHover { hovering = $0 }
        }
    }
}
