import SnowTrackCore
import SwiftData
import SwiftUI

/// SwiftData に保存された滑走セッション履歴一覧・シーズン累計サマリー・プランステータス
struct SessionHistoryView: View {
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Environment(ProPurchaseStore.self) private var purchaseStore
    @Query(
        filter: #Predicate<SkiSessionRecord> { $0.isInProgress == false },
        sort: \SkiSessionRecord.startedAt,
        order: .reverse
    ) private var sessions: [SkiSessionRecord]

    @State private var showProUpgradeSheet = false
    @State private var isRequestingHealthKit = false
    @State private var healthKitMessage: String?

    private let seasonCalculator = SeasonStatsCalculator()
    private let healthKitService = HealthKitWorkoutService()

    private var formatter: MeasurementFormatHelper {
        MeasurementFormatHelper(locale: locale)
    }

    private var seasonSummary: SeasonStatsSummary {
        let inputs = sessions.map {
            SeasonSessionInput(
                date: $0.startedAt,
                resortID: $0.resortID,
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

                Section {
                    planStatusRow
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
                        ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                            let isLockedForFree = !purchaseStore.isProUnlocked
                                && index >= SaveQuotaPolicy.annualFreeSaveLimit
                            if isLockedForFree {
                                Button {
                                    showProUpgradeSheet = true
                                } label: {
                                    HStack {
                                        SessionRow(session: session, formatter: formatter)
                                            .opacity(0.6)
                                        Image(systemName: "lock.fill")
                                            .foregroundStyle(.yellow)
                                    }
                                }
                                .buttonStyle(.plain)
                            } else {
                                let olderSessions = sessions.filter { $0.startedAt < session.startedAt }
                                NavigationLink {
                                    SessionDetailCoachingView(session: session, previousSessions: olderSessions)
                                } label: {
                                    SessionRow(session: session, formatter: formatter)
                                }
                            }
                        }
                        .onDelete(perform: deleteSessions)
                    }
                }

                Section {
                    SnowGearShopSectionView()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .bottom) {
                AdBannerSlotView {
                    showProUpgradeSheet = true
                }
                .padding(.horizontal)
                .padding(.bottom, 6)
            }
            .navigationTitle("history.title")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let privacyURL = LegalLinks.privacyPolicyURL {
                        Link(destination: privacyURL) {
                            Image(systemName: "hand.raised.fill")
                        }
                        .accessibilityLabel("legal.privacyPolicy")
                    }
                }
            }
            .sheet(isPresented: $showProUpgradeSheet) {
                ProUpgradeSheet()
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
                sessionCount: sessions.count,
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

    @ViewBuilder
    private var planStatusRow: some View {
        if !purchaseStore.isProUnlocked {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("pro.quota.freeTitle")
                        .font(.subheadline.bold())
                    Text("pro.quota.freeHistoryNote \(SaveQuotaPolicy.annualFreeSaveLimit)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("pro.quota.upgradeButton") {
                    showProUpgradeSheet = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.yellow)
                .foregroundStyle(.black)
                .font(.caption.bold())
            }
            .padding(.vertical, 4)
        } else {
            Label("pro.badge.active", systemImage: "checkmark.seal.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.green)
        }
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
