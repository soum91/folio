import Foundation
import MozillaAppServices
import Security

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Account {
    static let scope = "https://identity.mozilla.com/apps/oldsync"
    static let redirect = "urn:ietf:wg:oauth:2.0:oob:oauth-redirect-webchannel"
    static let queue = DispatchQueue(label: "folio.account", qos: .userInitiated)
    // Mozilla requires global initialization before any Rust component is used.
    // This lazy constant runs once in each process, including the extension.
    static let setup: Void = {
        MozillaAppServices.initialize()
        Viaduct.shared.initialize(userAgent: "Folio/1.0 (iOS)")
    }()
    static func info(_ name: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: name) as? String ?? ""
    }
    static func failure(_ error: Error, at stage:String) -> String {
        if let problem = error as? Problem { return problem.message }
        guard let e = error as? FxaError else { return stage + " failed. Try again." }
        switch e {
        case .Network: return stage + " failed during Mozilla network discovery. Retry Sync."
        case .Authentication, .Forbidden: return stage + " authorization was refused. Sign in again."
        case .SyncScopedKeyMissingInServerResponse: return "Mozilla did not return a Sync key."
        case .WrongAuthFlow, .NoExistingAuthFlow, .OriginMismatch: return "This login expired or did not match. Start a fresh sign-in."
        default: return stage + " failed inside Mozilla’s account service."
        }
    }
    static func initialize(_ account: FirefoxAccount) throws {
        _ = setup
        _ = try account.processEvent(event: .initialize(deviceConfig:
            DeviceConfig(name: "Safari · Folio", deviceType: .mobile, capabilities: [.sendTab])))
    }
    static var group:String? { Signing.active }
    static func usable(_ account: FirefoxAccount) throws -> Bool {
        switch account.getState() {
        case .connected: return true
        case .authIssues:
            // A scoped client may lack Mozilla's full account session.
            // Require a fresh grant for Sync and its scoped key before use.
            guard account.hasScope(scope: scope) else { return false }
            let grant = try account.getAccessToken(scope:scope,useCache:false)
            return grant.scope == scope && grant.key != nil
        default: return false
        }
    }
    static func needsLogin(_ error: Error) -> Bool {
        if let p = error as? Problem { return p.message.hasPrefix("Sign in") }
        if let e = error as? FxaError {
            switch e {
            case .Authentication, .Forbidden, .SyncScopedKeyMissingInServerResponse: return true
            default: break
            }
        }
        return false
    }
    static func locked<T>(_ body: (URL) throws -> T) throws -> T {
        _ = setup
        let dir: URL
        if let group, let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:group) {
            dir = container
        } else {
            guard Bundle.main.bundleURL.pathExtension != "appex" else {
                throw Problem("Shared App Group missing. Send and receive links in Folio or re-sign both targets with the same group.")
            }
            dir = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        }
        let fd = open(dir.appendingPathComponent("lock").path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw Problem("Cannot access shared storage.") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw Problem("Sync is busy. Try again.") }
        defer { flock(fd, LOCK_UN) }
        return try body(dir)
    }
    static var key: [String: Any] {
        var query: [String:Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"Folio",
         kSecAttrAccount as String:"Mozilla"]
        if let group { query[kSecAttrAccessGroup as String] = group }
        return query
    }
    static func load() throws -> FirefoxAccount {
        _ = setup
        var q = key
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        let result = SecItemCopyMatching(q as CFDictionary, &item)
        guard result == errSecSuccess, let data = item as? Data else {
            throw Problem(result == errSecItemNotFound ? "Sign in through Folio first." : "Keychain unavailable (\(result)). Check signing.")
        }
        let account = try FirefoxAccount.fromJson(data: String(decoding: data, as: UTF8.self))
        try initialize(account)
        return account
    }
    static func save(_ account: FirefoxAccount) throws {
        let attrs: [String:Any] = [kSecValueData as String:Data(try account.toJson().utf8),
            kSecAttrAccessible as String:kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var result = SecItemUpdate(key as CFDictionary, attrs as CFDictionary)
        if result == errSecItemNotFound {
            result = SecItemAdd(key.merging(attrs) { _, b in b } as CFDictionary, nil)
        }
        guard result == errSecSuccess else { throw Problem("Cannot save account (\(result)). Check Keychain Sharing.") }
    }
    static func clear(_ dir: URL) throws {
        let result = SecItemDelete(key as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw Problem("Keychain deletion failed.") }
        try clearCache(dir)
    }
    static func clearCache(_ dir:URL) throws {
        let folder = dir.appendingPathComponent("Firefox")
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
    }
}
