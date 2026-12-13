import Foundation

struct UsageWindow {
    let usedPercent: Int
    let durationMinutes: Int?
    let resetsAt: TimeInterval?

    var remainingPercent: Int {
        100 - min(100, max(0, usedPercent))
    }
}

// Email identifies a login, not the ChatGPT workspace selected for that login.
// Use the ID attached to the quota response, keeping separate members distinct.
struct Workspace {
    let id: String?
    let userID: String?
    let email: String?
    let title: String?
    let plan: String?

    init(accountInfo: [String: Any], usage: [String: Any]) {
        func clean(_ raw: Any?) -> String? {
            guard let value = raw as? String else { return nil }
            let s = value.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            return s.isEmpty ? nil : s
        }
        let account = accountInfo["account"] as? [String: Any]
        id = clean(usage["accountId"])?.lowercased()
        userID = clean(accountInfo["userId"])
        email = clean(account?["email"])
        title = clean(account?["workspaceName"])
        plan = clean(account?["planType"])?.lowercased()
    }

    var displayName: String? {
        if let title = title { return title }
        switch plan {
        case "free", "go", "plus", "pro", "prolite", "promax": return "Personal"
        case "team", "business", "self_serve_business_prolite", "self_serve_business_usage_based": return "Business"
        case "enterprise", "ent26", "enterprise_cbp_automation", "enterprise_cbp_usage_based": return "Enterprise"
        case "edu", "edu_plus", "edu_pro": return "Education"
        default: return nil
        }
    }

    func matches(_ other: Workspace) -> Bool {
        guard let id = id, id == other.id else { return false }
        if let a = userID, let b = other.userID { return a == b }
        if let a = email, let b = other.email { return a.caseInsensitiveCompare(b) == .orderedSame }
        return false
    }
}

struct UsageSnapshot {
    let workspace: Workspace
    var weekly: UsageWindow? { [primary, secondary].compactMap { $0 }.first { $0.durationMinutes == 10080 } }
    var fiveHour: UsageWindow? { [primary, secondary].compactMap { $0 }.first { $0.durationMinutes == 300 } }
    let primary: UsageWindow?
    let secondary: UsageWindow?
    var choices: [RequestedWorkspace] = []
    let fetchedAt: Date
    var bank: ResetBank? = nil
}

struct RequestedWorkspace: Codable, Equatable {
    let id: UUID
    let title: String

    func accepts(_ workspace: Workspace) -> Bool {
        workspace.id == id.uuidString.lowercased()
    }
}

struct ActiveSession {
    let id: String
    let selected: UUID?
    var choices: [RequestedWorkspace] = []

    init?(_ result: [String: Any]) {
        guard let sessions = result["sessions"] as? [[String: Any]],
              let active = sessions.first(where: { $0["isActive"] as? Bool == true }),
              let sessionID = active["sessionId"] as? String else { return nil }
        id = sessionID
        selected = (active["selectedWorkspaceAccountId"] as? String).flatMap(UUID.init(uuidString:))
        var seen = Set<UUID>()
        for item in active["workspaces"] as? [[String: Any]] ?? [] {
            guard let raw = item["accountId"] as? String, let id = UUID(uuidString: raw),
                  item["isDeactivated"] as? Bool != true, seen.insert(id).inserted else { continue }
            let name = (item["name"] as? String ?? "").components(separatedBy: .newlines)
                .joined(separator: " ").trimmingCharacters(in: .whitespaces)
            let fallback = item["kind"] as? String == "personal" ? "Personal" : "Workspace " + raw.suffix(6)
            choices.append(RequestedWorkspace(id: id, title: name.isEmpty ? String(fallback) : String(name.prefix(80))))
        }
    }
}
