import SwiftUI

/// The Go and Playback menus: every shortcut action, with the key the user recorded for it, so the menu bar
/// shows them and they work from anywhere in the app.
struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { Task { await model.updater.checkNow() } }
                .disabled(model.updater.installing)
        }
        // The sidebar is the app's own card, not a split view's column: its own Show/Hide item, at ⌃⌘S as usual.
        CommandGroup(replacing: .sidebar) {
            Button(model.showsSidebar ? "Hide Sidebar" : "Show Sidebar") { model.toggleSidebar() }
                .keyboardShortcut("s", modifiers: [.control, .command])
        }
        CommandGroup(after: .sidebar) {
            Divider()
            ShortcutItems(model: model, actions: [.search])
        }
        CommandMenu("Go") {
            ShortcutItems(model: model, actions: [.back, .reload])
            Divider()
            ShortcutItems(model: model, actions: [.goHome, .goSubscriptions, .goWatchLater, .goLiked, .goHistory,
                                                  .goDownloads])
        }
        CommandMenu("Playback") {
            ShortcutItems(model: model, actions: [.playPause, .seekBack, .seekForward])
            Divider()
            ShortcutItems(model: model, actions: [.volumeUp, .volumeDown, .mute])
            Divider()
            ShortcutItems(model: model, actions: [.faster, .slower])
            Divider()
            ShortcutItems(model: model, actions: [.fullScreen, .pictureInPicture, .miniPlayer])
            Divider()
            ShortcutItems(model: model, actions: [.download])
        }
    }
}

private struct ShortcutItems: View {
    let model: AppModel
    let actions: [ShortcutAction]
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ForEach(actions) { action in
            Button(title(action), systemImage: action.icon) { model.perform(action, openWindow: openWindow) }
                .keyboardShortcut(model.shortcuts.shortcut(for: action)?.keyboardShortcut)
                .disabled(!model.canPerform(action))
        }
    }

    private func title(_ action: ShortcutAction) -> String {
        switch action {
        case .search: "Search…"
        case .playPause: model.isPlaying ? "Pause" : "Play"
        case .mute: model.isMuted ? "Unmute" : "Mute"
        case .faster, .slower: "\(action.title) (now \(SpeedMenu.name(model.speed)))"
        default: action.title
        }
    }
}
