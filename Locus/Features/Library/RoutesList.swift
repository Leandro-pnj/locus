import SwiftUI
import UniformTypeIdentifiers

struct RoutesList: View {
    var close: () -> Void

    @EnvironmentObject private var library: RouteLibrary
    @EnvironmentObject private var recorder: LocationRecorder

    @State private var showImporter = false
    @State private var routeToRename: SavedRoute?
    @State private var renameText = ""
    @State private var routeToDelete: SavedRoute?
    @State private var errorText: String?

    private var importTypes: [UTType] {
        [UTType(filenameExtension: "gpx"), .xml, .data].compactMap { $0 }
    }

    var body: some View {
        List {
            Section {
                if recorder.phase == .idle {
                    Button {
                        recorder.start()
                        // Back to the map, where the recording indicator lives.
                        if recorder.phase == .recording { close() }
                    } label: {
                        Label("Enregistrer un itinéraire", systemImage: "record.circle")
                            .font(.body.weight(.semibold))
                    }
                }
                RecordingBanner(glass: false)
                Button {
                    showImporter = true
                } label: {
                    Label("Importer un GPX", systemImage: "square.and.arrow.down")
                }
            }

            Section("Trajets") {
                if library.routes.isEmpty {
                    Text("Enregistrez un trajet ou importez un fichier GPX.")
                        .foregroundStyle(.secondary)
                }
                ForEach(library.routes) { route in
                    NavigationLink {
                        RouteDetailView(routeID: route.id, close: close)
                    } label: {
                        RouteRow(route: route)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            routeToDelete = route
                        } label: {
                            Label("Supprimer", systemImage: "trash.fill")
                        }
                        .tint(LocusTheme.danger)
                        Button {
                            renameText = route.name
                            routeToRename = route
                        } label: {
                            Label("Renommer", systemImage: "pencil")
                        }
                        .tint(.gray)
                    }
                }
                if library.unreadableCount > 0 {
                    Text("\(library.unreadableCount) fichier(s) illisible(s), conservé(s) sur l’appareil.")
                        .font(.footnote)
                        .foregroundStyle(LocusTheme.statusWarn)
                }
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: importTypes) { result in
            do {
                try library.importGPX(result.get())
            } catch {
                errorText = error.localizedDescription
            }
        }
        .alert("Renommer l’itinéraire", isPresented: Binding(
            get: { routeToRename != nil },
            set: { if !$0 { routeToRename = nil } }
        )) {
            TextField("Nom", text: $renameText)
            Button("Annuler", role: .cancel) {}
            Button("Enregistrer") {
                guard let route = routeToRename else { return }
                do { try library.rename(route.id, to: renameText) } catch { errorText = error.localizedDescription }
            }
        }
        .confirmationDialog(
            "Supprimer cet itinéraire ?",
            isPresented: Binding(get: { routeToDelete != nil }, set: { if !$0 { routeToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Supprimer", role: .destructive) {
                guard let route = routeToDelete else { return }
                do { try library.delete(route.id) } catch { errorText = error.localizedDescription }
            }
        }
        .alert("Itinéraires", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }
}

enum RouteFormat {
    static func distance(_ meters: Double) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    static func duration(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "—" }
        return Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond))
    }
}

private struct RouteRow: View {
    let route: SavedRoute

    var body: some View {
        HStack(spacing: 12) {
            RouteShape(segments: route.segments)
                .stroke(LocusTheme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .padding(6)
                .frame(width: 52, height: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.08)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(route.name).lineLimit(1)
                HStack(spacing: 10) {
                    Label(RouteFormat.distance(route.distance), systemImage: "ruler")
                    Label(RouteFormat.duration(route.duration), systemImage: "clock")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(route.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Small north-up sketch of a track, cheap enough for list rows.
private struct RouteShape: Shape {
    let segments: [[RoutePoint]]

    func path(in rect: CGRect) -> Path {
        let points = segments.flatMap { $0 }
        guard let first = points.first else { return Path() }
        var minLat = first.latitude, maxLat = first.latitude
        var minLon = first.longitude, maxLon = first.longitude
        for p in points {
            minLat = min(minLat, p.latitude); maxLat = max(maxLat, p.latitude)
            minLon = min(minLon, p.longitude); maxLon = max(maxLon, p.longitude)
        }
        let shrink = cos((minLat + maxLat) / 2 * .pi / 180)
        let width = max((maxLon - minLon) * shrink, 1e-6)
        let height = max(maxLat - minLat, 1e-6)
        let scale = min(rect.width / width, rect.height / height)
        let originX = rect.midX - width * scale / 2
        let originY = rect.midY + height * scale / 2

        var path = Path()
        for segment in segments {
            let stride = max(1, segment.count / 200)
            for (index, p) in segment.enumerated() where index % stride == 0 || index == segment.count - 1 {
                let spot = CGPoint(
                    x: originX + (p.longitude - minLon) * shrink * scale,
                    y: originY - (p.latitude - minLat) * scale)
                if index == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
            }
        }
        return path
    }
}
