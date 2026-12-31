import AppTrackingTransparency
import OSLog
import StoreKit
import SwiftUI
import UIKit
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif
#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif

/// Google AdMob のアプリ ID および広告ユニット ID を管理する設定
enum AdMobConfiguration {
    /// AdMob アプリ ID（Info.plist の GADApplicationIdentifier と一致させる）
    static let appId = "ca-app-pub-4261439423960578~9967695096"

    /// 本番用バナー広告ユニット ID（標準 / アダプティブ）
    static let bannerAdUnitId = "ca-app-pub-4261439423960578/1944579891"

    /// 本番用インタースティシャル広告ユニット ID（リザルト画面終了時・1日1回上限）
    static let interstitialAdUnitId = "ca-app-pub-4261439423960578/3597110284"

    /// 実際に広告リクエストで使用するバナー広告ユニット ID（DEBUG 時は Google 公式テスト ID を自動使用）
    static var effectiveBannerAdUnitId: String {
        #if DEBUG
        return "ca-app-pub-3940256099942544/2934735716"
        #else
        return bannerAdUnitId
        #endif
    }

    /// 実際に広告リクエストで使用するインタースティシャル広告ユニット ID（DEBUG 時は Google 公式テスト ID を自動使用）
    static var effectiveInterstitialAdUnitId: String {
        #if DEBUG
        return "ca-app-pub-3940256099942544/4411468910"
        #else
        return interstitialAdUnitId
        #endif
    }
}

/// 旧「買い切りPro」購入者向けの広告非表示特典（レガシー互換）を端末内の購入履歴から判定する
enum LegacyPurchaseChecker {
    static let productID = "com.naritamasayuki.SnowTrackPro.pro.unlimited"

    static func hasLegacyPro() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == productID,
               transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }
}

/// UMP（GDPR 同意）→ ATT → Google Mobile Ads SDK 初期化とインタースティシャル（1日1回上限）を管理するコントローラ
@MainActor
@Observable
final class AdMobController: NSObject {
    private static let lastInterstitialShownKey = "admob.lastResultInterstitialShownAt"

    private(set) var isReadyForAds: Bool = false
    private(set) var isLegacyAdFree: Bool = false
    private var legacyCheckTask: Task<Bool, Never>?
    private var isInitializing: Bool = false
    private var hasStartedMobileAds: Bool = false
    private var isLoadingInterstitial: Bool = false
    #if canImport(GoogleMobileAds)
    private var interstitialAd: InterstitialAd?
    #endif

    func initializeIfNeeded() async {
        // 最初の呼び出しで1回だけレガシー購入判定を行い、scenePhase やオンボーディング経由の同時呼び出しも同じ結果を待つ
        let checkTask = legacyCheckTask ?? Task { await LegacyPurchaseChecker.hasLegacyPro() }
        legacyCheckTask = checkTask
        isLegacyAdFree = await checkTask.value
        guard !isLegacyAdFree else { return }
        guard UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") else {
            return
        }

        guard !isInitializing else { return }
        let needsATT = ATTrackingManager.trackingAuthorizationStatus == .notDetermined
        guard needsATT || !hasStartedMobileAds else { return }
        guard UIApplication.shared.applicationState == .active else { return }

        isInitializing = true
        defer { isInitializing = false }

        // 画面描画とアクティブ化が完了してから同意・ATTフローを開始する（iPadOS での表示漏れ防止）
        try? await Task.sleep(for: .milliseconds(1000))
        guard UIApplication.shared.applicationState == .active else { return }

        #if canImport(UserMessagingPlatform)
        do {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: nil)
            try await ConsentForm.loadAndPresentIfRequired(from: activeRootViewController())
        } catch {
            AppLogger.tracking.warning("UMP 同意情報の更新に失敗しました: \(error.localizedDescription, privacy: .public)")
        }
        #endif

        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined,
           UIApplication.shared.applicationState == .active {
            _ = await ATTrackingManager.requestTrackingAuthorization()
        }

        guard !hasStartedMobileAds else { return }
        #if canImport(GoogleMobileAds)
        #if canImport(UserMessagingPlatform)
        // 同意フローの失敗時も、端末に保存済みの同意状態（canRequestAds）に従う。
        // 未同意・未取得の地域では広告を始めず、次回のアクティブ化で同意フローを再試行する
        let allowedByConsent = ConsentInformation.shared.canRequestAds
        if allowedByConsent {
            await MobileAds.shared.start()
            hasStartedMobileAds = true
            isReadyForAds = true
            preloadInterstitialIfNeeded()
        }
        #else
        await MobileAds.shared.start()
        hasStartedMobileAds = true
        isReadyForAds = true
        preloadInterstitialIfNeeded()
        #endif
        #endif
    }

    /// 次回のリザルト終了時に備えてインタースティシャル広告を事前読み込みする
    func preloadInterstitialIfNeeded() {
        #if canImport(GoogleMobileAds)
        guard isReadyForAds, !isLegacyAdFree, interstitialAd == nil, !isLoadingInterstitial else { return }
        isLoadingInterstitial = true
        Task {
            defer { isLoadingInterstitial = false }
            do {
                let loaded = try await InterstitialAd.load(
                    with: AdMobConfiguration.effectiveInterstitialAdUnitId,
                    request: Request()
                )
                loaded.fullScreenContentDelegate = self
                interstitialAd = loaded
            } catch {
                AppLogger.tracking.warning("インタースティシャル広告の事前読み込みに失敗しました: \(error.localizedDescription, privacy: .public)")
            }
        }
        #endif
    }

    /// 滑走リザルト画面を閉じた時のみ、1日1回を上限としてインタースティシャル広告を表示する
    func presentResultInterstitialIfEligible() {
        #if canImport(GoogleMobileAds)
        guard isReadyForAds, !isLegacyAdFree else { return }
        if let lastShown = UserDefaults.standard.object(forKey: Self.lastInterstitialShownKey) as? Date,
           Calendar.current.isDateInToday(lastShown) {
            return
        }
        guard let ad = interstitialAd, let rootVC = activeRootViewController() else {
            preloadInterstitialIfNeeded()
            return
        }
        interstitialAd = nil
        ad.present(from: rootVC)
        #endif
    }

    /// 過去の買い切り Pro 購入特典を再検証する（購入復元ボタン用）
    @discardableResult
    func recheckLegacyEntitlement() async -> Bool {
        legacyCheckTask = nil
        let hasPro = await LegacyPurchaseChecker.hasLegacyPro()
        isLegacyAdFree = hasPro
        if hasPro {
            #if canImport(GoogleMobileAds)
            interstitialAd = nil
            #endif
        }
        return hasPro
    }

    private func activeRootViewController() -> UIViewController? {
        var top = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .windows
            .first(where: \.isKeyWindow)?
            .rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

#if canImport(GoogleMobileAds)
extension AdMobController: FullScreenContentDelegate {
    nonisolated func adDidRecordImpression(_ ad: any FullScreenPresentingAd) {
        Task { @MainActor in
            UserDefaults.standard.set(Date(), forKey: Self.lastInterstitialShownKey)
        }
    }

    nonisolated func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) {
        Task { @MainActor [weak self] in
            self?.preloadInterstitialIfNeeded()
        }
    }

    nonisolated func ad(_ ad: any FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: any Error) {
        Task { @MainActor [weak self] in
            AppLogger.tracking.warning("インタースティシャル広告の表示に失敗しました: \(error.localizedDescription, privacy: .public)")
            self?.preloadInterstitialIfNeeded()
        }
    }
}
#endif

/// 全ユーザー向けの下部バナー広告領域（完全無料・広告収益モデル）
struct AdBannerSlotView: View {
    @Environment(AdMobController.self) private var adMobController
    @State private var adDidFailToLoad = false

    var body: some View {
        if adMobController.isLegacyAdFree {
            EmptyView()
        } else {
            bannerContent
        }
    }

    @ViewBuilder
    private var bannerContent: some View {
        #if canImport(GoogleMobileAds)
        if adMobController.isReadyForAds && !adDidFailToLoad {
            let adSize = currentOrientationAnchoredAdaptiveBanner(width: Self.adaptiveBannerWidth())
            GoogleAdMobBannerRepresentable(
                adUnitID: AdMobConfiguration.effectiveBannerAdUnitId,
                adSize: adSize,
                onAdFailed: {
                    adDidFailToLoad = true
                },
                onAdLoaded: {
                    adDidFailToLoad = false
                }
            )
            .frame(maxWidth: .infinity)
            .frame(height: max(50, adSize.size.height))
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityLabel("ad.accessibilityLabel")
        } else {
            fallbackTipBanner
                .task(id: adDidFailToLoad) {
                    // 圏外や一時的な読み込み失敗から復帰できるよう、45秒後に自動リトライする
                    guard adDidFailToLoad else { return }
                    try? await Task.sleep(for: .seconds(45))
                    guard !Task.isCancelled else { return }
                    adDidFailToLoad = false
                }
        }
        #else
        fallbackTipBanner
        #endif
    }

    #if canImport(GoogleMobileAds)
    private static func adaptiveBannerWidth() -> CGFloat {
        let windowWidth = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .bounds.width ?? 360
        return max(320, windowWidth - 32)
    }
    #endif

    /// 初期化待機中・オフライン（ゲレンデ圏外）・広告取得失敗時に表示するフォールバックバナー
    private var fallbackTipBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "snowflake")
                .font(.subheadline)
                .foregroundStyle(.cyan)

            Text("banner.tip.pocket")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

#if canImport(GoogleMobileAds)
/// Google Mobile Ads SDK (v13+) の BannerView を SwiftUI から利用するためのラッパー
private struct GoogleAdMobBannerRepresentable: UIViewRepresentable {
    let adUnitID: String
    let adSize: AdSize
    let onAdFailed: () -> Void
    let onAdLoaded: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onAdFailed: onAdFailed, onAdLoaded: onAdLoaded)
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)
        banner.adUnitID = adUnitID
        banner.delegate = context.coordinator
        banner.rootViewController = Self.activeRootViewController()
        banner.load(Request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {
        if uiView.rootViewController == nil {
            uiView.rootViewController = Self.activeRootViewController()
        }
    }

    private static func activeRootViewController() -> UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        private let logger = Logger(subsystem: "com.naritamasayuki.SnowTrackPro", category: "AdBannerSlotView")
        private let onAdFailed: () -> Void
        private let onAdLoaded: () -> Void

        init(onAdFailed: @escaping () -> Void, onAdLoaded: @escaping () -> Void) {
            self.onAdFailed = onAdFailed
            self.onAdLoaded = onAdLoaded
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            logger.debug("AdMobバナー広告の読み込みに成功しました")
            DispatchQueue.main.async { [onAdLoaded] in
                onAdLoaded()
            }
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            logger.warning("AdMobバナー広告の読み込みに失敗しました: \(error.localizedDescription, privacy: .public)")
            DispatchQueue.main.async { [onAdFailed] in
                onAdFailed()
            }
        }
    }
}
#endif
