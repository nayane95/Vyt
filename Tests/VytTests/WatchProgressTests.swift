import Foundation
import Testing
@testable import Vyt

@MainActor
struct WatchProgressTests {
    @Test func recordsAndReadsBack() {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString + "/watched.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let progress = WatchProgress(file: file)
        progress.record("a", at: 30, of: 120)
        progress.record("b", at: 121, of: 120)
        progress.record("live", at: 30, of: .infinity)
        progress.record("loading", at: 0, of: .nan)
        #expect(WatchProgress(file: file).fractions == ["a": 0.25, "b": 1])
        progress.clear()
        #expect(WatchProgress(file: file).fractions.isEmpty)
    }

    @Test func resumesOnlyInTheMiddle() {
        #expect(WatchProgress.resumePoint(0.5, of: 600) == 300)
        #expect(WatchProgress.resumePoint(0.001, of: 600) == nil)
        #expect(WatchProgress.resumePoint(0.97, of: 600) == nil)
        #expect(WatchProgress.resumePoint(nil, of: 600) == nil)
        #expect(WatchProgress.resumePoint(0.5, of: .infinity) == nil)
    }
}
