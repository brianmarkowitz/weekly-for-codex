#if RELEASE_UPDATES
import Sparkle
import SwiftUI

// Sparkle owns the preferences. Read them again if its update dialog changes them.
@MainActor
final class AppUpdates: ObservableObject {
    let controller: SPUStandardUpdaterController
    private var observations: [NSKeyValueObservation] = []

    init() {
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        let updater = controller.updater
        let keys: [KeyPath<SPUUpdater, Bool>] = [\.automaticallyChecksForUpdates, \.automaticallyDownloadsUpdates, \.canCheckForUpdates]
        observations = keys.map { key in
            updater.observe(key, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
            }
        }
    }

    enum Mode { case manual, notify, automatic }

    var mode: Mode {
        get {
            let updater = controller.updater
            if !updater.automaticallyChecksForUpdates { return .manual }
            return updater.automaticallyDownloadsUpdates ? .automatic : .notify
        }
        set {
            let updater = controller.updater
            if newValue != .manual { updater.automaticallyChecksForUpdates = true }
            updater.automaticallyDownloadsUpdates = newValue == .automatic
            if newValue == .manual { updater.automaticallyChecksForUpdates = false }
        }
    }
}

struct UpdatePreferences: View {
    @ObservedObject var updates: AppUpdates
    var body: some View {
        Picker("App updates", selection: $updates.mode) {
            Text("Automatic").tag(AppUpdates.Mode.automatic)
            Text("Notify me").tag(AppUpdates.Mode.notify)
            Text("Manual").tag(AppUpdates.Mode.manual)
        }
        HStack {
            Text("Version " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                .foregroundStyle(.secondary)
            Spacer()
            Button("Check for Updates…") { updates.controller.checkForUpdates(nil) }
                .disabled(!updates.controller.updater.canCheckForUpdates)
        }
    }
}
#endif
