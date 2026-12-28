import Foundation
import SideBCore

/// YouTube Music anuncia un «mejor resultado» aunque el texto no coincida con nada. Acá se decide cuándo ese anuncio es
/// falso: sólo si ninguna palabra de la búsqueda aparece, ni siquiera mal escrita, en ningún título o artista de la
/// página. Equivale a `windows/src/lib/search/relevance.ts` (FIX-391).
enum SearchRelevance {
    /// Hay filas que llegan sin título o con un relleno invisible («ㅤ»): no son un resultado que se pueda elegir.
    static func hasVisibleTitle(_ title: String?) -> Bool {
        guard let title else { return false }
        return title.unicodeScalars.contains { scalar in
            guard !invisibleLetters.contains(scalar.value) else { return false }
            switch scalar.properties.generalCategory {
            case .control, .format, .surrogate, .privateUse, .unassigned,
                 .spaceSeparator, .lineSeparator, .paragraphSeparator,
                 .nonspacingMark, .spacingMark, .enclosingMark: return false
            default: return true
            }
        }
    }

    /// Rellenos del coreano y el braille vacío: Unicode los cuenta como letras o símbolos, pero no se ven.
    private static let invisibleLetters: Set<UInt32> = [0x115F, 0x1160, 0x2800, 0x3164, 0xFFA0]

    /// Verdadero cuando la página declara un mejor resultado y nada de lo que trae se parece a la búsqueda.
    static func isUnrelated(_ page: SearchPageRecord?, query: String) -> Bool {
        // Una búsqueda corregida ya dice a qué texto pertenecen los resultados.
        guard let page, page.correction == nil, page.sections.contains(where: { $0.layout == "top" }) else { return false }
        let tokens = words(query).map(Array.init)
        guard !tokens.isEmpty else { return false }
        let latin = !containsOtherAlphabet(query)
        var rows = 0, comparable = 0
        func compares(title: String, fields: [String?]) -> Bool {
            rows += 1
            let readable = latin ? containsLatin(title) : containsOtherAlphabet(title)
            if readable { comparable += 1 }
            return fields.contains { field in
                guard let field, !field.isEmpty else { return false }
                let own = words(field)
                return tokens.contains { matches($0, own) }
            }
        }
        for section in page.sections {
            for card in section.items where compares(title: card.title, fields: [card.title, card.subtitle]) { return false }
            for song in section.songs where compares(title: song.title, fields: [song.title, song.artists, song.album]) { return false }
        }
        // «Shingeki no kyojin» responde en japonés y «宇多田» en letras latinas: alfabetos distintos no se comparan.
        return rows > 0 && comparable * 2 > rows
    }

    /// Las mismas filas sin mejor resultado: se enumeran, no se recomiendan.
    static func withoutTopResult(_ page: SearchPageRecord) -> SearchPageRecord {
        var result = page
        result.sections = page.sections.map { section in
            guard section.layout == "top" else { return section }
            var plain = section
            plain.layout = "list"
            plain.title = ""
            plain.primaryItemIndex = nil
            plain.relatedItemIndices = []
            plain.actions = []
            return plain
        }
        return result
    }

    // MARK: - Comparación

    private static func words(_ text: String) -> [String] {
        var result: [String] = []
        var word = ""
        for scalar in text.decomposedStringWithCanonicalMapping.lowercased().unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark: continue
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
                 .decimalNumber, .letterNumber, .otherNumber: word.unicodeScalars.append(scalar)
            default:
                if !word.isEmpty { result.append(word); word = "" }
            }
        }
        if !word.isEmpty { result.append(word) }
        return result
    }

    private static func matches(_ token: [Character], _ own: [String]) -> Bool {
        let text = String(token)
        if own.joined().contains(text) { return true }
        if token.count >= 2, String(own.compactMap(\.first)).hasPrefix(text) { return true }
        let limit = token.count >= 6 ? 2 : token.count >= 4 ? 1 : 0
        return own.contains { word in
            (word.count >= 4 && text.contains(word)) || (limit > 0 && within(token, Array(word), limit: limit))
        }
    }

    /// Cambios entre dos palabras (un par invertido cuenta una vez).
    private static func within(_ a: [Character], _ b: [Character], limit: Int) -> Bool {
        guard abs(a.count - b.count) <= limit, !a.isEmpty, !b.isEmpty else { return false }
        var before: [Int] = []
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var row = [i]
            for j in 1...b.count {
                var value = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { value = min(value, before[j - 2] + 1) }
                row.append(value)
            }
            before = previous
            previous = row
        }
        return previous[b.count] <= limit
    }

    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x41...0x2AF, 0x1E00...0x1EFF, 0x2C60...0x2C7F, 0xA720...0xA7FF, 0xFF21...0xFF5A: return true
        default: return false
        }
    }

    private static func containsLatin(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.properties.isAlphabetic && isLatin($0) }
    }

    private static func containsOtherAlphabet(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            guard !isLatin(scalar) else { return false }
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
            default: return false
            }
        }
    }
}
