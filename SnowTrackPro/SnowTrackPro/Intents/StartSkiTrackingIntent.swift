import AppIntents
import Foundation
import Observation

/// ショートカット・Siri・アクションボタンからの開始／終了要求を、コールドスタート時とバックグラウンド計測中の両方で確実に配信するルーター
@MainActor
@Observable
final class IntentRouter {
    static let shared = IntentRouter()

    enum Request {
        case start
        case stop
    }

    var pending: Request?
    var handler: (@MainActor (Request) -> Bool)?

    @discardableResult
    func submit(_ request: Request) -> Bool {
        if let handler {
            return handler(request)
        }
        guard request == .start else { return false }
        pending = request
        return true
    }
}

/// アクションボタン・ショートカット・Siri から即座に滑走計測を開始する AppIntent
struct StartSkiTrackingIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.startTracking.title"
    static let description = IntentDescription("intent.startTracking.description")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentRouter.shared.submit(.start)
        return .result()
    }
}

/// 手袋のまま Siri やアクションボタンからロック解除なしで滑走計測を終了する AppIntent
struct StopSkiTrackingIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.stopTracking.title"
    static let description = IntentDescription("intent.stopTracking.description")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let stopped = IntentRouter.shared.submit(.stop)
        return .result(dialog: stopped ? "intent.stopTracking.done" : "intent.stopTracking.notTracking")
    }
}

/// Siri・ショートカットアプリ・アクションボタンへ登録する App Shortcuts
struct SnowTrackShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSkiTrackingIntent(),
            phrases: [
                "Start tracking in \(.applicationName)",
                "Start skiing in \(.applicationName)",
                "\(.applicationName)で滑走を開始",
                "\(.applicationName)で計測を開始"
            ],
            shortTitle: "intent.startTracking.shortTitle",
            systemImageName: "figure.skiing.downhill"
        )
        AppShortcut(
            intent: StopSkiTrackingIntent(),
            phrases: [
                "Stop tracking in \(.applicationName)",
                "Finish skiing in \(.applicationName)",
                "\(.applicationName)で滑走を終了",
                "\(.applicationName)で計測を終了"
            ],
            shortTitle: "intent.stopTracking.shortTitle",
            systemImageName: "stop.circle"
        )
    }
}
