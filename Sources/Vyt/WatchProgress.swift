import Foundation

/// How much of each video was watched here, 0...1 by video ID, kept in Application Support/Vyt/watched.json.
@Observable @MainActor
final class WatchProgress {
    private(set) var fractions: [String: Double]
    @ObservationIgnored private let file: URL

    init(file: URL = .applicationSupportDirectory.appending(path: "Vyt/watched.json")) {
        self.file = file
        fractions = (try? JSONDecoder().decode([String: Double].self, from: Data(contentsOf: file))) ?? [:]
    }

    func record(_ id: String, at seconds: Double, of duration: Double) {
        guard duration.isFinite, duration > 0, seconds.isFinite else { return }
        fractions[id] = min(max(seconds / duration, 0), 1)
        save()
    }

    func clear() {
        fractions = [:]
        save()
    }

    /// Where to pick a video up again: nil for one barely started or as good as finished, which starts over.
    static func resumePoint(_ fraction: Double?, of duration: Double) -> Double? {
        guard let fraction, duration.isFinite, duration > 0, fraction < 0.95 else { return nil }
        let seconds = fraction * duration
        return seconds >= 5 ? seconds : nil
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(fractions).write(to: file, options: .atomic)
    }
}
