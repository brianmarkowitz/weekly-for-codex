import Cocoa

private final class SwitchChoice {
    let profile: Profile
    let target: RequestedWorkspace
    init(_ profile: Profile, _ target: RequestedWorkspace) {
        self.profile = profile
        self.target = target
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let service = CodexUsageService()
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private var profiles = [Profile(nil, UserDefaults.standard.string(forKey: "PrimaryLabel") ?? "Current")]
    private var focus = try? String(contentsOf: focusFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    private var visible: [Profile] { visibleProfiles(profiles, focus: focus) }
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
        let dirs = (try? fm.contentsOfDirectory(at: profileRoot, includingPropertiesForKeys: nil)) ?? []
        func added(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
        }
        for dir in dirs.sorted(by: { added($0) < added($1) }) {
            guard isProfileHome(dir),
                  let label = try? String(contentsOf: dir.appendingPathComponent("label"), encoding: .utf8) else { continue }
            profiles.append(Profile(dir, label))
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.autoenablesItems = false
        statusItem?.menu = menu
        statusItem?.button?.image = Gauge.menuIcon
        statusItem?.button?.imagePosition = .imageLeading
        statusItem?.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        refresh()
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func applicationWillTerminate(_ notification: Notification) {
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
        setFocus(p)
    }

    @objc private func showAll() { setFocus(nil) }
    private func setFocus(_ p: Profile?, refreshImmediately: Bool = true) {
        focus = p?.localKey
        do {
            try (focus ?? "").write(to: focusFile, atomically: true, encoding: .utf8)
            notice = nil
        } catch { notice = "Couldn’t save menu preference." }
        render()
        if refreshImmediately { refresh() }
    }

    private func render() {
        statusItem?.button?.title = " " + summary(visible)
        statusItem?.button?.toolTip = visible.map { title(for: $0) + " · " + $0.percent + " weekly remaining" }
            .joined(separator: "\n")
        populate(menu, showing: visible)
    }

    private func workspaceTitle(_ name: String, percent: String) -> NSAttributedString {
        let label = name.count > 23 ? String(name.prefix(22)) + "…" : name
        let font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        let width = (label as NSString).size(withAttributes: [.font: font]).width
        let tab = NSMutableParagraphStyle()
        tab.tabStops = [NSTextTab(textAlignment: .right, location: max(195, width + 65))]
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
        row("WEEKLY REMAINING", in: menu)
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
            if p.home == nil {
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
            row("Rename…", #selector(renameProfile(_:)), p, in: sub)
            if p.home != nil {
                row("Remove Workspace…", #selector(removeProfile(_:)), p, in: sub).isEnabled = !p.busy
            }
            if let first = shown.prefix(while: { $0 !== p }).first(where: { other in
                guard let a = other.workspace, let b = p.workspace else { return false }
                return a.matches(b)
            }) {
                row("Same workspace and member as " + title(for: first), in: menu)
            }
            row(p.detail, in: menu)
            menu.addItem(.separator())
        }
        if shown.count < profiles.count { row("Show All Workspaces", #selector(showAll), in: menu) }
        if missingCLI { row("Install or update the Codex CLI", in: menu) }
        if let message = notice { row(message, in: menu) }
        if pending != nil {
            row("Complete sign-in in your browser…", in: menu)
            row("Cancel Sign-In", #selector(cancelLogin), in: menu)
        } else {
            row("Add Account or Workspace…", #selector(signInCurrent), in: menu)
        }
        row("Refresh Now", #selector(refreshNow), in: menu).isEnabled = shown.contains { !$0.busy }
        row("Launch at Login", #selector(launchAtLoginClicked(_:)), in: menu).state = launchAtLoginEnabled ? .on : .off
        menu.addItem(.separator())
        row("Quit Weekly for Codex", #selector(quitClicked), in: menu)
    }

    @objc private func refreshNow() {
        notice = nil
        refresh(manual: true)
    }

    private func refresh(manual: Bool = false) {
        for p in visible where !p.busy {
            p.busy = true
            let list = p.home != nil && (manual || Date().timeIntervalSince(p.lastList) >= 900)
            DispatchQueue.global(qos: .utility).async {
                let result = Result { try self.service.fetch(home: p.home, listWorkspaces: list) }
                DispatchQueue.main.async {
                    p.busy = false
                    self.missingCLI = false
                    if case .failure(MonitorError.codexNotFound) = result { self.missingCLI = true }
                    p.update(try? result.get(), listed: list)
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
            if focus == p.localKey { setFocus(nil) }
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
                DispatchQueue.main.sync {
                    if self.pending === p { self.loginProcess = proc }
                    else if proc.isRunning { proc.terminate() }
                }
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
                    let wasFocused = self.visible.count < self.profiles.count
                    self.profiles.append(p)
                    if wasFocused { self.setFocus(p, refreshImmediately: false) }
                }
                self.notice = "Connected " + self.title(for: p)
                if adding { self.chooseWorkspace(p) }
            }
        }
    }

    @objc private func quitClicked() { NSApp.terminate(nil) }
    @objc private func launchAtLoginClicked(_ sender: NSMenuItem) {
        do {
            try setLaunchAtLogin(!launchAtLoginEnabled)
            sender.state = launchAtLoginEnabled ? .on : .off
        } catch {
            notice = "Couldn’t update Launch at Login"; render()
        }
    }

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
