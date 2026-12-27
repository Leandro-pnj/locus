import Combine
import Foundation

@MainActor
final class RouteLibrary: ObservableObject {
    @Published private(set) var routes: [SavedRoute] = []
    @Published private(set) var unreadableCount = 0

    let repository: RouteRepository

    init(repository: RouteRepository = .standard()) {
        self.repository = repository
        let loaded = repository.loadAll()
        routes = loaded.routes
        unreadableCount = loaded.unreadable
    }

    func add(_ route: SavedRoute) throws {
        try repository.save(route)
        routes.removeAll { $0.id == route.id }
        routes.append(route)
        routes.sort { $0.createdAt > $1.createdAt }
    }

    func rename(_ id: UUID, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var route = routes.first(where: { $0.id == id }) else { return }
        route.name = trimmed
        try add(route)
    }

    func delete(_ id: UUID) throws {
        try repository.delete(id)
        routes.removeAll { $0.id == id }
    }

    func importGPX(_ url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        try add(GPXDocument.parse(data, fallbackName: url.deletingPathExtension().lastPathComponent))
    }

    /// Writes a temporary `.gpx` named after the route, ready for the share sheet.
    func exportFile(for route: SavedRoute) throws -> URL {
        let safe = route.name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n")).joined(separator: "-")
        let base = safe.isEmpty ? "Locus-Route" : String(safe.prefix(60))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(base).gpx")
        try Data(GPXDocument.export(route).utf8).write(to: url, options: .atomic)
        return url
    }
}
