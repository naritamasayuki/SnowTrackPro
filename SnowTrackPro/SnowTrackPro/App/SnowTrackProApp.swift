import SwiftData
import SwiftUI

@main
struct SnowTrackProApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var purchaseStore = ProPurchaseStore()
    @State private var adMobController = AdMobController()
    @State private var hasLoadedPurchaseState = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(purchaseStore)
                .environment(adMobController)
                .preferredColorScheme(.dark)
                .task {
                    // 購入状態を確定させてから、広告まわり（UMP → ATT → SDK）を初期化する
                    await purchaseStore.load()
                    hasLoadedPurchaseState = true
                    // scenePhase はキャプチャ時点の古い値になり得るため判定に使わない。
                    // アクティブかどうかは initializeIfNeeded 内の applicationState（常に最新）で判定し、
                    // 非アクティブなら後続の onChange(.active) が再試行する
                    await adMobController.initializeIfNeeded(isProUnlocked: purchaseStore.isProUnlocked)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    guard newPhase == .active, hasLoadedPurchaseState else { return }
                    Task {
                        await adMobController.initializeIfNeeded(isProUnlocked: purchaseStore.isProUnlocked)
                    }
                }
        }
        .modelContainer(for: [SkiSessionRecord.self, TrackPointRecord.self])
    }
}
