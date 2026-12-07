import CoreGraphics
import Foundation

/// 이슈 #114: GPS 샘플 간격이 0.5초 이상 벌어지면 히트맵이 듬성듬성하게 보인다
/// (`WorkoutManager`는 고정 주기가 아니라 `distanceFilter`로 기록하므로, 멈춰 있거나
/// 신호가 흔들리면 간격이 벌어진다). 표시용 포인트만 채워 넣는다 — `AnalysisQuarter.points`
/// 자체(스프린트 감지, OVR 점수, movementSection)는 실측값이어야 해서 건드리지 않는다.
enum GapInterpolation {
    /// 경기장 밖으로 나가서 안 보이는 구간은 채우지 않고, 상한을 넘는 간격은 실제
    /// 단절(측정 일시정지 등)로 보고 그대로 둔다.
    static func fillGaps(
        _ samples: [(position: CGPoint, timestamp: Date)],
        gapThreshold: TimeInterval = 0.5,
        step: TimeInterval = 0.5,
        maxGapDuration: TimeInterval = 5.0
    ) -> [CGPoint] {
        guard let first = samples.first else { return [] }
        var result = [first.position]
        for index in 1..<samples.count {
            let previous = samples[index - 1]
            let current = samples[index]
            let gap = current.timestamp.timeIntervalSince(previous.timestamp)
            if gap >= gapThreshold, gap <= maxGapDuration,
               isInsideField(previous.position), isInsideField(current.position) {
                var elapsed = step
                while elapsed < gap {
                    result.append(lerp(previous.position, current.position, CGFloat(elapsed / gap)))
                    elapsed += step
                }
            }
            result.append(current.position)
        }
        return result
    }

    private static func isInsideField(_ point: CGPoint) -> Bool {
        point.x.isFinite && point.y.isFinite && (0...1).contains(point.x) && (0...1).contains(point.y)
    }

    private static func lerp(_ a: CGPoint, _ b: CGPoint, _ fraction: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * fraction, y: a.y + (b.y - a.y) * fraction)
    }
}
