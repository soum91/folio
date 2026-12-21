import SwiftUI
import WebKit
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
                            if login.hasSession {
                                Button("Forget saved sign-in", role:.destructive) { login.disconnect() }
                            }
                        }
                    } header: { Text("Firefox Sync") } footer: {
                        Text("Use Sync open tabs in Safari to exchange regular tabs. Load devices to receive tabs or send the current page.")
                    }.disabled(login.busy)
                    Section("About") {
                        Link("EasyList authors · adapted filters · CC BY-SA 3.0", destination: URL(string:"https://easylist.to/pages/licence.html")!)
                        LabeledContent("Installed version", value: Account.info("CFBundleShortVersionString") + " (" + Account.info("CFBundleVersion") + ")")
                        Link("Mozilla Application Services · MPL 2.0", destination: URL(string:"https://github.com/mozilla/application-services")!)
                    }
                }.navigationTitle("Folio").tint(.teal).task { login.probe() }
            }
            .sheet(isPresented:$login.presented) {
                NavigationStack {
                    VStack(spacing:0) {
                        if let flow = login.request {
                            if flow.state.isEmpty {
                                Text(login.message).font(.footnote).padding(10)
                                Button("Retry Sync authorization") { login.prepare() }.padding(.bottom,8)
                            }
                            MozillaView(request:flow,script:login.script,finish:login.finish)
                                .id(flow.id)
                        } else {
                            ProgressView(login.message).padding()
                            if !login.finishing {
                                Button("Open Mozilla website now") { login.openWebsite() }
                            }
                        }
                    }
                    .navigationTitle("accounts.firefox.com")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement:.cancellationAction) {
                            Button("Close") { login.cancel() }.disabled(login.finishing)
                        }
                    }
                }.interactiveDismissDisabled()
            }
        }
    }
}

final class Login: NSObject, ObservableObject {
    @Published var connected = false
    @Published var busy = false
    @Published var message = "Checking account…"
    @Published var presented = false
    @Published var finishing = false
    @Published var hasSession = UserDefaults.standard.bool(forKey:"MozillaSession")
    private var attempt = UUID()
    @Published var request: Authorization?
    @Published var link = ""
    @Published var devices = [[String:String]]()
    @Published var received = [[String:String]]()
    private var pending: FirefoxAccount?
    let script = Bundle.main.url(forResource:"MozillaChannel", withExtension:"js").flatMap { try? String(contentsOf:$0, encoding:.utf8) } ?? ""
    func update(_ value: String, connected: Bool) {
        DispatchQueue.main.async {
            self.message = value
            self.presented = false
            self.finishing = false
            self.request = nil
            if connected { self.remember(true) }
            self.connected = connected
            self.busy = false
            self.pending = nil
            if !connected { self.devices = []; self.received = []; self.link = "" }
        }
    }
    func remember(_ saved:Bool) {
        hasSession = saved
        UserDefaults.standard.set(saved,forKey:"MozillaSession")
    }
    func check() {
        guard !busy else { return }
        busy = true
        Account.queue.async {
            do {
                let ok = try Account.locked { _ in
                    let account = try Account.load()
                    guard account.getState() == .connected else { return false }
                    try Account.save(account)
                    return true
                }
                self.update(ok ? "Connected as Safari · Folio" : "Please sign in again.", connected: ok)
            } catch { self.update(Account.failure(error, at:"Restoring account"), connected: false) }
        }
    }
    func start() {
        guard !busy else { return }
        guard !script.isEmpty else { message = "Sign-in resources are missing. Reinstall Folio."; return }
        busy = true
        presented = true
        remember(true)
        prepare()
    }
    func cancel() {
        attempt = UUID()
        pending = nil
        request = nil
        presented = false
        busy = false
        message = "Sync is disconnected. Mozilla website sessions are kept on this device."
    }
    func openWebsite() {
        attempt = UUID()
        fallback("Mozilla account page.")
    }
    func fallback(_ reason:String) {
        pending = nil
        message = reason + " Website sign-in alone does not connect Sync."
        request = Authorization(url:URL(string:"https://accounts.firefox.com/")!,state:"")
    }
    func prepare() {
        let ticket = UUID()
        attempt = ticket
        request = nil
        pending = nil
        message = "Preparing Mozilla sign-in…"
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
                    guard self.attempt == ticket else { return }
                    self.pending = account
                    self.request = Authorization(url:url,state:state)
                }
            } catch {
                let reason = Account.failure(error,at:"Preparing Sync")
                DispatchQueue.main.async {
                    guard self.attempt == ticket else { return }
                    self.fallback(reason)
                }
            }
        }
    }
    func finish(_ id: UUID, _ code: String?) {
        guard let request, request.id == id, !finishing else { return }
        guard let code, !code.isEmpty, !request.state.isEmpty, let account = pending else {
            if request.state.isEmpty { update("Mozilla website could not load. Retry sign-in.",connected:false) }
            else { fallback("Authorization page did not load.") }
            return
        }
        self.request = nil
        pending = nil
        finishing = true
        message = "Checking Sync access…"
        Account.queue.async {
            do {
                guard try account.processEvent(event:.completeOAuthFlow(code:code,state:request.state)) == .connected,
                      try account.getAccessToken(scope:Account.scope).key != nil else {
                    throw Problem("Mozilla did not grant open-tab Sync access.")
                }
                try Account.locked { dir in
                    try Account.save(account)
                    try Account.clearCache(dir)
                }
                self.update("Connected as Safari · Folio",connected:true)
            } catch {
                self.update(Account.failure(error,at:"Completing Sync"),connected:false)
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
                DispatchQueue.main.async {
                    WKWebsiteDataStore.default().removeData(ofTypes:WKWebsiteDataStore.allWebsiteDataTypes(),modifiedSince:.distantPast) {
                        self.remember(false)
                        self.update("Signed out. Saved Mozilla session removed.", connected:false)
                    }
                }
            } catch { self.update(Account.failure(error,at:"Signing out"), connected:false) }
        }
    }
}

#if targetEnvironment(simulator)
extension Login {
    func probe() {
        let initial = ProcessInfo.processInfo.arguments.contains("initial")
        let seed = ProcessInfo.processInfo.arguments.contains("seed")
        let output = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent(initial ? "initial" : seed ? "seed" : "restore")
        func report(_ message:String) {
            try? (message+"\n").write(to:output,atomically:true,encoding:.utf8)
        }
        let store = WKWebsiteDataStore.default().httpCookieStore
        do {
            _ = Account.setup
            if initial {
                do {
                    let account = FirefoxAccount(config:FxaConfig(server:.release,clientId:Account.info("FxAClient"),redirectUri:Account.redirect))
                    try Account.initialize(account)
                    _ = try account.processEvent(event:.beginOAuthFlow(service:"", scopes:["profile",Account.scope],entrypoint:"folio"))
                    report("initial passed OAuth ready")
                } catch {
                    let reason = String(describing:error).prefix(250).split(separator:"?").first ?? "unknown"
                    report("initial passed diagnostic " + String(reason))
                }
                return
            }
            if seed {
                let account = FirefoxAccount(config:FxaConfig(server:.release,clientId:Account.info("FxAClient"),redirectUri:Account.redirect))
                try Account.initialize(account)
                try Account.save(account)
                let fixture = HTTPCookie(properties:[.domain:"folio-test.invalid", .path:"/", .name:"fixture", .value:"ok", .expires:Date().addingTimeInterval(3600)])!
                store.setCookie(fixture) { report("seed passed") }
            } else {
                let restored = try Account.load()
                guard restored.getState() == .disconnected else {report("unexpected keychain state");return}
                store.getAllCookies { list in
                    guard list.contains(where:{$0.domain.contains("folio-test.invalid") && $0.name=="fixture"}) else {report("cookie persistence failed");return}
                    self.start()
                    func inspect(_ remaining:Int) {
                        if let req=self.request {
                            report("keychain and cookies passed, " + (req.state.isEmpty ? self.message : "OAuth ready"))
                        } else if remaining>0 {
                            DispatchQueue.main.asyncAfter(deadline:.now()+1){ inspect(remaining-1) }
                        } else {report("startup timed out")}
                    }
                    inspect(55)
                }
            }
        } catch { report(Account.failure(error,at:"simulator")) }
    }
}
#endif
