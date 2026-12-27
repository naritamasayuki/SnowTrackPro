# Google AdMob 導入設定（v1.3.0 で本番導入済み）

v1.3.0 より Google Mobile Ads SDK（Swift Package Manager v13+）を組み込み、下部バナー領域（`AdBannerSlotView.swift`）で AdMob バナー広告を表示しています。
v1.5.0 より完全無料・全機能開放＋バナー広告モデルへ移行しました。なお、v1.4.x 以前に旧「プロプラン（買い切り）」を購入済みのユーザーには、`LegacyPurchaseChecker` により引き続き広告・ATT を表示しない互換対応を維持しています。

## 本番設定値

* **AdMob アプリ ID（`GADApplicationIdentifier`）**: `ca-app-pub-4261439423960578~9967695096`
* **バナー広告ユニット ID（`SnowTrack Pro Banner`）**: `ca-app-pub-4261439423960578/1944579891`
* **インタースティシャル広告ユニット ID（`SnowTrack Pro Result Interstitial`）**: `ca-app-pub-4261439423960578/3597110284`（リザルト画面終了時・1日1回上限）
* **DEBUG ビルド時**: Google 公式テストバナー ID（`ca-app-pub-3940256099942544/2934735716`）・テストインタースティシャル ID（`ca-app-pub-3940256099942544/4411468910`）を自動使用
* **app-ads.txt**: `https://naritamasayuki.github.io/app-ads.txt` に公開済み
* **ATT（App Tracking Transparency）**: 初回アクティブ時に `ATTrackingManager.requestTrackingAuthorization()` を実行し、`NSUserTrackingUsageDescription` は 4 言語対応（`en`, `ja`, `zh-Hans`, `zh-Hant`）
