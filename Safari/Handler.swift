import Foundation
import SafariServices
import MozillaAppServices

typealias Object = [String:Any]
final class Handler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let msg = item?.userInfo?[SFExtensionMessageKey] as? Object ?? [:]
        Account.queue.async {
            let response = NSExtensionItem()
            let result: Object
            do {
                result = try Account.locked { dir in
                    let account = try Account.load()
                    guard account.getState() == .connected else { throw Problem("Sign in again through Folio.") }
                    let folder = dir.appendingPathComponent("Firefox")
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let reply: Object
                    do { reply = try self.handle(msg, account, folder) }
                    catch { try? Account.save(account); throw error }
                    try Account.save(account)
                    return reply
                }
            } catch let e as Problem { result = ["error":e.message] }
              catch { result = ["error":"Firefox request failed. Check connectivity and Mozilla sign-in."] }
            response.userInfo = [SFExtensionMessageKey:result]
            context.completeRequest(returningItems:[response], completionHandler:nil)
        }
    }
    func valid(_ raw: String) -> Bool {
        guard let u = URLComponents(string: raw), let scheme = u.scheme?.lowercased() else { return false }
        return ["http","https"].contains(scheme) && u.host != nil && u.user == nil && u.password == nil && raw.utf8.count <= 8192
    }
    func handle(_ msg: Object, _ account: FirefoxAccount, _ dir: URL) throws -> Object {
        switch msg["op"] as? String {
        case "devices":
            let devices = try account.getDevices(ignoreCache: true)
                .filter { !$0.isCurrentDevice && $0.capabilities.contains(.sendTab) }
                .map { ["id":$0.id, "name":$0.displayName] }
            let file = dir.appendingPathComponent("inbox.json")
            var inbox = (try? JSONDecoder().decode([[String:String]].self, from: Data(contentsOf:file))) ?? []
            for command in try account.pollDeviceCommands() {
                if case let .tabReceived(sender,payload) = command {
                    for entry in payload.entries where !entry.isPrivate && valid(entry.url) {
                        inbox.insert(["url":entry.url,"title":(sender?.displayName ?? "Firefox") + " · " + entry.title], at:0)
                    }
                }
            }
            inbox = Array(inbox.prefix(40))
            try JSONEncoder().encode(inbox).write(to:file, options:[.atomic,.completeFileProtection])
            let groups: [Object] = inbox.isEmpty ? [] : [["name":"Received","tabs":inbox]]
            return ["devices":devices,"inbox":groups]
        case "send":
            guard let id = msg["id"] as? String, let tab = msg["tab"] as? [String:String],
                  let url = tab["url"], valid(url) else { throw Problem("Invalid tab.") }
            try account.sendSingleTab(targetDeviceId:id, title:tab["title"] ?? url, url:url)
            return ["sent":true]
        case "sync":
            guard let tabs = msg["tabs"] as? [[String:String]] else { throw Problem("Invalid tabs.") }
            return try sync(tabs,account,dir)
        default: throw Problem("Unknown operation.")
        }
    }
    func sync(_ tabs: [[String:String]], _ account: FirefoxAccount, _ dir: URL) throws -> Object {
        let state = dir.appendingPathComponent("sync.txt")
        let token = try account.getAccessToken(scope:Account.scope)
        guard let key = token.key else { throw Problem("Mozilla Sync key unavailable.") }
        let auth = SyncAuthInfo(kid:key.kid, fxaAccessToken:token.token, syncKey:key.k,
                                tokenserverUrl:try account.getTokenServerEndpointUrl())
        let device = DeviceSettings(fxaDeviceId:try account.getCurrentDeviceId(), name:"Safari · Folio", kind:.mobile)
        let store = TabsStore(path:dir.appendingPathComponent("tabs.sqlite").path)
        defer { store.closeConnection() }
        store.registerWithSyncManager()
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        store.setLocalTabs(remoteTabs:tabs.compactMap { tab -> RemoteTabRecord? in
            guard let url = tab["url"], valid(url) else { return nil }
            return RemoteTabRecord(title:tab["title"] ?? url, urlHistory:[url], icon:nil, lastUsed:now)
        })
        let params = SyncParams(reason:.user, engines:.some(engines:["tabs"]),
            engineChoicesModel:.account(enabledChanges:[:]), localEncryptionKeys:[:], authInfo:auth,
            persistedState:try? String(contentsOf:state, encoding:.utf8), deviceSettings:device)
        let result = try SyncManager().sync(params:params)
        try Data(result.persistedState.utf8).write(to:state, options:[.atomic,.completeFileProtection])
        guard result.status == .ok, result.successful.contains("tabs") else {
            if result.status == .authError { account.clearAccessTokenCache() }
            throw Problem("Sync did not complete (\(result.status)). Check Open Tabs in Firefox Sync and try later.")
        }
        let groups: [Object] = store.getAll().filter { !$0.tabsDisabled }.map { client in
            let links = client.remoteTabs.compactMap { tab -> [String:String]? in
                guard let url = tab.urlHistory.first, valid(url) else { return nil }
                return ["title":tab.title,"url":url]
            }
            return ["name":client.clientName,"tabs":links]
        }
        return ["groups":groups]
    }
}
