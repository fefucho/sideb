import SideBCore

/// Páginas de una playlist que se pidieron salteadas, porque alguien bajó hasta ahí sin pasar por lo del medio.
///
/// Se ubican por la posición que les da YouTube, que también cuenta las canciones no disponibles. Por eso son
/// provisorias: sirven para mostrar y elegir, y se descartan cuando está la lista completa.
struct PlaylistAheadPages: Equatable {
    struct Page: Equatable {
        var start: Int
        var next: Int
        var items: [SongItemRecord]

        /// Saca lo que ya está antes de `row`. Las filas cuentan canciones no disponibles que no vienen en `items`, así que
        /// el corte se busca por la última canción que ya se ve, y sólo sin ella se calcula.
        mutating func skip(to row: Int, last: SongItemRecord?) {
            let limit = min(row - start, items.count), missing = next - start - items.count
            let first = max(0, limit - max(0, missing) - 1)
            let repeated = last.flatMap { song in items[first..<max(first, limit)].lastIndex { $0.videoId == song.videoId } }
            items.removeFirst(repeated.map { $0 + 1 } ?? limit)
            start = row
        }

        /// Saca lo que ya está desde `row`.
        mutating func stop(at row: Int, first song: SongItemRecord?) {
            let expected = min(row - start, items.count), missing = next - start - items.count
            let earliest = max(0, expected - max(0, missing))
            let repeated = song.flatMap { song in items[earliest..<min(items.count, expected + 1)].firstIndex { $0.videoId == song.videoId } }
            items.removeLast(items.count - (repeated ?? min(expected, max(0, items.count - (next - row)))))
            next = row
        }
    }

    private(set) var pages: [Page] = []
    var isEmpty: Bool { pages.isEmpty }

    mutating func removeAll() { pages.removeAll() }

    /// `next` es donde empieza lo que sigue; sin él, la página llega hasta el final de la lista.
    mutating func insert(start: Int, next: Int, items: [SongItemRecord]) {
        guard next > start, !items.isEmpty else { return }
        var page = Page(start: start, next: next, items: items)
        if let previous = pages.last(where: { $0.start <= page.start }), previous.next > page.start {
            guard previous.next < page.next else { return }
            page.skip(to: previous.next, last: previous.items.last)
        }
        if let following = pages.first(where: { $0.start > page.start }), following.start < page.next {
            page.stop(at: following.start, first: following.items.first)
        }
        // Un hueco donde sólo había canciones no disponibles queda cubierto igual: si no, se volvería a pedir sin fin.
        pages.append(page)
        pages.sort { $0.start < $1.start }
    }

    private enum Piece {
        case loaded(Page)
        case gap(Range<Int>)
        var count: Int {
            switch self {
            case .loaded(let page): page.items.count
            case .gap(let rows): rows.count
            }
        }
    }

    /// Lo que sigue a las canciones cargadas desde el principio, que llegan hasta la fila `row` de YouTube.
    private func pieces(after row: Int, total: Int, last: SongItemRecord?) -> [Piece] {
        var cursor = row
        var pieces: [Piece] = []
        for var page in pages where page.next > cursor && page.start < total {
            if page.start > cursor { pieces.append(.gap(cursor..<page.start)) }
            if page.start < cursor { page.skip(to: cursor, last: last) }
            if !page.items.isEmpty { pieces.append(.loaded(page)) }
            cursor = page.next
        }
        if cursor < total { pieces.append(.gap(cursor..<total)) }
        return pieces
    }

    func tail(after row: Int, total: Int, last: SongItemRecord? = nil) -> [TrackTableSpan] {
        pieces(after: row, total: total, last: last).map {
            switch $0 {
            case .loaded(let page): .loaded(page.items)
            case .gap(let rows): .pending(rows.count)
            }
        }
    }

    enum Location: Equatable {
        /// La página donde está la canción y su lugar dentro de ella.
        case loaded(page: [SongItemRecord], index: Int)
        /// Fila de YouTube que falta y el hueco al que pertenece.
        case missing(row: Int, gap: Range<Int>)
    }

    /// Qué hay en una posición contada desde el final de lo ya cargado.
    func location(at offset: Int, after row: Int, total: Int, last: SongItemRecord? = nil) -> Location? {
        var offset = offset
        for piece in pieces(after: row, total: total, last: last) {
            if offset >= piece.count { offset -= piece.count; continue }
            switch piece {
            case .loaded(let page): return .loaded(page: page.items, index: offset)
            case .gap(let rows): return .missing(row: rows.lowerBound + offset, gap: rows)
            }
        }
        return nil
    }
}
