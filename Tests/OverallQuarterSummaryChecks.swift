import Foundation
import SwiftData

/// 이슈 #128 회귀 방지.
///
/// 목록 조회는 용량 때문에 GPS 포인트를 빼고 받는다. 예전에는 홈이 그 포인트로만 OVR을
/// 계산해서, 경기를 다 받아 놓고도 홈 통계가 비어 있었다. 서버 쿼터 집계만으로 OVR이
/// 계산되는지(=포인트 없이도 집계되는지)와, 그 값이 SwiftData를 거쳐 그대로 돌아오는지
/// 확인한다.
@main
struct OverallQuarterSummaryChecks {
    @MainActor static func main() throws {
        let start = Date(timeIntervalSince1970: 1_793_491_200)
        let matchID = UUID()
        let quarterID = UUID()

        let ready = quarterResult(
            id: quarterID, matchID: matchID, number: 1, startedAt: start,
            durationSeconds: 600, totalDistanceM: 1_200, maxSpeedMps: 7,
            accelerationCount: 12, decelerationCount: 9, totalCaloriesKcal: 80
        )

        // 1. GPS 포인트가 하나도 없어도 쿼터 집계만으로 OverallWorkout이 나온다.
        guard let workout = OverallWorkout(quarterResult: ready) else {
            fatalError("쿼터 집계만으로 OverallWorkout을 만들 수 있어야 한다")
        }
        precondition(workout.date == start, "쿼터 시작 시각을 그대로 쓴다")
        precondition(workout.distanceMeters == 1_200, "totalDistanceM을 그대로 쓴다")
        precondition(abs(workout.peakSpeedKmh - 25.2) < 0.0001, "maxSpeedMps는 km/h로 환산한다")
        precondition(workout.accelerationCount == 12 && workout.decelerationCount == 9,
                     "가감속 횟수는 서버 계산값을 그대로 쓴다")
        precondition(workout.isValid, "홈 OVR 계산에 쓸 수 있는 값이어야 한다")

        let history = OverallCalculator.history(from: [workout])
        precondition(history.current != nil, "OVR이 계산되어야 한다 — 이슈 #128의 증상이 여기였다")

        // 2. 집계가 아직 안 끝난 쿼터는 저장하지 않고 다음 진입에서 다시 받는다.
        let processing = quarterResult(
            id: UUID(), matchID: matchID, number: 2, startedAt: start.addingTimeInterval(900),
            durationSeconds: nil, totalDistanceM: nil, maxSpeedMps: nil,
            accelerationCount: nil, decelerationCount: nil, totalCaloriesKcal: nil
        )
        precondition(OverallWorkout(quarterResult: processing) == nil,
                     "필수 집계가 비면 OVR 산정에서 제외한다")

        // 3. 시작 시각이 없는 쿼터도 제외한다 — 누적 OVR은 시간순 정렬에 기댄다.
        let undated = quarterResult(
            id: UUID(), matchID: matchID, number: 3, startedAt: nil,
            durationSeconds: 600, totalDistanceM: 1_200, maxSpeedMps: 7,
            accelerationCount: 12, decelerationCount: 9, totalCaloriesKcal: 80
        )
        precondition(OverallWorkout(quarterResult: undated) == nil, "시작 시각이 없으면 제외한다")

        // 4. SwiftData에 저장했다가 다시 읽어도 같은 OverallWorkout이 나온다.
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("overall-quarter-summary-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        let container = try ModelContainer(
            for: CachedQuarterSummary.self, configurations: ModelConfiguration(url: url)
        )
        let context = container.mainContext
        let ownerID = UUID()
        context.insert(CachedQuarterSummary(
            ownerID: ownerID, matchID: matchID, quarterID: quarterID, workout: workout
        ))
        try context.save()

        let stored = try context.fetch(FetchDescriptor<CachedQuarterSummary>())
        precondition(stored.count == 1, "쿼터 집계 한 건이 저장된다")
        precondition(stored[0].ownerID == ownerID && stored[0].matchID == matchID,
                     "계정·경기 식별자가 함께 남아야 중복 집계를 걸러낼 수 있다")
        precondition(stored[0].workout == workout, "저장·재조회 후에도 같은 값이 나온다")

        print("PASS: 포인트 없는 쿼터 집계로 OVR 계산·SwiftData 왕복")
    }

    private static func quarterResult(
        id: UUID, matchID: UUID, number: Int, startedAt: Date?,
        durationSeconds: Double?, totalDistanceM: Double?, maxSpeedMps: Double?,
        accelerationCount: Int?, decelerationCount: Int?, totalCaloriesKcal: Double?
    ) -> QuarterResultResponse {
        QuarterResultResponse(
            quarter: QuarterResponse(
                id: id, matchId: matchID, number: number, durationSeconds: 600,
                status: .completed, startedAt: startedAt,
                endedAt: startedAt?.addingTimeInterval(600), matchVersion: 1,
                createdAt: Date(timeIntervalSince1970: 1_793_491_200),
                updatedAt: Date(timeIntervalSince1970: 1_793_491_200)
            ),
            stats: nil,
            position: nil,
            workout: nil,
            summary: QuarterSummary(
                quarterId: id, workoutPayloadId: UUID(),
                calculationStatus: durationSeconds == nil ? .processing : .ready,
                calculationVersion: "v1", metricStatus: [:],
                durationSeconds: durationSeconds, maxSpeedMps: maxSpeedMps,
                totalDistanceM: totalDistanceM, totalCaloriesKcal: totalCaloriesKcal,
                averageSpeedMps: nil, highIntensityDistanceM: nil,
                accelerationCount: accelerationCount, decelerationCount: decelerationCount,
                directionChangeCount: nil, averageHeartRateBpm: nil, maxHeartRateBpm: nil,
                trimpEdwards: nil, hrMaxReferenceBpm: nil, validHrDurationSeconds: nil,
                validGpsDurationSeconds: nil, calculatedAt: nil,
                updatedAt: Date(timeIntervalSince1970: 1_793_491_200)
            )
        )
    }
}
