import Foundation

enum CalcFunction: String, Equatable {
    case sin, cos, tan, asin, acos, atan, sinh, cosh, tanh, asinh, acosh, atanh
    case ln, log, exp, tenPower, sqrt, cbrt

    var label: String {
        switch self {
        case .asin: return "sin⁻¹"
        case .acos: return "cos⁻¹"
        case .atan: return "tan⁻¹"
        case .asinh: return "sinh⁻¹"
        case .acosh: return "cosh⁻¹"
        case .atanh: return "tanh⁻¹"
        case .exp: return "e^"
        case .tenPower: return "10^"
        case .sqrt: return "√"
        case .cbrt: return "∛"
        default: return rawValue
        }
    }
}

enum PostfixOp: Equatable {
    case percent, factorial, square, cube, reciprocal

    var label: String {
        switch self {
        case .percent: return "%"
        case .factorial: return "!"
        case .square: return "²"
        case .cube: return "³"
        case .reciprocal: return "⁻¹"
        }
    }
}

enum CalcConstant: Equatable {
    case pi, e
    var label: String { self == .pi ? "π" : "e" }
    var value: Double { self == .pi ? Double.pi : 2.718281828459045 }
}

enum AngleUnit: String, Equatable {
    case radians, degrees
}

enum CalcToken: Equatable {
    case number(String)
    case op(BinaryOp)
    case open
    case close
    case function(CalcFunction)
    case constant(CalcConstant)
    case postfix(PostfixOp)

    var endsValue: Bool {
        switch self {
        case .number, .close, .constant, .postfix: return true
        case .op, .open, .function: return false
        }
    }

    var startsValue: Bool {
        switch self {
        case .number, .open, .function, .constant: return true
        case .op, .close, .postfix: return false
        }
    }
}

/// Recursive descent with the usual precedence: ^ before × ÷ before + −.
struct CalcEvaluator {
    private typealias Operand = (value: CalcNumber, isPercent: Bool)

    private let tokens: [CalcToken]
    private let angle: AngleUnit
    private var index = 0

    private init(tokens: [CalcToken], angle: AngleUnit) {
        self.tokens = tokens
        self.angle = angle
    }

    static func evaluate(_ tokens: [CalcToken], angle: AngleUnit = .radians) throws -> CalcNumber {
        var input = tokens
        // A dangling operator or parenthesis is ignored: "2 +" or "3 × (".
        while let last = input.last, !last.endsValue { input.removeLast() }
        guard !input.isEmpty else { throw CalcError.syntax }
        var evaluator = CalcEvaluator(tokens: input, angle: angle)
        let value = try evaluator.expression()
        guard evaluator.index == input.count else { throw CalcError.syntax }
        return value
    }

    private var peek: CalcToken? { index < tokens.count ? tokens[index] : nil }

    private mutating func expression() throws -> CalcNumber {
        var value = try term().value
        while case .op(let op)? = peek, op == .add || op == .subtract {
            index += 1
            let operand = try term()
            // "200 + 10 %" adds 10 % of 200.
            let rhs = try operand.isPercent ? CalcNumber.apply(.multiply, value, operand.value) : operand.value
            value = try CalcNumber.apply(op, value, rhs)
        }
        return value
    }

    private mutating func term() throws -> Operand {
        var operand = try unary()
        while let token = peek {
            if case .op(let op) = token, op == .multiply || op == .divide {
                index += 1
                let rhs = try unary().value
                operand = try (CalcNumber.apply(op, operand.value, rhs), false)
            } else if token.startsValue {
                // Implicit multiplication: "2π", "3(4+1)".
                let rhs = try unary().value
                operand = try (CalcNumber.apply(.multiply, operand.value, rhs), false)
            } else {
                break
            }
        }
        return operand
    }

    private mutating func unary() throws -> Operand {
        if case .op(.subtract)? = peek {
            index += 1
            let operand = try unary()
            return try (CalcNumber.apply(.subtract, .zero, operand.value), operand.isPercent)
        }
        return try powered()
    }

    private mutating func powered() throws -> Operand {
        let base = try postfixed()
        if case .op(let op)? = peek, op == .power || op == .root {
            index += 1
            let exponent = try unary().value
            return try (CalcNumber.apply(op, base.value, exponent), false)
        }
        return base
    }

    private mutating func postfixed() throws -> Operand {
        var value = try primary()
        var isPercent = false
        while case .postfix(let op)? = peek {
            index += 1
            isPercent = op == .percent
            switch op {
            case .percent: value = try CalcNumber.apply(.divide, value, .exact(100))
            case .factorial: value = try CalcNumber.factorial(value)
            case .square: value = try CalcNumber.apply(.multiply, value, value)
            case .cube: value = try CalcNumber.apply(.power, value, .exact(3))
            case .reciprocal: value = try CalcNumber.apply(.divide, .exact(1), value)
            }
        }
        return (value, isPercent)
    }

    private mutating func primary() throws -> CalcNumber {
        guard let token = peek else { throw CalcError.syntax }
        index += 1
        switch token {
        case .number(let text):
            guard let number = CalcNumber(text: text) else { throw CalcError.syntax }
            return number
        case .constant(let constant):
            return try CalcNumber(constant.value)
        case .open:
            let value = try expression()
            if peek == .close { index += 1 } // a missing ")" closes at the end
            return value
        case .function(let function):
            let argument = try primary()
            return try apply(function, argument)
        case .op, .close, .postfix:
            throw CalcError.syntax
        }
    }

    private func apply(_ function: CalcFunction, _ number: CalcNumber) throws -> CalcNumber {
        let x = number.double
        let toRadians = angle == .degrees ? Double.pi / 180 : 1
        let fromRadians = angle == .degrees ? 180 / Double.pi : 1
        func snapped(_ value: Double) -> Double { abs(value) < 1e-15 ? 0 : value }
        let result: Double
        switch function {
        case .sin: result = snapped(sin(x * toRadians))
        case .cos: result = snapped(cos(x * toRadians))
        case .tan:
            if abs(cos(x * toRadians)) < 1e-15 { throw CalcError.undefined }
            result = snapped(tan(x * toRadians))
        case .asin: result = asin(x) * fromRadians
        case .acos: result = acos(x) * fromRadians
        case .atan: result = atan(x) * fromRadians
        case .sinh: result = sinh(x)
        case .cosh: result = cosh(x)
        case .tanh: result = tanh(x)
        case .asinh: result = asinh(x)
        case .acosh: result = acosh(x)
        case .atanh: result = atanh(x)
        case .ln:
            guard x > 0 else { throw CalcError.undefined }
            result = log(x)
        case .log:
            guard x > 0 else { throw CalcError.undefined }
            result = log10(x)
        case .exp: result = exp(x)
        case .tenPower: return try CalcNumber.apply(.power, .exact(10), number)
        case .sqrt:
            guard x >= 0 else { throw CalcError.undefined }
            result = x.squareRoot()
        case .cbrt: result = cbrt(x)
        }
        return try CalcNumber(result)
    }
}
