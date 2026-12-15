import SwiftUI
import UniformTypeIdentifiers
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

private struct AccountDrag: Codable, Transferable {
    let id: String

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: UTType(exportedAs: "io.github.brianmarkowitz.weeklyforcodex.account"))
            .visibility(.ownProcess)
    }
}

private struct AccountRow: View {
    let account: AccountSettings.Row
    let previous: String?
    let next: String?
    let setEnabled: (String, Bool) -> Void
    let move: (String, String) -> Void
    @State private var targeted = false

    var body: some View {
        HStack(spacing: 10) {
            if previous != nil || next != nil {
                Image(systemName: "line.3.horizontal")
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 28)
                    .contentShape(Rectangle())
                    .draggable(AccountDrag(id: account.id)) { Text(account.title).padding(6) }
                    .help("Drag to reorder")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(account.title)
                Text(account.source).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if previous != nil || next != nil {
                moveButton("chevron.up", "Move up", previous)
                moveButton("chevron.down", "Move down", next)
            }
            Toggle(account.title, isOn: Binding(get: { account.enabled }, set: { setEnabled(account.id, $0) }))
                .labelsHidden()
        }
        .contentShape(Rectangle())
        .background(targeted ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .dropDestination(for: AccountDrag.self) { items, _ in
            guard let source = items.first, source.id != account.id else { return false }
            move(source.id, account.id)
            return true
        } isTargeted: { targeted = $0 }
    }

    private func moveButton(_ symbol: String, _ label: String, _ target: String?) -> some View {
        Button {
            if let target = target { move(account.id, target) }
        } label: {
            Image(systemName: symbol).frame(width: 18, height: 22)
        }
        .buttonStyle(.borderless)
        .disabled(target == nil)
        .help(label)
        .accessibilityLabel(label + " · " + account.title)
    }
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
    let moveAccount: (String, String) -> Void
    let apply: (MenuSettings) -> Void
    let setLaunchAtLogin: (Bool) throws -> Void
    @State private var loginError = false
    @State private var permissionError = false
    @State private var requesting = false

    var body: some View {
        let rows = accounts.rows
        Form {
            Section("Accounts") {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, account in
                    AccountRow(account: account,
                               previous: index > 0 ? rows[index - 1].id : nil,
                               next: index + 1 < rows.count ? rows[index + 1].id : nil,
                               setEnabled: setAccountEnabled, move: moveAccount)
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
                        if settings.display != .iconOnly && rows.contains(where: \.enabled) {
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
