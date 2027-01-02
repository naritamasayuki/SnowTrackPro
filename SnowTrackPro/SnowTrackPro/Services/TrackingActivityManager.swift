import ActivityKit
import Foundation

/// Live Activities（ロック画面／Dynamic Island）の開始・更新・終了を Swift 6 並行性安全に管理するマネージャー
@MainActor
final class TrackingActivityManager {
    /// 休憩中はGPS更新が間引かれるため staleDate は余裕を持って15分後に設定する
    private static let staleInterval: TimeInterval = 15 * 60

    private var activeActivityID: String?
    private var updateTask: Task<Void, Never>?

    /// 強制終了やクラッシュで残存した Live Activity を終了する（呼び出し時点で確定した対象のみを終了）
    func endOrphanedActivities() {
        let currentID = activeActivityID
        let orphanIDs = Activity<SnowTrackActivityAttributes>.activities
            .map(\.id)
            .filter { $0 != currentID }
        guard !orphanIDs.isEmpty else { return }
        Task.detached {
            for targetID in orphanIDs {
                if let orphan = Activity<SnowTrackActivityAttributes>.activities.first(where: { $0.id == targetID }) {
                    await orphan.end(nil, dismissalPolicy: .immediate)
                }
            }
            AppLogger.tracking.info("残存していた Live Activity を終了しました（件数: \(orphanIDs.count)）")
        }
    }

    /// Live Activity を開始する（未許可または非対応環境では安全にスキップ）
    func start(resortName: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            endOrphanedActivities()
            AppLogger.tracking.info("Live Activities が無効のためスキップします。")
            return
        }

        let attributes = SnowTrackActivityAttributes(sessionStartedAt: Date())
        let initialState = SnowTrackActivityAttributes.ContentState(
            resortName: resortName,
            currentSpeedKmh: 0,
            maxSpeedKmh: 0,
            distanceMeters: 0,
            runCount: 0,
            activityLabel: String(localized: "state.resting"),
            isSkiing: false
        )

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: Date().addingTimeInterval(Self.staleInterval)),
                pushType: nil
            )
            activeActivityID = activity.id
            // 新規 Activity の ID を確定してから古い残存分のみを終了する
            endOrphanedActivities()
            AppLogger.tracking.info("Live Activity を開始しました。")
        } catch {
            endOrphanedActivities()
            AppLogger.tracking.error("Live Activity の開始に失敗しました: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// リアルタイム滑走数値を直列化して Live Activity へ反映する（古い更新による上書きを防止）
    func update(
        resortName: String,
        currentSpeedKmh: Double,
        maxSpeedKmh: Double,
        distanceMeters: Double,
        runCount: Int,
        activityLabel: String,
        isSkiing: Bool
    ) {
        guard let targetID = activeActivityID else { return }
        let updatedState = SnowTrackActivityAttributes.ContentState(
            resortName: resortName,
            currentSpeedKmh: currentSpeedKmh,
            maxSpeedKmh: maxSpeedKmh,
            distanceMeters: distanceMeters,
            runCount: runCount,
            activityLabel: activityLabel,
            isSkiing: isSkiing
        )
        let staleDate = Date().addingTimeInterval(Self.staleInterval)
        let previous = updateTask
        updateTask = Task.detached {
            await previous?.value
            guard let activity = Activity<SnowTrackActivityAttributes>.activities.first(where: { $0.id == targetID }) else {
                return
            }
            await activity.update(.init(state: updatedState, staleDate: staleDate))
        }
    }

    /// 計測終了時に進行中の更新完了を待ってから Live Activity を終了する
    func end() {
        guard let targetID = activeActivityID else { return }
        activeActivityID = nil
        let pending = updateTask
        updateTask = nil
        Task.detached {
            await pending?.value
            guard let activity = Activity<SnowTrackActivityAttributes>.activities.first(where: { $0.id == targetID }) else {
                return
            }
            await activity.end(nil, dismissalPolicy: .immediate)
            AppLogger.tracking.info("Live Activity を終了しました。")
        }
    }
}
