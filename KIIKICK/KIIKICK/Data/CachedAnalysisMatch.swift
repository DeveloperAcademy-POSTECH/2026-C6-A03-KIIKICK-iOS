import Foundation
import SwiftData

/// 서버에서 내려받은 경기 결과와 샘플을 기기에 보관한다.
@Model
final class CachedAnalysisMatch {
    var matchID: UUID
    var ownerID: UUID
    var snapshotData: Data
    var savedAt: Date
    @Transient private var decodedEntry: AnalysisEntry?

    init(matchID: UUID, ownerID: UUID, snapshot: OwnMatchAnalysisSnapshot) throws {
        self.matchID = matchID
        self.ownerID = ownerID
        self.snapshotData = try JSONEncoder().encode(snapshot)
        self.savedAt = Date()
    }

    @MainActor var entry: AnalysisEntry? {
        if let decodedEntry { return decodedEntry }
        guard let snapshot = try? JSONDecoder().decode(OwnMatchAnalysisSnapshot.self, from: snapshotData) else { return nil }
        decodedEntry = OwnMatchAnalysisLoader.entry(from: snapshot)
        return decodedEntry
    }

    /// 목록 진입 시 생략했던 쿼터별 GPS 포인트를 디테일 화면에서 받아온 뒤 채워 넣는다.
    /// `entry`가 다시 디코딩되도록 캐시를 지운다.
    func updatingPoints(_ points: [UUID: [TrackPointResponse]]) {
        guard let snapshot = try? JSONDecoder().decode(OwnMatchAnalysisSnapshot.self, from: snapshotData) else { return }
        let updated = OwnMatchAnalysisSnapshot(result: snapshot.result, quarters: snapshot.quarters, pointsByQuarter: points)
        guard let data = try? JSONEncoder().encode(updated) else { return }
        snapshotData = data
        decodedEntry = nil
    }
}
