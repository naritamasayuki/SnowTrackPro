import ActivityKit
import Foundation

/// ロック画面・Dynamic Island（Live Activities）用の属性およびリアルタイム状態定義
struct SnowTrackActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var resortName: String
        var currentSpeedKmh: Double
        var maxSpeedKmh: Double
        var distanceMeters: Double
        var runCount: Int
        var activityLabel: String
        var isSkiing: Bool? = nil
    }

    var sessionStartedAt: Date
}
