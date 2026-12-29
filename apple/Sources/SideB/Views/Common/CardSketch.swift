import AppKit
import SideBCore

/// La imagen de una tarjeta, sin los controles que la hacen interactiva: carátula y textos en su lugar exacto.
///
/// Es lo que se ve casi siempre, también con la lista quieta: una tarjeta completa tiene una docena de vistas que
/// macOS revisa en cada cuadro, y este dibujo son dos o tres capas. `HydratedCollectionItem` pone la de verdad cuando
/// alguien la usa.
struct CardSketch: Equatable {
    /// Lo que rodea a la carátula en las tarjetas destacadas de Inicio. Su color sale de la propia carátula.
    enum Finish: Equatable {
        case plain
        /// Degradado inferior, detrás del texto, que cubre esa fracción de la carátula.
        case scrim(fraction: CGFloat, cover: String?, session: String)
        /// Panel claro debajo de la carátula.
        case panel(HomeAlbumCardStyle, cover: String?, session: String)
    }

    var artwork: CGRect
    var radius: CGFloat
    /// Sin imagen queda el fondo, y el ícono va entre los elementos.
    var url: URL?
    /// Mismo tamaño que pide la tarjeta completa, para compartir la imagen ya decodificada.
    var target: CGSize
    var elements: [TrackRowElement]
    /// Lo que lee VoiceOver.
    var label = ""
    var finish = Finish.plain
    /// Fondo tenue de una fila.
    var plate: CGRect?
    struct Border: Equatable { var color: NSColor, width: CGFloat }
    var border: Border?
    /// La imagen cubre todo su lugar en vez de entrar completa.
    var fillsArtwork = false
}

/// Dibujos ya hechos. Volver a pasar por una tarjeta vista la muestra en el acto, por rápido que se desplace: ponerla
/// cuesta menos que un lugar vacío que después hay que completar.
@MainActor
enum CardSketchMemory {
    /// Qué tarjeta es y a qué tamaño se dibujó.
    final class Key: NSObject {
        private let id: AnyHashable, kind: String, type: ObjectIdentifier, size: CGSize
        init(id: AnyHashable, kind: String, type: ObjectIdentifier, size: CGSize) {
            self.id = id; self.kind = kind; self.type = type; self.size = size
        }
        override var hash: Int {
            var hasher = Hasher()
            hasher.combine(id); hasher.combine(kind); hasher.combine(type); hasher.combine(size.width); hasher.combine(size.height)
            return hasher.finalize()
        }
        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? Key else { return false }
            return id == other.id && kind == other.kind && type == other.type && size == other.size
        }
    }
    final class Drawing {
        let sketch: CardSketch, text: CGImage, frame: CGRect, scale: CGFloat, isDark: Bool
        init(sketch: CardSketch, text: CGImage, frame: CGRect, scale: CGFloat, isDark: Bool) {
            self.sketch = sketch; self.text = text; self.frame = frame; self.scale = scale; self.isDark = isDark
        }
    }
    private static let drawings: NSCache<Key, Drawing> = {
        let cache = NSCache<Key, Drawing>()
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()
    static func drawing(for key: Key) -> Drawing? { drawings.object(forKey: key) }
    static func remember(_ drawing: Drawing, for key: Key) {
        drawings.setObject(drawing, forKey: key, cost: drawing.text.bytesPerRow * drawing.text.height)
    }
    static func removeAll() { drawings.removeAllObjects() }
}

@MainActor
class CardSketchView: NSView {
    private(set) var sketch: CardSketch?
    /// Con qué nombre se guarda lo que se dibuje.
    var memoryKey: CardSketchMemory.Key?
    var onResize: (() -> Void)?
    /// El dibujo está a la vista. En falso hay una tarjeta de verdad encima y no se dibuja nada debajo.
    var isResting = false { didSet { if oldValue != isResting { updateVisibility() } } }

    private let cover = CALayer()
    /// Textos, o el panel entero, en una sola imagen.
    private let text = CALayer()
    private var picture: CALayer?
    private var scrim: CAGradientLayer?
    private var plate: CALayer?
    private var isPlace = false
    private var drawnScale: CGFloat = 0
    private var wash: CGImage?
    private var hasCover = false
    private var request: Task<Void, Never>?
    private var tint: Task<Void, Never>?
    override var isFlipped: Bool { true }

    private static let coverColor = NSColor.secondaryLabelColor.withAlphaComponent(0.12)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        cover.masksToBounds = true
        cover.isHidden = true
        text.isHidden = true
        text.contentsGravity = .resize
        layer?.addSublayer(cover)
        layer?.addSublayer(text)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    // MARK: Estados

    /// Todavía no se sabe qué es: sólo la forma de la carátula.
    func showPlace(_ artwork: CGRect, radius: CGFloat) {
        clear()
        still {
            isPlace = true
            cover.frame = artwork
            cover.cornerRadius = radius
            cover.borderWidth = 0
            cover.backgroundColor = ArtworkPlaceholderView.color
            updateVisibility()
        }
    }

    func show(_ next: CardSketch) {
        let scale = backingScale
        guard next != sketch || scale != drawnScale || isPlace else { isResting = true; return }
        let keepsCover = hasCover && sketch?.url == next.url && sketch?.target == next.target && sketch?.finish == next.finish
        if !keepsCover { clear() }
        sketch = next
        still {
            isPlace = false
            layoutCover(next)
            paintTint(next)
            drawText()
            isResting = true
            updateVisibility()
        }
        if !keepsCover { loadCover(next) }
    }

    /// Pone el dibujo de la última vez, si se guardó. Devuelve si lo encontró.
    func recall() -> Bool {
        guard let memoryKey, let known = CardSketchMemory.drawing(for: memoryKey),
              known.scale == backingScale, known.isDark == isDark else { return false }
        clear()
        sketch = known.sketch
        drawnScale = known.scale
        still {
            layoutCover(known.sketch)
            paintTint(known.sketch)
            text.frame = known.frame
            text.contentsScale = known.scale
            text.contents = known.text
            isResting = true
        }
        loadCover(known.sketch)
        return true
    }

    private var isDark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    func clear() {
        request?.cancel(); request = nil
        tint?.cancel(); tint = nil
        sketch = nil
        wash = nil
        hasCover = false
        isPlace = false
        isResting = false
        still {
            cover.contents = nil
            picture?.contents = nil
            text.contents = nil
            updateVisibility()
        }
    }

    private func updateVisibility() {
        still {
            cover.isHidden = !isResting && !isPlace
            text.isHidden = !isResting
            plate?.isHidden = !isResting || sketch?.plate == nil
            guard let layer else { return }
            if isResting, case .panel = sketch?.finish {
                let shadow = HomeCollectionCardMetrics.restShadow
                layer.shadowColor = NSColor.black.cgColor
                layer.shadowOffset = .zero
                layer.shadowRadius = shadow.radius
                layer.shadowPath = shadow.path(in: bounds, isFlipped: true)
                layer.shadowOpacity = shadow.opacity
            } else if layer.shadowOpacity != 0 {
                layer.shadowOpacity = 0
                layer.shadowPath = nil
            }
        }
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    // MARK: Carátula

    private func layoutCover(_ next: CardSketch) {
        effectiveAppearance.performAsCurrentDrawingAppearance { cover.backgroundColor = Self.coverColor.cgColor }
        if let frame = next.plate {
            let back = plate ?? CALayer()
            if plate == nil { plate = back; back.cornerRadius = 8; layer?.insertSublayer(back, below: cover) }
            back.frame = frame
            effectiveAppearance.performAsCurrentDrawingAppearance { back.backgroundColor = NSColor.labelColor.withAlphaComponent(0.04).cgColor }
        }
        cover.cornerRadius = next.radius
        cover.frame = next.artwork
        cover.contentsGravity = next.finish == .plain && !next.fillsArtwork ? .resizeAspect : .resizeAspectFill
        cover.borderWidth = next.border?.width ?? 0
        cover.borderColor = next.border?.color.cgColor
        scrim?.isHidden = true
        picture?.isHidden = true
        switch next.finish {
        case .plain: break
        case .scrim(let fraction, _, _):
            let gradient = scrim ?? CAGradientLayer()
            if scrim == nil { scrim = gradient; cover.addSublayer(gradient) }
            let height = next.artwork.height * fraction
            gradient.isHidden = false
            gradient.frame = CGRect(x: 0, y: next.artwork.height - height, width: next.artwork.width, height: height)
            gradient.startPoint = CGPoint(x: 0.5, y: 1)
            gradient.endPoint = CGPoint(x: 0.5, y: 0)
            gradient.locations = HomeCoverScrim.stops.map { NSNumber(value: $0.location) }
        case .panel:
            // Se alarga un radio por debajo del panel, que la tapa: sólo se ven redondas las esquinas de arriba.
            cover.frame.size.height += next.radius
            let image = picture ?? CALayer()
            if picture == nil { picture = image; cover.addSublayer(image) }
            image.isHidden = false
            image.contentsGravity = .resizeAspectFill
            image.masksToBounds = true
            image.frame = CGRect(origin: .zero, size: next.artwork.size)
        }
    }

    private func loadCover(_ next: CardSketch) {
        guard let url = next.url else { return }
        if let ready = ImageCache.shared.imageFromMemoryCache(for: url, targetSize: next.target) { setCover(ready); return }
        request = Task { @MainActor [weak self] in
            let image = await ImageCache.shared.image(for: url, targetSize: next.target)
            guard !Task.isCancelled, let self, self.sketch?.url == url, let image else { return }
            self.setCover(image)
        }
    }

    private func setCover(_ image: NSImage) {
        guard let sketch, let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        hasCover = true
        still {
            if case .panel = sketch.finish { picture?.contents = bitmap } else { cover.contents = bitmap }
        }
        requestTint(sketch, image: bitmap)
    }

    // MARK: Color de la carátula

    /// Lo que ya se conoce, para que una tarjeta que vuelve no cambie de color a la vista.
    private func paintTint(_ next: CardSketch) {
        switch next.finish {
        case .plain: break
        case .scrim(_, let cover, let session):
            paintScrim(cover.flatMap { HomeCoverColorStore.shared.cached(url: $0, session: session) ?? nil })
        case .panel(let style, let cover, let session):
            wash = HomeCollectionCardPalette.make(style).washed
                ? cover.flatMap { HomeCoverWashStore.shared.cached(url: $0, session: session) ?? nil } : nil
        }
    }

    private func paintScrim(_ color: HomeAmbientRGB?) {
        let base = HomeCoverScrim.color(cover: color)
        scrim?.colors = HomeCoverScrim.stops.map { base.nsColor.withAlphaComponent($0.alpha).cgColor }
    }

    private func requestTint(_ sketch: CardSketch, image: CGImage) {
        tint?.cancel()
        switch sketch.finish {
        case .plain: break
        case .scrim(_, let cover?, let session):
            guard HomeCoverColorStore.shared.cached(url: cover, session: session) == nil else { return }
            tint = Task { @MainActor [weak self] in
                let color = await HomeCoverColorStore.shared.color(url: cover, session: session, image: { image })
                guard !Task.isCancelled, let self, self.sketch?.finish == sketch.finish else { return }
                self.still { self.paintScrim(color) }
            }
        case .panel(let style, let cover?, let session):
            guard HomeCollectionCardPalette.make(style).washed, wash == nil else { return }
            tint = Task { @MainActor [weak self] in
                let image = await HomeCoverWashStore.shared.wash(url: cover, session: session, image: { image })
                guard !Task.isCancelled, let self, let image, self.sketch?.finish == sketch.finish else { return }
                self.wash = image
                self.still { self.drawText() }
            }
        case .scrim, .panel: break
        }
    }

    // MARK: Textos

    private var backingScale: CGFloat { window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }

    /// Una imagen con sólo la zona de los textos: del tamaño de toda la tarjeta costaría memoria por nada.
    private func drawText() {
        guard let sketch else { return }
        let scale = backingScale
        drawnScale = scale
        var area = sketch.elements.reduce(CGRect.null) { $0.union($1.frame) }.insetBy(dx: -2, dy: -2).integral
        var palette: HomeCollectionCardPalette?
        if case .panel(let style, _, _) = sketch.finish {
            palette = .make(style)
            area = CGRect(x: 0, y: sketch.artwork.maxY, width: sketch.artwork.width, height: HomeCollectionCardMetrics.panelHeight)
        }
        guard !area.isNull, area.width > 0, area.height > 0,
              let context = CGContext(data: nil, width: Int((area.width * scale).rounded(.up)), height: Int((area.height * scale).rounded(.up)),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { text.contents = nil; return }
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if let palette { drawPanel(palette, in: area, context: context) }
            TrackRowElement.draw(sketch.elements, in: self, scale: scale)
        }
        NSGraphicsContext.restoreGraphicsState()
        text.frame = area
        text.contentsScale = scale
        let image = context.makeImage()
        text.contents = image
        if let memoryKey, let image {
            CardSketchMemory.remember(.init(sketch: sketch, text: image, frame: area, scale: scale, isDark: isDark), for: memoryKey)
        }
    }

    private func drawPanel(_ palette: HomeCollectionCardPalette, in area: CGRect, context: CGContext) {
        let radius = HomeCollectionCardMetrics.cornerRadius, bleed = HomeCollectionCardMetrics.washBleed
        let shape = CGRect(x: area.minX, y: area.minY - radius, width: area.width, height: area.height + radius)
        context.saveGState()
        context.addPath(CGPath(roundedRect: shape, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        context.setFillColor(palette.panel.cgColor)
        context.fill(area)
        if palette.washed, let wash {
            // Llena el panel más 34 pt por lado, para que no se vean los bordes del desenfoque.
            let place = area.insetBy(dx: -bleed, dy: -bleed)
            let fill = max(place.width / CGFloat(wash.width), place.height / CGFloat(wash.height))
            let size = CGSize(width: CGFloat(wash.width) * fill, height: CGFloat(wash.height) * fill)
            NSImage(cgImage: wash, size: size).draw(in: CGRect(x: place.midX - size.width / 2, y: place.midY - size.height / 2,
                                                               width: size.width, height: size.height),
                                                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            context.setFillColor(HomeCollectionCardPalette.veil.cgColor)
            context.fill(area)
        }
        context.restoreGState()
    }

    override func setFrameSize(_ size: NSSize) {
        let changed = size != frame.size
        super.setFrameSize(size)
        if changed, isResting { onResize?(); updateVisibility() }
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if isResting, backingScale != drawnScale { still { drawText() } }
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        guard isResting, let sketch else { return }
        still { layoutCover(sketch); drawText() }
    }

    /// Capas a la vista: es lo que cuesta tener una tarjeta quieta.
    var visibleLayerCountForTesting: Int {
        [cover, text, picture, scrim, plate].compactMap { $0 }.filter { !$0.isHidden }.count
    }
    var hasCoverForTesting: Bool { hasCover }
}
