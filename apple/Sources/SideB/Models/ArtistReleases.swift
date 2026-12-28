import Foundation
import SideBCore

/// Orden de la página «Ver todo» de un artista. Equivale a `windows/src/lib/detail/releases.ts` (FIX-388).
enum ArtistReleases {
    enum Order: String, CaseIterable, Identifiable {
        case newest, oldest, name
        var id: String { rawValue }
        var title: String {
            switch self {
            case .newest: L10n.text("detail.releases.newest")
            case .oldest: L10n.text("detail.releases.oldest")
            case .name: L10n.text("detail.releases.name")
            }
        }
    }

    /// Los catálogos de lanzamientos se piden como `MPAD` + el identificador del canal.
    static func artistId(catalog browseId: String) -> String? {
        guard browseId.hasPrefix("MPADUC") else { return nil }
        return String(browseId.dropFirst(4))
    }

    /// El proveedor escribe «Album • 2008»: el año es un dato del renglón y nunca se saca del título.
    static func year(of card: BrowseCardRecord) -> Int? {
        (card.subtitle ?? "").components(separatedBy: CharacterSet(charactersIn: "•·"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .last { $0.count == 4 && ($0.hasPrefix("19") || $0.hasPrefix("20")) && $0.allSatisfy(\.isNumber) }
            .flatMap { Int($0) }
    }

    /// Ordenar por año sólo tiene sentido si el proveedor lo manda para al menos la mitad.
    static func canOrder(_ cards: [BrowseCardRecord]) -> Bool {
        cards.count > 1 && cards.filter { year(of: $0) != nil }.count * 2 >= cards.count
    }

    /// Los empates conservan el orden del proveedor y los que no traen año van siempre al final.
    static func ordered(_ cards: [BrowseCardRecord], by order: Order) -> [BrowseCardRecord] {
        let entries = cards.enumerated().map { (index: $0.offset, card: $0.element, year: year(of: $0.element)) }
        return entries.sorted { left, right in
            switch order {
            case .name:
                let result = left.card.title.localizedStandardCompare(right.card.title)
                return result == .orderedSame ? left.index < right.index : result == .orderedAscending
            case .newest, .oldest:
                guard let first = left.year, let second = right.year else {
                    if (left.year == nil) == (right.year == nil) { return left.index < right.index }
                    return left.year != nil
                }
                if first == second { return left.index < right.index }
                return order == .newest ? first > second : first < second
            }
        }.map(\.card)
    }
}

/// Nombres de los artistas ya abiertos, para encabezar su página «Ver todo»: el catálogo sólo trae los lanzamientos.
@MainActor enum ArtistNameDirectory {
    private static var names: [String: String] = [:]

    static func remember(_ name: String, for channelId: String) {
        guard !channelId.isEmpty, !name.isEmpty else { return }
        if names.count > 500 { names.removeAll(keepingCapacity: true) }
        names[channelId] = name
    }

    static func name(for channelId: String) -> String? { names[channelId] }
}
