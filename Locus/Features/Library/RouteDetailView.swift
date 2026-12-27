import MapKit
import SwiftUI

extension RoutePoint {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct RouteDetailView: View {
    let routeID: UUID
    var close: () -> Void

    @EnvironmentObject private var library: RouteLibrary
    @EnvironmentObject private var session: SpoofSession
    @EnvironmentObject private var pairing: PairingStore
    @EnvironmentObject private var recorder: LocationRecorder
    @Environment(\.dismiss) private var dismiss

    @State private var share: SharedFile?
    @State private var showRename = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @State private var errorText: String?

    var body: some View {
        Group {
            if let route = library.routes.first(where: { $0.id == routeID }) {
                content(route)
            } else {
                ContentUnavailableView("Itinéraire introuvable", systemImage: "map")
            }
        }
    }

    private func content(_ route: SavedRoute) -> some View {
        List {
            Section {
                Map {
                    ForEach(Array(route.segments.enumerated()), id: \.offset) { item in
                        MapPolyline(coordinates: item.element.map(\.coordinate))
                            .stroke(LocusTheme.accent, lineWidth: 4)
                    }
                    if let start = route.points.first {
                        Marker("Départ", systemImage: "flag.fill", coordinate: start.coordinate)
                            .tint(LocusTheme.statusGood)
                    }
                    if let end = route.points.last {
                        Marker("Arrivée", systemImage: "flag.checkered", coordinate: end.coordinate)
                            .tint(LocusTheme.accentSecondary)
                    }
                }
                .frame(height: 260)
                .listRowInsets(EdgeInsets())
            }

            Section {
                LabeledContent("Distance", value: RouteFormat.distance(route.distance))
                LabeledContent("Durée", value: RouteFormat.duration(route.duration))
                LabeledContent("Créé le", value: route.createdAt.formatted(date: .long, time: .shortened))
                LabeledContent("Points", value: "\(route.points.count)")
            }

            Section {
                Button {
                    replay(route)
                } label: {
                    Label("Rejouer l’itinéraire", systemImage: "play.fill")
                        .font(.body.weight(.semibold))
                }
                Button {
                    session.mapRequest = MapRequest(points: route.points)
                    close()
                } label: {
                    Label("Afficher sur la carte", systemImage: "map")
                }
                Button {
                    do { share = SharedFile(url: try library.exportFile(for: route)) }
                    catch { errorText = error.localizedDescription }
                } label: {
                    Label("Exporter en GPX", systemImage: "square.and.arrow.up")
                }
                Button {
                    renameText = route.name
                    showRename = true
                } label: {
                    Label("Renommer", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Supprimer", systemImage: "trash")
                }
            } footer: {
                if recorder.phase == .recording {
                    Text("Le rejeu simule votre position : l’enregistrement en cours sera mis en pause.")
                } else if route.duration == nil {
                    Text("Ce trajet n’a pas d’horaires : il sera rejoué à la vitesse du mode de déplacement choisi.")
                }
            }
        }
        .navigationTitle(route.name)
        .sheet(item: $share) { file in
            ActivityView(url: file.url)
        }
        .alert("Renommer l’itinéraire", isPresented: $showRename) {
            TextField("Nom", text: $renameText)
            Button("Annuler", role: .cancel) {}
            Button("Enregistrer") {
                do { try library.rename(route.id, to: renameText) } catch { errorText = error.localizedDescription }
            }
        }
        .confirmationDialog("Supprimer cet itinéraire ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                do {
                    try library.delete(route.id)
                    dismiss()
                } catch {
                    errorText = error.localizedDescription
                }
            }
        }
        .alert("Itinéraire", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func replay(_ route: SavedRoute) {
        // Checked here: an alert on the map can't appear while this sheet closes.
        guard pairing.hasPairingFile else {
            errorText = "Importez d’abord un fichier RPPairing dans les réglages."
            return
        }
        session.mapRequest = MapRequest(points: route.points)
        close()
        session.replayRoute(route, pairing: pairing)
    }
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
