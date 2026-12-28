import SwiftUI

@main
struct LocusApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var session: SpoofSession
    @StateObject private var library: RouteLibrary
    @StateObject private var recorder: LocationRecorder
    @StateObject private var pairing = PairingStore()
    @State private var pendingGPX: URL?

    init() {
        let session = SpoofSession()
        let library = RouteLibrary()
        _session = StateObject(wrappedValue: session)
        _library = StateObject(wrappedValue: library)
        _recorder = StateObject(wrappedValue: LocationRecorder(library: library, session: session))
    }

    var body: some Scene {
        WindowGroup {
            AppShellView(pendingGPX: $pendingGPX)
                .environmentObject(session)
                .environmentObject(pairing)
                .environmentObject(library)
                .environmentObject(recorder)
                .onOpenURL { url in
                    handleIncoming(url)
                }
        }
    }

    private func handleIncoming(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if ["plist", "mobiledevicepairing", "mobiledevicepair"].contains(ext) {
            try? pairing.importPairing(from: url)
        } else if ext == "gpx" {
            pendingGPX = url
        }
    }
}

extension Notification.Name {
    static let locusImportGPX = Notification.Name("locusImportGPX")
}
