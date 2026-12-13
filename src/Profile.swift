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
    var localKey: String { home?.lastPathComponent ?? "current" }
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
        if let home = home {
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
        if mismatch { return "Different workspace returned · Sign in again" }
        if failed { return home == nil ? "Check your Codex CLI login" : "Couldn’t refresh · Try again or sign in" }
        guard let snapshot = snapshot else { return "Checking usage…" }
        guard let w = snapshot.weekly else { return "No weekly limit reported" }
        guard let t = w.resetsAt else { return "Reset time unavailable" }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE MMM d jm")
        return "Resets " + f.string(from: Date(timeIntervalSince1970: t))
    }
    func rename(_ value: String) throws {
        if let home = home {
            try value.write(to: home.appendingPathComponent("label"), atomically: true, encoding: .utf8)
        } else { UserDefaults.standard.set(value, forKey: "PrimaryLabel") }
        name = value
    }
}

func visibleProfiles(_ profiles: [Profile], focus: String?) -> [Profile] {
    guard let id = focus, let p = profiles.first(where: { $0.localKey == id }) else { return profiles }
    return [p]
}

func summary(_ profiles: [Profile]) -> String {
    if profiles.count == 1, let first = profiles.first, first.home != nil {
        let name = first.displayName
        return String(name.prefix(18)) + (name.count > 18 ? "…" : "") + " " + first.percent
    }
    let values = profiles.prefix(3).map { $0.percent }.joined(separator: " · ")
    return values + (profiles.count > 3 ? " +\(profiles.count - 3)" : "")
}
