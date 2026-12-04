import Foundation
import WidgetKit

/// ホーム画面ウィジェットへ受け渡すシーズン累計サマリーのスナップショット
struct SeasonWidgetSnapshot: Codable, Sendable {
    let totalDistanceMeters: Double
    let totalVerticalDropMeters: Double
    let bestSpeedKmh: Double
    let sessionCount: Int
    let updatedAt: Date

    static let empty = SeasonWidgetSnapshot(
        totalDistanceMeters: 0,
        totalVerticalDropMeters: 0,
        bestSpeedKmh: 0,
        sessionCount: 0,
        updatedAt: .distantPast
    )
}

/// アプリ本体とウィジェット拡張の間でシーズン累計データを共有するストア
enum SeasonWidgetStore {
    static let appGroupID = "group.com.naritamasayuki.SnowTrackPro"
    private static let snapshotKey = "season_widget_snapshot_v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    static func save(_ snapshot: SeasonWidgetSnapshot) {
        guard let encoded = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(encoded, forKey: snapshotKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "SeasonSummaryWidget")
    }

    static func load() -> SeasonWidgetSnapshot {
        guard let data = defaults.data(forKey: snapshotKey),
              let decoded = try? JSONDecoder().decode(SeasonWidgetSnapshot.self, from: data) else {
            return .empty
        }
        return decoded
    }
}
