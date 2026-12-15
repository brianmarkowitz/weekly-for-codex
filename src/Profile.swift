import Foundation

let fm = FileManager.default
let support = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Weekly for Codex")
let profileRoot = support.appendingPathComponent("Profiles")
let focusFile = support.appendingPathComponent("menu-profile")

func isDirectory(_ url: URL) -> Bool {
    guard let info = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey]) else { return false }
    return info.isDirectory == true && info.isSymbolicLink == false
}

func isProfileHome(_ home: URL, under root: URL = profileRoot) -> Bool {
    home.deletingLastPathComponent().standardizedFileURL.path == root.standardizedFileURL.path
        && UUID(uuidString: home.lastPathComponent) != nil
        && isDirectory(root.deletingLastPathComponent()) && isDirectory(root) && isDirectory(home)
}

func createProfileHome() throws -> URL {
    for directory in [support, profileRoot] {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard isDirectory(directory) else { throw MonitorError.invalidResponse("Invalid profile directory") }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    }
    let home = profileRoot.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: home, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return home
}

final class Profile {
    let home: URL?
    // A linked home belongs to another client. Never expose it as an app-owned
    // home to login, switch, rename or removal code.
    private(set) var linkedHome: URL?
    var localKey: String {
        if let link = linkedHome { return "linked-" + link.lastPathComponent }
        return home?.lastPathComponent ?? "current"
    }

    static func linked(defaults: UserDefaults = .standard) -> Profile? {
        guard let info = defaults.dictionary(forKey: "LinkedCodexProfile") as? [String: String],
              let folder = info["folder"], UUID(uuidString: folder) != nil,
              let id = info["workspaceID"].flatMap(UUID.init(uuidString:)),
              let name = info["name"], !name.isEmpty else { return nil }
        let root = support.deletingLastPathComponent().appendingPathComponent("Codex Usage/Profiles", isDirectory: true)
        let profile = Profile(nil, name)
        profile.linkedHome = root.appendingPathComponent(folder, isDirectory: true)
        profile.selection = RequestedWorkspace(id: id, title: name)
        return profile
    }
    private(set) var selection: RequestedWorkspace?
    private(set) var snapshot: UsageSnapshot?
    private(set) var choices = [RequestedWorkspace]()
    private(set) var lastList = Date.distantPast
    private(set) var mismatch = false
    private(set) var failed = false
    var busy = false
    var name: String

    init(_ home: URL?, _ name: String) {
        self.home = home
        self.name = name
        if let home = home, let data = try? Data(contentsOf: home.appendingPathComponent("workspace.json")) {
            selection = try? JSONDecoder().decode(RequestedWorkspace.self, from: data)
        }
    }

    // Only a user-initiated switch may change the saved workspace. The active
    // CLI row has no profile home and always follows the CLI instead.
    @discardableResult
    func update(_ incoming: UsageSnapshot?, switchingTo target: RequestedWorkspace? = nil,
                listed: Bool = false) -> Bool {
        failed = true
        snapshot = nil
        guard let next = incoming else { return false }
        if linkedHome != nil {
            guard target == nil, selection?.accepts(next.workspace) == true else {
                mismatch = true
                return false
            }
        } else if let home = home {
            let expected = target ?? selection
            guard let id = next.workspace.id.flatMap(UUID.init(uuidString:)),
                  expected?.accepts(next.workspace) ?? true else {
                mismatch = true
                return false
            }
            let listedName = next.choices.first { $0.id == id }?.title
            let title = next.workspace.title ?? listedName ?? target?.title ?? selection?.title
                ?? next.workspace.displayName ?? "Workspace"
            let value = RequestedWorkspace(id: id, title: title)
            if value != selection {
                do {
                    try JSONEncoder().encode(value).write(to: home.appendingPathComponent("workspace.json"), options: .atomic)
                } catch { return false }
                selection = value
            }
            if listed {
                lastList = next.fetchedAt
                choices = next.choices
            }
        }
        mismatch = false
        failed = false
        snapshot = next
        return true
    }

    var workspace: Workspace? { snapshot?.workspace }
    var displayName: String {
        let automatic = name == "Current" || name == "Workspace"
        guard let detected = selection?.title ?? workspace?.displayName else { return name }
        if automatic || name.caseInsensitiveCompare(detected) == .orderedSame { return detected }
        return name + " · " + detected
    }
    var percent: String {
        if failed { return "!" }
        guard let snapshot = snapshot else { return "…" }
        return snapshot.weekly.map { "\($0.remainingPercent)%" } ?? "—"
    }
    var detail: String {
        if linkedHome != nil && failed {
            return mismatch ? "Different workspace returned · Check T3" : "Check this provider’s login in T3"
        }
        if mismatch { return "Different workspace returned · Sign in again" }
        if failed { return home == nil ? "Check your Codex CLI login" : "Couldn’t refresh · Try again or sign in" }
        guard let snapshot = snapshot else { return "Checking usage…" }
        guard let w = snapshot.weekly else { return "No weekly limit reported" }
        guard let t = w.resetsAt else { return "Reset time unavailable" }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE MMM d jm")
        return "Resets " + f.string(from: Date(timeIntervalSince1970: t))
    }
    var fiveHourDetail: String? {
        guard let limit = snapshot?.fiveHour else { return nil }
        let label = "5-hour · \(limit.remainingPercent)% left"
        guard let reset = limit.resetsAt else { return label }
        let time = DateFormatter.localizedString(from: Date(timeIntervalSince1970: reset),
                                                 dateStyle: .none, timeStyle: .short)
        return label + " · Resets " + time
    }
    func rename(_ value: String) throws {
        guard linkedHome == nil else { throw MonitorError.invalidResponse("Linked provider") }
        if let home = home {
            try value.write(to: home.appendingPathComponent("label"), atomically: true, encoding: .utf8)
        } else { UserDefaults.standard.set(value, forKey: "PrimaryLabel") }
        name = value
    }
}

struct ProfileOrder {
    private var keys: [String]

    init(defaults: UserDefaults = .standard) {
        keys = defaults.stringArray(forKey: "ProfileOrder") ?? []
    }

    func arranged(_ profiles: [Profile]) -> [Profile] {
        var remaining = Dictionary(uniqueKeysWithValues: profiles.map { ($0.localKey, $0) })
        let known = keys.compactMap { remaining.removeValue(forKey: $0) }
        return known + profiles.filter { remaining[$0.localKey] != nil }
    }

    mutating func move(_ key: String, to target: String, in profiles: [Profile], defaults: UserDefaults = .standard) {
        var order = arranged(profiles).map(\.localKey)
        guard let from = order.firstIndex(of: key), let to = order.firstIndex(of: target), from != to else { return }
        order.remove(at: from)
        order.insert(key, at: to)
        keys = order
        defaults.set(order, forKey: "ProfileOrder")
    }
}

struct ProfileVisibility {
    var focus: String?
    var hidden: Set<String>

    init(defaults: UserDefaults = .standard, focusURL: URL = focusFile) {
        let key = try? String(contentsOf: focusURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        focus = key == "" ? nil : key
        hidden = Set(defaults.stringArray(forKey: "HiddenProfiles") ?? [])
    }

    func visible(in profiles: [Profile]) -> [Profile] {
        let shown = profiles.filter { !hidden.contains($0.localKey) }
        if let id = focus, let selected = shown.first(where: { $0.localKey == id }) { return [selected] }
        return shown
    }

    mutating func setEnabled(_ enabled: Bool, for profile: Profile, in profiles: [Profile]) {
        // Preserve the other switches when leaving Show Only This Workspace.
        if focus != nil {
            let shown = Set(visible(in: profiles).map(\.localKey))
            hidden.formUnion(profiles.map(\.localKey).filter { !shown.contains($0) })
            focus = nil
        }
        if enabled { hidden.remove(profile.localKey) }
        else { hidden.insert(profile.localKey) }
    }

    func save(to defaults: UserDefaults = .standard, focusURL: URL = focusFile) throws {
        if focus != nil || fm.fileExists(atPath: focusURL.path) {
            try (focus ?? "").write(to: focusURL, atomically: true, encoding: .utf8)
        }
        if hidden.isEmpty { defaults.removeObject(forKey: "HiddenProfiles") }
        else { defaults.set(Array(hidden), forKey: "HiddenProfiles") }
    }
}

func summary(_ profiles: [Profile], display: MenuSettings.Display = .automatic) -> String {
    if display == .iconOnly { return "" }
    if display == .named {
        let labels = profiles.prefix(3).map { profile -> String in
            let name = profile.displayName
            return String(name.prefix(14)) + (name.count > 14 ? "…" : "") + " " + profile.percent
        }
        return labels.joined(separator: " · ") + (profiles.count > 3 ? " +\(profiles.count - 3)" : "")
    }
    if display == .automatic, profiles.count == 1, let first = profiles.first, first.home != nil || first.linkedHome != nil {
        let name = first.displayName
        return String(name.prefix(18)) + (name.count > 18 ? "…" : "") + " " + first.percent
    }
    let values = profiles.prefix(3).map { $0.percent }.joined(separator: " · ")
    return values + (profiles.count > 3 ? " +\(profiles.count - 3)" : "")
}
