import SwiftUI

/// The Locus interface: the setup walkthrough, then the map.
struct LocusView: View {
    @EnvironmentObject private var pairing: PairingStore
    @AppStorage(SetupGate.defaultsKey) private var setupComplete = false
    @Environment(\.returnToCalculator) private var returnToCalculator

    /// Map when setup finished, or when already paired outside this walkthrough.
    private var showMap: Bool {
        setupComplete || (pairing.hasPairingFile && !SetupGate.isInProgress)
    }

    var body: some View {
        Group {
            if showMap {
                RootView()
            } else {
                SetupFlowView(initialStep: SetupGate.initialStep(hasPairingFile: pairing.hasPairingFile)) {
                    SetupGate.markComplete()
                    setupComplete = true
                }
                .overlay(alignment: .topTrailing) {
                    if let returnToCalculator {
                        CalculatorReturnButton(action: returnToCalculator)
                            .padding(.trailing, 16)
                            .padding(.top, 28)
                    }
                }
            }
        }
        .onAppear {
            if !setupComplete, pairing.hasPairingFile, !SetupGate.isInProgress {
                SetupGate.markComplete()
                setupComplete = true
            }
        }
    }
}

/// Brings the calculator back; Locus keeps running behind it.
struct CalculatorReturnButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus.forwardslash.minus")
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 40)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Calculatrice")
        .accessibilityIdentifier("return-to-calculator")
    }
}
