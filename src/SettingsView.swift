import SwiftUI
import UserNotifications

extension MenuSettings.Icon {
    private static let codexImage: NSImage = {
        guard let image = NSImage(named: "chatgptTemplate") else { return Gauge.menuIcon }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    var image: NSImage { self == .codex ? Self.codexImage : Gauge.menuIcon }
}

final class AccountSettings: ObservableObject {
    struct Row: Identifiable, Equatable {
        let id: String
        let title: String
        let source: String
        let enabled: Bool
    }

    @Published var rows = [Row]()
}

struct SettingsView: View {
    #if RELEASE_UPDATES
    @EnvironmentObject private var updates: AppUpdates
    private let panelHeight: CGFloat = 614
    #else
    private let panelHeight: CGFloat = 540
    #endif
    @State var settings: MenuSettings
    @State var launchAtLogin: Bool
    @ObservedObject var accounts: AccountSettings
    let setAccountEnabled: (String, Bool) -> Void
    let apply: (MenuSettings) -> Void
    let setLaunchAtLogin: (Bool) throws -> Void
    @State private var loginError = false
    @State private var permissionError = false
    @State private var requesting = false

    var body: some View {
        Form {
            Section("Accounts") {
                ForEach(accounts.rows) { account in
                    Toggle(isOn: Binding(get: { account.enabled }, set: { setAccountEnabled(account.id, $0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.title)
                            Text(account.source).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Turning off an account hides it and pauses usage checks and alerts. You stay signed in.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Menu bar") {
                LabeledContent("Icon") {
                    Picker("Icon", selection: $settings.icon) {
                        Text("Codex").tag(MenuSettings.Icon.codex)
                        Text("Gauge").tag(MenuSettings.Icon.gauge)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                Picker("Display", selection: $settings.display) {
                    Text("Automatic").tag(MenuSettings.Display.automatic)
                    Text("Names and percentages").tag(MenuSettings.Display.named)
                    Text("Icon and percentage").tag(MenuSettings.Display.compact)
                    Text("Icon only").tag(MenuSettings.Display.iconOnly)
                }
                LabeledContent("Preview") {
                    HStack(spacing: 5) {
                        Image(nsImage: settings.icon.image)
                        if settings.display != .iconOnly && accounts.rows.contains(where: \.enabled) {
                            Text(settings.display == .named ? "Home 74% · Work 41%" : (settings.display == .automatic ? "Work 74%" : "74%")).monospacedDigit()
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityElement(children: .combine)
                }
            }
            Section("Usage") {
                Picker("Refresh every", selection: $settings.refresh) {
                    Text("1 minute").tag(MenuSettings.Refresh.minute)
                    Text("5 minutes").tag(MenuSettings.Refresh.fiveMinutes)
                    Text("15 minutes").tag(MenuSettings.Refresh.fifteenMinutes)
                }
                Toggle("Show weekly pace estimate", isOn: $settings.showPace)
                Toggle("Show five-hour limit when available", isOn: $settings.showFiveHour)
            }
            Section("Notifications") {
                Toggle("Weekly low balance alerts", isOn: Binding(get: { settings.alerts }, set: { enabled in
                    guard enabled else { settings.alerts = false; return }
                    requesting = true
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                        DispatchQueue.main.async {
                            requesting = false
                            settings.alerts = granted
                            permissionError = !granted
                        }
                    }
                })).disabled(requesting)
                Text("Alerts at 20%, 10% and 5% remaining for visible workspaces.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                #if RELEASE_UPDATES
                UpdatePreferences(updates: updates)
                #endif
                Toggle("Launch at login", isOn: Binding(get: { launchAtLogin }, set: { enabled in
                    do {
                        try setLaunchAtLogin(enabled)
                        launchAtLogin = enabled
                    } catch { loginError = true }
                }))
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .frame(width: 438, height: panelHeight)
        .onChange(of: settings, perform: apply)
        .alert("Notifications unavailable", isPresented: $permissionError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Allow notifications for this app in System Settings → Notifications, then try again.")
        }
        .alert("Couldn’t update Launch at Login", isPresented: $loginError) {
            Button("OK", role: .cancel) {}
        }
    }
}
