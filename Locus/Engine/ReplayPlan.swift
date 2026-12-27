import Foundation

struct ReplayStep: Equatable {
    var latitude: Double
    var longitude: Double
    /// Seconds to wait before moving here.
    var delay: TimeInterval
}

/// Turns a saved route into small timed moves for the existing spoof engine.
enum ReplayPlan {
    static let maxStepMeters = 15.0
    static let maxStepSeconds = 1.0
    static let maxSpeed = 90.0

    /// Average speed of the route when known, otherwise the selected travel mode.
    static func fallbackSpeed(for route: SavedRoute, modeSpeed: Double) -> Double {
        guard let duration = route.duration, duration > 0, route.distance / duration > 0.5 else { return modeSpeed }
        return route.distance / duration
    }

    static func steps(for segments: [[RoutePoint]], fallbackSpeed: Double) -> [ReplayStep] {
        let speed = min(max(fallbackSpeed, 0.5), maxSpeed)
        var steps: [ReplayStep] = []
        var previous: RoutePoint?

        for segment in segments {
            for (index, point) in segment.enumerated() {
                guard let from = previous else {
                    steps.append(ReplayStep(latitude: point.latitude, longitude: point.longitude, delay: 0))
                    previous = point
                    continue
                }
                previous = point
                let meters = from.distance(to: point)
                // Gaps between segments (index 0) are walked at the fallback speed: no jumps.
                var seconds = meters / speed
                if index > 0, let start = from.timestamp, let end = point.timestamp, end > start {
                    seconds = min(max(end.timeIntervalSince(start), meters / maxSpeed), max(meters / 0.3, 300))
                }
                guard seconds > 0 else { continue }
                let wanted = max(meters / maxStepMeters, seconds / maxStepSeconds)
                let count = max(1, Int(min(wanted.rounded(.up), 20_000)))
                var deltaLon = point.longitude - from.longitude
                if deltaLon > 180 { deltaLon -= 360 }
                if deltaLon < -180 { deltaLon += 360 }
                for i in 1...count {
                    let t = Double(i) / Double(count)
                    var lon = from.longitude + deltaLon * t
                    if lon > 180 { lon -= 360 }
                    if lon < -180 { lon += 360 }
                    steps.append(ReplayStep(
                        latitude: from.latitude + (point.latitude - from.latitude) * t,
                        longitude: lon,
                        delay: seconds / Double(count)))
                }
            }
        }
        return steps
    }
}
