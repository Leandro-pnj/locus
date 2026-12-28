import Combine
import Foundation

// Simulator stand-in for Locus/Engine/PairOnDeviceService.swift.
@MainActor
final class PairOnDeviceService: ObservableObject {
    enum Phase: Equatable {
        case idle
        case advertising
        case deviceConnected
        case awaitingPIN(String)
        case succeeded
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var pin: String?
    @Published private(set) var debugPort: UInt16?

    var isBusy: Bool { false }

    func start(pairingStore: PairingStore) {}
    func acknowledgeFailure() {}
    func resetToIdle() {}
}
