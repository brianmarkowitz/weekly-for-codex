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

let domain = "WeeklyForCodex.tests." + UUID().uuidString
let defaults = UserDefaults(suiteName: domain)!
defer { defaults.removePersistentDomain(forName: domain) }
var preferences = MenuSettings(defaults: defaults)
precondition(preferences.icon == .codex && preferences.display == .automatic)
precondition(!preferences.showFiveHour && preferences.refresh == .minute)
preferences.icon = .gauge
preferences.display = .iconOnly
preferences.showFiveHour = true
preferences.refresh = .fifteenMinutes
preferences.save(to: defaults)
precondition(MenuSettings(defaults: defaults) == preferences)
defaults.set(0, forKey: "RefreshSeconds")
defaults.set("unknown", forKey: "MenuIcon")
let recovered = MenuSettings(defaults: defaults)
precondition(recovered.icon == .codex && recovered.refresh == .minute && recovered.showFiveHour)
print("✓ Defaults, persistence and recovery from invalid menu preferences")

let a = Profile(nil, "Current")
let b = Profile(home, "Workspace")
var opened = false
let personal = try service.fetch(home: home, login: { url in
    precondition(url.host == "auth.openai.com" && url.query == nil)
    opened = true
})
precondition(personal.bank?.count == 2 && personal.bank?.expirations.count == 1)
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
    precondition(summary([b], display: .compact) == "18%")
    precondition(summary([a, b], display: .iconOnly).isEmpty)
    precondition(a.fiveHourDetail == "5-hour · 88% left" && b.fiveHourDetail == a.fiveHourDetail)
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
let testFocus = root.appendingPathComponent("menu-profile")
var visibility = ProfileVisibility(defaults: defaults, focusURL: testFocus)
precondition(visibility.visible(in: [a, b]).count == 2)
visibility.focus = b.localKey
precondition(visibility.visible(in: [a, b]).first === b)
precondition(visibility.visible(in: [a]).first === a)
try b.rename("Work")
precondition(b.displayName == "Work · Northwind")
b.update(nil)
precondition(b.percent == "!" && b.snapshot == nil && b.fiveHourDetail == nil)
let timed = UsageWindow(usedPercent: 9, durationMinutes: 300, resetsAt: 1800150000)
let different = UsageWindow(usedPercent: 4, durationMinutes: 60, resetsAt: nil)
precondition(a.update(UsageSnapshot(workspace: personal.workspace, primary: timed, secondary: nil, fetchedAt: Date())))
precondition(a.fiveHourDetail?.hasPrefix("5-hour · 91% left · Resets ") == true)
precondition(a.update(UsageSnapshot(workspace: personal.workspace, primary: different, secondary: personal.weekly, fetchedAt: Date())))
precondition(a.fiveHourDetail == nil && a.percent == "63%")
print("✓ Display formats, optional five-hour reset and missing or unrelated limit windows")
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

let now = Date(timeIntervalSince1970: 1800150000)
let edge = now.addingTimeInterval(48 * 3600)
func testCredit(_ id: String, _ seconds: Double, status: String = "available") -> [String:Any] {
    ["id": id, "status": status, "expiresAt": now.timeIntervalSince1970 + seconds]
}
let bank = ResetBank(["availableCount": 4, "credits": [
    testCredit("late", 3 * 86400), testCredit("used", 3, status: "redeemed"),
    testCredit("next", 48 * 3600), testCredit("next", 48 * 3600),
    ["id":"perm", "status":"available", "expiresAt":NSNull()]
]] as [String: Any])!
precondition(bank.warning(at: now) && !bank.warning(at: now.addingTimeInterval(-1)))
precondition(bank.next(at: now) == edge && bank.remaining(at: now) == 4)
precondition(bank.remaining(at: edge) == 3 && bank.permanent == 1)
precondition(bank.details(at: now).last == "Expiry unavailable for 1")
precondition(!bank.warning(at: now.addingTimeInterval(3 * 86400)))
precondition(ResetBank(["availableCount":0]) == nil && ResetBank(nil) == nil)
let noDates = ResetBank(["availableCount":1, "credits":NSNull()] as [String: Any])!
precondition(!noDates.warning(at: now) && noDates.label(at: now) == "1 banked reset")
precondition(noDates.details(at: now) == ["Expiry unavailable for 1"])
func sample(_ left: Int, _ until: Double = 302400, workspace: Workspace = personal.workspace) -> UsageSnapshot {
    let weekly = UsageWindow(usedPercent:100-left, durationMinutes:10080, resetsAt:now.timeIntervalSince1970 + until)
    return UsageSnapshot(workspace:workspace, primary:weekly, secondary:nil, fetchedAt:now)
}
precondition(sample(70).countdown(at: now) == "In 3d 12h")
precondition(sample(70).pace(at: now)?.risk == false && sample(30).pace(at: now)?.risk == true)
precondition(sample(10, -5).pace(at: now) == nil && sample(10, -5).countdown(at: now) == "Reset due")
precondition(sample(99,604700).pace(at: now)?.text.hasPrefix("Estimating") == true)
precondition(onlyShort.countdown(at: now) == nil)
func alert(_ percent: Int, until: Double = 302400) -> WeeklyAlert? {
    WeeklyAlert(sample(percent,until),profile:"a",defaults:defaults,now:now)
}
precondition(alert(21) == nil && alert(0,until:-10) == nil)
for limit in [20,10,5] {
    let event = alert(limit)!
    precondition(event.level == limit)
    event.mark(in:defaults)
    precondition(alert(limit) == nil && alert(limit-1) == nil)
}
precondition(alert(20) == nil && alert(19,until:400000) != nil)
precondition(WeeklyAlert(sample(3,workspace: b.workspace ?? reconnected.workspace),profile:"b",defaults:defaults,now:now)?.level == 5)
precondition(!preferences.alerts && preferences.showPace)
preferences.alerts = true
preferences.showPace = false
preferences.save(to: defaults)
precondition(MenuSettings(defaults: defaults) == preferences)
print("✓ Banked reset count, expiry at 48 hours, partial data, countdown, pace and alert deduplication")

defaults.set(["folder": home.lastPathComponent, "workspaceID": target.id.uuidString, "name":target.title], forKey:"LinkedCodexProfile")
let linked = Profile.linked(defaults:defaults)!
precondition(linked.home == nil && linked.linkedHome != nil && linked.localKey != b.localKey)
precondition(!linked.update(personal) && linked.snapshot == nil && linked.mismatch)
precondition(linked.update(reconnected) && linked.percent == "18%")
precondition((try? linked.rename("Other")) == nil)
let duplicate = Profile(home,"Workspace")
precondition(a.update(personal))
let profiles = [a, duplicate, linked]
defaults.set([duplicate.localKey], forKey: "HiddenProfiles")
visibility = ProfileVisibility(defaults: defaults, focusURL: testFocus)
let shown = visibility.visible(in: profiles)
precondition(shown.count == 2 && shown[0] === a && shown[1] === linked)
precondition(summary(shown,display:.named) == "Personal 63% · Northwind 18%")
visibility.focus = linked.localKey
try visibility.save(to: defaults, focusURL: testFocus)
visibility = ProfileVisibility(defaults: defaults, focusURL: testFocus)
precondition(visibility.visible(in: profiles).map(\.localKey) == [linked.localKey])
var onlyLinked = visibility
onlyLinked.setEnabled(false, for: linked, in: profiles)
precondition(onlyLinked.visible(in: profiles).isEmpty)
visibility.setEnabled(true, for: duplicate, in: profiles)
precondition(visibility.visible(in: profiles).map(\.localKey) == [duplicate.localKey, linked.localKey])
visibility.setEnabled(false, for: linked, in: profiles)
visibility.setEnabled(false, for: duplicate, in: profiles)
try visibility.save(to: defaults, focusURL: testFocus)
visibility = ProfileVisibility(defaults: defaults, focusURL: testFocus)
precondition(visibility.focus == nil && visibility.visible(in: profiles).isEmpty)
precondition(summary(visibility.visible(in: profiles)).isEmpty)
visibility.setEnabled(true, for: a, in: profiles)
try visibility.save(to: defaults, focusURL: testFocus)
visibility = ProfileVisibility(defaults: defaults, focusURL: testFocus)
precondition(visibility.visible(in: profiles).map(\.localKey) == [a.localKey])
precondition(duplicate.selection == target && linked.selection == target)
print("✓ Account switches preserve focus choices, allow all off and restore individual accounts")
var order = ProfileOrder(defaults: defaults)
precondition(order.arranged(profiles).map(\.localKey) == profiles.map(\.localKey))
order.move(linked.localKey, to: a.localKey, in: profiles, defaults: defaults)
order.move(a.localKey, to: duplicate.localKey, in: profiles, defaults: defaults)
order = ProfileOrder(defaults: defaults)
let reordered = order.arranged(profiles)
precondition(reordered.map(\.localKey) == [linked.localKey, duplicate.localKey, a.localKey])
precondition(visibility.visible(in: reordered).map(\.localKey) == [a.localKey])
visibility.setEnabled(true, for: linked, in: profiles)
precondition(summary(visibility.visible(in: reordered)) == "18% · 63%")
visibility.focus = a.localKey
precondition(visibility.visible(in: reordered).map(\.localKey) == [a.localKey])
let added = Profile(root.appendingPathComponent(UUID().uuidString), "Northwind")
precondition(order.arranged([a, added, linked]).map(\.localKey) == [linked.localKey, a.localKey, added.localKey])
order.move("missing", to: a.localKey, in: profiles, defaults: defaults)
precondition(order.arranged(profiles).map(\.localKey) == reordered.map(\.localKey))
defaults.set([linked.localKey, "missing", linked.localKey], forKey: "ProfileOrder")
precondition(ProfileOrder(defaults: defaults).arranged(profiles).map(\.localKey) == [linked.localKey, a.localKey, duplicate.localKey])
print("✓ Moves up and down, saved order, hidden and focused accounts, additions and stale keys")
try mode("normal")
let linkedSample = try service.readUsage(home:nil,linked:home,listWorkspaces:false)
precondition(linkedSample.weekly?.remainingPercent == 63 && linkedSample.choices.isEmpty)
print("✓ Linked workspace identity, isolated access, hidden duplicates, order and labels")
