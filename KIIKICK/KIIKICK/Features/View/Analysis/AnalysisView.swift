//
//  AnalysisView.swift
//  KIIKICK
//
//  Figma node 331:2810 "analysis" (이슈 #17), 541:3658 "analysis_empty"(이슈 #43) —
//  AnalysisMockData를 치우고 실제 WorkoutRecord에서 목록을 만든다. 쿼터 하나 =
//  WorkoutRecord 하나라서, 한 경기 안에서 연달아 기록된 WorkoutRecord들을 모으면
//  그게 경기(AnalysisEntry) 하나다 — 묶는 로직은 AnalysisEntry+WorkoutRecord.swift.
//
//  이슈 #50 확인 중 발견: 원래는 "같은 날짜(달력 기준)·같은 운동장"으로 묶었는데,
//  WorkoutPayload에 매치 세션을 구분할 ID가 없어서(DESIGN-GAP, AnalysisQuarter.position
//  주석 참고) 같은 날 테스트를 여러 번 하면 전부 "하루 = 경기 1개"로 합쳐져 홈 탭의
//  "총 경기 수"는 늘어도 분석 탭 카드 수는 안 늘어나는 버그가 있었다. 지금은 "직전
//  쿼터가 끝난 시각(date+duration) 대비 이 레코드가 matchGroupingGap 안에서 시작했는지"
//  로 묶는다 — 진짜 매치 ID가 생기기 전까지의 휴리스틱이다.
//
//  처음 경기 카드를 누르면 분석 플로우대로
//  ReadyForDetailView(포지션/반전 확인) → AnalyzingView(분석 중) → AnalysisDetailView
//  순서를 거친다. 분석 보기를 저장한 경기는 상세로 바로 이동한다.
//
//  이 세 화면은 전부 router.paths[.analysis](AppRouter가 들고 있는 NavigationPath)에
//  직접 쌓는다 — item/isPresented 기반 로컬 push로는 "분석이 끝나면 ready+analyzing을
//  건너뛰고 detail만 남긴다"를 할 수 없기 때문이다(NavigationPath는 removeLast(n)이
//  되지만 로컬 push 상태는 한 단계씩만 떼어낼 수 있다). AnalysisDetailView에서 뒤로
//  가면 ready/analyzing이 이미 스택에서 빠져 있어서 바로 이 화면(AnalysisView)으로
//  돌아온다.
//

import SwiftUI
import SwiftData

struct AnalysisView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router
    @Query(sort: \WorkoutRecord.date, order: .reverse) private var records: [WorkoutRecord]
    @Query(sort: \CachedAnalysisMatch.savedAt, order: .reverse) private var cachedMatches: [CachedAnalysisMatch]

    @State private var loadedUserID: UUID? = UserSession.userId
    @State private var isLoadingRemote = false
    @State private var isDeleting = false
    @State private var loadError: String?
    @State private var deleteError: String?
    @State private var year = 2026
    @State private var month = 10

    /// 한 경기 안에서 연달아 기록된 WorkoutRecord(쿼터)들을 모아 경기(AnalysisEntry)
    /// 하나로 묶는다. 같은 운동장에서, 직전 쿼터가 끝난 시각으로부터 matchGroupingGap
    /// 이내에 시작한 레코드만 같은 경기로 본다 — 운동장이 다르거나 간격이 벌어지면
    /// 새 경기로 끊는다.
    private var entries: [AnalysisEntry] {
        let local = WorkoutMatchGrouping.groups(from: records).compactMap(AnalysisEntry.build(from:))
        let localIDs = Set(local.compactMap { $0.records.first?.matchId })
        let cached = cachedMatches.filter { $0.ownerID == loadedUserID && !localIDs.contains($0.matchID) }
            .compactMap(\.entry)
        return (local + cached)
            .sorted { $0.date > $1.date }
    }

    private var availableYearMonths: [YearMonth] {
        Array(Set(entries.map {
            let comps = Calendar.current.dateComponents([.year, .month], from: $0.date)
            return YearMonth(year: comps.year!, month: comps.month!)
        }))
    }

    private var entriesInSelectedMonth: [AnalysisEntry] {
        entries.filter {
            let comps = Calendar.current.dateComponents([.year, .month], from: $0.date)
            return comps.year == year && comps.month == month
        }
    }

    var body: some View {
        Group {
            if entries.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("분석")
                            .font(.head1B)
                            .foregroundStyle(.gray50)
                        if isLoadingRemote {
                            ProgressView("경기 기록을 불러오는 중...")
                                .tint(.mint500)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 135)
                        } else {
                            EmptyStateView(
                                title: "아직 경기 기록이 없어요",
                                subtitle: "경기를 완료하면 이곳에서 분석 결과를 볼 수 있어요"
                            )
                            .padding(.top, 135)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ZStack(alignment: .leading) {
                    ScrollView {
                        VStack { }
                            .frame(height: 50)
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(entriesInSelectedMonth) { entry in
                                CardSummaryView(
                                    dateAndQuarter: entry.dateAndQuarter,
                                    fieldName: entry.fieldName,
                                    stats: entry.stats.map { CardSummaryView.Stat(label: $0.label, value: $0.value, unit: $0.unit) },
                                    action: { router.showAnalysis(entry, in: .analysis) }
                                )
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        delete(entry)
                                    } label: {
                                        Label("삭제", systemImage: "trash")
                                    }
                                    .disabled(isDeleting)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                    }
                    VStack {
                        DatePickerView(year: $year, month: $month, availableYearMonths: availableYearMonths)
                        Spacer()
                    }
                    .padding(.top, 20)
                    .padding(.leading, 24)
                }
            }
        }
        .background(Color.gray950)
        .navigationBarHidden(true)
        .alert("경기 기록을 불러오지 못했어요", isPresented: Binding(
            get: { loadError != nil }, set: { if !$0 { loadError = nil } }
        )) { } message: { Text(loadError ?? "") }
        .alert("경기 기록을 삭제하지 못했어요", isPresented: Binding(
            get: { deleteError != nil }, set: { if !$0 { deleteError = nil } }
        )) { } message: { Text(deleteError ?? "") }
        .onAppear {
            syncToLatestMonthIfNeeded()
            Task { await loadRemoteEntries() }
        }
        .onChange(of: records) { _, _ in
            // 탭이 계속 떠 있는 동안(TabView가 형제 탭을 메모리에서 안 지운다) 새 경기가
            // 도착해도 .onAppear는 다시 안 불린다 — year/month가 예전 달에 멈춰 있으면
            // entries엔 있는데 entriesInSelectedMonth만 비어서 "경기가 안 보이는" 것처럼
            // 보였다(이슈 #50 확인 중 발견). records가 바뀔 때마다 다시 확인한다.
            syncToLatestMonthIfNeeded()
        }
        .onChange(of: cachedMatches) { _, _ in
            syncToLatestMonthIfNeeded()
        }
    }

    private func loadRemoteEntries() async {
        guard !isLoadingRemote else { return }
        let userID = UserSession.userId
        loadedUserID = userID
        isLoadingRemote = true
        defer { isLoadingRemote = false }
        do {
            guard let userID else { return }
            let localIDs = Set(WorkoutMatchGrouping.groups(from: records).compactMap { $0.first?.matchId })
            let cachedIDs = Set(cachedMatches.filter { $0.ownerID == userID }.map(\.matchID))
            _ = try await OwnMatchAnalysisLoader.load(excluding: localIDs.union(cachedIDs), includePoints: false) { snapshot in
                // 경기 하나가 끝날 때마다 바로 저장한다 — 나머지 경기 조회 중 취소되거나
                // 실패해도 이미 처리한 만큼은 남아서, 다음 진입 때 전체를 다시 받지 않는다.
                guard UserSession.userId == userID,
                      let cached = try? CachedAnalysisMatch(matchID: snapshot.result.match.id,
                        ownerID: userID, snapshot: snapshot) else { return }
                modelContext.insert(cached)
                try? modelContext.save()
                // 홈 통계는 GPS 포인트 없이도 계산할 수 있는 쿼터 집계를 따로 쓴다
                // (이슈 #128) — 여기서 같이 저장해 두면 분석 탭을 먼저 연 경우에도
                // 홈이 바로 채워지고, 홈 동기화가 같은 경기를 다시 받지 않는다.
                CachedQuarterSummaryStore.save(
                    matchID: snapshot.result.match.id, ownerID: userID,
                    quarters: snapshot.quarters, in: modelContext
                )
            }
            guard UserSession.userId == userID else { return }
            syncToLatestMonthIfNeeded()
        } catch {
            // 로컬 기록은 계속 표시하고, 다음 진입 때 다시 조회한다.
            if entries.isEmpty { loadError = error.localizedDescription }
        }
    }

    /// 지금 선택된 (year, month)에 보여줄 경기가 없을 때만 최신 달로 이동한다 — 사용자가
    /// 과거 달을 직접 보고 있는 중이면 끼어들지 않는다.
    private func syncToLatestMonthIfNeeded() {
        guard entriesInSelectedMonth.isEmpty, let latest = availableYearMonths.sorted().last else { return }
        year = latest.year
        month = latest.month
    }

    /// 서버 경기 삭제가 성공한 뒤 로컬 쿼터와 기기 캐시를 함께 지운다.
    private func delete(_ entry: AnalysisEntry) {
        guard !isDeleting else { return }
        Task { await deleteEntry(entry) }
    }

    private func deleteEntry(_ entry: AnalysisEntry) async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }

        if UserSession.token != nil {
            let matchID = entry.records.first?.matchId ?? entry.id
            do {
                let detail: Envelope<MatchResponse> = try await NetworkService.provider.request(
                    with: MatchEndpoints.detail(matchId: matchID)
                )
                try await NetworkService.provider.requestWithoutResponse(
                    with: MatchEndpoints.delete(
                        matchId: matchID,
                        ifMatch: "\"\(detail.data.version)\""
                    )
                )
            } catch NetworkError.invalidHttpStatusCode(404, _) {
                // 목업 기록이거나 이미 서버에서 삭제된 경기면 로컬 정리를 계속한다.
            } catch {
                deleteError = error.localizedDescription
                return
            }
        }

        deleteLocalData(for: entry)
    }

    private func deleteLocalData(for entry: AnalysisEntry) {
        entry.records.forEach(modelContext.delete)

        for cachedMatch in cachedMatches where cachedMatch.matchID == entry.id {
            modelContext.delete(cachedMatch)
        }

        if let ownerID = UserSession.userId {
            let matchID = entry.records.first?.matchId ?? entry.id
            CachedQuarterSummaryStore.delete(matchID: matchID, ownerID: ownerID, in: modelContext)
        }

        do {
            try modelContext.save()
            syncToLatestMonthIfNeeded()
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack {
        AnalysisView()
    }
    .environment(AppRouter())
}
