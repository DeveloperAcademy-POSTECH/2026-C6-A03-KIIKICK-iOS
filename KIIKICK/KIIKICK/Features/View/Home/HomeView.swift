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
//  로컬 WorkoutRecord의 속도 샘플과, 서버에서 받아 SwiftData에 저장해 둔 쿼터 집계
//  (CachedQuarterSummary)로 누적 OVR을 계산한다(이슈 #128).
//

import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Environment(WatchSessionManager.self) private var sessionManager
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutRecord.date, order: .reverse) private var records: [WorkoutRecord]
    @Query(sort: \CachedQuarterSummary.date, order: .reverse) private var quarterSummaries: [CachedQuarterSummary]

    @State private var preparedField: Field?
    @State private var isSelectingField = false
    @State private var selectedMetric: PerformanceMetric = .overall
    @State private var loadedUserID: UUID? = UserSession.userId
    @State private var isSyncing = false

    private var localGroups: [[WorkoutRecord]] {
        WorkoutMatchGrouping.groups(from: records)
    }

    /// 로컬 쿼터가 있는 경기는 로컬 값을 쓰고, 그 외 현재 계정 소유 경기만 저장해 둔
    /// 서버 집계로 보탠다 — 같은 경기가 OVR에 두 번 들어가지 않게 한다.
    private var remoteQuarters: [CachedQuarterSummary] {
        let localIDs = Set(localGroups.compactMap { $0.first?.matchId })
        return quarterSummaries.filter { $0.ownerID == loadedUserID && !localIDs.contains($0.matchID) }
    }

    private var overallHistory: OverallHistory {
        let local = records.compactMap { OverallWorkoutInput(record: $0).workout() }
        return OverallCalculator.history(from: local + remoteQuarters.map(\.workout))
    }

    private var matchCount: Int {
        localGroups.count + Set(remoteQuarters.map(\.matchID)).count
    }
    
    private var matchState: HomeMatchState {
        if sessionManager.isMatchInProgress {
            return .inProgress
        }
        // 경기가 막 끝났을 때도 더 이상 배너를 안 띄운다 — 목업 경기 생성 이벤트는
        // 알림으로 간다. 바로 다음 상태로 넘어간다.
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
            + remoteQuarters.reduce(0) { $0 + $1.distanceMeters }) / 1000
    }

    private var avgCalories: Int {
        let remote = remoteQuarters
        let count = records.count + remote.count
        guard count > 0 else { return 0 }
        let total = records.reduce(0) { $0 + $1.totalCalories }
            + remote.reduce(0) { $0 + $1.calories }
        return Int(total / Double(count))
    }

    private var trendPoints: [PerformanceTrendPoint] {
        let history = overallHistory          // ← 한 번만 평가
        return history.workouts.enumerated().map { index, workout in
            let value: Double
            switch selectedMetric {
            case .overall: value = Double(history.cumulative[index].score)
            case .speed:    value = workout.peakSpeedKmh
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

    private func trendAxisValues(from points: [PerformanceTrendPoint]) -> [Double] {
        let values = points.map(\.value)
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
        // overallHistory 한 번 = 서버 쿼터 집계 + OVR 누적 계산 한 번이다. 예전처럼
        // overallStat / trendPoints / trendAxisValues / dateLabel이 각자 읽으면 같은
        // 계산이 body 한 번에 네 번 넘게 돌았다(이슈 #128: 메인 스레드 2초 행).
        let history = overallHistory
        let points = trendPoints
        
        return ZStack(alignment: .top) {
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
                        stat: OverallStat(score: history.current?.score, delta: history.delta),
                        matchCount: matchCount,
                        totalDistanceKm: totalDistanceKm,
                        avgCalories: avgCalories
                    )
                    .padding(.horizontal, 24)
                    
                    if matchCount > 0 {
                        PerformanceTrendsView(
                            selectedMetric: $selectedMetric,
                            points: points,
                            unit: trendUnit,
                            dateLabel: history.workouts.last?.date.formatted(date: .abbreviated, time: .omitted) ?? "",
                            yAxisValues: trendAxisValues(from: points)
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
                    // 워치에 경기가 준비됐다고 알린다 — StartView가 대기 화면 대신
                    // "경기 시작" 버튼을 보여주게 된다. sessionManager가 Field 참조도
                    // 들고 있다가(이슈 #66) 경기 종료 후 생성되는 기록의 Field로 사용한다.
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

    /// 서버 경기 집계를 SwiftData에 채워 넣는다. 이미 저장된 경기는 건너뛰므로
    /// 두 번째 진입부터는 경기 목록 요청 한 번으로 끝난다(이슈 #128).
    private func synchronizeMatches() async {
        guard !isSyncing, UserSession.token != nil, let ownerID = UserSession.userId else { return }
        isSyncing = true
        defer { isSyncing = false }
        // 로그인/계정 전환 직후 첫 진입에서 저장된 집계가 통째로 가려지지 않도록 맞춘다.
        loadedUserID = ownerID
        do {
            let known = CachedQuarterSummaryStore.knownMatchIDs(ownerID: ownerID, in: modelContext)
            let synced = try await HomeMatchSync.load(excluding: known)
            guard UserSession.userId == ownerID else { return }
            for match in synced {
                CachedQuarterSummaryStore.save(
                    matchID: match.id, ownerID: ownerID, quarters: match.quarters, in: modelContext
                )
            }
        } catch {
            // 네트워크 오류 중에는 저장해 둔 집계를 그대로 보여준다.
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

            // 이슈 #42 "Remind" 댓글 — 안 읽은 알림이 있으면 벨 아이콘이 바뀐다.
            // sessionManager.notifications가 공용 저장소라서 목업 경기 생성이 끝나면
            // 바로 반영된다. 분석/댓글 셀 진입 시 로컬 읽음
            // 상태를 갱신한다. 서버 읽음 상태 동기화·영속화는 별도 작업이다.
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
