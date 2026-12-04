import AppIntents
import Foundation

extension Notification.Name {
    static let startSkiTrackingFromIntent = Notification.Name("com.naritamasayuki.SnowTrackPro.startSkiTrackingFromIntent")
}

/// アクションボタン・ショートカット・Siri から即座に滑走計測を開始する AppIntent
struct StartSkiTrackingIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.startTracking.title"
    static let description = IntentDescription("intent.startTracking.description")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .startSkiTrackingFromIntent, object: nil)
        return .result()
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
    }
}
