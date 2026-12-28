import Foundation

/// El proveedor siempre responde en inglés (el core lo pide así: reconoce filtros y estantes por esos nombres). Acá se
/// traduce sólo lo que se dibuja, y sólo en español: identidad, orden y preferencias siguen usando el texto original.
/// Lo que no se reconoce queda tal como vino, así que nombres de canciones, álbumes y listas nunca cambian.
enum ProviderText {
    /// Filtros, momentos, géneros y acciones cortas de un resultado.
    static func label(_ raw: String, language: AppLanguage? = nil) -> String {
        guard (language ?? L10n.language) == .es else { return raw }
        return remembered("label", raw) {
            let name = normalized(raw)
            return ProviderTerms.actions[name] ?? ProviderTerms.moods[name] ?? ProviderTerms.headings[name]
                ?? ProviderTerms.kinds[name] ?? raw
        }
    }

    /// Títulos de sección que no pertenecen a las familias propias (`L10n.providerHeading`).
    static func heading(_ raw: String, language: AppLanguage? = nil) -> String {
        guard (language ?? L10n.language) == .es else { return raw }
        return remembered("heading", raw) {
            let name = normalized(raw)
            if let known = ProviderTerms.headings[name] ?? ProviderTerms.moods[name] { return known }
            guard let match = groups(leadPattern, trimmed(raw)) else { return raw }
            let lead = match[1].lowercased()
            // «Playlists by X» es un título del proveedor; «Playlists X» puede ser un nombre propio.
            guard lead != "playlists" || !match[2].isEmpty, let translated = leads[lead] else { return raw }
            return "\(translated) \(match[3])"
        }
    }

    /// Renglones de datos: «138 views • 96 tracks • 7 hours, 1 minute», «Album • Nombre». Cada tramo se lee por separado.
    static func line(_ raw: String?, language: AppLanguage? = nil) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        guard (language ?? L10n.language) == .es else { return raw }
        return remembered("line", raw) {
            var result = "", fragment = ""
            for character in raw {
                if character == "•" || character == "·" {
                    result += translatedFragment(fragment)
                    result.append(character)
                    fragment = ""
                } else { fragment.append(character) }
            }
            return result + translatedFragment(fragment)
        }
    }

    /// Fechas del proveedor: «Last week», «Monday», «September 1, 2009», «Jan 3, 2024», «June 2024».
    static func date(_ raw: String, language: AppLanguage? = nil) -> String {
        let value = trimmed(raw)
        guard (language ?? L10n.language) == .es else {
            return ["hoy": "Today", "ayer": "Yesterday"][normalized(value)] ?? value
        }
        return remembered("date", value) { spanishDate(value) }
    }

    /// Roles de los créditos de Genius: «Mastered At», «Label».
    static func credit(_ raw: String, language: AppLanguage? = nil) -> String {
        let value = trimmed(raw)
        guard (language ?? L10n.language) == .es else { return value }
        return ProviderTerms.credits[normalized(value).replacingOccurrences(of: " & ", with: " and ")] ?? value
    }

    // MARK: - Lectura

    private static let leads = [
        "playlists": "Listas de", "similar to": "Parecido a", "more from": "Más de",
        "because you listened to": "Porque escuchaste", "more like": "Más como"
    ]
    private static let leadPattern = expression(#"^(playlists|similar to|more from|because you listened to|more like) (by )?(.+)$"#)
    private static let songsPattern = expression(#"^([\d.,]+)\+? (?:songs?|tracks?)$"#)
    private static let viewsPattern = expression(#"^([\d.,]+[KMB]?) views?$"#)
    private static let playsPattern = expression(#"^([\d.,]+[KMB]?) plays?$"#)
    private static let subscribersPattern = expression(#"^([\d.,]+[KMB]?) subscribers?$"#)
    private static let listenersPattern = expression(#"^([\d.,]+[KMB]?) monthly (?:audience|listeners?)$"#)
    private static let albumsPattern = expression(#"^([\d.,]+) albums?$"#)
    private static let episodesPattern = expression(#"^([\d.,]+) episodes?$"#)
    private static let durationPattern = expression(#"^\d+\+? (?:hours?|minutes?|seconds?)(?:, \d+ (?:minutes?|seconds?))*$"#)
    private static let durationPartPattern = expression(#"^(\d+\+?) (hour|minute|second)s?$"#)
    private static let madeForPattern = expression(#"^made for(?: (.+))?$"#)
    private static let updatedPattern = expression(#"^updated (.+)$"#)
    private static let agoPattern = expression(#"^(\d+) (day|week|month|year)s? ago$"#)
    private static let andMorePattern = expression(#"^(.+), and more$"#)
    private static let fullDatePattern = expression(#"^([a-z]+)\.? (\d{1,2}),? (\d{4})$"#)
    private static let partialDatePattern = expression(#"^([a-z]+)(?: (\d{4}))?$"#)

    private static let cache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 2_000
        return cache
    }()

    /// Las celdas de Inicio y Biblioteca se reconfiguran al desplazarse: cada texto se resuelve una sola vez.
    private static func remembered(_ scope: String, _ raw: String, _ resolve: () -> String) -> String {
        let key = "\(scope)\u{1F}\(raw)" as NSString
        if let known = cache.object(forKey: key) { return known as String }
        let value = resolve()
        cache.setObject(value as NSString, forKey: key)
        return value
    }

    private static func expression(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    private static func groups(_ pattern: NSRegularExpression, _ value: String) -> [String]? {
        guard let match = pattern.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) else { return nil }
        return (0..<match.numberOfRanges).map { index -> String in
            guard let range = Range(match.range(at: index), in: value) else { return "" }
            return String(value[range])
        }
    }

    private static func trimmed(_ raw: String) -> String { raw.trimmingCharacters(in: .whitespacesAndNewlines) }

    private static func normalized(_ raw: String) -> String {
        raw.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Conserva los espacios que rodean al tramo, para que los renglones partidos sigan uniéndose bien.
    private static func translatedFragment(_ fragment: String) -> String {
        let value = trimmed(fragment)
        guard !value.isEmpty, let shown = term(value), let range = fragment.range(of: value) else { return fragment }
        return fragment.replacingCharacters(in: range, with: shown)
    }

    private static func term(_ value: String) -> String? {
        if let kind = ProviderTerms.kinds[normalized(value)] { return kind }
        if let match = groups(songsPattern, value) {
            let digits = match[1].filter(\.isNumber)
            guard digits.count > 3 || match[1].contains(","), let shown = amount(match[1]) else {
                return Int(digits).map { L10n.songCount($0, language: .es) }
            }
            return "\(shown) canciones"
        }
        if let match = groups(viewsPattern, value) { return quantity(match[1], one: "vista", many: "vistas") }
        if let match = groups(playsPattern, value) { return quantity(match[1], one: "reproducción", many: "reproducciones") }
        if let match = groups(subscribersPattern, value) {
            return quantity(match[1], one: "suscriptor", many: "suscriptores", linksMillions: true)
        }
        if let match = groups(listenersPattern, value) {
            return quantity(match[1], one: "oyente mensual", many: "oyentes mensuales", linksMillions: true)
        }
        if let match = groups(albumsPattern, value) { return quantity(match[1], one: "álbum", many: "álbumes") }
        if let match = groups(episodesPattern, value) { return quantity(match[1], one: "episodio", many: "episodios") }
        if let length = duration(value) { return length }
        if let match = groups(madeForPattern, value) { return match[1].isEmpty ? "Hecha para" : "Hecha para \(match[1])" }
        if let match = groups(updatedPattern, value) { return "Actualizada \(updated(match[1]))" }
        if let match = groups(andMorePattern, value) { return "\(match[1]) y más" }
        return nil
    }

    private static func amount(_ raw: String) -> String? { PlayCountFormatter.display(raw, language: .es) }

    /// «1,2 M de suscriptores», pero «138 vistas»: el «de» sólo va después de los millones.
    private static func quantity(_ raw: String, one: String, many: String, linksMillions: Bool = false) -> String {
        let shown = amount(raw) ?? raw
        let suffix = raw.uppercased().last
        let link = linksMillions && (suffix == "M" || suffix == "B") ? " de" : ""
        return "\(shown)\(link) \(raw == "1" ? one : many)"
    }

    /// «7 hours, 1 minute» → «7 h 1 min».
    private static func duration(_ raw: String) -> String? {
        guard groups(durationPattern, raw) != nil else { return nil }
        let units = ["hour": "h", "minute": "min", "second": "s"]
        return raw.components(separatedBy: ", ").compactMap { part in
            groups(durationPartPattern, part).flatMap { match in
                units[match[2].lowercased()].map { "\(match[1]) \($0)" }
            }
        }.joined(separator: " ")
    }

    private static func updated(_ raw: String) -> String {
        let value = normalized(raw)
        if value == "today" { return "hoy" }
        if value == "yesterday" { return "ayer" }
        if let match = groups(agoPattern, value) {
            let names = ["day": ("día", "días"), "week": ("semana", "semanas"), "month": ("mes", "meses"), "year": ("año", "años")]
            if let name = names[match[2]] { return "hace \(match[1]) \(match[1] == "1" ? name.0 : name.1)" }
        }
        return spanishDate(trimmed(raw))
    }

    private static func spanishDate(_ value: String) -> String {
        let name = normalized(value)
        if let relative = ProviderTerms.headings[name] { return relative }
        if let day = ProviderTerms.days[name] { return capitalized(day) }
        if let match = groups(fullDatePattern, value), let number = Int(match[2]) {
            let month = match[1].lowercased()
            if let full = ProviderTerms.months[month] { return "\(number) de \(full) de \(match[3])" }
            if let short = ProviderTerms.monthAbbreviations[String(month.prefix(3))] { return "\(number) de \(short). de \(match[3])" }
            return value
        }
        if let match = groups(partialDatePattern, value), let month = ProviderTerms.months[match[1].lowercased()] {
            return match[2].isEmpty ? capitalized(month) : "\(capitalized(month)) de \(match[2])"
        }
        return value
    }

    private static func capitalized(_ value: String) -> String { value.prefix(1).uppercased() + value.dropFirst() }
}
