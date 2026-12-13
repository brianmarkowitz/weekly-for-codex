import SwiftUI

struct UsageView: View {
    @Environment(\.colorScheme) private var scheme
    private var danger: Color { scheme == .dark ? Color(red: 1, green: 0.51, blue: 0.46) : Color(red: 0.71, green: 0.08, blue: 0.06) }
    private var caution: Color { scheme == .dark ? .orange : Color(red: 0.58, green: 0.29, blue: 0.02) }

    let sample: UsageSnapshot
    let detail: String
    let showPace: Bool
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let week = sample.weekly {
                let left = week.remainingPercent
                let color: Color = left <= 10 ? .red : (left <= 20 ? .orange : .accentColor)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(0.13))
                        Capsule().fill(color).frame(width: proxy.size.width * CGFloat(left) / 100)
                    }
                }
                .frame(height: 6)
                .accessibilityElement()
                .accessibilityLabel("Weekly allowance remaining")
                .accessibilityValue("\(left) percent")
            }
            HStack {
                Text(detail)
                Spacer(minLength: 4)
                if let countdown = sample.countdown(at: now) {
                    Text(countdown).fontWeight(.medium).foregroundStyle(.primary).monospacedDigit()
                }
            }
            if showPace, let pace = sample.pace(at: now) {
                Label(pace.text, systemImage: pace.risk ? "exclamationmark.triangle" : "chart.line.uptrend.xyaxis")
                    .foregroundColor(pace.risk ? caution : .secondary)
            }
            if let bank = sample.bank, let label = bank.label(at: now) {
                let urgent = bank.warning(at: now)
                let dates = bank.details(at: now)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Label(label, systemImage: urgent ? "exclamationmark.triangle.fill" : "arrow.counterclockwise.circle")
                        Spacer(minLength: 2)
                        if urgent, let date = bank.next(at: now) {
                            Text("Use within " + durationLabel(date.timeIntervalSince(now))).monospacedDigit()
                        }
                    }.fontWeight(.semibold)
                    if let line = dates.first {
                        Text(line + (dates.count > 1 ? "  ·  More in submenu" : ""))
                            .font(.system(size: 11))
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .foregroundColor(urgent ? danger : .primary)
                .background((urgent ? Color.red : Color.accentColor).opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .frame(width: 287, alignment: .leading)
        .padding(.horizontal, 19)
        .padding(.top, 3).padding(.bottom, 5)
        .fixedSize()
    }
}
