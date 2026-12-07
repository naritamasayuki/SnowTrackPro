import SwiftData
import SwiftUI

@main
struct SnowTrackProApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var purchaseStore = ProPurchaseStore()
    @State private var adMobController = AdMobController()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(purchaseStore)
                .environment(adMobController)
                .preferredColorScheme(.dark)
                .task {
                    // 全ユーザー完全無料・広告表示モデルのため起動直後に広告まわり（UMP → ATT → SDK）を初期化する
                    await adMobController.initializeIfNeeded()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    guard newPhase == .active else { return }
                    Task {
                        await adMobController.initializeIfNeeded()
                    }
                }
        }
        .modelContainer(for: [SkiSessionRecord.self, TrackPointRecord.self])
    }
}
