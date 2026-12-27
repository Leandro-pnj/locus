import Foundation
import XCTest
@testable import LocusCore

final class CalculatorTests: XCTestCase {
    private let g = CalcDisplay.grouping

    /// "0"–"9" digits, + - * / ^ ( ) = % , as keys; n = ±, c = C, a = AC, < = ⌫.
    @discardableResult
    private func press(_ keys: String, on model: inout CalculatorModel) -> Int {
        let map: [Character: CalcKey] = [
            "+": .operation(.add), "-": .operation(.subtract), "*": .operation(.multiply),
            "/": .operation(.divide), "^": .operation(.power), "(": .openParen, ")": .closeParen,
            "=": .equals, "%": .percent, ",": .decimal, "n": .toggleSign, "c": .clear,
            "a": .allClear, "<": .backspace,
        ]
        var reveals = 0
        for c in keys {
            guard let key = c.wholeNumberValue.map(CalcKey.digit) ?? map[c] else {
                XCTFail("unknown key \(c)")
                continue
            }
            if model.press(key)?.isSecret == true { reveals += 1 }
        }
        return reveals
    }

    private func shown(_ keys: String) -> String {
        var model = CalculatorModel()
        press(keys, on: &model)
        return model.primaryText
    }

    func testPriorityAndParentheses() {
        XCTAssertEqual(shown("2+3*4="), "14")
        XCTAssertEqual(shown("10-4-3="), "3")
        XCTAssertEqual(shown("100/4/5="), "5")
        XCTAssertEqual(shown("(2+3)*4="), "20")
        XCTAssertEqual(shown("2(3+1)="), "8")
        XCTAssertEqual(shown("2^10="), "1\(g)024")
        XCTAssertEqual(shown("(2+3="), "5", "missing parenthesis closes at the end")
    }

    func testDecimalPrecision() {
        XCTAssertEqual(shown("0,1+0,2="), "0,3")
        XCTAssertEqual(shown("1/3*3="), "1")
        XCTAssertEqual(shown("1,1*1,1="), "1,21")
        XCTAssertEqual(shown("2/3="), "0,666666666666667")
        XCTAssertEqual(shown("1000000*1000000="), "1\(g)000\(g)000\(g)000\(g)000".replacingOccurrences(of: "\(g)000\(g)000\(g)000\(g)000", with: "\(g)000\(g)000\(g)000\(g)000"))
        XCTAssertEqual(shown("999999999999999*999999999999999="), "1e30")
    }

    func testNegativeNumbers() {
        XCTAssertEqual(shown("5n+3="), "−2")
        XCTAssertEqual(shown("3*-2="), "−6")
        XCTAssertEqual(shown("-4+1="), "−3")
        XCTAssertEqual(shown("5nn="), "5")
        XCTAssertEqual(shown("7*(2)n="), "−14")
    }

    func testPercent() {
        XCTAssertEqual(shown("200+10%="), "220")
        XCTAssertEqual(shown("200*10%="), "20")
        XCTAssertEqual(shown("50%="), "0,5")
        XCTAssertEqual(shown("100-25%="), "75")
    }

    func testErrorsAndRecovery() {
        var model = CalculatorModel()
        press("1/0=", on: &model)
        XCTAssertEqual(model.error, .divisionByZero)
        press("7", on: &model)
        XCTAssertEqual(model.primaryText, "7")

        press("a1/0=<", on: &model)
        XCTAssertEqual(model.primaryText, "1 ÷ 0")

        press("a4n", on: &model)
        model.press(.function(.sqrt))
        press("=", on: &model)
        XCTAssertEqual(model.error, .undefined)
    }

    func testRepeatEqualsAndChaining() {
        XCTAssertEqual(shown("2+3=="), "8")
        XCTAssertEqual(shown("2+3==="), "11")
        XCTAssertEqual(shown("2+3=*4="), "20")
        XCTAssertEqual(shown("2+3=7"), "7")
    }

    func testEditing() {
        XCTAssertEqual(shown("12<"), "1")
        XCTAssertEqual(shown("5+3c"), "5 + ")
        XCTAssertEqual(shown("5+3a"), "0")
        XCTAssertEqual(shown("5+-"), "5 − ")
        XCTAssertEqual(shown("5*-"), "5 × −")
        XCTAssertEqual(shown("5*-+"), "5 + ")
        XCTAssertEqual(shown("1,,5"), "1,5")
        XCTAssertEqual(shown("007"), "7")
        XCTAssertEqual(shown("1234567"), "1\(g)234\(g)567")
    }

    func testScientificKeys() {
        var model = CalculatorModel()
        model.angle = .degrees
        press("30", on: &model)
        model.press(.function(.sin))
        press("=", on: &model)
        XCTAssertEqual(model.primaryText, "0,5")

        press("9", on: &model)
        model.press(.function(.sqrt))
        XCTAssertEqual(model.secondaryText, "3")

        press("a", on: &model)
        model.press(.function(.ln))
        model.press(.constant(.e))
        press("=", on: &model)
        XCTAssertEqual(model.primaryText, "1")

        press("5", on: &model)
        model.press(.postfix(.factorial))
        press("=", on: &model)
        XCTAssertEqual(model.primaryText, "120")

        press("27", on: &model)
        model.press(.operation(.root))
        press("3=", on: &model)
        XCTAssertEqual(model.primaryText, "3")

        press("2", on: &model)
        model.press(.exponent)
        press("3=", on: &model)
        XCTAssertEqual(model.primaryText, "2\(g)000")

        press("a5", on: &model)
        model.press(.memoryAdd)
        press("a", on: &model)
        model.press(.memoryRecall)
        press("*2=", on: &model)
        XCTAssertEqual(model.primaryText, "10")
    }

    func testRevealOnOnePlusOne() {
        var model = CalculatorModel()
        XCTAssertEqual(press("1+1=", on: &model), 1)
        XCTAssertEqual(model.primaryText, "2")
        XCTAssertEqual(press("1+1=", on: &model), 1, "works again after a result")
        XCTAssertEqual(press("a1+1=", on: &model), 1)
        XCTAssertEqual(press("=", on: &model), 0, "repeating = never reveals")
    }

    func testNoAccidentalReveal() {
        let others = ["2+2=", "1+2=", "2+1=", "11+1=", "1+11=", "1+1+0=", "1*1=", "2-1+1=", "1,+1=",
                      "1+1,=", "(1+1)=", "1+1%=", "1+1n=", "0+1==", "3-2=+1=", "1=+1=", "12<+1="]
        for keys in others {
            var model = CalculatorModel()
            XCTAssertEqual(press(keys, on: &model), 0, keys)
        }
        var model = CalculatorModel()
        model.press(.insert(.exact(1)))
        XCTAssertEqual(press("+1=", on: &model), 0, "a pasted 1 is not a typed 1")
    }

    func testFrenchFormatting() {
        XCTAssertEqual(CalcDisplay.number("1234567.5"), "1\(g)234\(g)567,5")
        XCTAssertEqual(CalcDisplay.number("-5"), "−5")
        XCTAssertEqual(CalcDisplay.number("1e-12"), "1e−12")
        XCTAssertEqual(CalcDisplay.number("12."), "12,")
    }

    func testNotes() {
        let text = "loyer = 800\nloyer × 12 =\nbonjour\n1 000 + 2,5\n3 x 4\n42\n√16 + 2π × 0"
        XCTAssertEqual(NotesEvaluator.results(for: text),
                       ["800", "9\(g)600", nil, "1\(g)002,5", "12", nil, "4"])
    }

    func testConversions() throws {
        func convert(_ value: String, _ category: ConversionCategory, _ from: String, _ to: String,
                     rates: CurrencyRates? = nil) throws -> String {
            let units = UnitConversion.units(for: category, rates: rates)
            let source = try XCTUnwrap(units.first { $0.id == from })
            let target = try XCTUnwrap(units.first { $0.id == to })
            return try UnitConversion.convert(XCTUnwrap(CalcNumber(text: value)), from: source, to: target).text
        }
        XCTAssertEqual(try convert("1", .length, "in", "cm"), "2.54")
        XCTAssertEqual(try convert("100", .temperature, "°C", "°F"), "212")
        XCTAssertEqual(try convert("32", .temperature, "°F", "°C"), "0")
        XCTAssertEqual(try convert("36", .speed, "km/h", "m/s"), "10")

        let xml = """
        <Cube><Cube time='2026-12-24'><Cube currency='USD' rate='1.25'/><Cube currency='GBP' rate='0.8'/></Cube></Cube>
        """
        let rates = try XCTUnwrap(CurrencyRates.parse(xml))
        XCTAssertEqual(rates.date, "2026-12-24")
        XCTAssertEqual(try convert("10", .currency, "EUR", "USD", rates: rates), "12.5")
        XCTAssertNil(CurrencyRates.parse("<html></html>"))
    }
}
