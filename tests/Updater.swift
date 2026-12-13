import Cocoa
import Sparkle

@main
struct UpdaterTest {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let updates = AppUpdates()
        let u = updates.controller.updater
        precondition(u.feedURL?.scheme == "https" && u.feedURL?.lastPathComponent == "appcast.xml")
        precondition(updates.mode == .automatic && u.updateCheckInterval == 86400)
        updates.mode = .notify
        precondition(updates.mode == .notify)
        updates.mode = .manual
        precondition(updates.mode == .manual)
        updates.mode = .automatic
        precondition(updates.mode == .automatic)
        updates.mode = .manual
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        print("✓ Update feed, daily schedule and three update modes")
    }
}
