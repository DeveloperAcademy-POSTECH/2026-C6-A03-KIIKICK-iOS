import Foundation
import SwiftData

/// 홈 통계(OVR·누적 거리·평균 칼로리)에 쓰는 서버 쿼터 집계.
///
/// 이슈 #128: `CachedAnalysisMatch`는 분석 화면용 스냅샷 전체를 JSON으로 들고 있어서
/// 홈에서 쓰기엔 무겁고(쿼터 수십 개를 body에서 디코딩), 목록 조회 때 GPS 포인트를
/// 빼고 저장하기 때문에 포인트 기반 OVR 계산으로는 아예 집계되지 않았다. 여기엔
/// `OverallWorkout`을 바로 만들 수 있는 값만 둬서
/// - 재설치/재실행 후에도 네트워크 없이 홈이 즉시 채워지고
/// - 홈 body에서 JSON 디코딩과 포인트 재계산이 사라지도록 한다.
@Model
final class CachedQuarterSummary {
    var ownerID: UUID
    var matchID: UUID
    var quarterID: UUID
    var date: Date
    var durationSeconds: Double
    var distanceMeters: Double
    var peakSpeedKmh: Double
    var accelerationCount: Int
    var decelerationCount: Int
    var calories: Double
    var savedAt: Date

    init(ownerID: UUID, matchID: UUID, quarterID: UUID, workout: OverallWorkout) {
        self.ownerID = ownerID
        self.matchID = matchID
        self.quarterID = quarterID
        self.date = workout.date
        self.durationSeconds = workout.durationSeconds
        self.distanceMeters = workout.distanceMeters
        self.peakSpeedKmh = workout.peakSpeedKmh
        self.accelerationCount = workout.accelerationCount
        self.decelerationCount = workout.decelerationCount
        self.calories = workout.calories
        self.savedAt = Date()
    }

    var workout: OverallWorkout {
        OverallWorkout(
            date: date, durationSeconds: durationSeconds, distanceMeters: distanceMeters,
            peakSpeedKmh: peakSpeedKmh, accelerationCount: accelerationCount,
            decelerationCount: decelerationCount, calories: calories
        )
    }
}
