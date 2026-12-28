import SwiftUI
import SideBCore

/// Datos de una lista que ya existe; las nuevas se arman en `PlaylistCreatorSheet`.
struct PlaylistEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let core: SideBCore
    let playlist: PlaylistDetailRecord
    let onSaved: (String) -> Void

    @State private var name: String
    @State private var description: String
    @State private var privacy: String
    @State private var isSaving = false
    @State private var errorMessage: AppMessage?

    init(core: SideBCore, playlist: PlaylistDetailRecord, onSaved: @escaping (String) -> Void) {
        self.core = core
        self.playlist = playlist
        self.onSaved = onSaved
        _name = State(initialValue: playlist.title)
        _description = State(initialValue: playlist.description ?? "")
        _privacy = State(initialValue: playlist.privacy ?? "PRIVATE")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.text("detail.playlistEditor.editTitle"))
                .font(.title2.bold())

            PlaylistFields(name: $name, description: $description, privacy: $privacy)
                .disabled(isSaving)

            if let errorMessage {
                Text(errorMessage.text)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button(L10n.text("common.cancel")) { dismiss() }
                    .disabled(isSaving)
                Button(L10n.text("common.save")) {
                    Task { await save() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 560)
    }

    private func save() async {
        guard !isSaving else { return }
        errorMessage = PlaylistDraft.problem(name: name, description: description)
        guard errorMessage == nil else { return }
        isSaving = true
        do {
            try await core.editPlaylistDetails(
                playlistId: playlist.id,
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                description: description,
                privacy: privacy
            )
            NotificationCenter.default.post(name: .sideBPlaylistsChanged, object: nil)
            onSaved(playlist.id)
            dismiss()
        } catch {
            errorMessage = AppMessage(verbatim: error.localizedDescription)
        }
        isSaving = false
    }
}
