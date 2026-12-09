//
//  FieldHeatmapView.swift
//  KIIKICK
//

import SwiftUI
import CoreLocation

struct FieldHeatmapView: View {
    let field: Field
    let points: [TrackPoint]
    let isAttackDirectionReversed: Bool
    let renderer: HeatmapRenderer
    
    init(field: Field, points: [TrackPoint], isAttackDirectionReversed: Bool = false, renderer: HeatmapRenderer = GridDensityHeatmapRenderer()) {
        self.field = field
        self.points = points
        self.isAttackDirectionReversed = isAttackDirectionReversed
        self.renderer = renderer
    }
    
    var body: some View {
        let mapper = FieldCoordinateMapper(field: field)
        let transform = AttackDirectionTransform(isReversed: isAttackDirectionReversed)
        let samples = points.compactMap { point -> (position: CGPoint, timestamp: Date)? in
            guard point.latitude.isFinite, point.longitude.isFinite else { return nil }
            let position = transform.apply(to: mapper.normalize(CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)))
            return (position, point.timestamp)
        }
        // 이슈 #114: GPS 간격이 0.5초 이상 벌어지면(멈춰 있거나 신호가 흔들릴 때) 히트맵이
        // 끊겨 보인다. 표시용으로만 채워 넣는다 — quarter.points(스프린트/OVR 등)는 그대로 둔다.
        let normalizedPoints = GapInterpolation.fillGaps(samples)
        
        FieldCanvasView { context, size in
            renderer.render(in: context, size: size, normalizedPoints: normalizedPoints)
        }
    }
}
