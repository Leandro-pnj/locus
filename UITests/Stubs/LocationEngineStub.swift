import Foundation

// Simulator stand-in for Locus/Engine/LocationEngine.swift: the native tunnel
// library only exists for real iPhones. Used by project-uitest.yml only.
enum LocationEngineError: LocalizedError {
    case unavailable
    var errorDescription: String? { "Indisponible dans le simulateur." }
}

enum LocationEngine {
    private(set) static var isSessionActive = false

    static func set(latitude: Double, longitude: Double, pairingPath: String, deviceIP: String) -> Result<Void, LocationEngineError> {
        isSessionActive = true
        return .success(())
    }

    static func clear() -> Result<Void, LocationEngineError> {
        isSessionActive = false
        return .success(())
    }
}
