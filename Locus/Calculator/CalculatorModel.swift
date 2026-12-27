import Foundation

enum CalcKey: Equatable {
    case digit(Int), decimal, operation(BinaryOp), equals
    case clear, allClear, backspace, toggleSign, percent
    case parentheses, openParen, closeParen
    case function(CalcFunction), postfix(PostfixOp), constant(CalcConstant)
    case exponent, random
    case memoryClear, memoryAdd, memorySubtract, memoryRecall
    /// A value from history or the clipboard.
    case insert(CalcNumber)
}

struct CalcEvaluation: Equatable {
    var expression: String
    var value: CalcNumber
    var isSecret: Bool
}

/// Keypad state machine: what is typed, the result, errors and memory.
struct CalculatorModel {
    /// Typing exactly these keys on a blank entry, then "=", reveals the second interface.
    static let secretKeys: [CalcKey] = [.digit(1), .operation(.add), .digit(1)]
    static let maxDigits = 15

    private(set) var tokens: [CalcToken] = []
    private(set) var result: CalcNumber?
    private(set) var error: CalcError?
    private(set) var lastExpression = ""
    private(set) var memory = CalcNumber.zero
    var angle = AngleUnit.radians
    private var repeatStep: (op: BinaryOp, operand: CalcNumber)?
    /// Keys typed since the entry was last blank.
    private var typed: [CalcKey] = []

    var openParentheses: Int {
        tokens.reduce(0) { $0 + ($1 == .open ? 1 : $1 == .close ? -1 : 0) }
    }

    /// The result, or what the current input evaluates to.
    var currentValue: CalcNumber? {
        if error != nil { return nil }
        if let result { return result }
        if tokens.isEmpty { return .zero }
        return try? CalcEvaluator.evaluate(tokens, angle: angle)
    }

    var primaryText: String {
        if let error { return error.message }
        if let result { return CalcDisplay.number(result.text) }
        return tokens.isEmpty ? "0" : render(tokens)
    }

    /// Previous expression after "=", live preview while typing.
    var secondaryText: String {
        if error != nil { return render(tokens) }
        if result != nil { return lastExpression }
        let isCalculation = tokens.contains { token in
            switch token {
            case .op, .function, .postfix: return true
            default: return false
            }
        }
        guard isCalculation, let value = try? CalcEvaluator.evaluate(tokens, angle: angle) else { return "" }
        return CalcDisplay.number(value.text)
    }

    /// "AC" when there is no partial entry to erase.
    var showsAllClear: Bool { tokens.isEmpty || result != nil || error != nil }

    func render(_ tokens: [CalcToken]) -> String {
        var output = ""
        for (index, token) in tokens.enumerated() {
            switch token {
            case .number(let text):
                let formatted = CalcDisplay.number(text)
                output += index > 0 && text.hasPrefix("-") ? "(\(formatted))" : formatted
            case .op(let op):
                let isSign = index == 0 || !tokens[index - 1].endsValue
                output += isSign ? op.rawValue : " \(op.rawValue) "
            case .open: output += "("
            case .close: output += ")"
            case .function(let function): output += function.label
            case .constant(let constant): output += constant.label
            case .postfix(let op): output += op.label
            }
        }
        return output
    }

    @discardableResult
    mutating func press(_ key: CalcKey) -> CalcEvaluation? {
        switch key {
        case .equals:
            return evaluate()
        case .memoryClear:
            memory = .zero
        case .memoryAdd, .memorySubtract:
            if let value = currentValue,
               let sum = try? CalcNumber.apply(key == .memoryAdd ? .add : .subtract, memory, value) {
                memory = sum
            }
        case .allClear:
            clearAll()
        default:
            if error != nil {
                error = nil
                // ⌫ brings the faulty expression back for editing.
                if key == .backspace { return nil }
                tokens = []
            }
            if result != nil { continueFromResult(for: key) }
            if tokens.isEmpty { typed = [] }
            typed.append(key)
            edit(key)
        }
        return nil
    }

    mutating func clearAll() {
        tokens = []
        result = nil
        error = nil
        lastExpression = ""
        repeatStep = nil
        typed = []
    }

    private mutating func continueFromResult(for key: CalcKey) {
        guard let value = result else { return }
        result = nil
        lastExpression = ""
        repeatStep = nil
        switch key {
        case .digit, .decimal, .constant, .openParen, .parentheses, .random, .memoryRecall, .insert, .clear:
            tokens = []
        case .backspace where value.text.contains("e"):
            tokens = []
        default:
            tokens = [.number(value.text)]
            // Continuing from a result is not "typing" it: "3 − 2 =" then "+ 1 =" must not match.
            typed = [.insert(value)]
        }
    }

    private mutating func edit(_ key: CalcKey) {
        switch key {
        case .digit(let digit): appendDigit(String(digit))
        case .decimal: appendDecimal()
        case .operation(let op): appendOperator(op)
        case .percent: appendPostfix(.percent)
        case .postfix(let op): appendPostfix(op)
        case .function(let function): applyFunction(function)
        case .constant(let constant): appendValue(.constant(constant))
        case .memoryRecall: appendValue(.number(memory.text))
        case .insert(let value): appendValue(.number(value.text))
        case .random:
            let value = try? CalcNumber(Double.random(in: 0..<1))
            appendValue(.number(value?.text ?? "0"))
        case .openParen: appendValue(.open)
        case .closeParen: closeParenthesis()
        case .parentheses:
            if openParentheses > 0, tokens.last?.endsValue == true {
                tokens.append(.close)
            } else {
                appendValue(.open)
            }
        case .toggleSign: toggleSign()
        case .exponent: appendExponent()
        case .backspace: backspace()
        case .clear:
            if case .number? = tokens.last { tokens.removeLast() } else { tokens = [] }
        case .equals, .allClear, .memoryClear, .memoryAdd, .memorySubtract:
            break
        }
    }

    private mutating func appendValue(_ token: CalcToken) {
        if tokens.last?.endsValue == true { tokens.append(.op(.multiply)) }
        tokens.append(token)
    }

    private mutating func appendDigit(_ digit: String) {
        guard case .number(let text)? = tokens.last else {
            appendValue(.number(digit))
            return
        }
        let last = tokens.count - 1
        if text == "0" {
            tokens[last] = .number(digit)
        } else if text == "-0" {
            tokens[last] = .number("-" + digit)
        } else if let e = text.firstIndex(of: "e") {
            if text[e...].filter(\.isNumber).count < 3 { tokens[last] = .number(text + digit) }
        } else if text.filter(\.isNumber).count < Self.maxDigits {
            tokens[last] = .number(text + digit)
        }
    }

    private mutating func appendDecimal() {
        if case .number(let text)? = tokens.last {
            if !text.contains(".") && !text.contains("e") { tokens[tokens.count - 1] = .number(text + ".") }
        } else {
            appendValue(.number("0."))
        }
    }

    private mutating func appendOperator(_ op: BinaryOp) {
        switch tokens.last {
        case nil:
            tokens = op == .subtract ? [.op(op)] : [.number("0"), .op(op)]
        case .op(let previous)?:
            if op == .subtract && (previous == .multiply || previous == .divide || previous == .power) {
                tokens.append(.op(op)) // "3 × −2"
                return
            }
            tokens.removeLast()
            if case .op? = tokens.last { tokens.removeLast() }
            if !tokens.isEmpty || op == .subtract { tokens.append(.op(op)) }
        case .open?:
            if op == .subtract { tokens.append(.op(op)) }
        case .function?:
            break
        default:
            tokens.append(.op(op))
        }
    }

    private mutating func appendPostfix(_ op: PostfixOp) {
        if tokens.last?.endsValue == true { tokens.append(.postfix(op)) }
    }

    private mutating func closeParenthesis() {
        if openParentheses > 0, tokens.last?.endsValue == true { tokens.append(.close) }
    }

    /// Where the last complete value (number, group or function call) begins.
    private func operandStart() -> Int? {
        guard tokens.last?.endsValue == true else { return nil }
        var index = tokens.count - 1
        while index >= 0, case .postfix = tokens[index] { index -= 1 }
        guard index >= 0 else { return nil }
        if tokens[index] == .close {
            var depth = 0
            while index >= 0 {
                if tokens[index] == .close { depth += 1 }
                if tokens[index] == .open { depth -= 1 }
                if depth == 0 { break }
                index -= 1
            }
            guard index >= 0 else { return nil }
            if index > 0, case .function = tokens[index - 1] { index -= 1 }
        }
        return index
    }

    /// After a value, wraps it (9 then √ gives √(9)); otherwise opens "f(".
    private mutating func applyFunction(_ function: CalcFunction) {
        if let start = operandStart() {
            let operand = Array(tokens[start...])
            tokens.removeSubrange(start...)
            if operand.first == .open && operand.last == .close {
                tokens += [.function(function)] + operand
            } else {
                tokens += [.function(function), .open] + operand + [.close]
            }
        } else {
            appendValue(.function(function))
            tokens.append(.open)
        }
    }

    private mutating func toggleSign() {
        switch tokens.last {
        case .number(let text)?:
            let last = tokens.count - 1
            if let e = text.firstIndex(of: "e") {
                // After EE, ± flips the exponent.
                let exponent = String(text[text.index(after: e)...])
                let flipped = exponent.hasPrefix("-") ? String(exponent.dropFirst()) : "-" + exponent
                tokens[last] = .number(String(text[...e]) + flipped)
            } else {
                tokens[last] = .number(text.hasPrefix("-") ? String(text.dropFirst()) : "-" + text)
            }
        case .close?, .constant?, .postfix?:
            guard let start = operandStart() else { return }
            if tokens.last == .close, tokens[start] == .open, tokens.count > start + 1, tokens[start + 1] == .op(.subtract) {
                tokens.removeLast()
                tokens.removeSubrange(start...(start + 1))
            } else {
                tokens.insert(contentsOf: [.open, .op(.subtract)], at: start)
                tokens.append(.close)
            }
        default:
            appendValue(.number("-0"))
        }
    }

    private mutating func appendExponent() {
        if case .number(let text)? = tokens.last, !text.contains("e") {
            let base = text.hasSuffix(".") ? String(text.dropLast()) : text
            tokens[tokens.count - 1] = .number(base + "e")
        }
    }

    private mutating func backspace() {
        guard let last = tokens.last else { return }
        if case .number(let text) = last {
            let shorter = String(text.dropLast())
            if shorter.isEmpty || shorter == "-" {
                tokens.removeLast()
            } else {
                tokens[tokens.count - 1] = .number(shorter)
            }
        } else {
            tokens.removeLast()
            if last == .open, case .function? = tokens.last { tokens.removeLast() }
        }
    }

    private mutating func evaluate() -> CalcEvaluation? {
        if error != nil { return nil }
        do {
            if let current = result {
                // "=" again repeats the last operation.
                guard let step = repeatStep else { return nil }
                let value = try CalcNumber.apply(step.op, current, step.operand)
                lastExpression = render([.number(current.text), .op(step.op), .number(step.operand.text)])
                result = value
                return CalcEvaluation(expression: lastExpression, value: value, isSecret: false)
            }
            guard !tokens.isEmpty else { return nil }
            let value = try CalcEvaluator.evaluate(tokens, angle: angle)
            let isSecret = typed == Self.secretKeys
            repeatStep = trailingStep()
            lastExpression = render(tokens)
            result = value
            return CalcEvaluation(expression: lastExpression, value: value, isSecret: isSecret)
        } catch {
            self.error = error as? CalcError ?? .syntax
            return nil
        }
    }

    private func trailingStep() -> (op: BinaryOp, operand: CalcNumber)? {
        let count = tokens.count
        guard count >= 3, tokens[count - 3].endsValue,
              case .op(let op) = tokens[count - 2], op != .power, op != .root,
              case .number(let text) = tokens[count - 1], let operand = CalcNumber(text: text) else { return nil }
        return (op, operand)
    }
}
