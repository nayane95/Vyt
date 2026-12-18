import AVFoundation
import Foundation
import Client

/// Videos saved for offline: AVFoundation downloads the HLS stream (up to 1080p, with its audio) as a movie
/// package that AVPlayer plays with no network. The list is kept in Application Support/Vyt/downloads.json.
@Observable @MainActor
final class Downloads {
    struct Entry: Codable, Identifiable {
        var item: Item
        /// The movie package, once AVFoundation says where it goes.
        var path: String?
        var done = false
        var error: String?
        var id: String { item.id }
    }

    private(set) var entries: [Entry] = []
    /// 0...1 for each download in progress.
    private(set) var progress: [String: Double] = [:]

    private var tasks: [String: AVAssetDownloadTask] = [:]
    @ObservationIgnored private lazy var session: AVAssetDownloadURLSession = {
        let delegate = Delegate { [weak self] event in Task { @MainActor in self?.handle(event) } }
        // Needs a bundle: a background session can't start under `swift run` (use scripts/package.sh).
        return AVAssetDownloadURLSession(
            configuration: .background(withIdentifier: (Bundle.main.bundleIdentifier ?? "local.vyt") + ".downloads"),
            assetDownloadDelegate: delegate, delegateQueue: .main)
    }()

    private static let file = URL.applicationSupportDirectory.appending(path: "Vyt/downloads.json")

    init() {
        entries = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: Self.file))) ?? []
        // shortcut: a download the app quit during is marked failed instead of resumed; Retry starts it again.
        for i in entries.indices where !entries[i].done {
            entries[i].error = "Interrupted"
        }
    }

    func entry(_ id: String) -> Entry? { entries.first { $0.id == id } }

    func localURL(_ id: String) -> URL? {
        guard let entry = entry(id), entry.done, let path = entry.path,
              FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(filePath: path)
    }

    func start(_ item: Item, client: Client) async {
        guard item.kind == .video, !item.isLive, tasks[item.id] == nil, localURL(item.id) == nil else { return }
        if let i = entries.firstIndex(where: { $0.id == item.id }) {
            entries[i] = Entry(item: item)
        } else {
            entries.insert(Entry(item: item), at: 0)
        }
        progress[item.id] = 0
        save()
        do {
            let asset = AVURLAsset(url: try await client.streamURL(item.id))
            let configuration = AVAssetDownloadConfiguration(asset: asset, title: item.title)
            configuration.primaryContentConfiguration.mediaSelections = try await asset.load(.allMediaSelections)
            configuration.primaryContentConfiguration.variantQualifiers = [
                AVAssetVariantQualifier(predicate: AVAssetVariantQualifier.predicate(
                    forPresentationHeight: 1080, operatorType: .lessThanOrEqualTo)),
            ]
            let task = session.makeAssetDownloadTask(downloadConfiguration: configuration)
            task.taskDescription = item.id
            tasks[item.id] = task
            task.resume()
            watchProgress()
        } catch {
            fail(item.id, error.localizedDescription)
        }
    }

    func cancel(_ id: String) {
        tasks.removeValue(forKey: id)?.cancel()
        remove(id)
    }

    func remove(_ id: String) {
        if let path = entry(id)?.path { try? FileManager.default.removeItem(atPath: path) }
        entries.removeAll { $0.id == id }
        progress[id] = nil
        save()
    }

    // MARK: Events

    enum Event: Sendable {
        case location(id: String, path: String)
        case finished(id: String, error: String?)
    }

    private func handle(_ event: Event) {
        switch event {
        case .location(let id, let path):
            update(id) { $0.path = path }
        case .finished(let id, let error):
            guard tasks.removeValue(forKey: id) != nil else { return }  // cancelled
            progress[id] = nil
            if let error { fail(id, error) } else { update(id) { $0.done = true } }
        }
    }

    private func fail(_ id: String, _ message: String) {
        progress[id] = nil
        update(id) { $0.error = message }
    }

    private func update(_ id: String, _ change: (inout Entry) -> Void) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[i])
        save()
    }

    /// Polls the tasks' progress once a second while any runs.
    private var watching = false
    private func watchProgress() {
        guard !watching else { return }
        watching = true
        Task {
            while !tasks.isEmpty {
                for (id, task) in tasks { progress[id] = task.progress.fractionCompleted }
                try? await Task.sleep(for: .seconds(1))
            }
            watching = false
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: Self.file, options: .atomic)
    }

    private final class Delegate: NSObject, AVAssetDownloadDelegate, Sendable {
        let send: @Sendable (Event) -> Void
        init(send: @escaping @Sendable (Event) -> Void) { self.send = send }

        func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) {
            guard let id = assetDownloadTask.taskDescription else { return }
            send(.location(id: id, path: location.path(percentEncoded: false)))
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
            guard let id = task.taskDescription else { return }
            send(.finished(id: id, error: error?.localizedDescription))
        }
    }
}
