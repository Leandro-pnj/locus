import SwiftUI

/// Typed maths notes: one calculation per line, with named values.
struct NotesView: View {
    var angle: AngleUnit

    @State private var notes = NotesView.load()
    @State private var editing: CalcNote?

    private static let key = "calculator.notes"

    private static func load() -> [CalcNote] {
        UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([CalcNote].self, from: $0) } ?? []
    }

    private func save() {
        if let data = try? JSONEncoder().encode(notes) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    var body: some View {
        VStack(spacing: 10) {
            if notes.isEmpty {
                ContentUnavailableView("Aucune note", systemImage: "note.text",
                                       description: Text("Une ligne par calcul. « loyer = 800 » définit une valeur réutilisable."))
            } else {
                List {
                    ForEach(notes) { note in
                        Button {
                            editing = note
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(note.title).font(.headline).lineLimit(1)
                                Text(note.updated.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .foregroundStyle(CalcTheme.ink)
                        }
                        .listRowBackground(CalcTheme.digit)
                    }
                    .onDelete {
                        notes.remove(atOffsets: $0)
                        save()
                    }
                }
                .scrollContentBackground(.hidden)
            }
            Button {
                editing = CalcNote()
            } label: {
                Label("Nouvelle note", systemImage: "square.and.pencil")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("new-note")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(item: $editing) { note in
            NoteEditor(note: note, angle: angle) { saved in
                notes.removeAll { $0.id == saved.id }
                if !saved.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { notes.insert(saved, at: 0) }
                save()
            }
        }
    }
}

private struct NoteEditor: View {
    let angle: AngleUnit
    let onSave: (CalcNote) -> Void

    @State private var note: CalcNote
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    init(note: CalcNote, angle: AngleUnit, onSave: @escaping (CalcNote) -> Void) {
        _note = State(initialValue: note)
        self.angle = angle
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextEditor(text: $note.text)
                    .font(.system(size: 18, design: .rounded))
                    .focused($focused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 8)
                    .accessibilityIdentifier("note-editor")
                Divider()
                results
            }
            .navigationTitle("Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        note.updated = Date()
                        onSave(note)
                        dismiss()
                    }
                }
            }
            .onAppear { focused = true }
        }
        .interactiveDismissDisabled()
    }

    private var results: some View {
        let values = NotesEvaluator.results(for: note.text, angle: angle)
        let lines = note.text.components(separatedBy: "\n")
        return ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines.indices, id: \.self) { index in
                    if let value = values[index] {
                        HStack {
                            Text(lines[index]).foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                            Text(value)
                                .font(.system(.body, design: .rounded).weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 200)
    }
}
