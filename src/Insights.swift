import Foundation
import CryptoKit

struct ResetBank {
    let count: Int
    let expirations: [Date]
    let permanent: Int

    init?(_ raw: Any?) {
        guard let summary = raw as? [String: Any],
              let count = summary["availableCount"] as? Int, count > 0 else { return nil }
        self.count = count
        // Details may be omitted or capped. The server count remains authoritative.
        var dates = [Date]()
        var unlimited = 0
        var seen = Set<String>()
        for credit in summary["credits"] as? [[String: Any]] ?? [] {
            guard credit["status"] as? String == "available",
                  let id = credit["id"] as? String, seen.insert(id).inserted else { continue }
            if let seconds = credit["expiresAt"] as? TimeInterval {
                dates.append(Date(timeIntervalSince1970: seconds))
            } else if credit["expiresAt"] is NSNull { unlimited += 1 }
        }
        expirations = Array(dates.sorted().prefix(count))
        permanent = min(unlimited, count - expirations.count)
    }

    func remaining(at now: Date) -> Int {
        count - expirations.filter { $0 <= now }.count
    }

    func next(at now: Date) -> Date? { expirations.first { $0 > now } }

    func warning(at now: Date) -> Bool {
        guard let date = next(at: now) else { return false }
        return date.timeIntervalSince(now) <= 48 * 3600
    }

    func label(at now: Date) -> String? {
        let n = remaining(at: now)
        guard n > 0 else { return nil }
        return "\(n) banked reset" + (n == 1 ? "" : "s")
    }

    func details(at now: Date) -> [String] {
        let dates = expirations.filter { $0 > now }
        var result = Dictionary(grouping: dates, by: { $0 }).sorted { $0.key < $1.key }.map { date, entries in
            let prefix = entries.count == 1 ? "Expires " : "\(entries.count) expire "
            return prefix + date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        }
        if permanent > 0 { result.append("\(permanent) without expiry") }
        let unknown = count - permanent - expirations.count
        if unknown > 0 { result.append("Expiry unavailable for \(unknown)") }
        return result
    }
}

func durationLabel(_ seconds: TimeInterval) -> String {
    guard seconds >= 60 else { return "<1m" }
    let minutes = Int(seconds / 60)
    let hours = minutes / 60
    if hours >= 24 { return "\(hours / 24)d \(hours % 24)h" }
    if hours > 0 { return "\(hours)h \(minutes % 60)m" }
    return "\(minutes)m"
}

extension UsageSnapshot {
    var weeklyReset: Date? { weekly?.resetsAt.map(Date.init(timeIntervalSince1970:)) }
    func countdown(at now: Date) -> String? {
        guard let date = weeklyReset else { return nil }
        return date > now ? "In " + durationLabel(date.timeIntervalSince(now)) : "Reset due"
    }

    // Compare the fraction used with the fraction of the seven-day window elapsed.
    // Anchor the estimate to the sample time, even when the user opens the menu later.
    func pace(at now: Date) -> (text: String, risk: Bool)? {
        guard let reset = weeklyReset, reset > now, let week = weekly else { return nil }
        let length: TimeInterval = 7 * 86400
        let elapsed = length - reset.timeIntervalSince(fetchedAt)
        guard elapsed >= 0, elapsed < length else { return nil }
        if week.remainingPercent == 0 { return ("Weekly limit reached", true) }
        guard elapsed >= 3600 else { return ("Estimating pace after the first hour", false) }
        let used = Double(100 - week.remainingPercent)
        if used == 0 { return ("On track · No usage yet", false) }
        let projected = length * used / elapsed
        if projected > 100 {
            let early = length - elapsed * 100 / used
            return ("At this pace · May run out " + durationLabel(early) + " early", true)
        }
        return ("On track · ~\(Int((100 - projected).rounded()))% left at reset", false)
    }
}

// At most one notification per crossed level per member and weekly window.
struct WeeklyAlert {
    let key: String
    let level: Int
    let reset: TimeInterval

    init?(_ sample: UsageSnapshot, profile: String, defaults: UserDefaults, now: Date) {
        guard let week = sample.weekly, let reset = week.resetsAt, reset > now.timeIntervalSince1970,
              let level = [5, 10, 20].first(where: { week.remainingPercent <= $0 }) else { return nil }
        let workspace = sample.workspace
        let identity = [workspace.id ?? profile, workspace.userID ?? workspace.email ?? profile].joined(separator: "/")
        let hash = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        let key = "WeeklyAlert." + hash
        if let last = defaults.dictionary(forKey: key), let end = last["reset"] as? Double,
           abs(end - reset) < 60, let previous = last["level"] as? Int, previous <= level { return nil }
        self.key = key
        self.level = level
        self.reset = reset
    }

    func mark(in defaults: UserDefaults) {
        defaults.set(["level": level, "reset": reset] as [String: Any], forKey: key)
    }
}
