import SwiftUI
import UIKit

private struct ReturnToCalculatorKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

private struct LocusVisibleKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Set by the shell so Locus can bring the calculator back.
    var returnToCalculator: (() -> Void)? {
        get { self[ReturnToCalculatorKey.self] }
        set { self[ReturnToCalculatorKey.self] = newValue }
    }

    /// False while Locus is kept alive behind the calculator.
    var isLocusVisible: Bool {
        get { self[LocusVisibleKey.self] }
        set { self[LocusVisibleKey.self] = newValue }
    }
}

/// Calculator in front, Locus behind. Once opened, Locus stays alive so nothing is lost.
struct AppShellView: View {
    @Binding var pendingGPX: URL?

    @StateObject private var calculator = CalculatorStore()
    @State private var locusLoaded = false
    @State private var showingLocus = false

    var body: some View {
        ZStack {
            if locusLoaded {
                LocusView()
                    .environment(\.returnToCalculator, { show(locus: false) })
                    .environment(\.isLocusVisible, showingLocus)
                    .opacity(showingLocus ? 1 : 0)
                    .allowsHitTesting(showingLocus)
                    .accessibilityHidden(!showingLocus)
                    .onAppear { deliverPendingGPX() }
            }
            if !showingLocus {
                CalculatorView(store: calculator) { reveal() }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        // Locus is designed dark; the calculator follows the system.
        .preferredColorScheme(showingLocus ? .dark : nil)
        .onChange(of: pendingGPX) { _, url in
            if url != nil, locusLoaded { deliverPendingGPX() }
        }
    }

    private func reveal() {
        show(locus: true)
        // Blank the calculator once it is out of sight.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            calculator.clearDisplay()
        }
    }

    private func show(locus: Bool) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        AppDelegate.lockOrientation(locus ? .portrait : .allButUpsideDown)
        withAnimation(.easeInOut(duration: 0.35)) {
            if locus { locusLoaded = true }
            showingLocus = locus
        }
    }

    /// A GPX opened from Files waits here until the map exists.
    private func deliverPendingGPX() {
        guard let url = pendingGPX else { return }
        pendingGPX = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            NotificationCenter.default.post(name: .locusImportGPX, object: url)
        }
    }
}
