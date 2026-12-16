//
//  HomeView.swift
//  KIIKICK
//

import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(WatchSessionManager.self) private var sessionManager
    @Query(sort: \WorkoutRecord.date, order: .reverse) private var records: [WorkoutRecord]
    @Query(sort: \CachedAnalysisMatch.savedAt, order: .reverse) private var cachedMatches: [CachedAnalysisMatch]

    @State private var preparedField: Field?
    @State private var isSelectingField = false
    @State private var selectedMetric: PerformanceMetric = .overall
    @State private var loadedUserID: UUID? = UserSession.userId

    @State private var remoteMatches: [HomeSyncedMatch]?
    @State private var isSyncing = false

    private var localGroups: [[WorkoutRecord]] {
        WorkoutMatchGrouping.groups(from: records)
    }
    
    private var ownCachedMatches: [CachedAnalysisMatch] {
        let localIDs = Set(localGroups.compactMap { $0.first?.matchId })
        return cachedMatches.filter { $0.ownerID == loadedUserID && !localIDs.contains($0.matchID) }
    }

    private var cachedWorkouts: [OverallWorkout] {
        ownCachedMatches.compactMap(\.entry).flatMap { entry in
            entry.detail.quarters.compactMap { OverallWorkoutInput(quarter: $0)?.workout() }
        }
    }

    private var additionalRemoteMatches: [HomeSyncedMatch] {
        let localIDs = Set(localGroups.compactMap { $0.first?.matchId })
        let cachedIDs = Set(ownCachedMatches.map(\.matchID))
        let excludedIDs = localIDs.union(cachedIDs)
        return (remoteMatches ?? []).filter { $0.status == .completed && !excludedIDs.contains($0.id) }
    }

    private var overallHistory: OverallHistory {
        let local = records.compactMap { OverallWorkoutInput(record: $0).workout() }
        let remote = additionalRemoteMatches.flatMap(\.workouts)
        return OverallCalculator.history(from: local + cachedWorkouts + remote)
    }

    private var matchCount: Int {
        localGroups.count + ownCachedMatches.count + additionalRemoteMatches.count
    }

    private var overallStat: OverallStat {
        OverallStat(score: overallHistory.current?.score, delta: overallHistory.delta)
    }
    
    private var matchState: HomeMatchState {
        if sessionManager.isMatchInProgress {
            return .inProgress
        }
        if let preparedField {
            return .prepared(fieldName: preparedField.name)
        }
        if !sessionManager.isReachable {
            return .watchDisconnected
        }
        if records.isEmpty && matchCount == 0 {
            return .noRecords
        }
        return .idle
    }
    
    private var totalDistanceKm: Double {
        (records.reduce(0) { $0 + $1.totalDistance }
            + cachedWorkouts.reduce(0) { $0 + $1.distanceMeters }
            + additionalRemoteMatches.reduce(0) { $0 + $1.totalDistanceMeters }) / 1000
    }

    private var avgCalories: Int {
        let remoteQuarters = additionalRemoteMatches.reduce(0) { $0 + $1.quarterCount }
        let count = records.count + cachedWorkouts.count + remoteQuarters
        guard count > 0 else { return 0 }
        let total = records.reduce(0) { $0 + $1.totalCalories }
            + cachedWorkouts.reduce(0) { $0 + $1.calories }
            + additionalRemoteMatches.reduce(0) { $0 + $1.totalCalories }
        return Int(total / Double(count))
    }

    private var trendPoints: [PerformanceTrendPoint] {
        overallHistory.workouts.enumerated().map { index, workout in
            let value: Double
            switch selectedMetric {
            case .overall: value = Double(overallHistory.cumulative[index].score)
            case .speed: value = workout.peakSpeedKmh
            case .distance: value = workout.distanceMeters / 1000
            case .calories: value = workout.calories
            }
            return PerformanceTrendPoint(quarterIndex: index + 1, value: value)
        }
    }

    private var trendUnit: String {
        switch selectedMetric {
        case .overall: "OVR"
        case .speed: "km/h"
        case .distance: "km"
        case .calories: "kcal"
        }
    }

    private var trendAxisValues: [Double] {
        let values = trendPoints.map(\.value)
        guard let minimum = values.min(), let maximum = values.max() else { return [0, 1] }
        let range = maximum - minimum
        let lower = range > 0 ? minimum : minimum - max(1, abs(minimum) * 0.05)
        let upper = range > 0 ? maximum : maximum + max(1, abs(maximum) * 0.05)
        return (0...4).map { lower + (upper - lower) * Double($0) / 4 }
    }

    private var hasUnreadNotifications: Bool {
        sessionManager.notifications.contains { !$0.isRead }
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack {
                    
                }
                .frame(height: 50)
                VStack(spacing: 20) {
                    MatchStatusHeaderView(
                        state: matchState,
                        onPrepareMatch: { isSelectingField = true },
                        onForceEndMatch: {
                            sessionManager.requestForceEndMatch()
                        }
                    )
                    .padding(.horizontal, 24)
                    
                    OverallSummaryView(
                        stat: overallStat,
                        matchCount: matchCount,
                        totalDistanceKm: totalDistanceKm,
                        avgCalories: avgCalories
                    )
                    .padding(.horizontal, 24)
                    
                    if matchCount > 0 {
                        PerformanceTrendsView(
                            selectedMetric: $selectedMetric,
                            points: trendPoints,
                            unit: trendUnit,
                            dateLabel: overallHistory.workouts.last?.date.formatted(date: .abbreviated, time: .omitted) ?? "",
                            yAxisValues: trendAxisValues
                        )
                        .padding(.horizontal, 24)
                    }
                }
                .padding(.bottom, 24)
            }
            .background(Color.gray950)
            .navigationDestination(isPresented: $isSelectingField) {
                FieldListView(onFieldPrepared: { field in
                    preparedField = field
                    isSelectingField = false
                    sessionManager.updateMatchPrepared(field: field)
                })
            }
            .onChange(of: sessionManager.isMatchInProgress) { _, isInProgress in
                if isInProgress {
                    preparedField = nil
                    sessionManager.clearPreparedFieldDisplay()
                }
            }
            headerBar
        }
        .onAppear {
            Task { await synchronizeMatches() }
        }
        .onChange(of: records) { _, _ in
            Task { await synchronizeMatches() }
        }
    }

    private func synchronizeMatches() async {
        guard !isSyncing, UserSession.token != nil else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let ownerID = UserSession.userId
            let result = try await HomeMatchSync.load()
            guard UserSession.userId == ownerID else { return }
            remoteMatches = result
        } catch {
            // 네트워크 오류 중에는 SwiftData의 기록을 그대로 보여준다.
        }
    }
    
    private var headerBar: some View {
        HStack {
            Image("LogoFull")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: 22)
            
            Spacer()
            
            Button { isSelectingField = true } label: {
                Image("ic_plus")
                    .resizable()
                    .frame(width: 30, height: 30)
                    .foregroundStyle(.brandPrimary)
                    .frame(width: 44, height: 44)
                    .glassCircleBackground()
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            
            Button { router.showNotifications(in: .home) } label: {
                if hasUnreadNotifications {
                    Image("ic_bell_new")
                        .renderingMode(.original)
                        .resizable()
                        .frame(width: 24, height: 24)
                        .frame(width: 44, height: 44)
                        .glassCircleBackground()
                } else {
                    Image("ic_bell")
                        .resizable()
                        .frame(width: 24, height: 24)
                        .foregroundStyle(.colorTextPrimary)
                        .frame(width: 44, height: 44)
                        .glassCircleBackground()
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }
}
