import SwiftUI
import UIKit

/// Visible indicator and controls while a track is being recorded.
struct RecordingBanner: View {
    var glass = true

    @EnvironmentObject private var recorder: LocationRecorder
    @State private var askName = false
    @State private var name = ""

    private var title: String {
        if recorder.phase == .paused { return "En pause" }
        switch recorder.signal {
        case .waiting: return "En attente du GPS…"
        case .good: return "Enregistrement"
        case .weak: return "Signal GPS faible"
        case .lost: return "Signal GPS perdu"
        }
    }

    private var color: Color {
        if recorder.phase == .paused { return LocusTheme.statusWarn }
        return recorder.signal == .good ? LocusTheme.statusBad : LocusTheme.statusWarn
    }

    var body: some View {
        if recorder.phase != .idle || recorder.message != nil {
            if glass {
                card
                    .padding(12)
                    .locusGlass(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                card
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            if recorder.phase != .idle {
                HStack(spacing: 8) {
                    Image(systemName: recorder.phase == .paused ? "pause.circle.fill" : "record.circle.fill")
                        .foregroundStyle(color)
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("\(RouteFormat.duration(recorder.core.duration(at: context.date)))  \(RouteFormat.distance(recorder.core.distance))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 10) {
                    if recorder.phase == .recording {
                        pill("Pause", "pause.fill") { recorder.pause() }
                    } else {
                        pill("Reprendre", "play.fill") { recorder.resume() }
                    }
                    pill("Arrêter", "stop.fill") {
                        recorder.pause()
                        let started = recorder.core.startedAt ?? Date()
                        name = "Trajet du \(started.formatted(date: .abbreviated, time: .shortened))"
                        askName = true
                    }
                }
            }
            if let message = recorder.message {
                HStack(alignment: .top) {
                    Text(message)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button {
                        recorder.message = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Fermer le message")
                }
                if recorder.needsSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Ouvrir les Réglages", destination: url)
                        .font(.caption.weight(.semibold))
                }
            }
        }
        .alert("Sauvegarder l’itinéraire", isPresented: $askName) {
            TextField("Nom", text: $name)
            Button("Sauvegarder") { recorder.finish(name: name) }
            Button("Abandonner le trajet", role: .destructive) { recorder.discard() }
            Button("Annuler", role: .cancel) {}
        }
    }

    private func pill(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color.primary.opacity(0.1)))
                .contentShape(Capsule())
        }
        // Borderless styles keep each button separately tappable inside a List row.
        .buttonStyle(.borderless)
    }
}

/// Shown while a saved route is being replayed.
struct ReplayBanner: View {
    @EnvironmentObject private var session: SpoofSession

    var body: some View {
        if let replay = session.replay {
            HStack(spacing: 10) {
                Image(systemName: "play.circle.fill")
                    .foregroundStyle(LocusTheme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(replay.routeName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    ProgressView(value: replay.progress)
                        .tint(LocusTheme.accent)
                }
                Button("Arrêter le rejeu") { session.cancelRoute() }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
                    .foregroundStyle(LocusTheme.danger)
            }
            .padding(12)
            .locusGlass(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}
