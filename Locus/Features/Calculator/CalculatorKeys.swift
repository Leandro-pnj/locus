import SwiftUI
import UIKit

/// The calculator's own palette: mist and petrol, with a persimmon "=".
enum CalcTheme {
    static let background = adaptive(light: 0xE9EEF0, dark: 0x0E191E)
    static let digit = adaptive(light: 0xFFFFFF, dark: 0x1C2A31)
    static let function = adaptive(light: 0xD3DEE2, dark: 0x2A3D46)
    static let operation = adaptive(light: 0x1D6C74, dark: 0x2F8E98)
    static let equals = adaptive(light: 0xD9542C, dark: 0xE8683F)
    static let ink = adaptive(light: 0x10222A, dark: 0xEAF2F3)
    static let muted = adaptive(light: 0x5A7078, dark: 0x8FA6AE)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: 1)
        })
    }
}

struct KeySpec: Identifiable {
    enum Style { case digit, function, operation, equals }

    let id: String
    let label: String
    let key: CalcKey
    let style: Style
    let spoken: String

    init(_ id: String, _ label: String, _ key: CalcKey, _ style: Style, _ spoken: String? = nil) {
        self.id = id
        self.label = label
        self.key = key
        self.style = style
        self.spoken = spoken ?? label
    }

    static func number(_ value: Int) -> KeySpec {
        KeySpec("\(value)", "\(value)", .digit(value), .digit)
    }
}

struct KeyButton: View {
    let spec: KeySpec
    var fontSize: CGFloat = 30
    var highlighted = false
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: fontSize > 20 ? 20 : 12, style: .continuous)
        Button(action: action) {
            Text(spec.label)
                .font(.system(size: fontSize, weight: .medium, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(foreground)
                .background(fill, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(KeyPressStyle())
        .accessibilityLabel(spec.spoken)
        .accessibilityIdentifier("key-\(spec.id)")
    }

    private var fill: Color {
        if highlighted { return CalcTheme.operation }
        switch spec.style {
        case .digit: return CalcTheme.digit
        case .function: return CalcTheme.function
        case .operation: return CalcTheme.operation
        case .equals: return CalcTheme.equals
        }
    }

    private var foreground: Color {
        if highlighted { return .white }
        switch spec.style {
        case .digit, .function: return CalcTheme.ink
        case .operation, .equals: return .white
        }
    }
}

struct KeyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.12 : 0)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct MainKeypad: View {
    var showsAllClear: Bool
    var press: (CalcKey) -> Void

    var body: some View {
        VStack(spacing: 9) {
            row(topRow)
            row([.number(7), .number(8), .number(9), KeySpec("times", "×", .operation(.multiply), .operation, "Multiplier")])
            row([.number(4), .number(5), .number(6), KeySpec("minus", "−", .operation(.subtract), .operation, "Moins")])
            row([.number(1), .number(2), .number(3), KeySpec("plus", "+", .operation(.add), .operation, "Plus")])
            row(bottomRow)
        }
    }

    private var topRow: [KeySpec] {
        let clear = showsAllClear
            ? KeySpec("clear", "AC", .allClear, .function, "Tout effacer")
            : KeySpec("clear", "C", .clear, .function, "Effacer")
        return [
            clear,
            KeySpec("paren", "( )", .parentheses, .function, "Parenthèses"),
            KeySpec("percent", "%", .percent, .function, "Pourcentage"),
            KeySpec("divide", "÷", .operation(.divide), .operation, "Diviser"),
        ]
    }

    private var bottomRow: [KeySpec] {
        [
            KeySpec("sign", "±", .toggleSign, .digit, "Changer de signe"),
            .number(0),
            KeySpec("decimal", ",", .decimal, .digit, "Virgule"),
            KeySpec("equals", "=", .equals, .equals, "Égal"),
        ]
    }

    private func row(_ specs: [KeySpec]) -> some View {
        HStack(spacing: 9) {
            ForEach(specs) { spec in
                KeyButton(spec: spec) { press(spec.key) }
            }
        }
    }
}

enum ScientificAction {
    case second, hyperbolic, angle
    case key(CalcKey)
}

struct ScientificKeypad: View {
    var angle: AngleUnit
    var second: Bool
    var hyperbolic: Bool
    var perform: (ScientificAction) -> Void

    private struct Item: Identifiable {
        let spec: KeySpec
        let action: ScientificAction
        var highlighted = false
        var id: String { spec.id }
    }

    var body: some View {
        let grid = rows
        VStack(spacing: 7) {
            ForEach(grid.indices, id: \.self) { index in
                HStack(spacing: 7) {
                    ForEach(grid[index]) { item in
                        KeyButton(spec: item.spec, fontSize: 17, highlighted: item.highlighted) {
                            perform(item.action)
                        }
                    }
                }
            }
        }
    }

    private func item(_ id: String, _ label: String, _ key: CalcKey, _ spoken: String? = nil) -> Item {
        Item(spec: KeySpec(id, label, key, .function, spoken), action: .key(key))
    }

    private func modeItem(_ id: String, _ label: String, _ spoken: String, _ action: ScientificAction, on: Bool = false) -> Item {
        Item(spec: KeySpec(id, label, .allClear, .function, spoken), action: action, highlighted: on)
    }

    private func trig(_ base: CalcFunction, _ inverse: CalcFunction, _ hyp: CalcFunction, _ inverseHyp: CalcFunction) -> Item {
        let function = hyperbolic ? (second ? inverseHyp : hyp) : (second ? inverse : base)
        return item(base.rawValue, function.label, .function(function))
    }

    private var rows: [[Item]] {
        let modes: [Item] = [
            modeItem("second", "2ⁿᵈ", "Fonctions secondaires", .second, on: second),
            modeItem("hyp", "hyp", "Fonctions hyperboliques", .hyperbolic, on: hyperbolic),
            item("open", "(", .openParen),
            item("close", ")", .closeParen),
            modeItem("angle", angle == .degrees ? "Rad" : "Deg", "Changer l’unité d’angle", .angle),
            item("rand", "Rand", .random, "Nombre aléatoire"),
        ]
        let trigonometry: [Item] = [
            trig(.sin, .asin, .sinh, .asinh),
            trig(.cos, .acos, .cosh, .acosh),
            trig(.tan, .atan, .tanh, .atanh),
            second ? item("ln", "eˣ", .function(.exp)) : item("ln", "ln", .function(.ln)),
            second ? item("log", "10ˣ", .function(.tenPower)) : item("log", "log", .function(.log)),
            item("ee", "EE", .exponent, "Exposant"),
        ]
        let powers: [Item] = [
            second ? item("square", "x³", .postfix(.cube)) : item("square", "x²", .postfix(.square)),
            second ? item("sqrt", "∛x", .function(.cbrt)) : item("sqrt", "√x", .function(.sqrt)),
            second ? item("power", "ʸ√x", .operation(.root)) : item("power", "xʸ", .operation(.power)),
            item("inverse", "1/x", .postfix(.reciprocal)),
            item("factorial", "x!", .postfix(.factorial)),
            item("pi", "π", .constant(.pi)),
        ]
        let memory: [Item] = [
            item("mc", "mc", .memoryClear),
            item("mplus", "m+", .memoryAdd),
            item("mminus", "m−", .memorySubtract),
            item("mr", "mr", .memoryRecall),
            item("e", "e", .constant(.e)),
            item("cube", "x³", .postfix(.cube)),
        ]
        return [modes, trigonometry, powers, memory]
    }
}
