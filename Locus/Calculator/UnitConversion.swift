import Foundation

struct ConversionUnit: Identifiable, Equatable {
    let id: String
    let name: String
    /// value in the base unit = value × factor + offset
    let factor: Decimal
    var offset: Decimal = 0
}

enum ConversionCategory: String, CaseIterable, Identifiable {
    case currency = "Devises"
    case length = "Longueur"
    case mass = "Masse"
    case temperature = "Température"
    case volume = "Volume"
    case area = "Surface"
    case speed = "Vitesse"
    case time = "Durée"
    case data = "Données"

    var id: String { rawValue }
}

enum UnitConversion {
    private static func d(_ text: String) -> Decimal {
        Decimal(string: text, locale: CalcNumber.posix) ?? 1
    }

    static func units(for category: ConversionCategory, rates: CurrencyRates? = nil) -> [ConversionUnit] {
        func unit(_ id: String, _ name: String, _ factor: String, offset: Decimal = 0) -> ConversionUnit {
            ConversionUnit(id: id, name: name, factor: d(factor), offset: offset)
        }
        switch category {
        case .currency:
            return rates?.units ?? []
        case .length:
            return [unit("m", "Mètres", "1"), unit("km", "Kilomètres", "1000"), unit("cm", "Centimètres", "0.01"),
                    unit("mm", "Millimètres", "0.001"), unit("mi", "Miles", "1609.344"), unit("yd", "Yards", "0.9144"),
                    unit("ft", "Pieds", "0.3048"), unit("in", "Pouces", "0.0254"), unit("NM", "Milles marins", "1852")]
        case .mass:
            return [unit("kg", "Kilogrammes", "1"), unit("g", "Grammes", "0.001"), unit("mg", "Milligrammes", "0.000001"),
                    unit("t", "Tonnes", "1000"), unit("lb", "Livres", "0.45359237"), unit("oz", "Onces", "0.028349523125")]
        case .temperature:
            return [unit("°C", "Celsius", "1"),
                    ConversionUnit(id: "°F", name: "Fahrenheit", factor: Decimal(5) / Decimal(9), offset: Decimal(-160) / Decimal(9)),
                    unit("K", "Kelvin", "1", offset: d("-273.15"))]
        case .volume:
            return [unit("L", "Litres", "1"), unit("mL", "Millilitres", "0.001"), unit("cL", "Centilitres", "0.01"),
                    unit("m³", "Mètres cubes", "1000"), unit("gal", "Gallons US", "3.785411784"),
                    unit("fl oz", "Onces liquides US", "0.0295735295625"), unit("cup", "Tasses US", "0.2365882365")]
        case .area:
            return [unit("m²", "Mètres carrés", "1"), unit("km²", "Kilomètres carrés", "1000000"),
                    unit("ha", "Hectares", "10000"), unit("cm²", "Centimètres carrés", "0.0001"),
                    unit("ft²", "Pieds carrés", "0.09290304"), unit("ac", "Acres", "4046.8564224")]
        case .speed:
            return [ConversionUnit(id: "km/h", name: "Kilomètres par heure", factor: d("1000") / d("3600")),
                    unit("m/s", "Mètres par seconde", "1"), unit("mph", "Miles par heure", "0.44704"),
                    ConversionUnit(id: "kn", name: "Nœuds", factor: d("1852") / d("3600"))]
        case .time:
            return [unit("h", "Heures", "3600"), unit("min", "Minutes", "60"), unit("s", "Secondes", "1"),
                    unit("j", "Jours", "86400"), unit("sem", "Semaines", "604800")]
        case .data:
            return [unit("Go", "Gigaoctets", "1000000000"), unit("Mo", "Mégaoctets", "1000000"),
                    unit("Ko", "Kilooctets", "1000"), unit("o", "Octets", "1"), unit("To", "Téraoctets", "1000000000000")]
        }
    }

    static func convert(_ value: CalcNumber, from: ConversionUnit, to: ConversionUnit) throws -> CalcNumber {
        let base = try CalcNumber.apply(.add, CalcNumber.apply(.multiply, value, .exact(from.factor)), .exact(from.offset))
        let result = try CalcNumber.apply(.divide, CalcNumber.apply(.subtract, base, .exact(to.offset)), .exact(to.factor))
        // 32 °F must read 0 °C, not 1e-35.
        return abs(result.double) < 1e-12 ? .zero : result
    }
}

/// European Central Bank euro reference rates.
struct CurrencyRates: Codable, Equatable {
    var date: String
    /// Units of each currency for one euro, as published.
    var perEuro: [String: String]

    static let source = URL(string: "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")!

    static func parse(_ xml: String) -> CurrencyRates? {
        guard let date = matches(#"time=['"](\d{4}-\d{2}-\d{2})['"]"#, in: xml).first?.first else { return nil }
        var rates: [String: String] = [:]
        for match in matches(#"currency=['"]([A-Z]{3})['"]\s+rate=['"]([0-9.]+)['"]"#, in: xml) where match.count == 2 {
            rates[match[0]] = match[1]
        }
        return rates.isEmpty ? nil : CurrencyRates(date: date, perEuro: rates)
    }

    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).compactMap { i in
                Range(match.range(at: i), in: text).map { String(text[$0]) }
            }
        }
    }

    var units: [ConversionUnit] {
        let preferred = ["USD", "GBP", "CHF", "JPY", "CAD", "AUD", "CNY"]
        let codes = ["EUR"] + preferred.filter { perEuro[$0] != nil }
            + perEuro.keys.filter { !preferred.contains($0) }.sorted()
        let locale = Locale(identifier: "fr_FR")
        return codes.compactMap { code -> ConversionUnit? in
            let name = locale.localizedString(forCurrencyCode: code) ?? code
            if code == "EUR" { return ConversionUnit(id: code, name: name, factor: 1) }
            guard let text = perEuro[code], let rate = Decimal(string: text, locale: CalcNumber.posix), rate != 0 else { return nil }
            return ConversionUnit(id: code, name: name, factor: 1 / rate)
        }
    }
}
