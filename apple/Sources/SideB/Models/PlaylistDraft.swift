import Foundation
import SideBCore

/// Reglas del borrador de una lista, sin interfaz. Equivale a `windows/src/lib/detail/playlistDraft.ts` (FIX-389).
enum PlaylistDraft {
    static let nameLimit = 150
    static let descriptionLimit = 5_000

    static func problem(name: String, description: String) -> AppMessage? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name.count > nameLimit { return AppMessage(key: "detail.playlistCreator.nameLength") }
        if name.contains("<") || name.contains(">") { return AppMessage(key: "detail.playlistCreator.invalidCharacters") }
        if description.trimmingCharacters(in: .whitespacesAndNewlines).count > descriptionLimit {
            return AppMessage(key: "detail.playlistCreator.descriptionLength")
        }
        return nil
    }

    /// «1 h 12 min», «8 min»; `nil` si ninguna canción trae su duración.
    static func totalDuration(_ songs: [SongItemRecord]) -> String? {
        let total = songs.reduce(0) { $0 + (seconds($1.duration) ?? 0) }
        guard total > 0 else { return nil }
        let minutes = max(1, Int((Double(total) / 60).rounded()))
        return [minutes >= 60 ? "\(minutes / 60) h" : nil, minutes % 60 > 0 ? "\(minutes % 60) min" : nil]
            .compactMap { $0 }.joined(separator: " ")
    }

    static func seconds(_ raw: String?) -> Int? {
        ExperimentalLyricsRequest.durationSeconds(raw).flatMap { Int(exactly: $0) }
    }

    /// Cuatro portadas distintas arman un mosaico, como hace el proveedor; con menos, la primera ocupa el cuadrado.
    static func covers(_ songs: [SongItemRecord]) -> [String] {
        var seen = Set<String>()
        let covers = songs.compactMap(\.thumbnail).filter { !$0.isEmpty && seen.insert($0).inserted }
        return Array(covers.prefix(covers.count >= 4 ? 4 : 1))
    }

    /// Un color estable para cada nombre mientras no hay portadas.
    static func hue(for name: String) -> Double {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return 356.0 / 360 }
        var hash: UInt32 = 0
        for scalar in value.unicodeScalars { hash = hash &* 31 &+ scalar.value }
        return Double(hash % 360) / 360
    }

    /// Las canciones subidas a mano no se pueden agregar a una lista.
    static func unique(_ songs: [SongItemRecord], limit: Int = 30) -> [SongItemRecord] {
        var seen = Set<String>()
        return Array(songs.filter { !$0.videoId.isEmpty && !$0.isUpload && seen.insert($0.videoId).inserted }.prefix(limit))
    }
}
