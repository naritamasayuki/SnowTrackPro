import SwiftUI
import WidgetKit

struct SeasonSummaryEntry: TimelineEntry {
    let date: Date
    let snapshot: SeasonWidgetSnapshot
}

struct SeasonSummaryProvider: TimelineProvider {
    func placeholder(in context: Context) -> SeasonSummaryEntry {
        SeasonSummaryEntry(
            date: Date(),
            snapshot: SeasonWidgetSnapshot(
                totalDistanceMeters: 42_500,
                totalVerticalDropMeters: 6_840,
                bestSpeedKmh: 68.4,
                sessionCount: 5,
                updatedAt: Date()
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SeasonSummaryEntry) -> Void) {
        let snap = context.isPreview ? placeholder(in: context).snapshot : SeasonWidgetStore.load()
        completion(SeasonSummaryEntry(date: Date(), snapshot: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SeasonSummaryEntry>) -> Void) {
        let entry = SeasonSummaryEntry(date: Date(), snapshot: SeasonWidgetStore.load())
        let nextUpdate = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

/// ホーム画面にシーズン累計滑走距離・標高差・自己最高速度を表示するウィジェット
struct SeasonSummaryWidget: Widget {
    let kind: String = "SeasonSummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SeasonSummaryProvider()) { entry in
            SeasonSummaryWidgetView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("SnowTrack Pro")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct SeasonSummaryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.locale) private var locale
    let entry: SeasonSummaryEntry

    private var formatter: MeasurementFormatHelper {
        MeasurementFormatHelper(locale: locale)
    }

    var body: some View {
        let distanceText = formatter.formattedDistance(meters: entry.snapshot.totalDistanceMeters)
        let elevationText = formatter.formattedElevation(meters: entry.snapshot.totalVerticalDropMeters)
        let speed = formatter.formattedSpeed(kilometersPerHour: entry.snapshot.bestSpeedKmh)

        if family == .accessoryCircular {
            accessoryCircularView(distanceText: distanceText)
        } else if family == .accessoryRectangular {
            accessoryRectangularView(distanceText: distanceText, elevationText: elevationText, speed: speed)
        } else {
            homeWidgetView(distanceText: distanceText, elevationText: elevationText, speed: speed)
        }
    }

    private func accessoryCircularView(distanceText: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "figure.skiing.downhill")
                .font(.caption.bold())
            Text(entry.snapshot.sessionCount == 0 ? "--" : distanceText)
                .font(.caption2.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private func accessoryRectangularView(
        distanceText: String,
        elevationText: String,
        speed: (value: String, unit: String)
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "figure.skiing.downhill")
                    .font(.caption2.bold())
                Text("SnowTrack Pro")
                    .font(.caption2.bold())
            }
            if entry.snapshot.sessionCount == 0 {
                Text("widget.empty")
                    .font(.caption2)
                    .lineLimit(2)
            } else {
                Text("\(distanceText) · \(speed.value) \(speed.unit)")
                    .font(.caption.bold().monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("↓ \(elevationText)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func homeWidgetView(
        distanceText: String,
        elevationText: String,
        speed: (value: String, unit: String)
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "figure.skiing.downhill")
                    .foregroundStyle(.cyan)
                Text("SnowTrack Pro")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                Spacer()
            }

            if entry.snapshot.sessionCount == 0 {
                Spacer()
                Text("widget.empty")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            } else if family == .systemSmall {
                Spacer()
                Text(distanceText)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.cyan)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("↓ \(elevationText) · \(speed.value) \(speed.unit)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Spacer()
                HStack(spacing: 12) {
                    widgetStat(labelKey: "widget.stat.distance", value: distanceText, color: .cyan)
                    widgetStat(labelKey: "widget.stat.drop", value: elevationText, color: .green)
                    widgetStat(labelKey: "widget.stat.maxSpeed", value: "\(speed.value) \(speed.unit)", color: .yellow)
                }
            }
        }
        .padding(4)
    }

    private func widgetStat(labelKey: LocalizedStringKey, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(labelKey)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
