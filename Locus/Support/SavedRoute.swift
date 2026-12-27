import Foundation

struct RoutePoint: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var timestamp: Date?

    var isValid: Bool {
        latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180
    }

    /// Haversine distance in meters.
    func distance(to other: RoutePoint) -> Double {
        let rad = Double.pi / 180
        let dLat = (other.latitude - latitude) * rad
        let dLon = (other.longitude - longitude) * rad
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(latitude * rad) * cos(other.latitude * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 6_371_000 * 2 * asin(min(1, sqrt(a)))
    }
}

struct SavedRoute: Codable, Identifiable, Equatable {
    static let currentVersion = 1

    var version = SavedRoute.currentVersion
    var id = UUID()
    var name: String
    var createdAt: Date
    /// One entry per uninterrupted stretch (pause or signal loss starts a new one).
    var segments: [[RoutePoint]]
    var distance: Double
    /// Active seconds, pauses excluded. `nil` when unknown (GPX without timestamps).
    var duration: TimeInterval?

    init(name: String, createdAt: Date, segments: [[RoutePoint]], duration: TimeInterval?) {
        self.name = name
        self.createdAt = createdAt
        self.segments = segments
        self.duration = duration
        self.distance = SavedRoute.length(of: segments)
    }

    var points: [RoutePoint] { segments.flatMap { $0 } }

    static func length(of segments: [[RoutePoint]]) -> Double {
        segments.reduce(0) { total, segment in
            total + zip(segment, segment.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
        }
    }
}
