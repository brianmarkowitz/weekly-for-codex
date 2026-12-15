import Cocoa
import SwiftUI
import UserNotifications

private final class SwitchChoice {
    let profile: Profile
    let target: RequestedWorkspace
    init(_ profile: Profile, _ target: RequestedWorkspace) {
        self.profile = profile
        self.target = target
    }
}

@preconcurrency @MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    #if RELEASE_UPDATES
    private lazy var updates = AppUpdates()
    #endif
    private let service = CodexUsageService()
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private var settings = MenuSettings()
    private var settingsWindow: NSWindow?
    private var refreshTimer: Timer?
    private var profiles = [Profile(nil, UserDefaults.standard.string(forKey: "PrimaryLabel") ?? "Current")]
    private var order = ProfileOrder()
    private var visibility = ProfileVisibility()
    private var visible: [Profile] { visibility.visible(in: order.arranged(profiles)) }
    private let accounts = AccountSettings()
    private var pending: Profile?
    private var loginProcess: Process?
    private var notice: String?
    private var missingCLI = false
    private let launchAgentLabel = "io.github.brianmarkowitz.WeeklyForCodex"

    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(launchAgentLabel).plist")
    }

    private var launchAtLoginEnabled: Bool {
        FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        #if RELEASE_UPDATES
        _ = updates
        #endif
        let dirs = (try? fm.contentsOfDirectory(at: profileRoot, includingPropertiesForKeys: nil)) ?? []
        func added(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
        }
        for dir in dirs.sorted(by: { added($0) < added($1) }) {
            guard isProfileHome(dir),
                  let label = try? String(contentsOf: dir.appendingPathComponent("label"), encoding: .utf8) else { continue }
            profiles.append(Profile(dir, label))
        }
        if let linked = Profile.linked() { profiles.append(linked) }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.autoenablesItems = false
        menu.delegate = self
        UNUserNotificationCenter.current().delegate = self
        statusItem?.menu = menu
        applyIcon()
        statusItem?.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        refresh()
        scheduleRefresh()
    }

    private func applyIcon() {
        statusItem?.button?.image = settings.icon.image
        statusItem?.button?.imagePosition = settings.display == .iconOnly ? .imageOnly : .imageLeading
    }

    private func scheduleRefresh() {
        refreshTimer?.invalidate()
        let interval = TimeInterval(settings.refresh.rawValue)
        refreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }
    }

    private func applySettings(_ updated: MenuSettings) {
        let previous = settings
        settings = updated
        settings.save()
        if updated.refresh != previous.refresh { scheduleRefresh() }
        applyIcon()
        render()
        if updated.alerts && !previous.alerts { refresh() }
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(settings: settings, launchAtLogin: launchAtLoginEnabled,
                                    accounts: accounts,
                                    setAccountEnabled: { [weak self] in self?.setAccountEnabled($0, $1) },
                                    moveAccount: { [weak self] in self?.moveAccount($0, to: $1) },
                                    apply: { [weak self] in self?.applySettings($0) },
                                    setLaunchAtLogin: { [weak self] in try self?.setLaunchAtLogin($0) })
            #if RELEASE_UPDATES
            let content = view.environmentObject(updates)
            #else
            let content = view
            #endif
            let window = NSWindow(contentViewController: NSHostingController(rootView: content))
            window.title = "Weekly for Codex Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTimer?.invalidate()
        let incomplete = pending.flatMap { candidate in
            profiles.contains(where: { $0 === candidate }) ? nil : candidate.home
        }
        cancelLogin()
        if let home = incomplete, isProfileHome(home) { try? fm.removeItem(at: home) }
    }

    @discardableResult
    private func row(_ text: String, _ action: Selector? = nil, _ profile: Profile? = nil, in parent: NSMenu? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = profile
        item.isEnabled = action != nil
        (parent ?? menu).addItem(item)
        return item
    }

    private func title(for profile: Profile) -> String {
        let label = profile.displayName
        let similar = profiles.filter { $0.displayName.caseInsensitiveCompare(label) == .orderedSame }
        guard similar.count > 1, let index = similar.firstIndex(where: { $0 === profile }) else { return label }
        return label + " (\(index + 1))"
    }

    @objc private func showOnly(_ item: NSMenuItem) {
        guard let p = item.representedObject as? Profile else { return }
        visibility.focus = p.localKey
        saveVisibility()
        refresh()
    }

    @objc private func showAll() {
        visibility.hidden.removeAll()
        visibility.focus = nil
        saveVisibility()
        refresh()
    }

    @objc private func hideProfile(_ item: NSMenuItem) {
        guard let profile = item.representedObject as? Profile, visible.count > 1 else { return }
        setAccountEnabled(profile.localKey, false)
    }

    private func setAccountEnabled(_ key: String, _ enabled: Bool) {
        guard let profile = profiles.first(where: { $0.localKey == key }) else { return }
        visibility.setEnabled(enabled, for: profile, in: profiles)
        saveVisibility()
        if enabled { refresh(only: profile) }
        else { render() }
    }

    private func moveAccount(_ key: String, to target: String) {
        order.move(key, to: target, in: profiles)
        render()
    }

    private func saveVisibility() {
        do {
            try visibility.save()
            notice = nil
        } catch { notice = "Couldn’t save menu preference." }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        populate(menu, showing: visible)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    private func notifyIfNeeded(_ profile: Profile) {
        guard settings.alerts, visible.contains(where: { $0 === profile }),
              let sample = profile.snapshot,
              let alert = WeeklyAlert(sample, profile: profile.localKey, defaults: .standard, now: Date()) else { return }
        let content = UNMutableNotificationContent()
        content.title = title(for: profile) + " · " + profile.percent + " weekly remaining"
        content.body = profile.detail
        content.sound = .default
        alert.mark(in: .standard)
        let request = UNNotificationRequest(identifier: alert.key, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if error != nil {
                DispatchQueue.main.async {
                    UserDefaults.standard.removeObject(forKey: alert.key)
                    self.notice = "Couldn’t deliver the alert. Check Notifications in System Settings."
                    self.render()
                }
            }
        }
    }

    private func updateAccountSettings(showing visible: [Profile]) {
        let enabled = Set(visible.map(\.localKey))
        let rows = order.arranged(profiles).map { profile -> AccountSettings.Row in
            let source: String
            if profile.linkedHome != nil { source = "Linked to T3" }
            else if profile.home == nil { source = "Current Codex login" }
            else { source = "Saved workspace" }
            return AccountSettings.Row(id: profile.localKey, title: title(for: profile), source: source,
                                       enabled: enabled.contains(profile.localKey))
        }
        if accounts.rows != rows { accounts.rows = rows }
    }

    private func render() {
        let visible = self.visible
        updateAccountSettings(showing: visible)
        let now = Date()
        let expiring = visible.contains { $0.snapshot?.bank?.warning(at: now) == true }
        statusItem?.button?.contentTintColor = expiring ? .systemOrange : nil
        let text = summary(visible, display: settings.display)
        statusItem?.button?.title = text.isEmpty ? "" : " " + text
        let tooltip = visible.isEmpty ? "No accounts enabled" : visible.map { profile -> String in
            var lines = [title(for: profile) + " · " + profile.percent + " weekly remaining", profile.detail]
            if let sample = profile.snapshot {
                if let duration = sample.countdown(at: now) { lines[1] += " · " + duration }
                if settings.showPace, let pace = sample.pace(at: now) { lines.append(pace.text) }
                if let bank = sample.bank, let label = bank.label(at: now) {
                    lines.append(label)
                    lines += bank.details(at: now)
                }
            }
            if settings.showFiveHour, let detail = profile.fiveHourDetail { lines.append(detail) }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
        statusItem?.button?.toolTip = tooltip
        statusItem?.button?.setAccessibilityLabel("Weekly for Codex")
        statusItem?.button?.setAccessibilityValue(tooltip)
        populate(menu, showing: visible)
    }

    private func workspaceTitle(_ name: String, percent: String) -> NSAttributedString {
        let label = name.count > 23 ? String(name.prefix(22)) + "…" : name
        let font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        let width = (label as NSString).size(withAttributes: [.font: font]).width
        let tab = NSMutableParagraphStyle()
        tab.tabStops = [NSTextTab(textAlignment: .right, location: max(286, width + 65))]
        let text = NSMutableAttributedString(string: label + "\t" + percent, attributes: [
            .font: font, .paragraphStyle: tab
        ])
        text.addAttribute(.font, value: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold),
                          range: NSRange(location: text.length - percent.utf16.count, length: percent.utf16.count))
        return text
    }

    func populate(_ menu: NSMenu, showing shown: [Profile]) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        let now = Date()
        row(shown.isEmpty ? "No accounts enabled" : "WEEKLY REMAINING", in: menu)
        for p in shown {
            let item = row(title(for: p) + "     " + p.percent, in: menu)
            item.attributedTitle = workspaceTitle(title(for: p), percent: p.percent)
            item.isEnabled = true
            let sub = NSMenu()
            sub.autoenablesItems = false
            item.submenu = sub
            if let email = p.workspace?.email { row(email, in: sub) }
            if let last = p.snapshot?.fetchedAt {
                row("Updated " + DateFormatter.localizedString(from: last, dateStyle: .none, timeStyle: .short), in: sub)
            }
            if let bank = p.snapshot?.bank, let label = bank.label(at: now) {
                sub.addItem(.separator())
                row(label, in: sub)
                for detail in bank.details(at: now) { row(detail, in: sub) }
                sub.addItem(.separator())
            }
            if p.linkedHome != nil {
                row("Linked to T3 · Manage sign-in in T3", in: sub)
            } else if p.home == nil {
                row("Follows your active Codex login", in: sub)
            } else {
                let switcher = row("Switch Workspace", in: sub)
                let choices = NSMenu()
                choices.autoenablesItems = false
                switcher.submenu = choices
                switcher.isEnabled = pending == nil && !p.busy
                if p.choices.isEmpty {
                    row("No workspaces listed by Codex", in: choices)
                    row("Update the CLI or sign in again", in: choices)
                }
                for target in p.choices {
                    let option = row(choiceTitle(target, in: p), #selector(switchWorkspace(_:)), in: choices)
                    option.representedObject = SwitchChoice(p, target)
                    if target.id == p.selection?.id && !p.failed {
                        option.state = .on
                        option.isEnabled = false
                    }
                }
                if p.failed {
                    row("Sign In Again…", #selector(reconnect(_:)), p, in: sub).isEnabled = pending == nil && !p.busy
                }
            }
            sub.addItem(.separator())
            if shown.count > 1 { row("Show Only This Workspace", #selector(showOnly(_:)), p, in: sub) }
            if shown.count > 1 { row("Hide This Workspace", #selector(hideProfile(_:)), p, in: sub) }
            if p.linkedHome == nil { row("Rename…", #selector(renameProfile(_:)), p, in: sub) }
            if p.home != nil {
                row("Remove Workspace…", #selector(removeProfile(_:)), p, in: sub).isEnabled = !p.busy
            }
            if let first = shown.prefix(while: { $0 !== p }).first(where: { other in
                guard let a = other.workspace, let b = p.workspace else { return false }
                return a.matches(b)
            }) {
                row("Same workspace and member as " + title(for: first), in: menu)
            }
            if let sample = p.snapshot {
                let view = NSHostingView(rootView: UsageView(sample: sample, detail: p.detail, showPace: settings.showPace, now: now))
                view.setFrameSize(view.fittingSize)
                row(p.detail, in: menu).view = view
            } else {
                row(p.detail, in: menu)
            }
            if settings.showFiveHour, let detail = p.fiveHourDetail { row(detail, in: menu) }
            menu.addItem(.separator())
        }
        if shown.count < profiles.count { row("Show All Workspaces", #selector(showAll), in: menu) }
        if missingCLI && !shown.isEmpty { row("Install or update the Codex CLI", in: menu) }
        if let message = notice { row(message, in: menu) }
        if pending != nil {
            row("Complete sign-in in your browser…", in: menu)
            row("Cancel Sign-In", #selector(cancelLogin), in: menu)
        } else {
            row("Add Account or Workspace…", #selector(signInCurrent), in: menu)
        }
        row("Refresh Now", #selector(refreshNow), in: menu).isEnabled = shown.contains { !$0.busy }
        row("Settings…", #selector(showSettings), in: menu).keyEquivalent = ","
        #if RELEASE_UPDATES
        let check = row("Check for Updates…", #selector(checkForUpdates), in: menu)
        check.isEnabled = updates.controller.updater.canCheckForUpdates && pending == nil
        #endif
        menu.addItem(.separator())
        row("Quit Weekly for Codex", #selector(quitClicked), in: menu)
    }

    #if RELEASE_UPDATES
    @objc private func checkForUpdates() {
        updates.controller.checkForUpdates(nil)
    }
    #endif

    @objc private func refreshNow() {
        notice = nil
        refresh(manual: true)
    }

    private func refresh(manual: Bool = false, only profile: Profile? = nil) {
        for p in visible where !p.busy && (profile == nil || p === profile) {
            p.busy = true
            let list = p.home != nil && (manual || Date().timeIntervalSince(p.lastList) >= 900)
            DispatchQueue.global(qos: .utility).async {
                let result = Result { try self.service.readUsage(home: p.home, linked: p.linkedHome, listWorkspaces: list) }
                DispatchQueue.main.async {
                    p.busy = false
                    self.missingCLI = false
                    if case .failure(MonitorError.codexNotFound) = result { self.missingCLI = true }
                    if p.update(try? result.get(), listed: list) { self.notifyIfNeeded(p) }
                    self.render()
                }
            }
        }
        render()
    }

    private func ask(_ p: Profile) -> String? {
        let alert = NSAlert()
        alert.messageText = "Rename workspace"
        alert.informativeText = "This label is only used in the menu bar. Your ChatGPT workspace name stays the same."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 285, height: 24))
        field.stringValue = p.name == "Workspace" ? (p.workspace?.displayName ?? p.name) : p.name
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let label = String(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
        if label.isEmpty || profiles.contains(where: { $0 !== p && $0.name.caseInsensitiveCompare(label) == .orderedSame }) {
            notice = "Choose a unique, nonempty label."
            render()
            return nil
        }
        return label
    }

    @objc private func renameProfile(_ sender: NSMenuItem) {
        guard let p = sender.representedObject as? Profile, let name = ask(p) else { return }
        do { try p.rename(name); notice = nil } catch { notice = "Couldn’t save that label." }
        render()
    }

    @objc private func removeProfile(_ sender: NSMenuItem) {
        guard let p = sender.representedObject as? Profile, let home = p.home, isProfileHome(home), !p.busy else { return }
        let alert = NSAlert()
        alert.messageText = "Remove \(title(for: p)) from the menu bar?"
        alert.informativeText = "This deletes only the monitor’s local sign-in for this workspace. Your ChatGPT workspace and its data stay intact."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Remove")
        NSApp.activate(ignoringOtherApps: true)
        p.busy = true
        defer { p.busy = false; render() }
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            try fm.removeItem(at: home)
            profiles.removeAll { $0 === p }
            notice = nil
            if visibility.focus == p.localKey {
                visibility.focus = nil
                saveVisibility()
                refresh()
            }
        } catch { notice = "Couldn’t remove this profile." }
    }

    @objc private func signInCurrent() {
        guard pending == nil else { return }
        do {
            startLogin(Profile(try createProfileHome(), "Workspace"))
        } catch {
            notice = "Couldn’t create a local sign-in."
            render()
        }
    }

    @objc private func reconnect(_ item: NSMenuItem) {
        guard let p = item.representedObject as? Profile else { return }
        startLogin(p)
    }

    @objc private func switchWorkspace(_ item: NSMenuItem) {
        guard let choice = item.representedObject as? SwitchChoice else { return }
        startLogin(choice.profile, target: choice.target)
    }

    private func choiceTitle(_ target: RequestedWorkspace, in p: Profile) -> String {
        let duplicates = p.choices.filter { $0.title.caseInsensitiveCompare(target.title) == .orderedSame }
        return duplicates.count > 1 ? target.title + " · " + target.id.uuidString.suffix(6) : target.title
    }

    // A normal ChatGPT sign-in may skip the workspace picker entirely.
    // Offer Codex's own list even if the login duplicated an existing row.
    private func chooseWorkspace(_ p: Profile) {
        guard p.choices.count > 1 else { return }
        p.busy = true
        let alert = NSAlert()
        alert.messageText = "Which workspace should this row track?"
        alert.informativeText = "You can change this later under Switch Workspace. Add the same account again to track another workspace alongside it."
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 28))
        popup.autoenablesItems = false
        popup.addItems(withTitles: p.choices.map { choiceTitle($0, in: p) })
        popup.selectItem(at: p.choices.firstIndex { $0.id == p.selection?.id } ?? 0)
        alert.accessoryView = popup
        alert.addButton(withTitle: "Track Workspace")
        alert.addButton(withTitle: "Keep Current")
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        p.busy = false
        guard response == .alertFirstButtonReturn, p.choices.indices.contains(popup.indexOfSelectedItem) else { return }
        let target = p.choices[popup.indexOfSelectedItem]
        if target.id != p.selection?.id { startLogin(p, target: target) }
    }

    @objc private func cancelLogin() {
        guard let p = pending else { return }
        if let proc = loginProcess, proc.isRunning { proc.terminate() }
        if profiles.contains(where: { $0 === p }) { p.update(nil) }
        pending = nil
        loginProcess = nil
        notice = "Sign-in canceled."
        render()
    }

    private func startLogin(_ p: Profile, target: RequestedWorkspace? = nil) {
        guard pending == nil, !p.busy, let home = p.home else { return }
        let adding = !profiles.contains { $0 === p }
        let saved = p.selection
        pending = p
        notice = nil
        p.busy = true
        render()
        DispatchQueue.global(qos: .userInitiated).async {
            let login: (URL) throws -> Void = { url in
                let opened = DispatchQueue.main.sync {
                    self.pending === p && NSWorkspace.shared.open(url)
                }
                if !opened { throw MonitorError.invalidResponse("Browser unavailable") }
            }
            let started: (Process) -> Void = { proc in
                let register: @MainActor () -> Void = {
                    if self.pending === p { self.loginProcess = proc }
                    else if proc.isRunning { proc.terminate() }
                }
                DispatchQueue.main.sync { register() }
            }
            let result: UsageSnapshot?
            if let target = target {
                result = try? self.service.fetch(home: home, target: target, login: login, started: started)
            } else {
                result = try? self.service.signIn(home: home, saved: saved, login: login, started: started)
            }
            DispatchQueue.main.async {
                var keep = !adding
                defer {
                    if !keep && isProfileHome(home) { try? fm.removeItem(at: home) }
                    self.render()
                }
                p.busy = false
                guard self.pending === p else { return }
                self.pending = nil
                self.loginProcess = nil
                guard p.update(result, switchingTo: target, listed: true) else {
                    self.notice = target == nil ? "Couldn’t verify sign-in and usage." : "Couldn’t verify the chosen workspace."
                    return
                }
                if adding {
                    do { try p.rename("Workspace") }
                    catch { self.notice = "Couldn’t save this sign-in."; return }
                    keep = true
                    self.profiles.append(p)
                    if self.visibility.focus != nil {
                        self.visibility.focus = p.localKey
                        self.saveVisibility()
                    }
                }
                self.notice = "Connected " + self.title(for: p)
                if adding { self.chooseWorkspace(p) }
            }
        }
    }

    @objc private func quitClicked() { NSApp.terminate(nil) }

    private func setLaunchAtLogin(_ enabled: Bool) throws {
        let fm = FileManager.default
        let url = launchAgentURL

        if !enabled {
            if fm.fileExists(atPath: url.path) {
                try fm.removeItem(at: url)
            }
            return
        }

        let directory = url.deletingLastPathComponent()
        try fm.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: nil
        )

        let appPath = Bundle.main.bundlePath
        let plist: [String: Any] = [
            "Label": launchAgentLabel,
            "ProgramArguments": [
                "/usr/bin/open",
                "-g",
                appPath
            ],
            "RunAtLoad": true,
            "ProcessType": "Interactive"
        ]

        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: url, options: .atomic)
    }
}
