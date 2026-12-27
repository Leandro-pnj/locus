import Combine
import CoreLocation
import Foundation
import UIKit

/// Records the device's real GPS track. Uses its own location manager so the
/// spoofer's low-power keep-alive is left untouched.
@MainActor
final class LocationRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Signal: Equatable { case waiting, good, weak, lost }

    @Published private(set) var core = RecordingCore()
    @Published private(set) var signal = Signal.waiting
    @Published var message: String?
    @Published private(set) var needsSettings = false

    let manager = CLLocationManager()
    private let library: RouteLibrary
    private weak var session: SpoofSession?
    private var watchdog: Timer?
    private var lastDraftSave = Date.distantPast
    private var startPending = false
    private var subscriptions = Set<AnyCancellable>()

    var phase: RecordingCore.Phase { core.phase }

    init(library: RouteLibrary, session: SpoofSession) {
        self.library = library
        self.session = session
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false

        if let draft = library.repository.loadDraft() {
            core.restore(draft)
            message = "Un enregistrement interrompu a été récupéré. Reprenez-le ou arrêtez-le pour le sauvegarder."
        }
        // While spoofing, iOS reports the fake position: never record it.
        session.$simulated
            .sink { [weak self] coordinate in
                if coordinate != nil {
                    self?.interrupt("Enregistrement en pause : la position est maintenant simulée.")
                }
            }
            .store(in: &subscriptions)
        _ = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.persistDraft() }
        }
    }

    // MARK: Controls

    func start() {
        guard core.phase == .idle else { return }
        requestAndBegin()
    }

    func resume() {
        guard core.phase == .paused else { return }
        requestAndBegin()
    }

    func pause() {
        guard core.phase == .recording else { return }
        core.pause(at: Date())
        haltUpdates()
        persistDraft()
    }

    /// Saves the track. On failure the recording (and its draft) is kept.
    @discardableResult
    func finish(name: String) -> Bool {
        pause()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? "Itinéraire" : trimmed
        guard let route = core.finished(name: title, at: Date()) else {
            message = "Trajet trop court : au moins deux positions GPS distinctes sont nécessaires."
            return false
        }
        do {
            try library.add(route)
        } catch {
            message = "Sauvegarde impossible : \(error.localizedDescription)"
            return false
        }
        discard()
        return true
    }

    func discard() {
        startPending = false
        haltUpdates()
        library.repository.deleteDraft()
        core.reset()
        message = nil
        needsSettings = false
    }

    // MARK: Internals

    private func requestAndBegin() {
        message = nil
        needsSettings = false
        startPending = false
        guard session?.simulated == nil else {
            message = "Appuyez d’abord sur Stop : pendant une simulation, le GPS réel n’est pas disponible."
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            startPending = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            refuse("Accès à la localisation refusé. Autorisez-le dans Réglages pour enregistrer.")
        case .authorizedAlways, .authorizedWhenInUse:
            guard manager.accuracyAuthorization == .reducedAccuracy else {
                beginUpdates()
                return
            }
            manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "RouteRecording") { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if self.manager.accuracyAuthorization == .fullAccuracy {
                        self.beginUpdates()
                    } else {
                        self.refuse("Activez « Position exacte » dans Réglages pour enregistrer.")
                    }
                }
            }
        @unknown default:
            refuse("Localisation indisponible.")
        }
    }

    private func refuse(_ text: String) {
        message = text
        needsSettings = true
    }

    private func beginUpdates() {
        guard core.phase != .recording, session?.simulated == nil else { return }
        if core.phase == .paused {
            core.resume(at: Date())
        } else {
            core.start(at: Date())
        }
        signal = .waiting
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkHealth(at: Date()) }
        }
    }

    private func haltUpdates() {
        manager.stopUpdatingLocation()
        watchdog?.invalidate()
        watchdog = nil
    }

    private func interrupt(_ reason: String) {
        startPending = false
        guard core.phase == .recording else { return }
        pause()
        message = reason
    }

    func checkHealth(at now: Date) {
        guard core.phase == .recording else { return }
        if let lastFix = core.lastFix, now.timeIntervalSince(lastFix) > 10 { signal = .lost }
        if now.timeIntervalSince(lastDraftSave) > 15 { persistDraft() }
    }

    private func persistDraft() {
        let now = Date()
        guard let draft = core.draft(at: now) else { return }
        do {
            try library.repository.saveDraft(draft)
            lastDraftSave = now
        } catch {
            message = "Sauvegarde temporaire impossible : \(error.localizedDescription)"
        }
    }

    func ingest(_ samples: [LocationSample]) {
        for sample in samples {
            switch core.ingest(sample) {
            case .recorded, .stationary: signal = .good
            case .inaccurate: signal = .weak
            case .simulated: interrupt("Enregistrement en pause : iOS signale une position simulée.")
            case .stale, .ignored: break
            }
        }
    }

    // MARK: CLLocationManagerDelegate (delivered on the main thread)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let samples = locations.map {
            LocationSample(
                latitude: $0.coordinate.latitude,
                longitude: $0.coordinate.longitude,
                timestamp: $0.timestamp,
                horizontalAccuracy: $0.horizontalAccuracy,
                isSimulated: $0.sourceInformation?.isSimulatedBySoftware ?? false)
        }
        MainActor.assumeIsolated { self.ingest(samples) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { self.authorizationChanged() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { self.failed(error) }
    }

    private func authorizationChanged() {
        switch manager.authorizationStatus {
        case .denied, .restricted:
            guard startPending || core.phase == .recording else { return }
            startPending = false
            pause()
            refuse("Accès à la localisation refusé. Autorisez-le dans Réglages pour enregistrer.")
        case .authorizedAlways, .authorizedWhenInUse:
            if startPending {
                requestAndBegin()
            } else if core.phase == .recording, manager.accuracyAuthorization == .reducedAccuracy {
                pause()
                refuse("Enregistrement en pause : « Position exacte » a été désactivée.")
            }
        default:
            break
        }
    }

    private func failed(_ error: Error) {
        guard core.phase == .recording else { return }
        switch (error as? CLError)?.code {
        case .locationUnknown:
            signal = .lost // transient: iOS keeps trying
        case .denied:
            pause()
            refuse("Accès à la localisation retiré. Enregistrement en pause.")
        default:
            signal = .lost
            message = "Erreur GPS : \(error.localizedDescription)"
        }
    }
}
