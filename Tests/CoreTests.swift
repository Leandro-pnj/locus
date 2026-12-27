import Foundation
import XCTest
@testable import LocusCore

final class CoreTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    /// ~11 m of latitude per 0.0001°.
    private func sample(_ lat: Double, at seconds: Double, accuracy: Double = 5, simulated: Bool = false) -> LocationSample {
        LocationSample(latitude: 48 + lat, longitude: 2, timestamp: t0.addingTimeInterval(seconds),
                       horizontalAccuracy: accuracy, isSimulated: simulated)
    }

    func testRejectsUnusableFixes() {
        var core = RecordingCore()
        XCTAssertEqual(core.ingest(sample(0, at: 0)), .ignored)
        core.start(at: t0)
        XCTAssertEqual(core.ingest(sample(0, at: -60)), .stale)
        XCTAssertEqual(core.ingest(sample(0, at: 1, accuracy: 500)), .inaccurate)
        XCTAssertEqual(core.ingest(sample(0, at: 1, accuracy: -1)), .inaccurate)
        XCTAssertEqual(core.ingest(sample(0, at: 1, simulated: true)), .simulated)
        XCTAssertEqual(core.pointCount, 0)
        XCTAssertEqual(core.duration(at: t0.addingTimeInterval(100)), 0, "no GPS, nothing counted")
        XCTAssertNil(core.finished(name: "x", at: t0))
    }

    func testPauseResumeExcludesGapFromDistanceAndDuration() throws {
        var core = RecordingCore()
        core.start(at: t0)
        core.ingest(sample(0, at: 0))
        core.ingest(sample(0.0001, at: 10))
        core.pause(at: t0.addingTimeInterval(10))
        XCTAssertEqual(core.ingest(sample(0.01, at: 50)), .ignored)
        core.resume(at: t0.addingTimeInterval(100))
        core.ingest(sample(0.01, at: 100))
        core.ingest(sample(0.0101, at: 110))
        let route = try XCTUnwrap(core.finished(name: "x", at: t0.addingTimeInterval(110)))
        XCTAssertEqual(route.segments.count, 2)
        XCTAssertEqual(route.distance, 22.2, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(route.duration), 20, accuracy: 0.001)
    }

    func testStopsAreKeptAndSignalLossSplits() {
        var core = RecordingCore()
        core.start(at: t0)
        core.ingest(sample(0, at: 0))
        for second in 1...20 {
            XCTAssertEqual(core.ingest(sample(0, at: Double(second))), .stationary)
        }
        core.ingest(sample(0.0001, at: 21))
        XCTAssertEqual(core.segments[0].count, 3)
        XCTAssertEqual(core.segments[0][1].timestamp, t0.addingTimeInterval(20))
        core.ingest(sample(0.01, at: 200))
        XCTAssertEqual(core.segments.count, 2)
    }

    func testReplayFollowsTimingWithoutJumps() {
        let a = RoutePoint(latitude: 48, longitude: 2, timestamp: t0)
        let b = RoutePoint(latitude: 48.001, longitude: 2, timestamp: t0.addingTimeInterval(100))
        let c = RoutePoint(latitude: 48.003, longitude: 2, timestamp: t0.addingTimeInterval(9000))
        let steps = ReplayPlan.steps(for: [[a, b], [c]], fallbackSpeed: 5)
        XCTAssertEqual(steps.reduce(0) { $0 + $1.delay }, 100 + a.distance(to: b) * 2 / 5, accuracy: 0.5)
        for (from, to) in zip(steps, steps.dropFirst()) {
            let meters = RoutePoint(latitude: from.latitude, longitude: from.longitude)
                .distance(to: RoutePoint(latitude: to.latitude, longitude: to.longitude))
            XCTAssertLessThanOrEqual(meters, ReplayPlan.maxStepMeters + 0.01)
            XCTAssertLessThanOrEqual(to.delay, ReplayPlan.maxStepSeconds + 0.001)
        }
        XCTAssertEqual(steps.last?.latitude ?? 0, 48.003, accuracy: 1e-9)
    }

    func testGPXRoundTripKeepsNameSegmentsAndTimes() throws {
        let route = SavedRoute(name: "Parc <A & B>", createdAt: t0, segments: [
            [RoutePoint(latitude: 48, longitude: 2, timestamp: t0),
             RoutePoint(latitude: 48.001, longitude: 2, timestamp: t0.addingTimeInterval(30))],
            [RoutePoint(latitude: 48.002, longitude: 2, timestamp: t0.addingTimeInterval(90)),
             RoutePoint(latitude: 48.003, longitude: 2, timestamp: t0.addingTimeInterval(100))],
        ], duration: 40)
        let back = try GPXDocument.parse(Data(GPXDocument.export(route).utf8), fallbackName: "f")
        XCTAssertEqual(back.name, route.name)
        XCTAssertEqual(back.segments.count, 2)
        XCTAssertEqual(try XCTUnwrap(back.duration), 40, accuracy: 0.01)
        XCTAssertEqual(back.distance, route.distance, accuracy: 0.1)
    }

    func testGPXWithoutTimesAndBadInput() throws {
        let gpx = #"<gpx><rte><rtept lon="2" lat="48"/><rtept lat="48.001" lon="2"/></rte></gpx>"#
        let route = try GPXDocument.parse(Data(gpx.utf8), fallbackName: "Fichier")
        XCTAssertEqual(route.name, "Fichier")
        XCTAssertNil(route.duration)
        XCTAssertEqual(route.points.count, 2)
        for bad in ["not xml", "<gpx></gpx>", #"<gpx><trk><trkseg><trkpt lat="999" lon="2"/></trkseg></trk></gpx>"#] {
            XCTAssertThrowsError(try GPXDocument.parse(Data(bad.utf8), fallbackName: "f"), bad)
        }
    }

    func testRepositoryPersistsAndSurvivesDamage() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repo = RouteRepository(directory: dir)
        let route = SavedRoute(name: "a", createdAt: t0, segments: [[RoutePoint(latitude: 1, longitude: 2)]], duration: nil)
        try repo.save(route)
        let damaged = dir.appendingPathComponent("broken.json")
        try Data("{".utf8).write(to: damaged)
        let loaded = RouteRepository(directory: dir).loadAll()
        XCTAssertEqual(loaded.routes, [route])
        XCTAssertEqual(loaded.unreadable, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: damaged.path))

        var core = RecordingCore()
        core.start(at: t0)
        core.ingest(sample(0, at: 0))
        core.ingest(sample(0.0001, at: 10))
        try repo.saveDraft(try XCTUnwrap(core.draft(at: t0.addingTimeInterval(10))))
        var recovered = RecordingCore()
        recovered.restore(try XCTUnwrap(repo.loadDraft()))
        XCTAssertEqual(recovered.phase, .paused)
        XCTAssertEqual(recovered.pointCount, 2)
        XCTAssertEqual(recovered.duration(at: Date()), 10, accuracy: 0.001)
        try repo.delete(route.id)
        XCTAssertTrue(repo.loadAll().routes.isEmpty)
    }
}
