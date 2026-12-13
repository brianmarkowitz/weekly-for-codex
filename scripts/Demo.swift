import Cocoa

// Render only our own native menu using fabricated data. No Codex process runs.
@main
enum Demo {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .aqua)
        let delegate = AppDelegate()
        let menu = NSMenu()
        let samples: [Profile] = [("Personal", 26, "2027-01-04T09:30:00Z"),
                                  ("Northwind", 59, "2027-01-07T15:00:00Z")].map { name, used, date in
            let profile = Profile(nil, "Current")
            let account = Workspace(accountInfo: ["account": ["workspaceName": name]], usage: [:])
            let reset = ISO8601DateFormatter().date(from: date)!.timeIntervalSince1970
            let weekly = UsageWindow(usedPercent: used, durationMinutes: 10080, resetsAt: reset)
            profile.update(UsageSnapshot(workspace: account, primary: weekly, secondary: nil, fetchedAt: Date()))
            return profile
        }
        delegate.populate(menu, showing: samples)
        precondition(menu.items.contains { $0.title.contains("74%") })
        precondition(menu.items.contains { $0.title.contains("41%") })
        func makeInert(_ menu: NSMenu) {
            for item in menu.items {
                item.target = nil
                item.action = nil
                if let sub = item.submenu { makeInert(sub) }
            }
        }
        makeInert(menu)
        var captured = false
        let timer = Timer(timeInterval: 0.18, repeats: false) { _ in
            defer { menu.cancelTracking() }
            guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                            kCGNullWindowID) as? [[String: Any]] else { return }
            for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == getpid() {
                guard let number = window[kCGWindowNumber as String] as? CGWindowID,
                      let image = CGWindowListCreateImage(.null, .optionIncludingWindow, number,
                                                          [.boundsIgnoreFraming, .bestResolution]),
                      image.width >= 180, image.height >= 180 else { continue }
                let out = URL(fileURLWithPath: "assets/menu.png")
                let bitmap = NSBitmapImageRep(cgImage: image)
                guard let data = bitmap.representation(using: .png, properties: [:]) else { continue }
                do { try data.write(to: out); captured = true } catch { print(error) }
                return
            }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        let frame = NSScreen.main!.visibleFrame
        menu.popUp(positioning: nil, at: NSPoint(x: frame.minX + 30, y: frame.maxY - 50), in: nil)
        if !captured { print("Menu capture unavailable"); exit(1) }
    }
}
