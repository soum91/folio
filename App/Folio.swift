import SwiftUI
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
                        Text("Folio tries to reveal paywalled news articles on the page. If the full text is missing, it opens Archive.ph with the article address. Use Read article for missed pages or switch off Auto-read in Safari.")
                    } header: { Text("Safari") }
                    Section {
                        Text(login.message)
                        if login.connected {
                            if Account.group == nil {
                                Text("Your signer removed the App Group. You can still send and receive links here. Safari Sync needs the shared group.").foregroundStyle(.secondary)
                            }
                            Button("Refresh devices and inbox") { login.exchange() }
                            if !login.devices.isEmpty {
                                TextField("Paste a link to send", text:$login.link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                                ForEach(login.devices.indices,id: \.self) { i in
                                    Button("Send to " + (login.devices[i]["name"] ?? "Firefox")) { login.exchange(login.devices[i]["id"]) }.disabled(login.link.isEmpty)
                                }
                            }
                            ForEach(login.received.indices,id: \.self) { i in
                                if let url = URL(string:login.received[i]["url"] ?? "") {
                                    Link(login.received[i]["title"] ?? url.absoluteString,destination:url)
                                }
                            }
                            Button("Disconnect Firefox", role: .destructive) { login.disconnect() }
                        } else {
                            Text("Folio uses Firefox’s public Sync client. Mozilla may display Firefox during sign-in. This independent integration is unsupported by Mozilla.").font(.footnote)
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
                }.navigationTitle("Folio").tint(.teal).task { login.start() }
            .sheet(item:$login.request) { request in
                NavigationStack {
                    MozillaView(request:request,script:login.script,finish:login.finish)
                        .navigationTitle("accounts.firefox.com")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cancel") { login.finish(request.id,nil) } } }
                }.interactiveDismissDisabled()
            }
            }
        }
    }
}

final class Login: NSObject, ObservableObject {
    @Published var connected = false
    @Published var busy = false
    @Published var message = "Checking account…"
    @Published var request: Authorization?
    @Published var link = ""
    @Published var devices = [[String:String]]()
    @Published var received = [[String:String]]()
    private var pending: FirefoxAccount?
    let script = Bundle.main.url(forResource:"MozillaChannel", withExtension:"js").flatMap { try? String(contentsOf:$0, encoding:.utf8) } ?? ""
    func update(_ value: String, connected: Bool) {
        DispatchQueue.main.async {
            self.message = value
            self.connected = connected
            self.busy = false
            self.pending = nil
            if !connected { self.devices = []; self.received = []; self.link = "" }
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
    func report(_ value:String) {
        try? value.write(to:FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("status"),atomically:true,encoding:.utf8)
    }
    func start() {
        guard !busy else { return }
        guard !script.isEmpty else { message = "Sign-in resources are missing. Reinstall Folio."; return }
        busy = true
        message = "Opening Mozilla sign-in…"
        Account.queue.async {
            do {
                _ = Account.setup
                let account = FirefoxAccount(config: FxaConfig(server:.release, clientId:Account.info("FxAClient"), redirectUri:Account.redirect))
                try Account.initialize(account)
                let step = try account.processEvent(event:.beginOAuthFlow(service:"", scopes:["profile",Account.scope], entrypoint:"folio"))
                guard case let .authenticating(raw, _) = step, let url = URL(string:raw),
                      Authorization.trusted(url),
                      let items = URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems,
                      let state = items.first(where:{$0.name == "state"})?.value, !state.isEmpty,
                      items.contains(where:{$0.name == "code_challenge_method" && $0.value == "S256"}) else {
                    throw Problem("Mozilla did not return a valid authorization URL.")
                }
                DispatchQueue.main.async {
                    self.pending = account
                    self.request = Authorization(url:url,state:state)
                    self.report("ready")
                }
            } catch {
                let summary = String(describing:error).components(separatedBy:"(").first ?? "unknown"
                self.report(String(summary.prefix(50)) + " " + ((error as? Problem)?.message ?? "SDK failed") )
            }
        }
    }
    func finish(_ id: UUID, _ code: String?) {
        guard let request, request.id == id, let account = pending else { return }
        self.request = nil
        pending = nil
        guard let code else { update("Sign-in closed. Try again.",connected:false); return }
        message = "Checking Sync access…"
        Account.queue.async {
            do {
                guard try account.processEvent(event:.completeOAuthFlow(code:code,state:request.state)) == .connected,
                      try account.getAccessToken(scope:Account.scope).key != nil else {
                    throw Problem("Mozilla did not grant open-tab Sync access.")
                }
                try Account.locked { dir in
                    try Account.clear(dir)
                    try Account.save(account)
                }
                self.update("Connected as Safari · Folio",connected:true)
            } catch {
                self.update((error as? Problem)?.message ?? "Mozilla could not complete sign-in. Retry with email sign-in.",connected:false)
            }
        }
    }
    func exchange(_ device: String? = nil) {
        guard !busy else { return }
        let url = link.trimmingCharacters(in:.whitespacesAndNewlines)
        busy = true
        Account.queue.async {
            do {
                let reply = try TabService.perform(device.map { ["op":"send","id":$0,"tab":["url":url,"title":url]] } ?? ["op":"devices"])
                DispatchQueue.main.async {
                    if device == nil {
                        self.devices = reply["devices"] as? [[String:String]] ?? []
                        let inbox = reply["inbox"] as? [Object]
                        self.received = inbox?.first?["tabs"] as? [[String:String]] ?? []
                    } else { self.link = "" }
                    self.message = device == nil ? "Updated Firefox devices and inbox." : "Tab sent."
                    self.busy = false
                }
            } catch { self.update((error as? Problem)?.message ?? "Firefox request failed. Check your connection.",connected:true) }
        }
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
