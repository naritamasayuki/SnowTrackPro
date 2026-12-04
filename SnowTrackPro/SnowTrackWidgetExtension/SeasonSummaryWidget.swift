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
        .description("Season total distance, vertical drop, and top speed.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct SeasonSummaryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SeasonSummaryEntry

    var body: some View {
        let km = entry.snapshot.totalDistanceMeters / 1000.0
        let drop = Int(entry.snapshot.totalVerticalDropMeters.rounded())

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "figure.skiing.downhill")
                    .foregroundStyle(.cyan)
                Text("SnowTrack Pro")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                Spacer()
            }

            if family == .systemSmall {
                Spacer()
                Text(String(format: "%.1f km", km))
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.cyan)
                Text(String(format: "↓ %ld m · %.1f km/h", drop, entry.snapshot.bestSpeedKmh))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Spacer()
                HStack(spacing: 12) {
                    widgetStat(label: "KM", value: String(format: "%.1f", km), color: .cyan)
                    widgetStat(label: "DROP (m)", value: "\(drop)", color: .green)
                    widgetStat(label: "MAX km/h", value: String(format: "%.1f", entry.snapshot.bestSpeedKmh), color: .yellow)
                }
            }
        }
        .padding(4)
    }

    private func widgetStat(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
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
