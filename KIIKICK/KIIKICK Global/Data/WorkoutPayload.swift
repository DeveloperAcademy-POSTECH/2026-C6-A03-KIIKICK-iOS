//
//  WorkoutPayload.swift
//  KIIKICK Global
//

import CoreLocation
import Foundation

struct WorkoutFieldPayload: Codable {
    struct Corner: Codable {
        let latitude: Double
        let longitude: Double
    }

    let name: String
    let cornerA: Corner
    let cornerB: Corner
    let cornerC: Corner
    let cornerD: Corner
    let rawCornerA: Corner?
    let rawCornerB: Corner?
    let rawCornerC: Corner?
    let rawCornerD: Corner?
}

struct WorkoutPayload: Codable {
    let startDate: Date
    let endDate: Date
    let points: [TrackPoint]
    let heartRateSamples: [HeartRateSample]
    let totalCalories: Double
    let totalDistance: Double
    let events: [MatchEvent]
    var field: WorkoutFieldPayload? = nil
    var position: Position? = nil
}
