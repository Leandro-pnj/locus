import SwiftUI

/// Unit and currency conversion of the value typed on the keypad.
struct ConverterView: View {
    @ObservedObject var store: CalculatorStore
    var press: (CalcKey) -> Void

    @AppStorage("calculator.category") private var category = ConversionCategory.length
    @AppStorage("calculator.from") private var fromID = ""
    @AppStorage("calculator.to") private var toID = ""

    var body: some View {
        let units = UnitConversion.units(for: category, rates: store.rates)
        let source = units.first { $0.id == fromID } ?? units.first
        let target = units.first { $0.id == toID } ?? units.dropFirst().first ?? units.first
        GeometryReader { proxy in
            VStack(spacing: 10) {
                Picker("Catégorie", selection: $category) {
                    ForEach(ConversionCategory.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("category-picker")

                Spacer(minLength: 0)

                if let source, let target {
                    valueRow(store.model.primaryText, unit: source, units: units, selection: $fromID, id: "convert-input")
                    HStack(spacing: 12) {
                        Button {
                            fromID = target.id
                            toID = source.id
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(CalcTheme.equals)
                                .frame(width: 44, height: 32)
                        }
                        .accessibilityLabel("Inverser les unités")
                        Rectangle().fill(CalcTheme.muted.opacity(0.25)).frame(height: 1)
                    }
                    valueRow(converted(from: source, to: target), unit: target, units: units, selection: $toID, id: "convert-output")
                } else {
                    Text(store.ratesUnavailable ? "Taux indisponibles : vérifiez la connexion." : "Chargement des taux…")
                        .foregroundStyle(CalcTheme.muted)
                }

                if category == .currency, let date = store.rates?.date {
                    Text("Taux de référence de la BCE du \(date)")
                        .font(.caption)
                        .foregroundStyle(CalcTheme.muted)
                }

                MainKeypad(showsAllClear: store.model.showsAllClear, press: press)
                    .frame(height: min(proxy.size.height * 0.6, 420))
            }
        }
        .task(id: category) {
            if category == .currency { await store.refreshRates() }
        }
    }

    private func valueRow(_ value: String, unit: ConversionUnit, units: [ConversionUnit],
                          selection: Binding<String>, id: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(value)
                .font(.system(size: 42, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(CalcTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityIdentifier(id)
            Menu {
                ForEach(units) { option in
                    Button("\(option.id) – \(option.name)") { selection.wrappedValue = option.id }
                }
            } label: {
                HStack(spacing: 3) {
                    Text(unit.id)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(CalcTheme.muted)
                .frame(minWidth: 56, alignment: .leading)
            }
            .accessibilityLabel(unit.name)
        }
    }

    private func converted(from source: ConversionUnit, to target: ConversionUnit) -> String {
        guard let value = store.model.currentValue,
              let result = try? UnitConversion.convert(value, from: source, to: target) else { return "—" }
        guard category == .currency, case .exact(var amount) = result else { return CalcDisplay.number(result.text) }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &amount, 2, .plain)
        let text = CalcDisplay.number(CalcNumber.exact(rounded).text)
        // Money reads with two decimals: 12,5 → 12,50.
        guard let comma = text.firstIndex(of: ",") else { return text + ",00" }
        return text.distance(from: comma, to: text.endIndex) == 2 ? text + "0" : text
    }
}
