import Foundation

struct LocationSample {
    var latitude: Double
    var longitude: Double
    var timestamp: Date
    var horizontalAccuracy: Double
    var isSimulated = false
}

struct RecordingDraft: Codable, Equatable {
    var startedAt: Date
    var segments: [[RoutePoint]]
    var activeDuration: TimeInterval
}

/// Recording rules, free of CoreLocation so they can be unit tested.
struct RecordingCore {
    enum Phase: Equatable { case idle, recording, paused }
    enum Verdict: Equatable { case recorded, stationary, simulated, inaccurate, stale, ignored }

    static let maxAccuracy = 50.0
    static let gapThreshold = 30.0
    static let maxSpeed = 340.0

    private(set) var phase = Phase.idle
    private(set) var segments: [[RoutePoint]] = []
    private(set) var distance = 0.0
    private(set) var startedAt: Date?
    private(set) var lastFix: Date?
    private var banked: TimeInterval = 0
    private var stretchStart: Date?
    /// Set by the first usable fix: time without GPS at the start is not counted.
    private var clockStart: Date?
    private var dwellUntil: Date?
    private var needsNewSegment = true

    var pointCount: Int { segments.reduce(0) { $0 + $1.count } }

    func duration(at now: Date) -> TimeInterval {
        banked + (clockStart.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    mutating func start(at now: Date) {
        guard phase == .idle else { return }
        startedAt = now
        begin(at: now)
    }

    mutating func resume(at now: Date) {
        guard phase == .paused else { return }
        begin(at: now)
    }

    private mutating func begin(at now: Date) {
        phase = .recording
        stretchStart = now
        lastFix = nil
        dwellUntil = nil
        needsNewSegment = true
    }

    mutating func pause(at now: Date) {
        guard phase == .recording else { return }
        banked = duration(at: now)
        clockStart = nil
        stretchStart = nil
        phase = .paused
    }

    mutating func reset() {
        self = RecordingCore()
    }

    mutating func restore(_ draft: RecordingDraft) {
        reset()
        phase = .paused
        startedAt = draft.startedAt
        segments = draft.segments
        banked = draft.activeDuration
        distance = SavedRoute.length(of: draft.segments)
    }

    func draft(at now: Date) -> RecordingDraft? {
        guard let startedAt else { return nil }
        return RecordingDraft(startedAt: startedAt, segments: segments, activeDuration: duration(at: now))
    }

    func finished(name: String, at now: Date) -> SavedRoute? {
        guard let startedAt, pointCount >= 2 else { return nil }
        return SavedRoute(name: name, createdAt: startedAt, segments: segments, duration: duration(at: now))
    }

    @discardableResult
    mutating func ingest(_ sample: LocationSample) -> Verdict {
        guard phase == .recording, let stretchStart else { return .ignored }
        if sample.isSimulated { return .simulated }
        let point = RoutePoint(latitude: sample.latitude, longitude: sample.longitude, timestamp: sample.timestamp)
        guard point.isValid, sample.horizontalAccuracy >= 0, sample.horizontalAccuracy <= Self.maxAccuracy else {
            return .inaccurate
        }
        // Cached fixes from before start/resume, or out of order.
        if sample.timestamp < stretchStart.addingTimeInterval(-1) { return .stale }
        if let lastFix, sample.timestamp <= lastFix { return .stale }
        // A long silence means we don't know the path taken: don't invent it.
        if let lastFix, sample.timestamp.timeIntervalSince(lastFix) > Self.gapThreshold {
            needsNewSegment = true
            dwellUntil = nil
        }

        guard !needsNewSegment, let last = segments.last?.last else {
            segments.append([point])
            needsNewSegment = false
            lastFix = sample.timestamp
            if clockStart == nil { clockStart = max(sample.timestamp, stretchStart) }
            return .recorded
        }

        let meters = last.distance(to: point)
        let elapsed = max(1, sample.timestamp.timeIntervalSince(lastFix ?? sample.timestamp))
        if meters / elapsed > Self.maxSpeed { return .inaccurate }
        lastFix = sample.timestamp

        if meters < max(4, min(sample.horizontalAccuracy * 0.5, 20)) {
            dwellUntil = sample.timestamp
            return .stationary
        }
        // Keep stops (traffic lights…) so replay waits instead of crawling.
        if let dwellUntil, let lastTime = last.timestamp, dwellUntil.timeIntervalSince(lastTime) > 5 {
            segments[segments.count - 1].append(
                RoutePoint(latitude: last.latitude, longitude: last.longitude, timestamp: dwellUntil))
        }
        dwellUntil = nil
        segments[segments.count - 1].append(point)
        distance += meters
        return .recorded
    }
}
