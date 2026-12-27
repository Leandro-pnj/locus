import Foundation

/// File storage for routes: one atomically written JSON file per route, so a crash
/// or a damaged file can never take the rest of the library with it.
struct RouteRepository {
    let directory: URL

    static func standard() -> RouteRepository {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return RouteRepository(directory: base.appendingPathComponent("Locus/Routes", isDirectory: true))
    }

    private var draftURL: URL { directory.appendingPathComponent("recording.draft") }

    private func url(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }

    /// Unreadable or newer-format files are counted and left untouched on disk.
    func loadAll() -> (routes: [SavedRoute], unreadable: Int) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var routes: [SavedRoute] = []
        var unreadable = 0
        for file in files where file.pathExtension == "json" {
            if let data = try? Data(contentsOf: file),
               let route = try? JSONDecoder().decode(SavedRoute.self, from: data),
               route.version <= SavedRoute.currentVersion {
                routes.append(route)
            } else {
                unreadable += 1
            }
        }
        return (routes.sorted { $0.createdAt > $1.createdAt }, unreadable)
    }

    func save(_ route: SavedRoute) throws {
        try write(route, to: url(for: route.id))
    }

    func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: url(for: id))
    }

    func saveDraft(_ draft: RecordingDraft) throws {
        try write(draft, to: draftURL)
    }

    func loadDraft() -> RecordingDraft? {
        guard let data = try? Data(contentsOf: draftURL) else { return nil }
        return try? JSONDecoder().decode(RecordingDraft.self, from: data)
    }

    func deleteDraft() {
        try? FileManager.default.removeItem(at: draftURL)
    }
}
