import AppKit
import Foundation

/// Finds a newer release on GitHub and installs it with the bundled install.sh, which checks the download's
/// checksum, quits this copy, swaps it and opens the new one.
// shortcut: the checksum comes from the same release as the app, so it catches damage, not a hijacked GitHub
// account; sign releases (Sparkle, or a Developer ID) before the app has users who didn't choose to trust it.
@Observable @MainActor
final class Updater {
    struct Release: Decodable, Equatable {
        let tag_name: String
        let html_url: URL
        var version: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name }
    }

    private(set) var available: Release?
    private(set) var installing = false

    private static let latest = URL(string: "https://api.github.com/repos/nayane95/Vyt/releases/latest")!
    /// Nothing to replace under `swift run` or `swift test`.
    private let isBundled = Bundle.main.bundleURL.pathExtension == "app"
    private let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// At launch and once a day after, unless switched off in Settings. Failures wait for the next try.
    func checkDaily() async {
        guard isBundled else { return }
        while !Task.isCancelled {
            if Pref.bool(Pref.checkForUpdates) { try? await check() }
            try? await Task.sleep(for: .seconds(24 * 3600))
        }
    }

    /// The menu's Check for Updates…: always answers.
    func checkNow() async {
        do {
            try await check()
            if available != nil { offer() } else { alert("Vyt is up to date", "You have version \(current).") }
        } catch {
            alert("Couldn't check for updates", error.localizedDescription)
        }
    }

    /// Asks, then updates.
    func offer() {
        guard let available, !installing else { return }
        let alert = NSAlert()
        alert.messageText = "Vyt \(available.version) is available"
        alert.informativeText = "You have version \(current). Vyt will quit and open again when the update is in place."
        alert.addButton(withTitle: "Update and Relaunch")
        alert.addButton(withTitle: "Later")
        alert.addButton(withTitle: "Release Notes")
        switch alert.runModal() {
        case .alertFirstButtonReturn: install()
        case .alertThirdButtonReturn: NSWorkspace.shared.open(available.html_url)
        default: break
        }
    }

    nonisolated static func isNewer(_ version: String, than current: String) -> Bool {
        version.compare(current, options: .numeric) == .orderedDescending
    }

    private func check() async throws {
        let (data, response) = try await URLSession.shared.data(from: Self.latest)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let release = try JSONDecoder().decode(Release.self, from: data)
        available = Self.isNewer(release.version, than: current) ? release : nil
    }

    private func install() {
        guard isBundled, let script = Bundle.main.url(forResource: "install", withExtension: "sh") else {
            return alert("Couldn't update Vyt", "This copy can't replace itself. Download the new version instead.")
        }
        // A file, not a pipe: the script outlives this app, and writing to a dead pipe would kill it mid-swap.
        let log = FileManager.default.temporaryDirectory.appending(path: "vyt-update.log")
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = [script.path(percentEncoded: false)]
        process.environment = ProcessInfo.processInfo.environment.merging([
            // No trailing slash: install.sh finds the running copy by its exact path.
            "VYT_DEST": (Bundle.main.bundlePath as NSString).deletingLastPathComponent,
        ]) { $1 }
        process.terminationHandler = { [weak self] process in
            // Reached only when the script gave up before quitting this copy.
            let status = process.terminationStatus
            Task { @MainActor in self?.finished(status, log: log) }
        }
        do {
            try Data().write(to: log)
            let output = try FileHandle(forWritingTo: log)
            process.standardOutput = output
            process.standardError = output
            try process.run()
            installing = true
        } catch {
            alert("Couldn't update Vyt", error.localizedDescription)
        }
    }

    private func finished(_ status: Int32, log: URL) {
        installing = false
        guard status != 0 else { return }
        let reason = (try? String(contentsOf: log, encoding: .utf8))?.split(separator: "\n").last.map(String.init)
        alert("Couldn't update Vyt", reason ?? "The installer failed.")
    }

    private func alert(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
