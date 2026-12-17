import Foundation
import SwiftData

/// `CachedQuarterSummary` 읽기/쓰기를 한 곳에 모은다. 홈 동기화(HomeMatchSync)와
/// 분석 목록 조회(OwnMatchAnalysisLoader) 양쪽이 같은 서버 쿼터 집계를 받아오므로
/// 어느 화면을 먼저 열어도 홈 통계가 같은 값으로 채워지게 하기 위함이다.
@MainActor
enum CachedQuarterSummaryStore {
    /// 집계를 이미 저장해 둔 경기들 — 홈 동기화에서 쿼터 조회를 건너뛰는 기준이다.
    static func knownMatchIDs(ownerID: UUID, in context: ModelContext) -> Set<UUID> {
        let descriptor = FetchDescriptor<CachedQuarterSummary>(
            predicate: #Predicate { $0.ownerID == ownerID }
        )
        return Set(((try? context.fetch(descriptor)) ?? []).map(\.matchID))
    }

    /// 경기 하나의 쿼터 집계를 통째로 교체한다. 서버가 나중에 재계산한 값을 내려줄 수
    /// 있어서 병합하지 않고 지우고 다시 넣는다.
    ///
    /// 쓸 수 있는 집계가 하나도 없으면(서버 계산이 아직 안 끝난 경기) 저장하지 않는다 —
    /// 빈 채로 저장해 두면 `knownMatchIDs`에 잡혀 영원히 다시 조회하지 않게 된다.
    static func save(
        matchID: UUID, ownerID: UUID, quarters: [QuarterResultResponse], in context: ModelContext
    ) {
        let workouts = quarters.compactMap { quarter -> (UUID, OverallWorkout)? in
            guard let workout = OverallWorkout(quarterResult: quarter) else { return nil }
            return (quarter.quarter.id, workout)
        }
        guard !workouts.isEmpty else { return }
        deleteRows(matchID: matchID, ownerID: ownerID, in: context)
        for (quarterID, workout) in workouts {
            context.insert(CachedQuarterSummary(
                ownerID: ownerID, matchID: matchID, quarterID: quarterID, workout: workout
            ))
        }
        try? context.save()
    }

    static func delete(matchID: UUID, ownerID: UUID, in context: ModelContext) {
        deleteRows(matchID: matchID, ownerID: ownerID, in: context)
        try? context.save()
    }

    private static func deleteRows(matchID: UUID, ownerID: UUID, in context: ModelContext) {
        let descriptor = FetchDescriptor<CachedQuarterSummary>(
            predicate: #Predicate { $0.matchID == matchID && $0.ownerID == ownerID }
        )
        for row in (try? context.fetch(descriptor)) ?? [] {
            context.delete(row)
        }
    }
}
