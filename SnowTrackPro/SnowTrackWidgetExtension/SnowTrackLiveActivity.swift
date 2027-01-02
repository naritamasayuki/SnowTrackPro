import ActivityKit
import SwiftUI
import WidgetKit

/// ロック画面・Dynamic Island にリアルタイムの滑走速度・距離・本数を表示する Live Activity
struct SnowTrackLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SnowTrackActivityAttributes.self) { context in
            let formatter = MeasurementFormatHelper(locale: .current)
            let isSkiing = context.state.isSkiing
                ?? (context.state.activityLabel == String(localized: "state.skiing"))
            let displayedSpeedKmh = isSkiing ? context.state.currentSpeedKmh : context.state.maxSpeedKmh
            let speed = formatter.formattedSpeed(kilometersPerHour: displayedSpeedKmh)
            let distanceText = formatter.formattedDistance(meters: context.state.distanceMeters)
            let runsText = String(localized: "live.runsCount \(context.state.runCount)")

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "figure.skiing.downhill")
                            .foregroundStyle(.cyan)
                        Text(context.state.resortName)
                            .font(.caption.bold())
                            .lineLimit(1)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(speed.value)
                            .font(.system(.title, design: .rounded).bold())
                            .monospacedDigit()
                            .foregroundStyle(.cyan)
                        Text(speed.unit)
                            .font(.caption2.bold())
                            .foregroundStyle(.secondary)
                        Text(isSkiing ? "live.current" : "live.todayMax")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(distanceText) · \(runsText)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(context.isStale ? "—" : context.state.activityLabel)
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((context.isStale ? Color.gray : Color.cyan).opacity(0.2), in: Capsule())
                        .foregroundStyle(context.isStale ? Color.secondary : Color.cyan)

                    Text(context.attributes.sessionStartedAt, style: .timer)
                        .font(.caption.monospacedDigit().bold())
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .activityBackgroundTint(Color.black.opacity(0.88))
            .activitySystemActionForegroundColor(.cyan)
        } dynamicIsland: { context in
            let formatter = MeasurementFormatHelper(locale: .current)
            let isSkiing = context.state.isSkiing
                ?? (context.state.activityLabel == String(localized: "state.skiing"))
            let displayedSpeedKmh = isSkiing ? context.state.currentSpeedKmh : context.state.maxSpeedKmh
            let speed = formatter.formattedSpeed(kilometersPerHour: displayedSpeedKmh)
            let distanceText = formatter.formattedDistance(meters: context.state.distanceMeters)
            let runsText = String(localized: "live.runsCount \(context.state.runCount)")
            let compactSpeed = formatter.usesImperialUnits ? displayedSpeedKmh * 0.621371 : displayedSpeedKmh

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.resortName, systemImage: "figure.skiing.downhill")
                        .font(.caption2.bold())
                        .foregroundStyle(.cyan)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.sessionStartedAt, style: .timer)
                        .font(.caption2.monospacedDigit().bold())
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text("\(speed.value) \(speed.unit)")
                            .font(.title3.bold().monospacedDigit())
                            .foregroundStyle(.cyan)
                        Spacer()
                        Text("\(distanceText) · \(runsText)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: "figure.skiing.downhill")
                    .foregroundStyle(.cyan)
            } compactTrailing: {
                HStack(spacing: 2) {
                    Text(String(format: "%.0f", compactSpeed))
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.cyan)
                    if !isSkiing {
                        Image(systemName: "arrow.up.to.line")
                            .imageScale(.small)
                            .foregroundStyle(.cyan.opacity(0.85))
                    }
                }
            } minimal: {
                Image(systemName: "figure.skiing.downhill")
                    .foregroundStyle(.cyan)
            }
        }
    }
}
