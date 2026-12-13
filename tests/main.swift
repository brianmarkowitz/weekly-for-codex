import Foundation
import Darwin

signal(SIGPIPE, SIG_IGN)
let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let home = root.appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
defer { try? fm.removeItem(at: root) }
let service = CodexUsageService(root: root, executable: CommandLine.arguments[1])
func mode(_ value: String) throws {
    try value.write(to: home.appendingPathComponent("mode"), atomically: true, encoding: .utf8)
}
func rejects(_ message: String, _ action: () throws -> UsageSnapshot) {
    do {
        _ = try action()
        fatalError("Accepted an invalid request")
    } catch MonitorError.invalidResponse(let reason) {
        precondition(reason == message)
    } catch { fatalError("Unexpected error") }
}

let a = Profile(nil, "Current")
let b = Profile(home, "Workspace")
var opened = false
let personal = try service.fetch(home: home, login: { url in
    precondition(url.host == "auth.openai.com" && url.query == nil)
    opened = true
})
precondition(opened && personal.choices.map(\.title) == ["Personal", "Northwind"])
let target = personal.choices[1]
precondition(a.update(personal) && b.update(personal, listed: true))
precondition(a.percent == "63%" && b.workspace?.matches(personal.workspace) == true)
precondition(b.choices == personal.choices)
for variant in ["normal", "camel", "silent"] {
    try mode(variant)
    opened = false
    let work = try service.fetch(home: home, target: target, login: { url in
        precondition(url.query == "allowed_workspace_id=" + target.id.uuidString.lowercased())
        opened = true
    })
    precondition(opened == (variant != "silent"))
    precondition(work.workspace.email == personal.workspace.email && !work.workspace.matches(personal.workspace))
    precondition(b.update(work, switchingTo: target, listed: true))
    precondition(summary([a, b]) == "63% · 18%")
    precondition(summary([b]) == "Northwind 18%")
    precondition(b.detail.hasPrefix("Resets "))
}
print("✓ Login, discovery, membership, both SSO formats, direct switch and weekly windows")
try mode("normal")
var authCount = 0
let reconnected = try service.signIn(home: home, saved: target, login: { _ in authCount += 1 })
precondition(authCount == 2 && target.accepts(reconnected.workspace))
let restored = Profile(home, "Workspace")
precondition(restored.selection == target && restored.displayName == "Northwind")
precondition(!restored.update(personal) && restored.mismatch && restored.snapshot == nil)
precondition(restored.percent == "!" && restored.selection == target)
precondition(visibleProfiles([a, b], focus: b.localKey).first === b)
precondition(visibleProfiles([a], focus: b.localKey).first === a)
precondition(visibleProfiles([a, b], focus: nil).count == 2)
try b.rename("Work")
precondition(b.displayName == "Work · Northwind")
b.update(nil)
precondition(b.percent == "!" && b.snapshot == nil)
precondition(UsageWindow(usedPercent: 112, durationMinutes: nil, resetsAt: nil).remainingPercent == 0)
precondition(UsageWindow(usedPercent: -1, durationMinutes: nil, resetsAt: nil).remainingPercent == 100)
let onlyShort = UsageSnapshot(workspace: personal.workspace, primary: personal.primary,
                              secondary: nil, fetchedAt: Date())
precondition(a.update(onlyShort) && a.percent == "—")
print("✓ Restart, saved selection, focus, stale data, labels and missing weekly window")
try mode("older")
let fallback = try service.fetch(home: home)
precondition(fallback.weekly?.remainingPercent == 63 && fallback.choices.isEmpty)
try mode("wrong-id")
rejects("Unexpected workspace") { try service.fetch(home: home, target: target, login: { _ in }) }
try mode("unscoped")
rejects("Unverified workspace login") {
    try service.fetch(home: home, target: target, login: { _ in fatalError("Unscoped URL") })
}
try mode("wrong-host")
rejects("Login unavailable") { try service.fetch(home: home, login: { _ in fatalError("Unexpected origin") }) }
rejects("Workspace unavailable") {
    let other = RequestedWorkspace(id: UUID(), title: "Unknown")
    return try service.fetch(home: home, target: other, login: { _ in fatalError("Unknown workspace") })
}
rejects("Sign-in requires a separate profile") { try service.fetch(target: target, login: { _ in }) }
let link = root.appendingPathComponent(UUID().uuidString)
try fm.createSymbolicLink(at: link, withDestinationURL: home)
rejects("Invalid profile") { try service.fetch(home: link, target: target, login: { _ in }) }
rejects("Invalid profile") { try service.fetch(home: root, login: { _ in }) }
print("✓ Older CLI fallback, mismatched quota, untrusted URLs and CLI profile isolation")
