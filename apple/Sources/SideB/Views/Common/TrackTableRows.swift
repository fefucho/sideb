import SideBCore

/// Un tramo de canciones: las que ya llegaron o el lugar de las que faltan.
public enum TrackTableSpan: Sendable, Equatable {
    case loaded([SongItemRecord])
    case pending(Int)

    var count: Int {
        switch self {
        case .loaded(let tracks): tracks.count
        case .pending(let count): count
        }
    }
}

enum TableRowItem: Equatable {
    case header(title: String, sectionIndex: Int)
    case track(track: SongItemRecord, overallIndex: Int, sectionIndex: Int, itemIndex: Int)
    /// La lista sabe que ahí hay una canción, pero todavía no la pidió.
    case placeholder(overallIndex: Int)
    case footer
    case scrollingHeader
    case columnLabels

    var overallIndex: Int? {
        switch self {
        case .track(_, let index, _, _), .placeholder(let index): index
        case .header, .footer, .scrollingHeader, .columnLabels: nil
        }
    }
}

/// Las filas de la tabla, calculadas al pedirlas. Una playlist de miles de canciones no arma miles de filas cada vez que
/// SwiftUI vuelve a evaluar la pantalla, y comparar dos versiones con la misma lista no recorre ninguna canción.
struct TrackTableRows: RandomAccessCollection, Equatable {
    private struct Group: Equatable {
        let title: String?
        let spans: [TrackTableSpan]
        let firstRow: Int
        let firstIndex: Int
        let songs: Int

        var hasHeader: Bool { title != nil }
        var endRow: Int { firstRow + (hasHeader ? 1 : 0) + songs }
    }

    private let leading: [TableRowItem]
    private let groups: [Group]
    private let hasFooter: Bool
    /// Canciones de la lista, incluidas las que todavía no se cargaron.
    let songCount: Int
    /// Canciones cargadas sin huecos desde el principio.
    let contiguousCount: Int
    let endIndex: Int
    var startIndex: Int { 0 }

    init(sections: [TrackTableSection], hasFooter: Bool, hasScrollingHeader: Bool, hasColumnLabels: Bool) {
        leading = (hasScrollingHeader ? [.scrollingHeader] : []) + (hasColumnLabels ? [.columnLabels] : [])
        var row = leading.count, index = 0, contiguous = 0, hasGap = false
        groups = sections.map { section in
            let spans = ([.loaded(section.tracks)] + section.tail).filter { $0.count > 0 }
            for span in spans where !hasGap {
                if case .loaded(let tracks) = span { contiguous += tracks.count } else { hasGap = true }
            }
            let title = section.title.flatMap { $0.isEmpty ? nil : $0 }
            let group = Group(title: title, spans: spans, firstRow: row, firstIndex: index,
                              songs: spans.reduce(0) { $0 + $1.count })
            row = group.endRow
            index += group.songs
            return group
        }
        self.hasFooter = hasFooter
        songCount = index
        contiguousCount = contiguous
        endIndex = row + (hasFooter ? 1 : 0)
    }

    subscript(row: Int) -> TableRowItem {
        precondition(row >= 0 && row < endIndex, "Fila fuera de la lista")
        if row < leading.count { return leading[row] }
        for (sectionIndex, group) in groups.enumerated() where row < group.endRow {
            var item = row - group.firstRow
            if let title = group.title {
                if item == 0 { return .header(title: title, sectionIndex: sectionIndex) }
                item -= 1
            }
            var offset = item
            for span in group.spans {
                if offset >= span.count { offset -= span.count; continue }
                switch span {
                case .loaded(let tracks):
                    return .track(track: tracks[offset], overallIndex: group.firstIndex + item,
                                  sectionIndex: sectionIndex, itemIndex: item)
                case .pending:
                    return .placeholder(overallIndex: group.firstIndex + item)
                }
            }
        }
        return .footer
    }

    var loadedTracks: [SongItemRecord] {
        let loaded = groups.flatMap(\.spans).compactMap { span -> [SongItemRecord]? in
            if case .loaded(let tracks) = span { return tracks }
            return nil
        }
        return loaded.count == 1 ? loaded[0] : loaded.flatMap { $0 }
    }

    /// Filas que cambian entre dos versiones; las demás quedan igual.
    struct Change: Equatable {
        let old: Range<Int>
        let new: Range<Int>
        var inserted: Int { new.count - old.count }
    }

    func change(to next: Self) -> Change? {
        guard self != next else { return nil }
        let shared = Swift.min(count, next.count)
        var start = 0
        while start < shared, self[start] == next[start] { start += 1 }
        var tail = 0
        while tail < shared - start, self[count - 1 - tail] == next[next.count - 1 - tail] { tail += 1 }
        return Change(old: start..<(count - tail), new: start..<(next.count - tail))
    }
}

/// Proyección pura de secciones a filas planas; `overallIndex` identifica la ocurrencia,
/// incluso si dos filas contienen el mismo `videoId`.
struct TrackTableRowProjection {
    let rows: TrackTableRows
    var tracks: [SongItemRecord] { rows.loadedTracks }

    static func make(sections: [TrackTableSection], hasFooter: Bool = false,
                     hasScrollingHeader: Bool = false, hasColumnLabels: Bool = false) -> Self {
        Self(rows: TrackTableRows(sections: sections, hasFooter: hasFooter,
                                  hasScrollingHeader: hasScrollingHeader, hasColumnLabels: hasColumnLabels))
    }
}
