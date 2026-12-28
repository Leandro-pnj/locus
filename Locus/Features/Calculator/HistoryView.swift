import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: CalculatorStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if store.history.isEmpty {
                    ContentUnavailableView("Aucun historique", systemImage: "list.bullet.rectangle",
                                           description: Text("Vos calculs apparaîtront ici."))
                } else {
                    List {
                        ForEach(store.history) { entry in
                            Button {
                                if let value = CalcNumber(text: entry.value) { store.press(.insert(value)) }
                                dismiss()
                            } label: {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(entry.expression)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Text(CalcDisplay.number(entry.value))
                                        .font(.system(size: 26, weight: .medium, design: .rounded))
                                        .foregroundStyle(.primary)
                                }
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                        }
                        .onDelete { store.deleteHistory(at: $0) }
                    }
                }
            }
            .navigationTitle("Historique")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button("Effacer", role: .destructive) { store.clearHistory() }
                        .disabled(store.history.isEmpty)
                }
            }
        }
    }
}
