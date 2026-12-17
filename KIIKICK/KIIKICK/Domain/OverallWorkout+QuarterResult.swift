import Foundation

extension OverallWorkout {
    /// 서버 쿼터 집계(QuarterSummary)에서 바로 만든다.
    ///
    /// 이슈 #128: `OverallWorkoutInput(quarter:)`는 GPS 포인트의 속도 샘플로 가감속을
    /// 세기 때문에 포인트가 없으면 `workout()`이 nil을 돌려준다. 목록 조회는 용량 때문에
    /// 포인트를 일부러 빼고 받으므로(`OwnMatchAnalysisLoader.load(includePoints: false)`)
    /// 그 경로로는 서버 경기가 OVR에 전혀 집계되지 않았다. 서버는 쿼터별 최고속도와
    /// 가감속 횟수를 이미 계산해 내려주니, 포인트 없이 그 값을 그대로 쓴다.
    init?(quarterResult: QuarterResultResponse) {
        guard let summary = quarterResult.summary,
              let date = quarterResult.quarter.startedAt,
              let duration = summary.durationSeconds,
              let distance = summary.totalDistanceM,
              let speed = summary.maxSpeedMps,
              let acceleration = summary.accelerationCount,
              let deceleration = summary.decelerationCount,
              let calories = summary.totalCaloriesKcal else { return nil }
        self.init(
            date: date, durationSeconds: duration, distanceMeters: distance,
            peakSpeedKmh: speed * 3.6, accelerationCount: acceleration,
            decelerationCount: deceleration, calories: calories
        )
    }
}
