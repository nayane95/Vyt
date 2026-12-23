import AppKit
import SwiftUI

/// The bare keys a video answers to, as on the web player. They work only in a window that shows the video, and
/// never while typing; the recordable shortcuts (`ShortcutAction`) work everywhere.
enum PlayerKey: Equatable {
    case action(ShortcutAction)
    /// 0–9: a tenth of the video each.
    case jump(Double)

    init?(_ key: String) {
        switch key {
        case Shortcut.space, "k": self = .action(.playPause)
        case Shortcut.left, "j": self = .action(.seekBack)
        case Shortcut.right, "l": self = .action(.seekForward)
        case Shortcut.up: self = .action(.volumeUp)
        case Shortcut.down: self = .action(.volumeDown)
        case "m": self = .action(.mute)
        case "f": self = .action(.fullScreen)
        case "i": self = .action(.miniPlayer)
        case ">": self = .action(.faster)
        case "<": self = .action(.slower)
        default:
            guard key.count == 1, let digit = Int(key) else { return nil }
            self = .jump(Double(digit) / 10)
        }
    }

    /// Whether holding the key down keeps going; held, the rest would flicker on and off.
    var repeats: Bool {
        switch self {
        case .action(.seekBack), .action(.seekForward), .action(.volumeUp), .action(.volumeDown): true
        default: false
        }
    }
}

extension View {
    /// Player keys for the window this view is in, while it's on screen.
    func playerKeys() -> some View { modifier(PlayerKeys()) }
}

private struct PlayerKeys: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var anchor = NSView()
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .background { Anchor(view: anchor).accessibilityHidden(true) }
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    MainActor.assumeIsolated { handle(event) } ? nil : event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }

    /// Whether the player took the key.
    private func handle(_ event: NSEvent) -> Bool {
        guard let window = anchor.window, event.window === window, !model.showsSearch, model.player != nil,
              event.modifierFlags.isDisjoint(with: [.command, .option, .control]),
              (window.firstResponder as? NSTextView)?.isEditable != true,
              let key = Shortcut.key(of: event).flatMap(PlayerKey.init) else { return false }
        // With Keyboard Navigation on, Space presses the focused button. K still plays and pauses.
        if NSApp.isFullKeyboardAccessEnabled, event.keyCode == 49 { return false }
        if event.isARepeat, !key.repeats { return true }
        switch key {
        case .action(let action): model.perform(action, openWindow: openWindow)
        case .jump(let fraction): if model.duration.isFinite { model.seek(to: model.duration * fraction) }
        }
        model.playerKeyPresses += 1
        return true
    }

    private struct Anchor: NSViewRepresentable {
        let view: NSView
        func makeNSView(context: Context) -> NSView { view }
        func updateNSView(_ view: NSView, context: Context) {}
    }
}
