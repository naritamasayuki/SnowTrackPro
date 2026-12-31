import CoreImage.CIFilterBuiltins
import SnowTrackCore
import SwiftUI

/// シェア画像のレイアウト形式（正方形〜標準カード / Instagram・TikTok向け 9:16 縦型ストーリー）
enum ShareCardFormat: String, CaseIterable, Identifiable {
    case story9x16
    case compact

    var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .story9x16: return "share.format.story"
        case .compact: return "share.format.card"
        }
    }
}

/// 計測終了直後に自動表示する「今日のリザルト」画面（最高速・距離・標高差・SNSシェア・バナー広告）
struct SessionResultSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    let session: SkiSessionRecord
    var personalBestKeys: [String] = []

    @State private var showShareSheet = false
    @State private var isBannerVisible = false

    private var formatter: MeasurementFormatHelper {
        MeasurementFormatHelper(locale: locale)
    }

    var body: some View {
        let maxSpeed = formatter.formattedSpeed(kilometersPerHour: session.maxSpeedKilometersPerHour)
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 6) {
                        Label("result.title.saved", systemImage: "checkmark.seal.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(.green)

                        Text(session.resortNameSnapshot)
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)

                        Text(session.startedAt, format: .dateTime.year().month().day().hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    if !personalBestKeys.isEmpty {
                        VStack(spacing: 8) {
                            Label("result.pb.celebrationTitle", systemImage: "trophy.fill")
                                .font(.headline.bold())
                                .foregroundStyle(.yellow)

                            HStack(spacing: 8) {
                                ForEach(personalBestKeys, id: \.self) { key in
                                    Text(LocalizedStringKey(key))
                                        .font(.caption.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.yellow.opacity(0.2), in: Capsule())
                                        .foregroundStyle(.yellow)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .padding(.horizontal, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.yellow.opacity(0.12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color.yellow.opacity(0.45), lineWidth: 1)
                                )
                        )
                    }

                    VStack(spacing: 4) {
                        Text("metric.maxSpeed")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(maxSpeed.value)
                                .font(.system(size: 64, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.cyan)
                            Text(maxSpeed.unit)
                                .font(.title3.bold())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ShareStatPill(titleKey: "metric.distance", value: formatter.formattedDistance(meters: session.displaySkiDistanceMeters))
                        ShareStatPill(titleKey: "metric.verticalDrop", value: formatter.formattedElevation(meters: session.verticalDropMeters))
                        ShareStatPill(titleKey: "metric.runs", value: "\(session.runCount)")
                        ShareStatPill(titleKey: "metric.turns", value: "\(session.turnCount)")
                    }

                    Button {
                        showShareSheet = true
                    } label: {
                        Label("share.button.openResultShare", systemImage: "square.and.arrow.up")
                            .font(.headline.bold())
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(Color.cyan, in: Capsule())
                    }

                    Spacer(minLength: 32)

                    Group {
                        if isBannerVisible {
                            AdBannerSlotView()
                        } else {
                            Color.clear
                        }
                    }
                    .frame(minHeight: 50)
                }
                .padding()
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("result.nav.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("common.close") {
                        dismiss()
                    }
                }
            }
            .task {
                // リザルト画面表示直後の誤タップを防ぐため、3秒経過後にバナーを表示する
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                isBannerVisible = true
            }
            .sheet(isPresented: $showShareSheet) {
                let sortedSamples = session.trackPoints
                    .map { $0.toTrackSample() }
                    .sorted { $0.timestamp < $1.timestamp }
                SessionShareCardSheet(
                    session: session,
                    samples: sortedSamples,
                    isPersonalBest: !personalBestKeys.isEmpty
                )
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Instagram ストーリーズや X へワンタップ共有できる SNS リザルトカード生成シート
struct SessionShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    let session: SkiSessionRecord
    let samples: [TrackSample]
    let isPersonalBest: Bool

    @State private var selectedFormat: ShareCardFormat = .story9x16
    @State private var renderedImage: UIImage?
    @State private var didCopyHashtags: Bool = false

    private static let shareHashtags = "#SnowTrackPro #スキー #スノーボード #skiing #snowboarding"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("share.format.picker", selection: $selectedFormat) {
                        ForEach(ShareCardFormat.allCases) { format in
                            Text(format.titleKey).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    cardPreview
                        .frame(maxWidth: selectedFormat == .story9x16 ? 260 : .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .shadow(color: .cyan.opacity(0.25), radius: 18, y: 8)
                        .padding(.horizontal)

                    if let image = renderedImage {
                        let swiftUIImage = Image(uiImage: image)
                        ShareLink(
                            item: swiftUIImage,
                            subject: Text(session.resortNameSnapshot),
                            message: Text("\(Self.shareHashtags) https://apps.apple.com/app/id6838124975"),
                            preview: SharePreview(session.resortNameSnapshot, image: swiftUIImage)
                        ) {
                            Label("share.button.shareCard", systemImage: "square.and.arrow.up")
                                .font(.headline.bold())
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(Color.cyan, in: Capsule())
                        }
                        .padding(.horizontal)
                    }

                    Button {
                        UIPasteboard.general.string = Self.shareHashtags
                        didCopyHashtags = true
                    } label: {
                        Label(
                            didCopyHashtags ? "share.hashtags.copied" : "share.hashtags.copy",
                            systemImage: didCopyHashtags ? "checkmark.circle.fill" : "doc.on.doc"
                        )
                        .font(.subheadline.bold())
                        .foregroundStyle(didCopyHashtags ? .green : .cyan)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("share.sheet.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onAppear {
                renderCardImage()
            }
            .onChange(of: selectedFormat) { _, _ in
                renderCardImage()
            }
        }
    }

    private var cardPreview: some View {
        SessionShareCardCanvas(
            session: session,
            samples: samples,
            isPersonalBest: isPersonalBest,
            format: selectedFormat,
            locale: locale
        )
    }

    @MainActor
    private func renderCardImage() {
        let targetWidth: CGFloat = 360
        let content: AnyView = switch selectedFormat {
        case .story9x16:
            AnyView(cardPreview.frame(width: targetWidth, height: 640).environment(\.locale, locale))
        case .compact:
            AnyView(cardPreview.frame(width: targetWidth).environment(\.locale, locale))
        }
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3.0
        renderedImage = renderer.uiImage
    }
}

/// 実際に画像書き出しされる SNS リザルトカード本体
private struct SessionShareCardCanvas: View {
    let session: SkiSessionRecord
    let samples: [TrackSample]
    let isPersonalBest: Bool
    let format: ShareCardFormat
    let locale: Locale

    private var formatter: MeasurementFormatHelper {
        MeasurementFormatHelper(locale: locale)
    }

    private var qrCodeImage: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data("https://apps.apple.com/app/id6838124975".utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    var body: some View {
        let maxSpeed = formatter.formattedSpeed(kilometersPerHour: session.maxSpeedKilometersPerHour)
        VStack(alignment: .leading, spacing: format == .story9x16 ? 22 : 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.resortNameSnapshot)
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text(session.startedAt, format: .dateTime.year().month().day())
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if isPersonalBest {
                    Label("pb.badge.short", systemImage: "trophy.fill")
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.yellow, in: Capsule())
                        .foregroundStyle(.black)
                }
            }

            if format == .story9x16 {
                Spacer(minLength: 4)
            }

            if samples.count >= 2 {
                TrackPathSilhouette(samples: samples)
                    .stroke(
                        LinearGradient(colors: [.blue, .cyan, .yellow, .red], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                    )
                    .frame(height: format == .story9x16 ? 190 : 110)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(maxSpeed.value)
                    .font(.system(size: format == .story9x16 ? 60 : 52, weight: .heavy, design: .rounded))
                    .foregroundStyle(.cyan)
                Text(maxSpeed.unit)
                    .font(.headline.bold())
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text("metric.maxSpeed")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.6))
            }

            HStack(spacing: 12) {
                ShareStatPill(titleKey: "metric.distance", value: formatter.formattedDistance(meters: session.displaySkiDistanceMeters))
                ShareStatPill(titleKey: "metric.verticalDrop", value: formatter.formattedElevation(meters: session.verticalDropMeters))
                ShareStatPill(titleKey: "metric.runs", value: "\(session.runCount)")
            }

            if format == .story9x16 {
                Spacer(minLength: 4)
            }

            HStack(spacing: 10) {
                Image(systemName: "figure.skiing.downhill")
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("SnowTrack Pro")
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.9))
                    Text("share.card.tagline")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                if let qr = qrCodeImage {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 44, height: 44)
                        .padding(3)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(.top, 4)
        }
        .padding(22)
        .aspectRatio(format == .story9x16 ? (9.0 / 16.0) : nil, contentMode: .fit)
        .background(
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.09, blue: 0.18), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
}

private struct ShareStatPill: View {
    let titleKey: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(titleKey)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
            Text(value)
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// 滑走軌跡のシルエットをオフラインでも美しく描画するカスタム Shape
private struct TrackPathSilhouette: Shape {
    let samples: [TrackSample]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard samples.count >= 2 else { return path }

        let lats = samples.map(\.latitude)
        let lons = samples.map(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLon = lons.min(), let maxLon = lons.max() else {
            return path
        }

        let latSpan = max(maxLat - minLat, 0.0001)
        let lonSpan = max(maxLon - minLon, 0.0001)
        let midLatRadians = (minLat + maxLat) / 2.0 * .pi / 180.0
        let cosLat = max(cos(midLatRadians), 0.1)
        let xSpan = max(lonSpan * cosLat, 0.0001)
        let insetRect = rect.insetBy(dx: 18, dy: 12)
        let scale = min(insetRect.width / xSpan, insetRect.height / latSpan)
        let offsetX = insetRect.midX - xSpan * scale / 2.0
        let offsetY = insetRect.midY - latSpan * scale / 2.0
        let stride = max(1, samples.count / 1500)

        var didMove = false
        for (index, sample) in samples.enumerated() where index % stride == 0 || index == samples.count - 1 {
            let point = CGPoint(
                x: offsetX + (sample.longitude - minLon) * cosLat * scale,
                y: offsetY + (maxLat - sample.latitude) * scale
            )
            if !didMove {
                path.move(to: point)
                didMove = true
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}
