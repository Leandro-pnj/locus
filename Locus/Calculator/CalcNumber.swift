import Foundation

enum CalcError: Error, Equatable {
    case divisionByZero, undefined, overflow, syntax

    var message: String {
        switch self {
        case .divisionByZero: return "Division par zéro"
        case .undefined: return "Indéfini"
        case .overflow: return "Nombre trop grand"
        case .syntax: return "Erreur"
        }
    }
}

enum BinaryOp: String, Equatable {
    case add = "+"
    case subtract = "−"
    case multiply = "×"
    case divide = "÷"
    case power = "^"
    /// `a ʸ√ b` is the b-th root of a.
    case root = "ʸ√"
}

/// Kept exact (`Decimal`) through + − × ÷; `Double` only when out of `Decimal` comfort range.
enum CalcNumber: Equatable {
    case exact(Decimal)
    case approx(Double)

    static let zero = CalcNumber.exact(0)
    static let posix = Locale(identifier: "en_US_POSIX")

    init(_ value: Double) throws {
        if value.isNaN { throw CalcError.undefined }
        if value.isInfinite { throw CalcError.overflow }
        if value == 0 {
            self = .zero
        } else if abs(value) < 1e100, abs(value) > 1e-100,
                  let decimal = Decimal(string: String(format: "%.15g", value), locale: Self.posix) {
            self = .exact(decimal)
        } else {
            self = .approx(value)
        }
    }

    /// Reads canonical or half-typed input such as "12.", "1.5e" or "-0".
    init?(text: String) {
        var input = text
        while let last = input.last, last == "e" || last == "." || last == "-" { input.removeLast() }
        guard let value = Double(input), value.isFinite else { return nil }
        if value != 0, abs(value) >= 1e100 || abs(value) <= 1e-100 {
            self = .approx(value)
        } else if let decimal = Decimal(string: input, locale: Self.posix) {
            self = .exact(decimal)
        } else {
            return nil
        }
    }

    var double: Double {
        switch self {
        case .exact(let value): return NSDecimalNumber(decimal: value).doubleValue
        case .approx(let value): return value
        }
    }

    var isZero: Bool {
        switch self {
        case .exact(let value): return value == 0
        case .approx(let value): return value == 0
        }
    }

    static func apply(_ op: BinaryOp, _ lhs: CalcNumber, _ rhs: CalcNumber) throws -> CalcNumber {
        switch op {
        case .add, .subtract, .multiply, .divide:
            if op == .divide && rhs.isZero { throw CalcError.divisionByZero }
            if case .exact(let a) = lhs, case .exact(let b) = rhs {
                let result: Decimal
                switch op {
                case .add: result = a + b
                case .subtract: result = a - b
                case .multiply: result = a * b
                default: result = a / b
                }
                let underflow = result == 0 && op == .multiply && a != 0 && b != 0
                if !result.isNaN && !underflow { return .exact(result) }
            }
            let x = lhs.double, y = rhs.double
            switch op {
            case .add: return try CalcNumber(x + y)
            case .subtract: return try CalcNumber(x - y)
            case .multiply: return try CalcNumber(x * y)
            default: return try CalcNumber(x / y)
            }
        case .power:
            return try power(lhs, rhs)
        case .root:
            if rhs.isZero { throw CalcError.undefined }
            let x = lhs.double, n = rhs.double
            if x < 0 {
                // Odd roots of negative numbers are real.
                guard n == n.rounded(), abs(n) < 1e15, Int64(n) % 2 != 0 else { throw CalcError.undefined }
                return try CalcNumber(-pow(-x, 1 / n))
            }
            return try CalcNumber(pow(x, 1 / n))
        }
    }

    private static func power(_ base: CalcNumber, _ exponent: CalcNumber) throws -> CalcNumber {
        let x = base.double, y = exponent.double
        if x == 0 && y < 0 { throw CalcError.divisionByZero }
        // Exact for small whole exponents (1.1² is 1.21, not 1.2100000000000002).
        if case .exact(let b) = base, y == y.rounded(), abs(y) <= 64 {
            var result: Decimal = 1
            for _ in 0..<Int(abs(y)) { result *= b }
            if !result.isNaN, !(result == 0 && b != 0) {
                if y >= 0 { return .exact(result) }
                return try apply(.divide, .exact(1), .exact(result))
            }
        }
        if x < 0 && y != y.rounded() { throw CalcError.undefined }
        return try CalcNumber(pow(x, y))
    }

    static func factorial(_ number: CalcNumber) throws -> CalcNumber {
        let x = number.double
        guard x >= 0, x == x.rounded() else { throw CalcError.undefined }
        guard x <= 170 else { throw CalcError.overflow }
        let n = Int(x)
        if n <= 27 {
            var result: Decimal = 1
            if n > 1 { for i in 2...n { result *= Decimal(i) } }
            return .exact(result)
        }
        return try CalcNumber(tgamma(x + 1))
    }

    /// Canonical form: at most 15 significant digits, "." separator, "e" for very large or small.
    var text: String {
        switch self {
        case .exact(let value):
            if value == 0 { return "0" }
            let magnitude = abs(NSDecimalNumber(decimal: value).doubleValue)
            if magnitude >= 1e15 || magnitude < 1e-9 { return Self.scientific(double) }
            var source = value
            var rounded = Decimal()
            NSDecimalRound(&rounded, &source, 14 - Int(floor(log10(magnitude))), .plain)
            if abs(NSDecimalNumber(decimal: rounded).doubleValue) >= 1e15 { return Self.scientific(double) }
            return rounded == 0 ? "0" : rounded.description
        case .approx(let value):
            return value == 0 ? "0" : Self.scientific(value)
        }
    }

    private static func scientific(_ value: Double) -> String {
        let parts = String(format: "%.9e", value).split(separator: "e")
        guard parts.count == 2, let exponent = Int(parts[1]) else { return "\(value)" }
        var mantissa = String(parts[0])
        if mantissa.contains(".") {
            while mantissa.hasSuffix("0") { mantissa.removeLast() }
            if mantissa.hasSuffix(".") { mantissa.removeLast() }
        }
        return "\(mantissa)e\(exponent)"
    }
}

/// French presentation: comma decimals, narrow no-break space between thousands.
enum CalcDisplay {
    static let grouping = "\u{202F}"

    static func number(_ text: String) -> String {
        var body = Substring(text)
        var sign = ""
        if body.hasPrefix("-") {
            sign = "−"
            body = body.dropFirst()
        }
        var exponent = ""
        if let e = body.firstIndex(of: "e") {
            exponent = "e" + body[body.index(after: e)...].replacingOccurrences(of: "-", with: "−")
            body = body[..<e]
        }
        let parts = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integer = parts.first.map(String.init) ?? ""
        var grouped = ""
        for (index, character) in integer.enumerated() {
            if index > 0 && (integer.count - index) % 3 == 0 { grouped += grouping }
            grouped.append(character)
        }
        let fraction = parts.count > 1 ? "," + parts[1] : ""
        return sign + grouped + fraction + exponent
    }
}
