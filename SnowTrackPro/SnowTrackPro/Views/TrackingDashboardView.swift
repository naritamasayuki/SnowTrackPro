import SnowTrackCore
import SwiftData
import SwiftUI

/// ゲレンデの眩しい雪面でも見やすいハイコントラスト計測ダッシュボード
struct TrackingDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(AdMobController.self) private var adMobController

    @ScaledMetric(relativeTo: .largeTitle) private var speedFontSize: CGFloat = 72
    @State private var isAdSuppressed: Bool = false

    let viewModel: TrackingViewModel

    private var formatter: MeasurementFormatHelper {
        MeasurementFormatHelper(locale: locale)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerStatusRow

                    if !viewModel.isTracking {
                        Group {
                            if isAdSuppressed {
                                Color.clear
                            } else {
                                AdBannerSlotView()
                            }
                        }
                        .frame(minHeight: 50)
                    }

                    if viewModel.isTracking {
                        TimelineView(.periodic(from: .now, by: 5)) { context in
                            if viewModel.isWaitingForGPS(now: context.date) {
                                Label("tracking.waitingForGPS", systemImage: "location.slash")
                                    .font(.footnote.bold())
                                    .foregroundStyle(.orange)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }

                    speedHeroCard

                    metricsGrid

                    TrackMapView(
                        samples: viewModel.samples,
                        speedSegments: viewModel.speedSegments,
                        events: viewModel.detectedEvents,
                        isMapInteractive: !viewModel.isTracking
                    )
                    .frame(height: 220)

                    if let statusBanner = viewModel.statusBannerMessage {
                        Label(statusBanner, systemImage: "checkmark.circle.fill")
                            .font(.footnote.bold())
                            .foregroundStyle(.green)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                    }

                    if let errorMessage = viewModel.errorMessage {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if viewModel.isLocationDenied,
                               let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                                Button("action.openSettings") {
                                    openURL(settingsURL)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.cyan)
                                .foregroundStyle(.black)
                                .font(.caption.bold())
                            }
                        }
                        .padding(10)
                        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding()
            }
            .safeAreaInset(edge: .bottom) {
                actionControls
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.92))
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("SnowTrack Pro")
            .navigationBarTitleDisplayMode(.inline)
            #if DEBUG
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !viewModel.isTracking {
                        Button("action.simulateRun") {
                            viewModel.startDemoSimulation()
                        }
                        .font(.caption.bold())
                    }
                }
            }
            #endif
            .onAppear {
                viewModel.recoverInProgressSessionsIfNeeded(modelContext: modelContext)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    viewModel.rebuildMapOverlaysIfNeeded()
                }
            }
            .task(id: viewModel.isTracking) {
                // 計測終了直後の誤タップ防止のため5秒間バナー表示を抑止（枠の高さは先に確保してレイアウトずれを防止）
                guard !viewModel.isTracking, viewModel.sessionStartedAt != nil else { return }
                isAdSuppressed = true
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                isAdSuppressed = false
            }
            .sheet(item: Binding(
                get: { viewModel.lastCompletedSession },
                set: { viewModel.lastCompletedSession = $0 }
            ), onDismiss: {
                guard !viewModel.isTracking else { return }
                adMobController.presentResultInterstitialIfEligible()
            }) { completed in
                SessionResultSheetView(
                    session: completed,
                    personalBestKeys: viewModel.lastCompletedPersonalBestKeys
                )
            }
            .sensoryFeedback(.impact(weight: .heavy), trigger: viewModel.isTracking)
            .sensoryFeedback(.success, trigger: viewModel.lastCompletedSession?.id) { _, newValue in
                newValue != nil
            }
        }
    }

    private var headerStatusRow: some View {
        HStack {
            Label {
                if let resort = viewModel.detectedResort {
                    Text(resort.localizedName(for: locale))
                } else if viewModel.isTracking {
                    Text("resort.detecting")
                } else {
                    Text("resort.unknown")
                }
            } icon: {
                Image(systemName: "mountain.2.fill")
            }
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .lineLimit(1)

            Spacer()

            if viewModel.isDemoSession {
                Text("DEMO")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.3), in: Capsule())
                    .foregroundStyle(.orange)
            }

            Text(activityLabelKey)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(activityBadgeColor.opacity(0.25), in: Capsule())
                .foregroundStyle(activityBadgeColor)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var speedHeroCard: some View {
        let speed = formatter.formattedSpeed(kilometersPerHour: viewModel.currentSpeedKmh)
        return VStack(spacing: 4) {
            Text("metric.currentSpeed")
                .font(.caption.bold())
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(speed.value)
                    .font(.system(size: min(speedFontSize, 108), weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .foregroundStyle(Color(red: 0.0, green: 0.92, blue: 0.98))

                Text(speed.unit)
                    .font(.title3.bold())
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("metric.currentSpeed"))
        .accessibilityValue(
            Text(
                Measurement(value: viewModel.currentSpeedKmh, unit: UnitSpeed.kilometersPerHour),
                format: .measurement(width: .wide, numberFormatStyle: .number.precision(.fractionLength(1)))
            )
        )
    }

    private var metricsGrid: some View {
        let maxSpeed = formatter.formattedSpeed(kilometersPerHour: viewModel.maxSpeedKmh)
        let skiDistance = viewModel.pureSkiDistanceMeters > 0
            ? viewModel.pureSkiDistanceMeters
            : viewModel.summary.totalDistanceMeters
        let columns: [GridItem] = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible()), GridItem(.flexible())]

        return LazyVGrid(columns: columns, spacing: 12) {
            MetricTile(
                titleKey: "metric.maxSpeed",
                value: "\(maxSpeed.value) \(maxSpeed.unit)",
                accent: .yellow
            )
            MetricTile(
                titleKey: "metric.distance",
                value: formatter.formattedDistance(meters: skiDistance),
                accent: .cyan
            )
            MetricTile(
                titleKey: "metric.verticalDrop",
                value: formatter.formattedElevation(meters: viewModel.verticalDropMeters),
                accent: .green
            )
            MetricTile(
                titleKey: "metric.runs",
                value: "\(viewModel.runCount)",
                accent: .orange
            )
            if viewModel.isTracking, let startedAt = viewModel.sessionStartedAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let elapsed = max(0, context.date.timeIntervalSince(startedAt))
                    MetricTile(
                        titleKey: "metric.elapsedTime",
                        value: formatter.formattedDuration(seconds: elapsed),
                        accent: .white
                    )
                }
            } else {
                MetricTile(
                    titleKey: "metric.elapsedTime",
                    value: formatter.formattedDuration(seconds: viewModel.summary.elapsedSeconds),
                    accent: .white
                )
            }
        }
    }

    @ViewBuilder
    private var actionControls: some View {
        if viewModel.isTracking {
            SlideToStopView {
                viewModel.finishSession(modelContext: modelContext)
            }
        } else {
            Button {
                viewModel.startSession(modelContext: modelContext)
            } label: {
                Text("action.startTracking")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(Color(red: 0.0, green: 0.92, blue: 0.98), in: Capsule())
            }
        }
    }

    private var activityLabelKey: LocalizedStringKey {
        switch viewModel.activityState {
        case .skiing:
            return "state.skiing"
        case .ridingLift:
            return "state.lift"
        case .resting:
            return "state.resting"
        }
    }

    private var activityBadgeColor: Color {
        switch viewModel.activityState {
        case .skiing:
            return .green
        case .ridingLift:
            return .yellow
        case .resting:
            return .gray
        }
    }
}

private struct MetricTile: View {
    let titleKey: LocalizedStringKey
    let value: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titleKey)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(titleKey))
        .accessibilityValue(Text(value))
    }
}
