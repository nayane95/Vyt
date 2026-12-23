import Foundation
import SwiftUI
import Testing
@testable import Vyt

@MainActor
@Suite(.serialized) struct ShortcutTests {
    init() { UserDefaults.standard.removeObject(forKey: "shortcuts") }

    @Test func defaultsAreUniqueAndAllNeedAModifier() {
        let all = ShortcutAction.allCases.compactMap(\.defaultShortcut)
        #expect(Set(all).count == all.count)
        #expect(all.allSatisfy { !$0.eventModifiers.isDisjoint(with: [.command, .option, .control]) })
    }

    @Test func displayReadsLikeAMenu() {
        #expect(Shortcut("k", [.command]).display == "⌘K")
        #expect(Shortcut(Shortcut.left, [.command, .option]).display == "⌥⌘←")
        #expect(Shortcut("f", [.shift, .command, .control]).display == "⌃⇧⌘F")
    }

    @Test func playerKeys() {
        #expect(PlayerKey(Shortcut.space) == .action(.playPause))
        #expect(PlayerKey("j") == .action(.seekBack))
        #expect(PlayerKey(">") == .action(.faster))
        #expect(PlayerKey("0") == .jump(0))
        #expect(PlayerKey("7") == .jump(0.7))
        #expect(PlayerKey("q") == nil)
        #expect(PlayerKey(Shortcut.left)?.repeats == true)
        #expect(PlayerKey(Shortcut.space)?.repeats == false)
    }

    @Test func takingAnotherActionsShortcutClearsItThere() {
        let store = ShortcutStore()
        let homeKeys = ShortcutAction.goHome.defaultShortcut!
        #expect(store.conflict(with: homeKeys, for: .search) == .goHome)
        store.set(homeKeys, for: .search)
        #expect(store.shortcut(for: .search) == homeKeys)
        #expect(store.shortcut(for: .goHome) == nil)
        // Saved, and read back by a new store.
        #expect(ShortcutStore().shortcut(for: .goHome) == nil)
        store.resetAll()
        #expect(!store.isCustomized)
        #expect(store.shortcut(for: .goHome) == homeKeys)
    }

    @Test func settingTheDefaultAgainIsNotACustomization() {
        let store = ShortcutStore()
        store.set(Shortcut("j", [.command]), for: .search)
        #expect(store.isCustomized)
        store.set(ShortcutAction.search.defaultShortcut, for: .search)
        #expect(!store.isCustomized)
    }
}
