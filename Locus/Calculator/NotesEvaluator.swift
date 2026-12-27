import Foundation

struct CalcNote: Codable, Identifiable, Equatable {
    var id = UUID()
    var text = ""
    var updated = Date()

    var title: String {
        text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? "Nouvelle note"
    }
}

/// Typed maths notes: each line is evaluated; "loyer = 800" defines a variable for the lines below.
enum NotesEvaluator {
    private static let functions: [String: CalcFunction] = [
        "sin": .sin, "cos": .cos, "tan": .tan, "ln": .ln, "log": .log,
        "exp": .exp, "sqrt": .sqrt, "racine": .sqrt,
    ]

    static func results(for text: String, angle: AngleUnit = .radians) -> [String?] {
        var variables: [String: CalcNumber] = [:]
        return text.components(separatedBy: "\n").map { line in
            evaluate(line, variables: &variables, angle: angle)
        }
    }

    private static func evaluate(_ line: String, variables: inout [String: CalcNumber], angle: AngleUnit) -> String? {
        var expression = line.trimmingCharacters(in: .whitespaces)
        var name: String?
        let sides = expression.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let asksResult = sides.count == 2 && sides[1].isEmpty
        if sides.count == 2 {
            if asksResult {
                expression = sides[0]
            } else if isName(sides[0]) {
                name = sides[0].lowercased()
                expression = sides[1]
            } else {
                return nil
            }
        }
        guard let tokens = tokenize(expression, variables: variables), !tokens.isEmpty,
              let value = try? CalcEvaluator.evaluate(tokens, angle: angle) else { return nil }
        if let name { variables[name] = value }
        // A lone number is just text, not a calculation.
        guard name != nil || asksResult || tokens.count > 1 else { return nil }
        return CalcDisplay.number(value.text)
    }

    private static func isName(_ text: String) -> Bool {
        let name = text.lowercased()
        return !name.isEmpty && name.allSatisfy { $0.isLetter || $0 == "_" }
            && !["x", "e", "pi", "π"].contains(name) && functions[name] == nil
    }

    private static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }

    static func tokenize(_ text: String, variables: [String: CalcNumber] = [:]) -> [CalcToken]? {
        let characters = Array(text.lowercased())
        var tokens: [CalcToken] = []
        var i = 0
        while i < characters.count {
            let c = characters[i]
            if c.isWhitespace { i += 1; continue }
            if isDigit(c) {
                tokens.append(.number(readNumber(characters, &i)))
                continue
            }
            if c.isLetter && c != "π" {
                var word = ""
                while i < characters.count, characters[i].isLetter || characters[i] == "_" {
                    word.append(characters[i])
                    i += 1
                }
                if word == "x", tokens.last?.endsValue == true {
                    tokens.append(.op(.multiply))
                } else if let value = variables[word] {
                    tokens.append(.number(value.text))
                } else if word == "pi" {
                    tokens.append(.constant(.pi))
                } else if word == "e" {
                    tokens.append(.constant(.e))
                } else if let function = functions[word] {
                    tokens.append(.function(function))
                } else {
                    return nil
                }
                continue
            }
            switch c {
            case "+": tokens.append(.op(.add))
            case "-", "−", "–": tokens.append(.op(.subtract))
            case "*", "×": tokens.append(.op(.multiply))
            case "/", "÷", ":": tokens.append(.op(.divide))
            case "^": tokens.append(.op(.power))
            case "(": tokens.append(.open)
            case ")": tokens.append(.close)
            case "%": tokens.append(.postfix(.percent))
            case "!": tokens.append(.postfix(.factorial))
            case "²": tokens.append(.postfix(.square))
            case "³": tokens.append(.postfix(.cube))
            case "√": tokens.append(.function(.sqrt))
            case "π": tokens.append(.constant(.pi))
            default: return nil
            }
            i += 1
        }
        return tokens
    }

    /// Accepts "1 000,50" as well as "1000.5".
    private static func readNumber(_ characters: [Character], _ i: inout Int) -> String {
        var number = ""
        while i < characters.count {
            let c = characters[i]
            if isDigit(c) {
                number.append(c)
            } else if c == "," || c == ".", !number.contains("."), i + 1 < characters.count, isDigit(characters[i + 1]) {
                number.append(".")
            } else if !(c.isWhitespace && !number.contains(".") && isThousandsGroup(characters, after: i)) {
                break
            }
            i += 1
        }
        return number
    }

    private static func isThousandsGroup(_ characters: [Character], after i: Int) -> Bool {
        guard i + 3 < characters.count, characters[(i + 1)...(i + 3)].allSatisfy(isDigit) else { return false }
        return i + 4 >= characters.count || !isDigit(characters[i + 4])
    }
}
