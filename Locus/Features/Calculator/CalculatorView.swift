import SwiftUI
import UIKit

enum CalcMode: String, CaseIterable, Identifiable {
    case standard = "Élémentaire"
    case scientific = "Scientifique"
    case notes = "Notes mathématiques"
    case convert = "Convertir"

    var id: String { rawValue }

    var accessibilityID: String {
        switch self {
        case .standard: return "basic"
        case .scientific: return "scientific"
        case .notes: return "math-notes"
        case .convert: return "convert"
        }
    }

    var symbol: String {
        switch self {
        case .standard: return "plus.forwardslash.minus"
        case .scientific: return "function"
        case .notes: return "pencil.and.outline"
        case .convert: return "arrow.left.arrow.right"
        }
    }
}

struct CalculatorView: View {
    @ObservedObject var store: CalculatorStore
    /// Called once the ordinary result of the reveal sequence has been shown.
    var onReveal: () -> Void

    @State private var mode = CalcMode.standard
    @State private var showHistory = false
    @State private var second = false
    @State private var hyperbolic = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let landscape = size.width > size.height
            VStack(spacing: 0) {
                header
                content(size: size, landscape: landscape)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: landscape ? .infinity : 540, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
        }
        .background(CalcTheme.background.ignoresSafeArea())
        .tint(CalcTheme.operation)
        .sensoryFeedback(.impact(weight: .light), trigger: store.pressCount)
        .sheet(isPresented: $showHistory) {
            HistoryView(store: store)
                .presentationDetents([.medium, .large])
        }
    }

    private var header: some View {
        HStack {
            Button {
                showHistory = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(CalcTheme.ink)
                    .frame(width: 42, height: 42)
                    .background(CalcTheme.function.opacity(0.28), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Historique")
            .accessibilityIdentifier("history-button")

            Spacer()

            Menu {
                ForEach(CalcMode.allCases) { option in
                    Button {
                        mode = option
                    } label: {
                        HStack {
                            Label(option.rawValue, systemImage: option.symbol)
                            if mode == option {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                            }
                        }
                    }
                    .accessibilityIdentifier("mode-\(option.accessibilityID)")
                }
            } label: {
                Image(systemName: "calculator")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(CalcTheme.ink)
                    .frame(width: 42, height: 42)
                    .background(CalcTheme.function.opacity(0.28), in: Circle())
                    .contentShape(Circle())
            }
            .menuStyle(.borderlessButton)
            .accessibilityLabel("Changer de mode")
            .accessibilityIdentifier("mode-button")
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func content(size: CGSize, landscape: Bool) -> some View {
        switch mode {
        case .standard, .scientific:
            if landscape {
                landscapeCalculator
            } else {
                portraitCalculator(size: size)
            }
        case .convert:
            ConverterView(store: store) { press($0, revealing: false) }
        case .notes:
            NotesView(angle: store.model.angle)
        }
    }

    private func portraitCalculator(size: CGSize) -> some View {
        let scientific = mode == .scientific
        let width = min(size.width, 540)
        let keypadHeight = min(size.height * (scientific ? 0.43 : 0.6), width * 1.2)
        return VStack(spacing: 10) {
            CalculatorDisplay(store: store) { press($0) }
            if scientific {
                scientificKeys
                    .frame(height: min(size.height * 0.24, 200))
            }
            MainKeypad(showsAllClear: store.model.showsAllClear) { press($0) }
                .frame(height: keypadHeight)
        }
    }

    private var landscapeCalculator: some View {
        VStack(spacing: 8) {
            CalculatorDisplay(store: store, compact: true) { press($0) }
                .frame(maxHeight: 96)
            HStack(spacing: 10) {
                scientificKeys
                MainKeypad(showsAllClear: store.model.showsAllClear) { press($0) }
            }
        }
    }

    private var scientificKeys: some View {
        ScientificKeypad(angle: store.model.angle, second: second, hyperbolic: hyperbolic) { action in
            switch action {
            case .second: second.toggle()
            case .hyperbolic: hyperbolic.toggle()
            case .angle: store.toggleAngle()
            case .key(let key): press(key)
            }
        }
    }

    private func press(_ key: CalcKey, revealing: Bool = true) {
        let matched = store.press(key)
        guard matched, revealing else { return }
        let count = store.pressCount
        // The result is shown first; any further key cancels.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if store.pressCount == count { onReveal() }
        }
    }
}

struct CalculatorDisplay: View {
    @ObservedObject var store: CalculatorStore
    var compact = false
    var press: (CalcKey) -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Spacer(minLength: 0)
            Text(store.model.secondaryText.isEmpty ? " " : store.model.secondaryText)
                .font(.system(size: compact ? 16 : 22, weight: .regular, design: .default))
                .foregroundStyle(CalcTheme.muted)
                .lineLimit(1)
                .truncationMode(.head)
                .accessibilityIdentifier("display-secondary")
            Text(store.model.primaryText)
                .font(.system(size: compact ? 36 : 62, weight: .light, design: .default))
                .monospacedDigit()
                .foregroundStyle(CalcTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .truncationMode(.head)
                .accessibilityIdentifier("display-primary")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .contentShape(Rectangle())
        .gesture(swipeToDelete)
        .contextMenu {
            Button {
                UIPasteboard.general.string = store.model.primaryText
            } label: {
                Label("Copier", systemImage: "doc.on.doc")
            }
            Button(action: paste) {
                Label("Coller", systemImage: "doc.on.clipboard")
            }
        }
    }

    private var swipeToDelete: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { value in
            if abs(value.translation.width) > abs(value.translation.height) { press(.backspace) }
        }
    }

    private func paste() {
        guard let text = UIPasteboard.general.string else { return }
        let canonical = text.filter { !$0.isWhitespace }
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "−", with: "-")
        if let value = CalcNumber(text: canonical) { press(.insert(value)) }
    }
}
