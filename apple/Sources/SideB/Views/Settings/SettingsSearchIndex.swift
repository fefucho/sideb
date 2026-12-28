import Foundation

/// Fila indexada para el buscador granular de Configuración.
struct SettingsSearchItem: Identifiable, Equatable, Sendable {
    let id: String
    let category: SettingsCategory
    let titleKey: String
    let subtitleKey: String?
    let keywords: [String]

    init(
        id: String,
        category: SettingsCategory,
        titleKey: String,
        subtitleKey: String? = nil,
        keywords: [String] = []
    ) {
        self.id = id
        self.category = category
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.keywords = keywords
    }

    func title(language: AppLanguage? = nil) -> String {
        if let language {
            return L10n.text(titleKey, language: language)
        }
        return L10n.text(titleKey)
    }

    func subtitle(language: AppLanguage? = nil) -> String? {
        guard let subtitleKey else { return nil }
        if let language {
            return L10n.text(subtitleKey, language: language)
        }
        return L10n.text(subtitleKey)
    }
}

/// Motor de búsqueda por categorías y filas individuales en Configuración.
enum SettingsSearchEngine {
    static let items: [SettingsSearchItem] = [
        // General
        SettingsSearchItem(
            id: "language",
            category: .general,
            titleKey: "settings.language",
            keywords: ["idioma", "language", "espanol", "english"]
        ),
        SettingsSearchItem(
            id: "play-on-start",
            category: .general,
            titleKey: "settings.playOnStart",
            subtitleKey: "settings.playOnStart.hint",
            keywords: ["inicio", "startup", "abrir", "reanudar", "resume", "auto"]
        ),
        SettingsSearchItem(
            id: "search-videos",
            category: .general,
            titleKey: "settings.search.showVideos",
            subtitleKey: "settings.search.showVideos.hint",
            keywords: ["video", "videos", "youtube", "buscar", "search"]
        ),
        SettingsSearchItem(
            id: "check-updates",
            category: .general,
            titleKey: "menu.check_updates",
            keywords: ["actualizar", "actualizaciones", "update", "updates", "version", "github"]
        ),
        SettingsSearchItem(
            id: "auto-updates",
            category: .general,
            titleKey: "settings.autoCheckUpdates",
            subtitleKey: "settings.autoCheckUpdates.hint",
            keywords: ["actualizaciones", "automaticas", "updates", "auto", "github", "version"]
        ),
        SettingsSearchItem(
            id: "skipped-version",
            category: .general,
            titleKey: "settings.skippedVersion",
            keywords: ["omitida", "skipped", "restablecer", "reset", "update", "version"]
        ),

        // Reproducción
        SettingsSearchItem(
            id: "autoplay",
            category: .playback,
            titleKey: "settings.autoplay",
            subtitleKey: "settings.autoplay.hint",
            keywords: ["autoplay", "automix", "radio", "continuar", "similares", "cola"]
        ),
        SettingsSearchItem(
            id: "sticky-shuffle",
            category: .playback,
            titleKey: "settings.stickyShuffle",
            subtitleKey: "settings.stickyShuffle.hint",
            keywords: ["aleatorio", "shuffle", "sticky", "persistente", "sesiones", "colas"]
        ),
        SettingsSearchItem(
            id: "prevent-duplicates",
            category: .playback,
            titleKey: "settings.preventDuplicates",
            subtitleKey: "settings.preventDuplicates.hint",
            keywords: ["duplicados", "duplicates", "encolar", "cola", "queue", "repetidas"]
        ),
        SettingsSearchItem(
            id: "queue-selection",
            category: .playback,
            titleKey: "queue.selection.label",
            subtitleKey: "queue.selection.hint",
            keywords: ["cola", "queue", "recomendaciones", "recommendations"]
        ),
        SettingsSearchItem(
            id: "normalize-volume",
            category: .playback,
            titleKey: "settings.normalizeVolume",
            subtitleKey: "settings.normalizeVolume.hint",
            keywords: ["normalizar", "normalize", "volumen", "volume", "loudness", "replaygain", "sonoridad", "audio"]
        ),
        SettingsSearchItem(
            id: "exponential-volume",
            category: .playback,
            titleKey: "settings.exponentialVolume",
            subtitleKey: "settings.exponentialVolume.hint",
            keywords: ["volumen", "volume", "exponencial", "exponential", "curva", "db", "audio"]
        ),
        SettingsSearchItem(
            id: "sidebar-bottom",
            category: .playback,
            titleKey: "settings.sidebarBottomContent.label",
            subtitleKey: "settings.sidebarBottomContent.hint",
            keywords: ["panel", "lateral", "sidebar", "cola", "letras", "ahora suena"]
        ),

        // Apariencia
        SettingsSearchItem(
            id: "sidebar-layout",
            category: .appearance,
            titleKey: "settings.sidebarLayout",
            keywords: ["barra", "lateral", "lista", "cuadricula", "grid", "list", "sidebar", "coleccion"]
        ),
        SettingsSearchItem(
            id: "home-background",
            category: .appearance,
            titleKey: "settings.homeBackground",
            subtitleKey: "settings.homeBackground.hint",
            keywords: ["fondo", "background", "inicio", "home", "ambient", "liso", "solido"]
        ),
        SettingsSearchItem(
            id: "fullscreen-backdrop",
            category: .appearance,
            titleKey: "settings.fullscreenBackdrop",
            subtitleKey: "settings.fullscreenBackdrop.hint",
            keywords: ["pantalla completa", "fullscreen", "fondo", "backdrop", "solido", "liso", "caratula"]
        ),
        SettingsSearchItem(
            id: "content-border",
            category: .appearance,
            titleKey: "settings.contentBorder",
            subtitleKey: "settings.contentBorder.hint",
            keywords: ["borde", "border", "linea", "marco", "contenido"]
        ),
        SettingsSearchItem(
            id: "album-card-style",
            category: .appearance,
            titleKey: "settings.albumCardStyle",
            subtitleKey: "settings.albumCardStyle.hint",
            keywords: ["tarjetas", "album", "cards", "blanco", "tenido", "tinted"]
        ),
        SettingsSearchItem(
            id: "animated-artwork",
            category: .appearance,
            titleKey: "settings.animatedArtwork",
            subtitleKey: "settings.animatedArtwork.hint",
            keywords: ["caratula", "animada", "artwork", "motion", "video", "portada"]
        ),

        // Atajos
        SettingsSearchItem(
            id: "shortcuts-list",
            category: .shortcuts,
            titleKey: "settings.category.shortcuts",
            subtitleKey: "settings.subtitle.shortcuts",
            keywords: ["atajos", "teclado", "shortcuts", "hotkeys", "cmd", "espacio", "space"]
        ),

        // Feed de Inicio
        SettingsSearchItem(
            id: "home-featured",
            category: .homeFeed,
            titleKey: "settings.featuredKind",
            keywords: ["destacados", "featured", "albumes", "listas", "inicio"]
        ),
        SettingsSearchItem(
            id: "home-sources",
            category: .homeFeed,
            titleKey: "settings.group.sources",
            subtitleKey: "settings.sourcesHint",
            keywords: ["fuentes", "recomendacion", "sources", "inicio", "feed"]
        ),
        SettingsSearchItem(
            id: "home-categories",
            category: .homeFeed,
            titleKey: "settings.categories",
            subtitleKey: "settings.categoriesHint",
            keywords: ["categorias", "categories", "orden", "estantes", "inicio"]
        ),

        // Letras
        SettingsSearchItem(
            id: "lyrics-mode",
            category: .lyrics,
            titleKey: "settings.lyrics.mode",
            subtitleKey: "settings.lyrics.mode.hint",
            keywords: ["letras", "lyrics", "karaoke", "lectura", "reading", "modo"]
        ),
        SettingsSearchItem(
            id: "lyrics-font-size",
            category: .lyrics,
            titleKey: "settings.lyrics.fontSize",
            subtitleKey: "settings.lyrics.fontSize.hint",
            keywords: ["letras", "lyrics", "tamano", "size", "fuente", "texto"]
        ),
        SettingsSearchItem(
            id: "lyrics-word-motion",
            category: .lyrics,
            titleKey: "settings.lyrics.wordMotion",
            subtitleKey: "settings.lyrics.wordMotion.hint",
            keywords: ["letras", "lyrics", "animacion", "palabra", "word", "karaoke"]
        ),
        SettingsSearchItem(
            id: "lyrics-translations",
            category: .lyrics,
            titleKey: "settings.lyrics.translations",
            subtitleKey: "settings.lyrics.translations.hint",
            keywords: ["letras", "lyrics", "traduccion", "translation"]
        ),
        SettingsSearchItem(
            id: "lyrics-romanization",
            category: .lyrics,
            titleKey: "settings.lyrics.romanization",
            subtitleKey: "settings.lyrics.romanization.hint",
            keywords: ["letras", "lyrics", "romanizacion", "romanization", "fonetica", "transliteration", "kpop"]
        ),
        SettingsSearchItem(
            id: "lyrics-default-source",
            category: .lyrics,
            titleKey: "settings.lyrics.defaultSource",
            subtitleKey: "settings.lyrics.defaultSource.hint",
            keywords: ["letras", "lyrics", "fuente", "source", "proveedor", "provider", "lrclib", "unison"]
        ),
        SettingsSearchItem(
            id: "lyrics-sources",
            category: .lyrics,
            titleKey: "lyrics.sources.title",
            subtitleKey: "lyrics.sources.hint",
            keywords: ["letras", "lyrics", "proveedor", "provider", "orden", "order", "kugou", "netease"]
        ),

        // Proveedores visuales
        SettingsSearchItem(
            id: "visual-providers",
            category: .visualProviders,
            titleKey: "settings.category.visualProviders",
            subtitleKey: "settings.subtitle.visualProviders",
            keywords: ["canvas", "spotify", "visual", "proveedor", "plugin", "token"]
        ),

        // Cuenta
        SettingsSearchItem(
            id: "enable-history",
            category: .account,
            titleKey: "settings.enableHistory",
            subtitleKey: "settings.enableHistory.hint",
            keywords: ["historial", "history", "privacidad", "privacy", "incognito", "busqueda", "reproduccion"]
        ),
        SettingsSearchItem(
            id: "session-storage",
            category: .account,
            titleKey: "settings.privacy.sessionStorage",
            keywords: ["keychain", "llavero", "sesion", "session", "cookies", "privacidad"]
        ),
        SettingsSearchItem(
            id: "cache-identity",
            category: .account,
            titleKey: "settings.privacy.cacheIdentity",
            keywords: ["identificador", "identity", "cuenta", "guest", "cache"]
        ),
        SettingsSearchItem(
            id: "external-services",
            category: .account,
            titleKey: "settings.privacy.servicesTitle",
            subtitleKey: "settings.privacy.services",
            keywords: ["privacidad", "privacy", "terceros", "genius", "spotify", "apple music", "github"]
        ),

        // Almacenamiento
        SettingsSearchItem(
            id: "storage-overview",
            category: .storage,
            titleKey: "settings.storage.total",
            keywords: ["espacio", "disco", "almacenamiento", "storage", "disk", "total", "mb", "gb"]
        ),
        SettingsSearchItem(
            id: "storage-artwork",
            category: .storage,
            titleKey: "settings.storage.artworkCache",
            subtitleKey: "settings.storage.artworkCache.hint",
            keywords: ["cache", "caratulas", "animadas", "artwork", "vaciar", "limpiar", "clear"]
        ),
        SettingsSearchItem(
            id: "storage-visual-provider",
            category: .storage,
            titleKey: "settings.storage.visualProviderCache",
            subtitleKey: "settings.storage.visualProviderCache.hint",
            keywords: ["cache", "visual", "canvas", "clips", "vaciar", "limpiar"]
        ),
        SettingsSearchItem(
            id: "storage-images",
            category: .storage,
            titleKey: "settings.storage.imageCache",
            subtitleKey: "settings.storage.imageCache.hint",
            keywords: ["cache", "imagenes", "images", "portadas", "miniaturas", "thumbnails", "vaciar", "limpiar"]
        ),
        SettingsSearchItem(
            id: "storage-database",
            category: .storage,
            titleKey: "settings.storage.database",
            subtitleKey: "settings.storage.database.hint",
            keywords: ["base de datos", "database", "sqlite", "sideb.db", "datos"]
        ),
        SettingsSearchItem(
            id: "storage-playback-state",
            category: .storage,
            titleKey: "settings.storage.playbackState",
            subtitleKey: "settings.storage.playbackState.hint",
            keywords: ["estado", "reproduccion", "playback", "cola", "guardada"]
        ),
        SettingsSearchItem(
            id: "storage-folder",
            category: .storage,
            titleKey: "settings.storage.openFolder",
            subtitleKey: "settings.storage.openFolder.hint",
            keywords: ["carpeta", "folder", "finder", "datos", "application support", "abrir", "mostrar"]
        ),
    ]

    static func normalized(_ text: String) -> String {
        text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    static func matchingSettings(query: String, language: AppLanguage? = nil) -> [SettingsSearchItem] {
        let needle = normalized(query)
        guard !needle.isEmpty else { return [] }
        return items.filter { item in
            if normalized(item.title(language: language)).contains(needle) { return true }
            if let subtitle = item.subtitle(language: language), normalized(subtitle).contains(needle) { return true }
            return item.keywords.contains { normalized($0).contains(needle) }
        }
    }

    /// The piece of the explanation that matched, so the result says why it is there. `nil` when the
    /// title already shows it or when only a synonym matched.
    static func matchDetail(for item: SettingsSearchItem, query: String, language: AppLanguage? = nil) -> String? {
        let needle = normalized(query)
        guard !needle.isEmpty, !normalized(item.title(language: language)).contains(needle),
              let subtitle = item.subtitle(language: language) else { return nil }
        return excerpt(subtitle, around: needle)
    }

    /// Starts shortly before the match, at a whole word: a narrow row must not cut it out.
    static func excerpt(_ text: String, around needle: String, lead: Int = 18) -> String? {
        guard let match = text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        guard text.distance(from: text.startIndex, to: match.lowerBound) > lead else { return text }
        let floor = text.index(match.lowerBound, offsetBy: -lead)
        let start = text[floor..<match.lowerBound].firstIndex(of: " ").map { text.index(after: $0) } ?? match.lowerBound
        return "…" + String(text[start...])
    }

    /// Section descriptions are not searched: nobody could tell why the section matched.
    static func matchingCategories(query: String, language: AppLanguage? = nil) -> [SettingsCategory] {
        let needle = normalized(query)
        guard !needle.isEmpty else { return Array(SettingsCategory.allCases) }
        let matchedByRow = Set(matchingSettings(query: needle, language: language).map(\.category))
        return SettingsCategory.allCases.filter { category in
            if matchedByRow.contains(category) { return true }
            let title = language.map { category.title(language: $0) } ?? category.title
            return normalized(title).contains(needle)
        }
    }
}
