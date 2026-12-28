import SwiftUI
import UIKit

enum CalcMode: String, CaseIterable, Identifiable {
    case standard = "Standard"
    case scientific = "Scientifique"
    case convert = "Convertir"
    case notes = "Notes"

    var id: String { rawValue }
}

struct CalculatorView: View {
    @ObservedObject var store: CalculatorStore
    /// Called once the ordinary result of the reveal sequence has been shown.
    var onReveal: () -> Void

    @AppStorage("calculator.mode") private var mode = CalcMode.standard
    @State private var showHistory = false
    @State private var second = false
    @State private var hyperbolic = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let landscape = size.width > size.height
            VStack(spacing: 10) {
                header
                content(size: size, landscape: landscape)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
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
        HStack(spacing: 10) {
            Button {
                showHistory = true
            } label: {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(CalcTheme.ink)
                    .frame(width: 40, height: 32)
                    .background(CalcTheme.function, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .accessibilityLabel("Historique")
            .accessibilityIdentifier("history-button")

            Picker("Mode", selection: $mode) {
                ForEach(CalcMode.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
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
            CalculatorDisplay(store: store, showsAngle: scientific) { press($0) }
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
            CalculatorDisplay(store: store, showsAngle: true, compact: true) { press($0) }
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
    var showsAngle: Bool
    var compact = false
    var press: (CalcKey) -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            VStack(alignment: .trailing, spacing: 4) {
                Spacer(minLength: 0)
                Text(store.model.secondaryText.isEmpty ? " " : store.model.secondaryText)
                    .font(.system(size: compact ? 16 : 22, design: .rounded))
                    .foregroundStyle(CalcTheme.muted)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .accessibilityIdentifier("display-secondary")
                Text(store.model.primaryText)
                    .font(.system(size: compact ? 36 : 62, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CalcTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .truncationMode(.head)
                    .accessibilityIdentifier("display-primary")
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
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

            HStack {
                if showsAngle {
                    Text(store.model.angle == .degrees ? "Deg" : "Rad")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(CalcTheme.muted)
                }
                Spacer()
                Button {
                    press(.backspace)
                } label: {
                    Image(systemName: "delete.left")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(CalcTheme.muted)
                        .frame(width: 48, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in press(.allClear) })
                .accessibilityLabel("Effacer le dernier chiffre")
                .accessibilityIdentifier("key-backspace")
            }
            Rectangle()
                .fill(CalcTheme.muted.opacity(0.25))
                .frame(height: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
