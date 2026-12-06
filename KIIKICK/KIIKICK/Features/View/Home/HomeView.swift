//
//  HomeView.swift
//  KIIKICK
//
//  이슈 #42: Figma "overall" 프레임 계열 기준으로 다시 구성했다. 구성: 상단 바(로고 +
//  새 경기 + 알림) → 상태 배너(MatchStatusHeaderView) → Overall 점수/통계
//  (OverallSummaryView) → 기록이 있을 때만 PerformanceTrendsView.
//
//  DESIGN-GAP: 탭바 아이콘(ic_ovr류)을 받지 못해 SF Symbol로 대체했다 — MainView.swift
//  주석 참고.
//
//  저장된 WorkoutRecord의 속도 샘플로 누적 OVR을 계산한다.
//

import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(WatchSessionManager.self) private var sessionManager
    @Query(sort: \WorkoutRecord.date, order: .reverse) private var records: [WorkoutRecord]
    
    @State private var preparedField: Field?
    @State private var isSelectingField = false
    @State private var selectedMetric: PerformanceMetric = .overall
    
    @State private var remoteMatches: [HomeSyncedMatch]?
    @State private var isSyncing = false

    private var localGroups: [[WorkoutRecord]] {
        WorkoutMatchGrouping.groups(from: records)
    }

    /// 로컬에 있는 경기는 로컬 값을 사용하고, 다른 기기에서 올린 경기만 서버 값으로 보탠다.
    private var additionalRemoteMatches: [HomeSyncedMatch] {
        let localIDs = Set(localGroups.compactMap { $0.first?.matchId })
        return (remoteMatches ?? []).filter { $0.status == .completed && !localIDs.contains($0.id) }
    }

    private var overallHistory: OverallHistory {
        let local = records.compactMap { OverallWorkoutInput(record: $0).workout() }
        let remote = additionalRemoteMatches.flatMap(\.workouts)
        return OverallCalculator.history(from: local + remote)
    }

    private var matchCount: Int {
        localGroups.count + additionalRemoteMatches.count
    }

    private var overallStat: OverallStat {
        OverallStat(score: overallHistory.current?.score, delta: overallHistory.delta)
    }
    
    private var matchState: HomeMatchState {
        if sessionManager.isMatchInProgress {
            return .inProgress
        }
        // 경기가 막 도착했을 때도 더 이상 배너를 안 띄운다 — 그 이벤트는 알림으로 간다
        // (SessionManager.didReceive(file:) 참고). 바로 다음 상태로 넘어간다.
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
            + additionalRemoteMatches.reduce(0) { $0 + $1.totalDistanceMeters }) / 1000
    }

    private var avgCalories: Int {
        let remoteQuarters = additionalRemoteMatches.reduce(0) { $0 + $1.quarterCount }
        let count = records.count + remoteQuarters
        guard count > 0 else { return 0 }
        let total = records.reduce(0) { $0 + $1.totalCalories }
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
        let maximum = trendPoints.map(\.value).max() ?? 0
        let ceiling = max(1, (maximum / 4).rounded(.up)) * 4
        return (0...4).map { Double($0) * ceiling / 4 }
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
        .task {
            await synchronizeMatches()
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
