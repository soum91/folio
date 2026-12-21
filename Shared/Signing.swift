import Foundation

enum Signing {
    static let expected = Account.info("SharedGroup")

    // Provisioning is a hint only. iOS must actually grant the container.
    // Never select a generic shared group belonging to unrelated signed apps.
    static let allowed: [String]? = {
        guard let file = Bundle.main.url(forResource:"embedded",withExtension:"mobileprovision"),
              let data = try? Data(contentsOf:file),
              let start = data.range(of:Data("<?xml".utf8))?.lowerBound,
              let end = data.range(of:Data("</plist>".utf8), in:start..<data.endIndex)?.upperBound,
              let plist = try? PropertyListSerialization.propertyList(from:data[start..<end],format:nil) as? [String:Any],
              let entitlements = plist["Entitlements"] as? [String:Any] else { return nil }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }()
    static func related(_ id:String) -> Bool {
        guard !expected.isEmpty, !id.contains("*") else { return false }
        if id == expected { return true }
        let base = String(expected.dropFirst("group.".count))
        let parts = id.split(separator:".")
        guard parts.count >= 3, parts[0] == "group" else { return false }
        let team = String(parts[1])
        let tail = String(parts.last!)
        func teamID(_ s:String) -> Bool {
            s.range(of:"^[A-Z0-9]{10}$",options:.regularExpression) != nil
        }
        return (teamID(team) && id == "group.\(team).\(base)") ||
            (teamID(tail) && id == "\(expected).\(tail)")
    }
    static let active: String? = {
        let candidates = [expected] + (allowed ?? []).sorted()
        return candidates.first {
            related($0) && FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:$0) != nil
        }
    }()
    static var detail:String {
        if let active { return "Folio can open \(active). The Safari extension needs the same group." }
        guard let allowed else { return "No shared container is accessible. The profile could not be checked." }
        if allowed.contains(where:related) {
            return "The profile lists a Folio group, but the signed app cannot open it. Keep App Groups when signing."
        }
        if allowed.contains(where:{$0.contains("*")}) {
            return "Folio cannot open the requested group. Check the final signature on both targets."
        }
        return "This profile does not list a matching Folio group. Use profiles that authorize the same App Group on both targets."
    }
}
