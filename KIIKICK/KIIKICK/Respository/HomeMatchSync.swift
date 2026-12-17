import Foundation

struct HomeSyncedMatch {
    let id: UUID
    let quarters: [QuarterResultResponse]
}

/// 로그인 계정의 서버 경기 결과를 홈 통계에 반영한다.
///
/// 이슈 #128: 예전에는 결과를 메모리(`@State`)에만 들고 있어서 앱을 다시 켤 때마다
/// "경기 수 + 1"번의 요청을 처음부터 다시 돌아야 했고, 그중 하나만 실패해도 전체가
/// throw되어 홈이 통째로 비었다. 이제는
/// - 최근 `recentMatchLimit`개만 보고(페이지네이션 전체 순회 제거)
/// - 이미 `CachedQuarterSummary`에 저장된 경기는 `excluding`으로 건너뛰며
/// - 경기 하나의 조회 실패는 흡수한다.
@MainActor
enum HomeMatchSync {
    /// 홈 통계가 한 번에 훑는 최근 경기 수 상한. 경기가 쌓여도 홈 진입 비용이
    /// 늘어나지 않도록 목록은 한 페이지만 받는다.
    static let recentMatchLimit = 20

    /// 쿼터 조회 동시 실행 수. 순차로 돌리면 경기 수만큼 왕복 시간이 그대로 더해지고,
    /// 무제한으로 열면 서버 부하가 커진다.
    private static let maxConcurrent = 5

    static func load(
        excluding knownMatchIDs: Set<UUID> = [],
        limit: Int = recentMatchLimit,
        provider: (any Provider)? = nil
    ) async throws -> [HomeSyncedMatch] {
        let provider = provider ?? NetworkService.provider
        let page = try await provider.request(
            with: MatchEndpoints.list(status: .completed, cursor: nil, limit: limit)
        )
        let pending = page.data.filter { !knownMatchIDs.contains($0.id) }
        guard !pending.isEmpty else { return [] }

        var result: [HomeSyncedMatch] = []
        var iterator = pending.makeIterator()
        try await withThrowingTaskGroup(of: HomeSyncedMatch?.self) { group in
            func addNext() {
                guard let match = iterator.next() else { return }
                group.addTask {
                    try Task.checkCancellation()
                    do {
                        let quarters = try await fetchQuarters(matchID: match.id, provider: provider)
                        return HomeSyncedMatch(id: match.id, quarters: quarters)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        // 경기 하나의 조회 실패로 홈 통계 전체가 비지 않게 한다.
                        return nil
                    }
                }
            }
            for _ in 0..<maxConcurrent { addNext() }
            while let match = try await group.next() {
                if let match { result.append(match) }
                addNext()
            }
        }
        return result
    }

    private static func fetchQuarters(matchID: UUID, provider: any Provider) async throws -> [QuarterResultResponse] {
        var result: [QuarterResultResponse] = []
        var cursor: String?
        var seenCursors = Set<String>()
        repeat {
            let page = try await provider.request(
                with: MatchResultEndpoints.quarterResults(matchId: matchID, cursor: cursor, limit: 100)
            )
            result += page.data
            guard page.meta.pagination.hasNext else { break }
            guard let next = page.meta.pagination.nextCursor, seenCursors.insert(next).inserted else {
                throw NetworkError.components
            }
            cursor = next
        } while true
        return result
    }
}
