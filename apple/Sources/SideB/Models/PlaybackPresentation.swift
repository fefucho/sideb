import QuartzCore
import Foundation

public enum PlaybackPresentation: Equatable { case bar, sidebar, fullscreen }
public enum PlaybackSidebarPanel: String, CaseIterable, Identifiable {
    case lyrics, artwork, queue
    public var id: String { rawValue }
    var title: String {
        L10n.text(self == .lyrics ? "fullscreen.lyrics" : self == .queue ? "queue.title" : "playbackSidebar.nowPlaying")
    }
    var icon: String { self == .lyrics ? "quote.bubble" : self == .queue ? "list.bullet" : "music.note" }
}

public enum SidebarBottomContent: String, CaseIterable, Identifiable {
    case queue = "queue"
    case lyrics = "lyrics"

    public var id: String { rawValue }

    public static func resolve(_ raw: String?) -> Self {
        Self(rawValue: raw ?? "") ?? .queue
    }

    public var labelKey: String {
        switch self {
        case .queue:
            return "settings.sidebarBottomContent.queue"
        case .lyrics:
            return "settings.sidebarBottomContent.lyrics"
        }
    }
}

enum SidebarBottomContentPreferences {
    static let preferenceKey = "sideb.sidebar.bottomContent.v1"

    static func selection(in defaults: UserDefaults = HomeAppearance.preferences) -> SidebarBottomContent {
        SidebarBottomContent.resolve(defaults.string(forKey: preferenceKey))
    }
}

/// UI state only. Playback occurrence, clock and queue remain authoritative in the player.
public struct PlaybackPresentationState: Equatable {
    public private(set) var mode: PlaybackPresentation = .bar
    private var fullscreenOrigin: PlaybackPresentation = .bar
    public init() {}
    public mutating func presentSidebar() { mode = .sidebar }
    public mutating func closeSidebar() { if mode == .sidebar { mode = .bar } }
    public mutating func setFullscreen(_ presented: Bool) {
        if presented {
            guard mode != .fullscreen else { return }
            fullscreenOrigin = mode
            mode = .fullscreen
        } else if mode == .fullscreen {
            mode = fullscreenOrigin
        }
    }
}

/// Ancho vivo del panel durante el arrastre. Lo lee SOLO `FullscreenCanvas` (la raiz de la ventana no lo observa), de modo
/// que cada tick re-evalua el panel y no toda la ventana; la reserva de la pagina se aplica una vez al soltar.
@MainActor @Observable final class PlaybackPanelResizeModel {
    var liveWidth: CGFloat?
    /// Ancho con el que la PAGINA reserva espacio en vivo: sigue a `liveWidth` a lo sumo una vez por fotograma.
    var pageWidth: CGFloat?
    var isResizing: Bool { liveWidth != nil }
    @ObservationIgnored private var lastPageUpdate: CFTimeInterval = 0
    static let pageInterval: CFTimeInterval = 1.0 / 60.0
    /// Coalesce: ignora cambios sub-punto; el panel sigue a frecuencia completa y la pagina a <= 1 vez por fotograma.
    func update(_ width: CGFloat, now: CFTimeInterval = CACurrentMediaTime()) {
        let rounded = width.rounded()
        if liveWidth != rounded { liveWidth = rounded }
        if pageWidth != rounded, now - lastPageUpdate >= Self.pageInterval { pageWidth = rounded; lastPageUpdate = now }
    }
    func finish() { liveWidth = nil; pageWidth = nil; lastPageUpdate = 0 }
}

/// Calculo puro del ancho objetivo de un arrastre (clamp 340-520 y limite por ventana).
struct PlaybackSidebarResizeDrag: Equatable {
    let startWidth: CGFloat
    let maximum: CGFloat

    /// Ancho objetivo para un desplazamiento horizontal del cursor.
    func target(translation: CGFloat) -> CGFloat {
        let upper = max(PlaybackSidebarLayout.minimumWidth, min(PlaybackSidebarLayout.maximumWidth, maximum))
        return min(upper, max(PlaybackSidebarLayout.minimumWidth, startWidth - translation))
    }

    /// Lado de la peticion de imagen redondeado hacia arriba a pasos de 64 pt: evita recargar por anchos intermedios.
    static func quantizedImageSide(_ side: CGFloat) -> CGSize {
        let q = max(64, (side / 64).rounded(.up) * 64)
        return CGSize(width: q, height: q)
    }
}

struct PlaybackSidebarLayout {
    /// Ancho por defecto (y ideal) del panel; el real es redimensionable entre `minimumWidth` y `maximumWidth`.
    static let width: CGFloat = 380
    static let minimumWidth: CGFloat = 340
    static let maximumWidth: CGFloat = 520
    static let keyboardStep: CGFloat = 16
    static let widthPreferenceKey = "sideb.playbackSidebar.width.v1"
    /// Pagina util minima que debe quedar junto al panel (si no, el panel se superpone como antes).
    static let minimumContentWidth: CGFloat = 480
    static let inset: CGFloat = 6
    static let reserve = width + inset * 2
    static func reserve(forWidth width: CGFloat) -> CGFloat { width + inset * 2 }

    static func clampWidth(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return width }
        return min(maximumWidth, max(minimumWidth, value))
    }
    static func storedWidth(in defaults: UserDefaults) -> CGFloat {
        guard defaults.object(forKey: widthPreferenceKey) != nil else { return width }
        return clampWidth(CGFloat(defaults.double(forKey: widthPreferenceKey)))
    }
    /// Ancho maximo que cabe dejando `minimumContentWidth` de pagina; nunca baja de `minimumWidth` (entonces se superpone).
    static func availableWidth(windowWidth: CGFloat, leftReserve: CGFloat) -> CGFloat {
        max(minimumWidth, min(maximumWidth, windowWidth - leftReserve - inset * 2 - minimumContentWidth))
    }
    /// Ancho efectivo: el guardado, reducido si la ventana es angosta (el valor guardado no se pierde).
    static func effectiveWidth(stored: CGFloat, windowWidth: CGFloat, leftReserve: CGFloat) -> CGFloat {
        min(clampWidth(stored), availableWidth(windowWidth: windowWidth, leftReserve: leftReserve))
    }
    static let metadataHeight: CGFloat = 68
    /// Header band that stays above the cover (the cover starts just inside it).
    static let coverTop: CGFloat = 56
    /// The cover matches the title/heart column: same side inset as text and controls.
    static let coverInset: CGFloat = contentInset
    static let contentInset: CGFloat = 20
    /// Single vertical rhythm of the artwork panel (cover → title, transport → lyrics → volume → edge),
    /// measured between visible glyph/shape edges rather than between layout frames.
    static let gap: CGFloat = 23
    /// Progress bar spacing, measured from the bar itself (not from the time labels around it).
    static let progressGap: CGFloat = 28
    /// Cover → title text; title glyphs sit ~6 pt below the metadata frame top.
    static let metadataSpacing: CGFloat = gap - 6
    /// Lyrics/queue footers keep their own metadata spacing.
    static let footerMetadataSpacing: CGFloat = 16
    /// Metadata frame leaves ~20 pt under the artist line; the bar is 4.5 pt below its view top.
    static let progressTopOffset: CGFloat = progressGap - 20 - 4.5
    /// Time labels (22.5 pt below the bar) leave the bar-bottom → play-top distance at `progressGap + 1`.
    static let progressToTransportGap: CGFloat = 6.5
    /// Volume glyphs sit 8 pt inside their 32 pt row.
    static let volumeRowSlack: CGFloat = 8
    static let footerHeight: CGFloat = 284
    static let lyricsFontSize: CGFloat = 28
    static let lyricsPreviewFontSize: CGFloat = 26
    static func showsUpcoming(for panelHeight: CGFloat, panel: PlaybackSidebarPanel, isPortrait: Bool = false) -> Bool {
        panel == .artwork && !isPortrait && panelHeight >= 840
    }
    static func footerHeight(for panelHeight: CGFloat, panel: PlaybackSidebarPanel = .lyrics, isPortrait: Bool = false, width: CGFloat = Self.width) -> CGFloat {
        let controls = min(240, max(200, panelHeight * 0.24))
        let minimum = controls + (panel == .artwork ? 0 : metadataHeight + footerMetadataSpacing)
            + (showsUpcoming(for: panelHeight, panel: panel, isPortrait: isPortrait) ? 134 : 0)
        guard panel == .artwork, !isPortrait else { return minimum }
        let idealHero = coverTop + max(0, width - coverInset * 2) + metadataSpacing + metadataHeight
        return max(minimum, panelHeight - idealHero)
    }
    /// Reserva de contenido: con `panelWidth` omitido usa el ancho por defecto. Si ni el ancho minimo deja
    /// `minimumContentWidth` de pagina, no se reserva (el panel se superpone).
    /// Ancho de los items del pie y la metadata en el modo carátula cuadrada: nunca mayor que la carátula ni que `panelWidth - 40`.
    /// Usa el mismo `cardSide` que `SidebarArtworkLayout` con la altura del hero (`panelHeight - footerHeight`).
    static func itemsWidth(panelWidth: CGFloat, panelHeight: CGFloat, panel: PlaybackSidebarPanel, isPortrait: Bool) -> CGFloat {
        let standard = max(0, panelWidth - contentInset * 2)
        guard panel == .artwork, !isPortrait else { return standard }
        let hero = max(0, panelHeight - footerHeight(for: panelHeight, panel: panel, isPortrait: isPortrait, width: panelWidth))
        let card = SidebarArtworkLayout(width: panelWidth, height: hero, portrait: false).cardSide
        return min(standard, max(minimumItemsWidth, card))
    }
    /// Suelo practico para que el transporte no se desborde cuando la altura deja una caratula diminuta.
    static let minimumItemsWidth: CGFloat = 240

    static func contentReserve(windowWidth: CGFloat, leftReserve: CGFloat, presented: Bool, panelWidth: CGFloat = Self.width) -> CGFloat {
        let reserve = reserve(forWidth: panelWidth)
        return presented && windowWidth - leftReserve - reserve >= minimumContentWidth ? reserve : 0
    }

    /// Tramo de la página que sigue por debajo del panel: el margen (6 pt) más el radio de sus esquinas (16 pt), con
    /// 2 pt de sobra. Más allá el panel es opaco: extenderla entera se vería igual y dejaría tarjetas vivas debajo.
    static let pageOverlap: CGFloat = 24
    static func contentOverlap(reserve: CGFloat) -> CGFloat { reserve > 0 ? min(reserve, pageOverlap) : 0 }
}
