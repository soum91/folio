import SwiftUI
import AuthenticationServices
import MozillaAppServices

@main
struct Folio: App {
    @StateObject private var login = Login()
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    Section {
                        Label("Enable Folio in Settings → Safari → Extensions. Allow access on the sites you want to filter.", systemImage: "shield.lefthalf.filled")
                        Text("Open Folio in Safari’s page menu to manage EasyList, check research papers with Unpaywall or look up an article on Archive.ph.")
                    } header: { Text("Safari") }
                    Section {
                        Text(login.message)
                        if login.connected {
                            Button("Disconnect Firefox", role: .destructive) { login.disconnect() }
                        } else {
                            Button("Sign in to Mozilla") { login.start() }
                        }
                    } header: { Text("Firefox Sync") } footer: {
                        Text("Use Sync open tabs in Safari to exchange regular tabs. Load devices to receive tabs or send the current page.")
                    }.disabled(login.busy)
                    Section("About") {
                        Link("EasyList authors · adapted filters · CC BY-SA 3.0", destination: URL(string:"https://easylist.to/pages/licence.html")!)
                        LabeledContent("Installed version", value: Account.info("CFBundleShortVersionString") + " (" + Account.info("CFBundleVersion") + ")")
                        Link("Mozilla Application Services · MPL 2.0", destination: URL(string:"https://github.com/mozilla/application-services")!)
                    }
                }.navigationTitle("Folio").tint(.teal).task { login.check() }
            }
        }
    }
}

final class Login: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published var connected = false
    @Published var busy = false
    @Published var message = "Checking account…"
    private var session: ASWebAuthenticationSession?
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? UIWindow()
    }
    func update(_ value: String, connected: Bool) {
        DispatchQueue.main.async {
            self.message = value
            self.connected = connected
            self.busy = false
            self.session = nil
        }
    }
    func check() {
        guard !busy else { return }
        busy = true
        Account.queue.async {
            do {
                let ok = try Account.locked { _ in try Account.load().getState() == .connected }
                self.update(ok ? "Connected as Safari · Folio" : "Please sign in again.", connected: ok)
            } catch { self.update(error.localizedDescription, connected: false) }
        }
    }
    func start() {
        let id = Account.info("FxAClient")
        guard !id.isEmpty else { message = "This build needs a Mozilla OAuth client ID with Sync access."; return }
        busy = true
        Account.queue.async {
            do {
                let account = FirefoxAccount(config: FxaConfig(server: .release, clientId: id, redirectUri: Account.redirect))
                try Account.initialize(account)
                let state = try account.processEvent(event: .beginOAuthFlow(service: "", scopes: ["profile", Account.scope], entrypoint: "folio"))
                guard case let .authenticating(raw, _) = state, let url = URL(string: raw), url.scheme == "https" else { throw Problem("Cannot start Mozilla sign-in.") }
                DispatchQueue.main.async { self.present(url, account) }
            } catch { self.update(error.localizedDescription, connected: false) }
        }
    }
    func present(_ url: URL, _ account: FirefoxAccount) {
        session = ASWebAuthenticationSession(url: url, callbackURLScheme: "foliosync") { callback, _ in
            guard let callback, callback.host == "oauth", callback.path == "/callback",
                  let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
                  let code = items.first(where: { $0.name == "code" })?.value,
                  let state = items.first(where: { $0.name == "state" })?.value else {
                self.update("Sign-in cancelled or denied.", connected: false); return
            }
            Account.queue.async {
                do {
                    try Account.locked { dir in
                        guard try account.processEvent(event: .completeOAuthFlow(code: code, state: state)) == .connected,
                              try account.getAccessToken(scope: Account.scope).key != nil else { throw Problem("Sync access was not granted.") }
                        try Account.clear(dir)
                        try Account.save(account)
                    }
                    self.update("Connected as Safari · Folio", connected: true)
                } catch { self.update(error.localizedDescription, connected: false) }
            }
        }
        session?.presentationContextProvider = self
        if session?.start() != true { update("Cannot open sign-in.", connected: false) }
    }
    func disconnect() {
        busy = true
        Account.queue.async {
            do {
                try Account.locked { dir in
                    if let account = try? Account.load() { account.disconnect() }
                    try Account.clear(dir)
                }
                self.update("Disconnected", connected: false)
            } catch { self.update(error.localizedDescription, connected: true) }
        }
    }
}
