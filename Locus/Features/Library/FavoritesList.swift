import CoreLocation
import SwiftUI

struct FavoritesList: View {
    var close: () -> Void

    @EnvironmentObject private var session: SpoofSession
    @EnvironmentObject private var pairing: PairingStore

    @State private var placeToRename: SavedPlace?
    @State private var renameText = ""
    @State private var pinToSave: CLLocationCoordinate2D?
    @State private var newName = ""

    var body: some View {
        List {
            Section {
                Button {
                    guard let pin = session.pin else { return }
                    newName = session.suggestedFavoriteName(for: pin, fallback: session.pinName(for: pin))
                    pinToSave = pin
                } label: {
                    Label("Enregistrer la position sélectionnée", systemImage: "plus.circle.fill")
                }
                .disabled(session.pin == nil)
            } footer: {
                if session.pin == nil {
                    Text("Touchez la carte pour placer une épingle, puis enregistrez-la ici.")
                }
            }

            Section("Favoris") {
                if session.favorites.isEmpty {
                    Text("Aucun favori pour l’instant.")
                        .foregroundStyle(.secondary)
                }
                ForEach(session.favorites) { place in
                    row(place, icon: "star.fill")
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                session.removeFavorite(place)
                            } label: {
                                Label("Supprimer", systemImage: "trash.fill")
                            }
                            Button {
                                renameText = place.name
                                placeToRename = place
                            } label: {
                                Label("Renommer", systemImage: "pencil")
                            }
                            .tint(.gray)
                        }
                }
            }

            Section("Récents") {
                if session.recents.isEmpty {
                    Text("Vos téléportations apparaissent ici.")
                        .foregroundStyle(.secondary)
                }
                ForEach(session.recents) { place in
                    row(place, icon: "clock")
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                session.removeRecent(place)
                            } label: {
                                Label("Supprimer", systemImage: "trash.fill")
                            }
                        }
                }
            }
        }
        .alert("Renommer le favori", isPresented: Binding(
            get: { placeToRename != nil },
            set: { if !$0 { placeToRename = nil } }
        )) {
            TextField("Nom", text: $renameText)
            Button("Annuler", role: .cancel) {}
            Button("Enregistrer") {
                if let place = placeToRename {
                    session.renameFavorite(place, to: renameText)
                }
            }
        }
        .alert("Nouveau favori", isPresented: Binding(
            get: { pinToSave != nil },
            set: { if !$0 { pinToSave = nil } }
        )) {
            TextField("Nom", text: $newName)
            Button("Annuler", role: .cancel) {}
            Button("Enregistrer") {
                if let pin = pinToSave {
                    session.addFavorite(name: newName, coordinate: pin)
                }
            }
        }
    }

    /// Tapping the row teleports (as before); the pin button only moves the pin.
    private func row(_ place: SavedPlace, icon: String) -> some View {
        HStack(spacing: 12) {
            Button {
                placePin(place)
                session.teleport(to: place.coordinate, pairing: pairing)
                close()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .foregroundStyle(LocusTheme.accentSecondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).foregroundStyle(.primary)
                        Text(String(format: "%.5f, %.5f", place.latitude, place.longitude))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)

            Button {
                placePin(place)
                close()
            } label: {
                Image(systemName: "mappin.and.ellipse")
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Placer l’épingle sans téléporter")
        }
    }

    private func placePin(_ place: SavedPlace) {
        session.pin = place.coordinate
        session.pinNameHint = (place.name, place.coordinate)
        session.mapRequest = MapRequest(points: [RoutePoint(latitude: place.latitude, longitude: place.longitude)])
    }
}
