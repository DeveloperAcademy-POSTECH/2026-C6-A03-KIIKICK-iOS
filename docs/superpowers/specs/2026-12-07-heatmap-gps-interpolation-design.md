# 히트맵 GPS 보간 (gap-fill) Design

> 이슈 #114. 사용자 위치(GPS)가 0.5초 이상 끊긴 구간이 있으면 히트맵이 듬성듬성하게 보이는 현상을 고친다.

## Overview

`WorkoutManager`는 `CLLocationManager.distanceFilter = 1`로 위치를 기록한다(고정 주기 타이머가 아님). 멈춰 서 있거나 실내·사각지대에서 GPS 신호가 잠깐 흔들리면 연속 샘플 사이 시간 간격이 벌어지고, `FieldHeatmapView`가 이 포인트들을 그대로 밀도 그리드에 뿌리면 실제로는 계속 움직였는데도 히트맵이 끊겨 보인다.

보간은 **히트맵 표시에만** 적용한다. `AnalysisQuarter.points`(스프린트 감지 `SprintDetector`, OVR 점수 계산 `OverallWorkoutInput`, `movementSection`의 평균 속력·방향 전환 횟수 등)는 전부 연속 포인트 간 시간/거리 델타에 민감한 실측 분석이라 원본 그대로 둔다. 과거 `MockHeatmapAnalysisAdapter`가 데모용으로 포인트 자체를 보간해 모든 하류 분석까지 오염시킨 사례가 있어, 같은 실수를 반복하지 않는다.

## 적용 범위와 데이터 흐름

```
quarter.points (원본 TrackPoint[], 불변 — 스프린트/OVR/movementSection이 그대로 사용)
   │
   ▼
FieldHeatmapView.body
   1. 각 포인트를 FieldCoordinateMapper.normalize() + AttackDirectionTransform으로
      (position: CGPoint, timestamp: Date) 쌍으로 변환 (기존엔 timestamp를 버렸음)
   2. GapInterpolation.fillGaps(samples)로 표시용 포인트만 늘림
   3. 결과를 GridDensityHeatmapRenderer에 그대로 전달 (렌더러 쪽 변경 없음)
```

영향 없음: `SprintMapView`, DEBUG 전용 `TrackingSatelliteDebugView`, `TimelineView`, `SprintDetector`, `OverallWorkoutInput`, `AnalysisEntry+WorkoutRecord.movementSection` — 전부 원본 `quarter.points`를 그대로 소비한다.

## `GapInterpolation` (신규, 순수 함수)

`KIIKICK/KIIKICK/Data/GapInterpolation.swift`에 추가한다. 뷰와 분리된 순수 로직이라 단위 테스트가 가능하다.

```swift
enum GapInterpolation {
    static func fillGaps(
        _ samples: [(position: CGPoint, timestamp: Date)],
        gapThreshold: TimeInterval = 0.5,
        step: TimeInterval = 0.5,
        maxGapDuration: TimeInterval = 5.0
    ) -> [CGPoint]
}
```

연속된 두 샘플 A(이전) → B(현재) 사이 Δt = `B.timestamp - A.timestamp`:

| 조건 | 동작 |
|---|---|
| Δt < 0.5s | 보간 없음 — 정상 샘플링 간격 |
| Δt > 5s (상한) | 보간 없음 — 실제 단절(혹은 측정 일시정지)로 간주하고 그대로 둔다 |
| A, B 둘 중 하나라도 정규화 좌표가 `[0,1] × [0,1]` 밖 | 보간 없음 — 경기장 밖으로 나가서 안 보이는 경우이므로 채우지 않는다 |
| 그 외 (0.5s ≤ Δt ≤ 5s, A·B 모두 경기장 내부) | A와 B 사이를 0.5초 간격으로 선형보간(lerp)한 좌표를 끼워 넣는다 |

- "경기장 내부" 판정은 `HeatmapDensity.values(for:)`·`SprintMapView`가 이미 쓰는 `(0...1).contains(x) && (0...1).contains(y)` 판정을 그대로 재사용한다(새 상수/헬퍼로 뽑을 필요 없이 `GapInterpolation` 내부에 동일 로직을 둔다).
- `AttackDirectionTransform.apply`는 `(1-x, 1-y)` 형태의 선형(affine) 변환이라 변환 전/후 보간 결과가 동일하다 — 그래서 변환까지 적용된 최종 정규화 좌표 위에서 보간해도 안전하다.
- 샘플이 0~1개면 그대로 반환. 첫 샘플은 항상 결과에 포함된다.

## `FieldHeatmapView` 변경

```swift
let samples: [(position: CGPoint, timestamp: Date)] = points.compactMap { point in
    guard point.latitude.isFinite, point.longitude.isFinite else { return nil }
    let position = transform.apply(to: mapper.normalize(
        CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)))
    return (position, point.timestamp)
}
let normalizedPoints = GapInterpolation.fillGaps(samples)
```

`compactMap`이 걸러낸(비정상 좌표) 포인트는 기존과 동일하게 제외되고, 그 둘 사이 시간 간격도 `GapInterpolation`이 그대로 보게 된다 — 즉 "좌표가 깨진 샘플"과 "경기장 밖으로 나간 샘플"은 결과적으로 똑같이 보간 대상에서 빠진다.

## 테스트 범위

`GapInterpolation.fillGaps`에 대한 순수 단위 테스트(기존 프로젝트에 XCTest 타겟이 없으므로, 있다면 추가하거나 없으면 수동 검증 + 주석으로 근거를 남긴다):
- 간격 0.5s 이하 → 변화 없음
- 간격 1.5s, 두 점 모두 경기장 내부 → 중간에 2개 보간 포인트 삽입(0.5s, 1.0s 지점)
- 간격 6s(상한 초과) → 보간 없음
- 한쪽 끝이 경기장 밖(`x` 또는 `y`가 `0...1` 밖) → 보간 없음
- 샘플 0개/1개 → 그대로 반환, 크래시 없음
