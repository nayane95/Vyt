import Foundation
import Testing
@testable import Vyt

struct UpdaterTests {
    @Test func comparesVersionsByNumber() {
        #expect(Updater.isNewer("0.10.0", than: "0.9.0"))
        #expect(Updater.isNewer("1.0.0", than: "0.9.9"))
        #expect(!Updater.isNewer("0.1.0", than: "0.1.0"))
        #expect(!Updater.isNewer("0.1.0", than: "0.2.0"))
    }

    @Test func readsGitHubsAnswer() throws {
        let json = Data(#"{"tag_name": "v0.2.0", "html_url": "https://github.com/x", "draft": false}"#.utf8)
        #expect(try JSONDecoder().decode(Updater.Release.self, from: json).version == "0.2.0")
    }
}
