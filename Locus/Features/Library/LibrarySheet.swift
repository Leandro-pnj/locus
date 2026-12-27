import SwiftUI

enum LibraryTab: String, CaseIterable, Identifiable {
    case favorites = "Favoris"
    case routes = "Itinéraires"
    var id: String { rawValue }
}

/// The panel behind the star buttons: GPS favorites and recorded routes.
struct LibrarySheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("locus.libraryTab") private var tab = LibraryTab.favorites

    var body: some View {
        NavigationStack {
            Group {
                switch tab {
                case .favorites: FavoritesList(close: { dismiss() })
                case .routes: RoutesList(close: { dismiss() })
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                Picker("Catégorie", selection: $tab) {
                    ForEach(LibraryTab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .navigationTitle(tab == .favorites ? "Favoris GPS" : "Itinéraires enregistrés")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
        .tint(LocusTheme.accent)
    }
}
