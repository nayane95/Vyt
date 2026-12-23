import SwiftUI

/// ⌘, — what the app shows and does, each switch taking effect at once.
struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettings() }
            Tab("Watching", systemImage: "play.rectangle") { WatchingSettings() }
            Tab("Search", systemImage: "magnifyingglass") { SearchSettings() }
            Tab("Shortcuts", systemImage: "command") { ShortcutSettings() }
        }
        .frame(width: 560)
        .scenePadding()
    }
}

private struct GeneralSettings: View {
    @AppStorage(Pref.startPage) private var startPage = StartPage.home.rawValue
    @AppStorage(Pref.heroBanners) private var heroBanners = true
    @AppStorage(Pref.hoverAnimation) private var hoverAnimation = true
    @AppStorage(Pref.liquidGlass) private var liquidGlass = true
    @AppStorage(Pref.checkForUpdates) private var checkForUpdates = true
    @Environment(AppModel.self) private var model
    @AppStorage(Pref.sidebarExplore) private var explore = true
    @AppStorage(Pref.sidebarLibrary) private var library = true
    @AppStorage(Pref.sidebarSubscriptions) private var subscriptions = true
    @AppStorage(Pref.sidebarSubscriptionCount) private var subscriptionCount = 8

    var body: some View {
        Form {
            Section("Appearance") {
                Toggle("Liquid Glass", isOn: $liquidGlass)
                Text("See-through glass for the window, controls and panels, tinted by what's behind it. "
                     + "Off, or with Reduce Transparency on, they're solid.").settingsNote()
            }
            Section("Pages") {
                Picker("Open at", selection: $startPage) {
                    ForEach(StartPage.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Hero banners", isOn: $heroBanners)
                Text("The big rotating picture at the top of Home and Explore.").settingsNote()
                Toggle("Lift cards under the pointer", isOn: $hoverAnimation)
            }
            Section("Sidebar") {
                Toggle("Explore", isOn: $explore)
                Toggle("Library", isOn: $library)
                Toggle("Subscriptions", isOn: $subscriptions)
                Stepper("Show \(subscriptionCount) channels before “Show More”", value: $subscriptionCount, in: 3...30)
                    .disabled(!subscriptions)
            }
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $checkForUpdates)
                Button("Check Now") { Task { await model.updater.checkNow() } }
                    .disabled(model.updater.installing)
            }
        }
        .formStyle(.grouped)
    }
}

private struct WatchingSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Pref.upNextColumn) private var upNext = true
    @AppStorage(Pref.autoplay) private var autoplay = true
    @AppStorage(Pref.autoplayCountdown) private var countdown = 5
    @AppStorage(Pref.showDescription) private var description = true
    @AppStorage(Pref.showComments) private var comments = true
    @AppStorage(Pref.controlsHideDelay) private var hideDelay = 2.5
    @AppStorage(Pref.showQualityButton) private var qualityButton = true
    @AppStorage(Pref.showAirPlayButton) private var airPlayButton = true
    @AppStorage(Pref.showPictureInPictureButton) private var pipButton = true
    @AppStorage(Pref.showSpeedButton) private var speedButton = true

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Watch page") {
                Toggle("Up Next column", isOn: $upNext)
                Text("Related videos beside the player. Off, the video and its details take the whole width.")
                    .settingsNote()
                Toggle("Description", isOn: $description)
                Toggle("Comments", isOn: $comments)
            }
            Section("When a video ends") {
                Toggle("Play the next video", isOn: $autoplay)
                Picker("Count down for", selection: $countdown) {
                    Text("No countdown").tag(0)
                    ForEach([3, 5, 10, 15], id: \.self) { Text("\($0) seconds").tag($0) }
                }
                .disabled(!autoplay)
            }
            Section("Watched videos") {
                LabeledContent {
                    Button("Clear") { model.watchProgress.clear() }
                        .disabled(model.watchProgress.fractions.isEmpty)
                } label: {
                    Text("Progress kept on this Mac")
                    Text("The red bar on a video, and where it picks up again.")
                }
            }
            Section("Player") {
                Picker("Quality", selection: $model.quality) {
                    Text("Auto").tag(Int?.none)
                    ForEach([2160, 1440, 1080, 720, 480, 360, 240, 144], id: \.self) {
                        Text("Up to " + QualityMenu.name($0)).tag(Int?.some($0))
                    }
                }
                Picker("Hide controls after", selection: $hideDelay) {
                    ForEach([1.5, 2.5, 4, 6], id: \.self) { Text("\($0.formatted()) seconds").tag($0) }
                }
                Picker("Speed", selection: $model.speed) {
                    ForEach(AppModel.speeds, id: \.self) { Text(SpeedMenu.name($0)).tag($0) }
                }
                Toggle("Speed button", isOn: $speedButton)
                Toggle("Quality button", isOn: $qualityButton)
                Toggle("AirPlay button", isOn: $airPlayButton)
                Toggle("Picture in Picture button", isOn: $pipButton)
            }
        }
        .formStyle(.grouped)
    }
}

private struct SearchSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Pref.searchSuggestions) private var suggestions = true
    @AppStorage(Pref.searchVideoPreviews) private var previews = true
    @AppStorage(Pref.searchHistory) private var history = true

    var body: some View {
        Form {
            Section("As you type") {
                Toggle("Suggestions", isOn: $suggestions)
                Text("Sends what you type to Google's suggestion service.").settingsNote()
                Toggle("Video previews", isOn: $previews)
            }
            Section("History") {
                Toggle("Remember searches", isOn: $history)
                LabeledContent("\(model.recentSearches.count) saved") {
                    Button("Clear History") { model.forgetSearch(nil) }
                        .disabled(model.recentSearches.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct ShortcutSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            ForEach(ShortcutAction.Group.allCases, id: \.self) { group in
                Section(group.rawValue) {
                    ForEach(ShortcutAction.allCases.filter { $0.group == group }) { action in
                        LabeledContent {
                            ShortcutRecorder(action: action)
                        } label: {
                            Label(action.title, systemImage: action.icon)
                        }
                    }
                }
            }
            Section("While watching") {
                Text("Space or K plays and pauses, ← → or J L skip 10 seconds, ↑ ↓ change the volume, M mutes, "
                     + "F is full screen, I opens the mini player, < > change the speed, and 0–9 jump through the video.")
                    .settingsNote()
            }
            Section {
                HStack {
                    Text("Click a shortcut, then press the new keys. Esc cancels, Delete removes it.").settingsNote()
                    Spacer()
                    Button("Restore Defaults") { model.shortcuts.resetAll() }
                        .disabled(!model.shortcuts.isCustomized)
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: 520)
    }
}

/// A shortcut's key cap; click it and press keys to record a new one.
struct ShortcutRecorder: View {
    let action: ShortcutAction
    @Environment(AppModel.self) private var model
    @State private var recording = false
    @State private var monitor: Any?
    @State private var note: String?

    private var shortcut: Shortcut? { model.shortcuts.shortcut(for: action) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 6) {
                if shortcut != action.defaultShortcut, !recording {
                    Button("Restore Default", systemImage: "arrow.counterclockwise") {
                        model.shortcuts.set(action.defaultShortcut, for: action)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Restore \(action.defaultShortcut?.display ?? "none")")
                }
                Button { recording ? stop() : start() } label: {
                    Text(recording ? "Type shortcut…" : shortcut?.display ?? "None")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(recording ? .primary : shortcut == nil ? .secondary : .primary)
                        .frame(minWidth: 96)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(recording ? Color.accentColor.opacity(0.25) : Theme.surface,
                                    in: .rect(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(recording ? Color.accentColor : .white.opacity(0.1)))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(action.title) shortcut: \(shortcut?.display ?? "none")")
                .accessibilityHint("Click, then press keys to record a new shortcut")
            }
            if let note {
                Text(note).font(.caption).foregroundStyle(.orange)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        note = nil
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { record(event) }
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        switch event.keyCode {
        case 53:  // esc
            stop()
        case 51, 117:  // delete, forward delete
            model.shortcuts.set(nil, for: action)
            stop()
        default:
            switch Shortcut.from(event) {
            case .success(let new):
                if let other = model.shortcuts.conflict(with: new, for: action) {
                    note = "Taken from “\(other.title)”, which now has none."
                }
                model.shortcuts.set(new, for: action)
                stop()
            case .failure(let problem):
                note = problem.message
            }
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

private extension Text {
    func settingsNote() -> some View {
        font(.caption).foregroundStyle(.secondary)
    }
}
