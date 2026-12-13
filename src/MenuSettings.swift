import Foundation

struct MenuSettings: Equatable {
    enum Icon: String { case codex, gauge }
    enum Display: String { case automatic, named, compact, iconOnly }
    enum Refresh: Int { case minute = 60, fiveMinutes = 300, fifteenMinutes = 900 }

    var icon: Icon
    var display: Display
    var refresh: Refresh
    var showFiveHour: Bool
    var showPace: Bool
    var alerts: Bool

    init(defaults: UserDefaults = .standard) {
        icon = Icon(rawValue: defaults.string(forKey: "MenuIcon") ?? "") ?? .codex
        display = Display(rawValue: defaults.string(forKey: "MenuDisplay") ?? "") ?? .automatic
        refresh = Refresh(rawValue: defaults.integer(forKey: "RefreshSeconds")) ?? .minute
        showPace = defaults.object(forKey: "ShowPace") as? Bool ?? true
        alerts = defaults.bool(forKey: "WeeklyAlerts")
        showFiveHour = defaults.bool(forKey: "ShowFiveHour")
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(icon.rawValue, forKey: "MenuIcon")
        defaults.set(display.rawValue, forKey: "MenuDisplay")
        defaults.set(refresh.rawValue, forKey: "RefreshSeconds")
        defaults.set(alerts, forKey: "WeeklyAlerts")
        defaults.set(showPace, forKey: "ShowPace")
        defaults.set(showFiveHour, forKey: "ShowFiveHour")
    }
}
