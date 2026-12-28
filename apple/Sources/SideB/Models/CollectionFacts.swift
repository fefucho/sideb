import Foundation

/// Un renglón de datos para la cabecera de una colección: «96 canciones · 7 h 1 min · 138 vistas». La cantidad se dice
/// una sola vez: el total del proveedor cuando se conoce, «98 de 100 canciones disponibles» cuando faltan y «5 de 96
/// canciones» al buscar. Lo que no es un dato (dueño, «Hecha para …») queda como crédito.
/// Equivale a `windows/src/lib/detail/collectionFacts.ts` (FIX-386).
struct CollectionFacts: Equatable {
    let credit: String?
    let summary: String

    /// - Parameters:
    ///   - loaded: canciones ya cargadas.
    ///   - isPartial: quedan páginas por cargar.
    ///   - matches: canciones que pasan la búsqueda de la cabecera; `nil` si no se busca nada.
    static func make(_ raw: [String?], loaded: Int, isPartial: Bool = false, matches: Int? = nil,
                     language selected: AppLanguage? = nil) -> CollectionFacts {
        let language = selected ?? L10n.language
        let parts = raw.compactMap { $0 }
            .flatMap { $0.components(separatedBy: CharacterSet(charactersIn: "•·")) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let total = parts.first { matchesPattern($0, songs) }.flatMap { Int($0.filter(\.isNumber)) }
        let known: Int? = total.map { max($0, loaded) } ?? (isPartial ? nil : loaded)

        let amount: String
        if let matches {
            amount = known.map { L10n.text("detail.count.matches", args: [number(matches, language), number($0, language)], language: language) }
                ?? L10n.text("detail.count.matches_partial", args: [number(matches, language), number(loaded, language)], language: language)
        } else if let known {
            if !isPartial, known > loaded, loaded > 0 {
                amount = L10n.text("detail.count.available", args: [number(loaded, language), number(known, language)], language: language)
            } else if known >= 1_000 {
                amount = L10n.text("detail.count.songs", args: [number(known, language)], language: language)
            } else {
                amount = L10n.songCount(known, language: language)
            }
        } else {
            amount = L10n.text("detail.count.loaded", args: [number(loaded, language)], language: language)
        }

        func shown(_ pattern: String) -> [String] {
            parts.filter { matchesPattern($0, pattern) }.map { ProviderText.line($0, language: language) }
        }
        let credit = parts.filter { part in ![songs, length, views, year, kinds].contains { matchesPattern(part, $0) } }
            .map { ProviderText.line($0, language: language) }.joined(separator: " · ")
        return CollectionFacts(credit: credit.isEmpty ? nil : credit,
                               summary: (shown(year) + [amount] + shown(length) + shown(views)).joined(separator: " · "))
    }

    private static let songs = #"^[\d.,]+\+? (songs?|tracks?|canci(ón|ones))$"#
    private static let length = #"^\d+\+? (hours?|minutes?|seconds?|h|min|s)\b"#
    private static let views = #"^([\d.,]+[KMB]?|no) (views?|plays?|vistas?)$"#
    private static let year = #"^(19|20)\d{2}$"#
    /// Ya lo dice la etiqueta sobre el título.
    private static let kinds = #"^(album|single|ep|playlist|auto playlist|álbum|sencillo)$"#

    private static func matchesPattern(_ value: String, _ pattern: String) -> Bool {
        value.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func number(_ value: Int, _ language: AppLanguage) -> String {
        value.formatted(.number.locale(language.locale))
    }
}
