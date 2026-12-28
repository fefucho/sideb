import Foundation
import Observation
import SideBCore

/// Estado de una lista nueva. Crear y agregar son pasos separados: si falla una canción la lista ya existe, y
/// reintentar agrega sólo lo que falta.
@MainActor @Observable
final class PlaylistCreatorModel {
    enum Source: String, CaseIterable, Identifiable {
        case playing, recent, liked
        var id: String { rawValue }
        var title: String {
            switch self {
            case .playing: L10n.text("detail.playlistCreator.playing")
            case .recent: L10n.text("detail.playlistCreator.recent")
            case .liked: L10n.text("detail.playlistCreator.liked")
            }
        }
    }

    /// Operaciones de la cuenta; las pruebas las reemplazan.
    struct Client {
        var create: @MainActor (_ name: String, _ description: String, _ privacy: String) async throws -> String
        var add: @MainActor (_ playlistId: String, _ videoId: String) async throws -> Void
        var search: @MainActor (_ query: String) async throws -> [SongItemRecord]
        var songs: @MainActor (_ source: Source) async throws -> [SongItemRecord]
    }

    var name = ""
    var description = ""
    var privacy = "PRIVATE"
    var query = ""
    var source: Source
    let sources: [Source]
    private(set) var chosen: [SongItemRecord]
    private(set) var found: [SongItemRecord] = []
    private(set) var isSearching = false
    private(set) var searchFailed = false
    private(set) var isLoadingSource = false
    private(set) var isSaving = false
    private(set) var progress = 0
    private(set) var errorMessage: AppMessage?
    /// La lista ya existe y estas canciones todavía no entraron.
    private(set) var missing: [SongItemRecord] = []
    private(set) var createdId: String?

    @ObservationIgnored private let client: Client
    @ObservationIgnored private let initialSongs: Int
    private var suggestions: [Source: [SongItemRecord]] = [:]

    init(client: Client, song: SongItemRecord? = nil, hasPlaybackQueue: Bool) {
        self.client = client
        chosen = song.map { [$0] } ?? []
        initialSongs = song == nil ? 0 : 1
        sources = hasPlaybackQueue ? Source.allCases : [.recent, .liked]
        source = hasPlaybackQueue ? .playing : .recent
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var offered: [SongItemRecord] { trimmedQuery.isEmpty ? suggestions[source] ?? [] : found }
    var facts: String {
        [chosen.isEmpty ? L10n.text("detail.playlistCreator.noSongs") : L10n.songCount(chosen.count), PlaylistDraft.totalDuration(chosen)]
            .compactMap { $0 }.joined(separator: " · ")
    }
    /// Escape no descarta lo que ya se armó; Cancelar siempre.
    var isUntouched: Bool {
        trimmedName.isEmpty && createdId == nil && chosen.count == initialSongs
            && description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func contains(_ song: SongItemRecord) -> Bool { chosen.contains { $0.videoId == song.videoId } }

    func toggle(_ song: SongItemRecord) {
        guard !isSaving else { return }
        if contains(song) { chosen.removeAll { $0.videoId == song.videoId } } else { chosen.append(song) }
    }

    func loadSource() async {
        let requested = source
        guard suggestions[requested] == nil else { isLoadingSource = false; return }
        isLoadingSource = true
        let songs = try? await client.songs(requested)
        if let songs { suggestions[requested] = PlaylistDraft.unique(songs) }
        // Un cambio de pestaña ya puso en marcha otra carga: el indicador es de ella.
        if requested == source, !Task.isCancelled { isLoadingSource = false }
    }

    /// Se llama con cada texto nuevo; la tarea anterior llega cancelada y no pisa el resultado.
    func search() async {
        let text = trimmedQuery
        searchFailed = false
        guard !text.isEmpty else { found = []; isSearching = false; return }
        isSearching = true
        do {
            try await Task.sleep(for: .milliseconds(320))
            let songs = try await client.search(text)
            guard !Task.isCancelled, text == trimmedQuery else { return }
            found = PlaylistDraft.unique(songs)
        } catch {
            guard !Task.isCancelled, text == trimmedQuery else { return }
            found = []
            searchFailed = true
        }
        isSearching = false
    }

    /// Crea la lista (una sola vez) y agrega las canciones. Verdadero cuando no quedó nada pendiente.
    func save() async -> Bool {
        guard !isSaving else { return false }
        errorMessage = PlaylistDraft.problem(name: name, description: description)
        guard errorMessage == nil else { return false }
        isSaving = true
        progress = 0
        defer { isSaving = false }
        let pending = createdId == nil ? chosen : missing
        let id: String
        do {
            if let createdId {
                id = createdId
            } else {
                id = try await client.create(trimmedName, description.trimmingCharacters(in: .whitespacesAndNewlines), privacy)
                createdId = id
            }
        } catch {
            errorMessage = AppMessage(verbatim: error.localizedDescription)
            return false
        }
        var failed: [SongItemRecord] = []
        for song in pending {
            do { try await client.add(id, song.videoId) } catch { failed.append(song) }
            progress += 1
        }
        missing = failed
        return failed.isEmpty
    }
}
