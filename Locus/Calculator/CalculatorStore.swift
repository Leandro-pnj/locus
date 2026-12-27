import Combine
import Foundation

struct HistoryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var expression: String
    var value: String
    var date = Date()
}

/// State shared by the calculator screens; history and rates survive relaunches.
@MainActor
final class CalculatorStore: ObservableObject {
    @Published private(set) var model = CalculatorModel()
    @Published private(set) var history: [HistoryEntry] = []
    @Published private(set) var rates: CurrencyRates?
    @Published private(set) var ratesUnavailable = false
    /// Counts key presses: drives haptics and cancels a pending reveal.
    @Published private(set) var pressCount = 0

    private let defaults: UserDefaults
    private var lastRatesFetch: Date?
    private static let historyKey = "calculator.history"
    private static let ratesKey = "calculator.rates"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        history = Self.load([HistoryEntry].self, key: Self.historyKey, from: defaults) ?? []
        rates = Self.load(CurrencyRates.self, key: Self.ratesKey, from: defaults)
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    /// Returns true when the reveal sequence was just completed.
    @discardableResult
    func press(_ key: CalcKey) -> Bool {
        pressCount += 1
        guard let evaluation = model.press(key) else { return false }
        history.insert(HistoryEntry(expression: evaluation.expression, value: evaluation.value.text), at: 0)
        if history.count > 200 { history.removeLast(history.count - 200) }
        save(history, key: Self.historyKey)
        return evaluation.isSecret
    }

    func toggleAngle() {
        model.angle = model.angle == .radians ? .degrees : .radians
    }

    /// Blank display; memory and angle unit are kept.
    func clearDisplay() {
        model.clearAll()
    }

    func deleteHistory(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) { history.remove(at: index) }
        save(history, key: Self.historyKey)
    }

    func clearHistory() {
        history = []
        save(history, key: Self.historyKey)
    }

    func refreshRates() async {
        if let lastRatesFetch, Date().timeIntervalSince(lastRatesFetch) < 3600 { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: CurrencyRates.source)
            guard let parsed = String(data: data, encoding: .utf8).flatMap(CurrencyRates.parse) else {
                ratesUnavailable = rates == nil
                return
            }
            rates = parsed
            ratesUnavailable = false
            lastRatesFetch = Date()
            save(parsed, key: Self.ratesKey)
        } catch {
            ratesUnavailable = rates == nil
        }
    }
}
