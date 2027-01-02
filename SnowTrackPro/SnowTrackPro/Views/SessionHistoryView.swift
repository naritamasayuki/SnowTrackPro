import SnowTrackCore
import StoreKit
import SwiftData
import SwiftUI

/// ホーム画面ウィジェットのシーズン累計スナップショットを即時同期するヘルパー
enum SeasonWidgetSync {
    /// 今シーズンの開始日（7月1日区切り）を返す
    static func currentSeasonStart(now: Date = .now, calendar: Calendar = .current) -> Date {
        let year = calendar.component(.year, from: now)
        let julyFirst = calendar.date(from: DateComponents(year: year, month: 7, day: 1)) ?? now
        if now >= julyFirst {
            return julyFirst
        }
        return calendar.date(byAdding: .year, value: -1, to: julyFirst) ?? julyFirst
    }

    @MainActor
    static func sync(modelContext: ModelContext) {
        let seasonStart = currentSeasonStart()
        let descriptor = FetchDescriptor<SkiSessionRecord>(
            predicate: #Predicate { $0.isInProgress == false && $0.startedAt >= seasonStart }
        )
        guard let seasonSessions = try? modelContext.fetch(descriptor) else { return }
        let inputs = seasonSessions.map {
            SeasonSessionInput(
                date: $0.startedAt,
                resortID: $0.resortID.map { ResortMatcher.canonicalID(for: $0) },
                totalDistanceMeters: $0.displaySkiDistanceMeters,
                verticalDropMeters: $0.verticalDropMeters,
                maxSpeedKilometersPerHour: $0.maxSpeedKilometersPerHour,
                runCount: $0.runCount,
                turnCount: $0.turnCount
            )
        }
        let summary = SeasonStatsCalculator().summarize(sessions: inputs)
        SeasonWidgetStore.save(
            SeasonWidgetSnapshot(
                totalDistanceMeters: summary.totalDistanceMeters,
                totalVerticalDropMeters: summary.totalVerticalDropMeters,
                bestSpeedKmh: summary.personalBestSpeedKmh,
                sessionCount: summary.sessionCount,
                updatedAt: Date()
            )
        )
    }
}

/// SwiftData に保存された滑走セッション履歴一覧・シーズン累計サマリー・プランステータス
struct SessionHistoryView: View {
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Environment(AdMobController.self) private var adMobController
    @Query(
        filter: #Predicate<SkiSessionRecord> { $0.isInProgress == false },
        sort: \SkiSessionRecord.startedAt,
        order: .reverse
    ) private var sessions: [SkiSessionRecord]

    @State private var isRequestingHealthKit = false
    @State private var healthKitMessage: String?
    @State private var showFeedbackSheet = false
    @State private var isRestoringLegacyPro = false
    @State private var restoreStatusMessage: String?

    private let seasonCalculator = SeasonStatsCalculator()
    private let healthKitService = HealthKitWorkoutService()

    private var formatter: MeasurementFormatHelper {
        MeasurementFormatHelper(locale: locale)
    }

    private var seasonSessions: [SkiSessionRecord] {
        let seasonStart = SeasonWidgetSync.currentSeasonStart()
        return sessions.filter { $0.startedAt >= seasonStart }
    }

    private var seasonSummary: SeasonStatsSummary {
        let inputs = seasonSessions.map {
            SeasonSessionInput(
                date: $0.startedAt,
                resortID: $0.resortID.map { ResortMatcher.canonicalID(for: $0) },
                totalDistanceMeters: $0.displaySkiDistanceMeters,
                verticalDropMeters: $0.verticalDropMeters,
                maxSpeedKilometersPerHour: $0.maxSpeedKilometersPerHour,
                runCount: $0.runCount,
                turnCount: $0.turnCount
            )
        }
        return seasonCalculator.summarize(sessions: inputs)
    }

    var body: some View {
        NavigationStack {
            List {
                if !sessions.isEmpty {
                    Section("season.summary.title") {
                        seasonSummaryCard
                    }
                }

                Section("healthkit.section.title") {
                    healthKitIntegrationRow
                }

                if sessions.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "history.empty.title",
                            systemImage: "snowflake",
                            description: Text("history.empty.description")
                        )
                    }
                } else {
                    Section {
                        ForEach(sessions) { session in
                            let olderSessions = sessions.filter { $0.startedAt < session.startedAt }
                            NavigationLink {
                                SessionDetailCoachingView(session: session, previousSessions: olderSessions)
                            } label: {
                                SessionRow(session: session, formatter: formatter)
                            }
                        }
                        .onDelete(perform: deleteSessions)
                    }
                }

                Section("feedback.section.title") {
                    Button {
                        showFeedbackSheet = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                                .foregroundStyle(.cyan)
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("feedback.entry.title")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.primary)
                                Text("feedback.entry.subtitle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    SnowGearShopSectionView()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                // 安全上の注意・免責事項
                Section("disclaimer.section.title") {
                    Text("disclaimer.body")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // 過去の Pro 購入復元（広告非表示特典）
                Section("settings.support.section") {
                    Button {
                        Task {
                            isRestoringLegacyPro = true
                            defer { isRestoringLegacyPro = false }
                            do {
                                try await AppStore.sync()
                            } catch StoreKitError.userCancelled {
                                restoreStatusMessage = nil
                                return
                            } catch {
                                restoreStatusMessage = String(localized: "settings.restoreLegacyPro.failed")
                                return
                            }
                            let restored = await adMobController.recheckLegacyEntitlement()
                            restoreStatusMessage = restored
                                ? String(localized: "settings.restoreLegacyPro.success")
                                : String(localized: "settings.restoreLegacyPro.notFound")
                        }
                    } label: {
                        HStack {
                            Label("settings.restoreLegacyPro", systemImage: "arrow.clockwise.circle")
                            Spacer()
                            if isRestoringLegacyPro {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isRestoringLegacyPro)

                    if let restoreStatusMessage {
                        Text(restoreStatusMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .bottom) {
                AdBannerSlotView()
                    .padding(.horizontal)
                    .padding(.bottom, 6)
            }
            .navigationTitle("history.title")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showFeedbackSheet = true
                    } label: {
                        Image(systemName: "envelope.fill")
                    }
                    .accessibilityLabel("feedback.nav_title")

                    if let privacyURL = LegalLinks.privacyPolicyURL {
                        Link(destination: privacyURL) {
                            Image(systemName: "hand.raised.fill")
                        }
                        .accessibilityLabel("legal.privacyPolicy")
                    }
                }
            }
            .sheet(isPresented: $showFeedbackSheet) {
                AnonymousFeedbackView()
            }
            .onAppear {
                syncSeasonWidgetSnapshot()
            }
            .onChange(of: sessions.count) { _, _ in
                syncSeasonWidgetSnapshot()
            }
        }
    }

    private func syncSeasonWidgetSnapshot() {
        let summary = seasonSummary
        SeasonWidgetStore.save(
            SeasonWidgetSnapshot(
                totalDistanceMeters: summary.totalDistanceMeters,
                totalVerticalDropMeters: summary.totalVerticalDropMeters,
                bestSpeedKmh: summary.personalBestSpeedKmh,
                sessionCount: summary.sessionCount,
                updatedAt: Date()
            )
        )
    }

    private func deleteSessions(at offsets: IndexSet) {
        for index in offsets {
            guard sessions.indices.contains(index) else { continue }
            modelContext.delete(sessions[index])
        }
        try? modelContext.save()
        SeasonWidgetSync.sync(modelContext: modelContext)
    }

    private var seasonSummaryCard: some View {
        let pbSpeed = formatter.formattedSpeed(kilometersPerHour: seasonSummary.personalBestSpeedKmh)
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                SeasonMiniStat(
                    titleKey: "season.pbSpeed",
                    value: "\(pbSpeed.value) \(pbSpeed.unit)",
                    color: .yellow
                )
                SeasonMiniStat(
                    titleKey: "season.totalDistance",
                    value: formatter.formattedDistance(meters: seasonSummary.totalDistanceMeters),
                    color: .cyan
                )
            }
            HStack(spacing: 12) {
                SeasonMiniStat(
                    titleKey: "season.totalVertical",
                    value: formatter.formattedElevation(meters: seasonSummary.totalVerticalDropMeters),
                    color: .green
                )
                SeasonMiniStat(
                    titleKey: "season.resortsAndRuns",
                    value: "\(seasonSummary.uniqueResortCount) / \(seasonSummary.totalRuns)",
                    color: .orange
                )
            }
        }
        .padding(.vertical, 4)
    }

    private var healthKitIntegrationRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.pink)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("healthkit.integration.title")
                        .font(.subheadline.bold())
                    Text("healthkit.integration.description")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Label(
                    healthKitService.isAvailable ? "healthkit.status.available" : "healthkit.status.unavailable",
                    systemImage: healthKitService.isAvailable ? "checkmark.circle.fill" : "exclamationmark.circle"
                )
                .font(.caption2.bold())
                .foregroundStyle(healthKitService.isAvailable ? .green : .secondary)

                Spacer()

                if healthKitService.isAvailable {
                    Button("healthkit.action.authorize") {
                        Task {
                            isRequestingHealthKit = true
                            healthKitMessage = nil
                            defer { isRequestingHealthKit = false }
                            do {
                                try await healthKitService.requestAuthorization()
                                healthKitMessage = healthKitService.isWorkoutSharingAuthorized
                                    ? String(localized: "healthkit.authorize.success")
                                    : String(localized: "healthkit.authorize.denied")
                            } catch {
                                healthKitMessage = error.localizedDescription
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.pink)
                    .font(.caption.bold())
                    .disabled(isRequestingHealthKit)
                }
            }

            if let healthKitMessage {
                Text(healthKitMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct SeasonMiniStat: View {
    let titleKey: LocalizedStringKey
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titleKey)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.bold())
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct SessionRow: View {
    let session: SkiSessionRecord
    let formatter: MeasurementFormatHelper

    var body: some View {
        let maxSpeed = formatter.formattedSpeed(kilometersPerHour: session.maxSpeedKilometersPerHour)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.resortNameSnapshot)
                    .font(.headline)
                if let tag = SnowConditionTag(rawValue: session.snowConditionRaw) {
                    Text(tag.labelKey)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.2), in: Capsule())
                        .foregroundStyle(.cyan)
                }
                Spacer()
                Text(session.startedAt, format: .dateTime.month().day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                Label(
                    formatter.formattedDistance(meters: session.displaySkiDistanceMeters),
                    systemImage: "point.topleft.down.curvedto.point.bottomright.up"
                )
                Label("\(maxSpeed.value) \(maxSpeed.unit)", systemImage: "speedometer")
                Label(formatter.formattedElevation(meters: session.verticalDropMeters), systemImage: "arrow.down.right")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.cyan)
        }
        .padding(.vertical, 4)
    }
}
