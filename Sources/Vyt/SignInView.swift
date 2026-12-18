import SwiftUI
import WebKit
import Client

/// Google's own sign-in page, in a web view. Once Google sends it on to the service signed in, it hands back
/// the site's cookies as one `Cookie` header. The web view's store is non-persistent: the app keeps the only
/// copy of the session, so rotation never leaves a stale twin for Google to flag as stolen.
struct SignInView: View {
    let onSignedIn: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var done = false

    static let start = Service.signIn

    var body: some View {
        VStack(spacing: 0) {
            SignInWebView(start: Self.start, finish: finishIfSignedIn)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Text("Your session is kept in your Keychain, on this Mac only.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(width: 480, height: 680)
    }

    /// Takes the session if the web view's cookies hold a signed-in one; true once signed in.
    private func finishIfSignedIn(_ web: WKWebView) async -> Bool {
        if done { return true }
        let cookies = await web.configuration.websiteDataStore.httpCookieStore.allCookies()
            .filter { Self.applies($0.domain, to: "www." + Service.domain) }
        // Landing on the service signed out also gets here; only a signed-in session has SAPISID.
        guard !done, cookies.contains(where: { $0.name == "SAPISID" }) else { return done }
        done = true
        onSignedIn(cookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; "))
        dismiss()
        return true
    }

    /// Whether a cookie set for `domain` (".example.com", "www.example.com") is sent to `host`.
    static func applies(_ domain: String, to host: String) -> Bool {
        let domain = domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        return !domain.isEmpty && (host == domain || host.hasSuffix("." + domain))
    }
}

private struct SignInWebView: NSViewRepresentable {
    let start: URL
    let finish: @MainActor (WKWebView) async -> Bool

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: configuration)
        // WebKit's own user agent has no "Version/… Safari/…", and Google refuses unknown browsers.
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 "
            + "(KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        web.navigationDelegate = context.coordinator
        web.load(URLRequest(url: start))
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.finish = finish
    }

    func makeCoordinator() -> Navigation { Navigation(finish: finish) }

    @MainActor
    final class Navigation: NSObject, WKNavigationDelegate {
        var finish: @MainActor (WKWebView) async -> Bool
        init(finish: @escaping @MainActor (WKWebView) async -> Bool) { self.finish = finish }

        func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            // Google's last redirect, to the service itself: sign-in is over, so it's never loaded. Loading it would
            // let macOS hand the site to an installed app of the service instead of this window.
            if let host = action.request.url?.host(), action.targetFrame?.isMainFrame != false,
               SignInView.applies(Service.domain, to: host), host != Service.accountsHost,
               await finish(web) {
                return .cancel
            }
            return .allow
        }

        func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
            guard let host = web.url?.host(), SignInView.applies(Service.domain, to: host) else { return }
            Task { _ = await finish(web) }
        }
    }
}
