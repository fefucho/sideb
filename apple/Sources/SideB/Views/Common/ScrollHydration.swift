import AppKit
import SwiftUI

/// Regla única de carga de la app: una lista sabe cuántos elementos tiene, pero sólo arma los que se llegan a mirar.
///
/// Rápido no se arma ni se pide nada: quedan los lugares vacíos. Lento, lo que entre en un par de milisegundos por
/// paso. Quieta, se completa lo que está a la vista. Lo que ya se armó no vuelve a pasar por acá.
///
/// Hay una sola instancia porque hay un solo hilo de interfaz: escucha a la vez todas las áreas desplazables,
/// verticales y horizontales, de AppKit y de SwiftUI. Una lista nueva no necesita registrarse; sólo usa una de estas
/// piezas: `HydratedCollectionItem` (tarjetas), `place(in:kind:)` (filas de tabla) o `HydratedContent` (SwiftUI).
/// Si armar una pieza cuesta más que un cuadro, da además su dibujo sin controles. En AppKit (`CardSketch`) la tarjeta
/// es ese dibujo también quieta; en SwiftUI (`isCardSketch`) el dibujo se ve en movimiento y quieta, la pieza.
@MainActor
final class ScrollHydration: NSObject {
    /// Trabajo de una vista. Si la vista desaparece, su trabajo también.
    @MainActor final class Ticket {
        fileprivate var work: (() -> Void)?
        fileprivate weak var view: NSView?
        var isPending: Bool { work != nil }
        nonisolated init() {}
        func cancel() { work = nil }
        /// Alguien va a usar esta vista ya: no espera su turno.
        func finishNow() { let work = work; self.work = nil; work?() }
    }

    private struct Entry { weak var ticket: Ticket? }

    static let shared: ScrollHydration = {
        let hydration = ScrollHydration()
        hydration.observeEveryScroll()
        hydration.motion.onFastChange = { ImageCache.shared.gate.setPaused($0) }
        hydration.motion.onRest = { NotificationCenter.default.post(name: ScrollHydration.didRest, object: nil) }
        return hydration
    }()

    private static let restBudget: CFTimeInterval = 0.004
    private static let movingBudget: CFTimeInterval = 0.002
    private let motion = ScrollMotion()
    private var entries: [Entry] = []
    /// Lo que ya se ve dibujado y sólo falta volver interactivo: espera a que todo quede quieto.
    private var resting: [Entry] = []

    /// Todo quedó quieto: momento de actualizar puntero, visibilidad y lo que no cambia mientras se desplaza.
    static let didRest = Notification.Name("ScrollHydrationDidRest")
    /// VoiceOver y la navegación completa por teclado recorren los controles: tienen que existir todos.
    var needsControls: () -> Bool = { NSWorkspace.shared.isVoiceOverEnabled || NSApp?.isFullKeyboardAccessEnabled == true }

    var isMoving: Bool { motion.isMoving }
    var isFast: Bool { motion.isFast }

    override init() {
        super.init()
        motion.onStep = { [weak self] in self?.step() ?? false }
    }

    private func observeEveryScroll() {
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled(_:)),
                                               name: NSScrollView.didLiveScrollNotification, object: nil)
    }

    @objc private func scrolled(_ notification: Notification) {
        guard let clip = (notification.object as? NSScrollView)?.contentView else { return }
        motion.moved(to: clip.bounds.origin, viewport: clip.bounds.size, source: ObjectIdentifier(clip))
    }

    func enqueue(_ ticket: Ticket, work: @escaping () -> Void) {
        let isQueued = ticket.isPending
        ticket.work = work
        if !isQueued { entries.append(Entry(ticket: ticket)) }
        motion.schedule()
    }

    func enqueueAtRest(_ ticket: Ticket, in view: NSView? = nil, work: @escaping () -> Void) {
        ticket.work = work
        ticket.view = view
        resting.append(Entry(ticket: ticket))
        motion.schedule()
    }

    /// Fila de una tabla: mientras se pasa rápido devuelve sólo su lugar, y al frenar pide la fila de verdad.
    func place(in table: NSTableView, kind: ArtworkPlaceholderView.Kind?, insets: NSEdgeInsets = NSEdgeInsets()) -> NSView? {
        guard isFast else { return nil }
        let view = (table.makeView(withIdentifier: ArtworkPlaceholderView.identifier, owner: nil) as? ArtworkPlaceholderView)
            ?? ArtworkPlaceholderView()
        view.identifier = ArtworkPlaceholderView.identifier
        view.kind = kind
        view.insets = insets
        enqueue(view.ticket) { [weak table, weak view] in
            guard let table, let view else { return }
            let row = table.row(for: view)
            guard row >= 0, row < table.numberOfRows else { return }
            table.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: IndexSet(integersIn: 0..<table.numberOfColumns))
            // Acomodarla ahora, y no al dibujar la ventana, hace que su costo cuente en el tiempo de este paso.
            table.view(atColumn: 0, row: row, makeIfNecessary: false)?.layoutSubtreeIfNeeded()
        }
        return view
    }

    /// Devuelve si queda algo por armar.
    private func step() -> Bool {
        guard !motion.isFast else { return hasPending }
        let start = CACurrentMediaTime()
        let budget = motion.isMoving ? Self.movingBudget : Self.restBudget
        while let ticket = next() {
            ticket.finishNow()
            if CACurrentMediaTime() - start > budget { break }
        }
        return hasPending
    }

    private var hasPending: Bool { !entries.isEmpty || !resting.isEmpty }

    /// Primero lo que todavía es un lugar vacío; después, quieta, lo dibujado que está a la vista.
    private func next() -> Ticket? {
        while !entries.isEmpty {
            if let ticket = entries.removeFirst().ticket, ticket.isPending { return ticket }
        }
        guard !motion.isMoving else { return nil }
        resting.removeAll { $0.ticket?.isPending != true }
        guard !resting.isEmpty else { return nil }
        let index = resting.firstIndex { $0.ticket?.view?.visibleRect.isEmpty == false } ?? 0
        return resting.remove(at: index).ticket
    }

    func moveForTesting(_ scroll: NSScrollView, by speed: CGFloat, now: CFTimeInterval) {
        let clip = scroll.contentView
        motion.moved(to: CGPoint(x: 0, y: speed * now), viewport: clip.bounds.size, source: ObjectIdentifier(clip), now: now)
    }
    func stepForTesting() { _ = step() }
    func finishForTesting() {
        motion.stop()
        while hasPending { _ = step() }
    }
}

/// Una tarjeta con controles que puede volver a ser un dibujo cuando nadie la usa.
@MainActor
protocol HydratedCard: NSView {
    /// Sin puntero, foco, selección, carga ni reproducción encima.
    var isIdle: Bool { get }
    /// Avisa cada vez que cambia de estado y queda libre.
    var onIdle: (() -> Void)? { get set }
    func press()
    func showMenu()
}

/// Tarjetas con controles que ya nadie usa, para la próxima que haga falta: crear una cuesta más que un cuadro.
@MainActor
private enum SpareCards {
    private static let limit = 4
    private struct Key: Hashable { let type: ObjectIdentifier, kind: String }
    private static var cards: [Key: [NSView]] = [:]

    static func take<Card: NSView>(_ type: Card.Type, kind: String) -> Card? {
        cards[Key(type: ObjectIdentifier(type), kind: kind)]?.popLast() as? Card
    }
    static func give<Card: NSView>(_ card: Card, kind: String) {
        let key = Key(type: ObjectIdentifier(Card.self), kind: kind)
        guard cards[key, default: []].count < limit else { return }
        cards[key, default: []].append(card)
    }
}

/// Tarjeta de una cuadrícula o de una fila horizontal. Rápido es sólo su lugar; después es un **dibujo**, quieta y en
/// movimiento, y los controles existen nada más en la que se está usando: la que está bajo el puntero, enfocada,
/// elegida, cargando o sonando. macOS revisa cada control en cada cuadro de un desplazamiento, así que lo que cuesta
/// no es armarlos sino tenerlos.
///
/// Sin `sketch` la tarjeta se arma entera cuando le toca, como cualquier vista.
@MainActor
class HydratedCollectionItem<Content: NSView>: NSCollectionViewItem {
    private static var restingDelay: TimeInterval { 0.3 }
    private let ticket = ScrollHydration.Ticket()
    private var id: AnyHashable?
    private var isReady = false
    private var isBuilt = false
    private var isSleepScheduled = false
    private var keepsControls = false
    private var sketch: ((CGSize) -> CardSketch?)?
    private var work: ((Content) -> Void)?
    /// La vista con controles, mientras existe.
    private(set) var loaded: Content?
    var isWaiting: Bool { ticket.isPending }
    /// La vista con controles. Si por ahora es un dibujo, la arma.
    var content: Content { wake() }
    /// La misma vista sabe mostrarse sin controles: se arma así en movimiento y se completa quieta.
    var sketchesItself: Bool { false }
    private(set) var isSketch = false
    /// Una tarjeta destacada no se recicla como una común: cambian sus capas.
    var spareKind = ""
    private var drawing: HydratedItemView { view as! HydratedItemView }

    func makeContent() -> Content { Content(frame: NSRect(origin: .zero, size: view.bounds.size)) }
    /// Recién creada o tomada de las que sobran.
    func didTake(_ content: Content) {}

    override func loadView() {
        let item = HydratedItemView(frame: NSRect(x: 0, y: 0, width: 160, height: 254))
        item.onPress = { [weak self] in
            guard let self, self.work != nil else { return nil }
            return self.wake() as? HydratedCard
        }
        item.onResize = { [weak self] in self?.redraw() }
        view = item
    }

    /// `artwork` es el lugar de la carátula dentro de la tarjeta; `sketch`, su dibujo para un tamaño dado.
    /// `keepsControls`: está sonando o cargando, así que muestra cosas que se mueven.
    func hydrate(id: AnyHashable, artwork: CGRect, radius: CGFloat, keepsControls: Bool = false,
                 sketch: ((CGSize) -> CardSketch?)? = nil, work: @escaping (Content) -> Void) {
        _ = view
        let isSame = isReady && self.id == id
        self.id = id
        self.sketch = sketch
        self.work = work
        self.keepsControls = keepsControls
        drawing.memoryKey = sketch == nil ? nil : .init(id: id, kind: spareKind, type: ObjectIdentifier(Content.self), size: view.bounds.size)
        guard !isSame, ScrollHydration.shared.isMoving else { settle(); return }
        isReady = false
        if sketch != nil { dropControls() } else { loaded?.isHidden = true; isBuilt = false }
        // Lo que ya se vio vuelve como estaba, y al frenar se comprueba que siga igual.
        if !drawing.recall() { drawing.showPlace(artwork, radius: radius) }
        ScrollHydration.shared.enqueue(ticket) { [weak self] in self?.settle() }
    }

    /// Cambió algo de lo que se ve sin que cambie la tarjeta (reproducción, carga).
    func update(keepsControls: Bool, _ change: (Content) -> Void) {
        self.keepsControls = keepsControls
        if isBuilt, let loaded { change(loaded) } else if isReady { wakeIfNeeded() }
    }

    /// Cambió el idioma, el tamaño o un dato: se vuelve a dibujar sólo si el resultado es otro.
    func redraw() {
        guard isReady, !isBuilt, let next = sketch?(view.bounds.size) else { return }
        drawing.memoryKey = id.map { .init(id: $0, kind: spareKind, type: ObjectIdentifier(Content.self), size: view.bounds.size) }
        drawing.show(next)
    }

    private func settle() {
        ticket.cancel()
        isReady = true
        let hydration = ScrollHydration.shared
        if let next = sketch?(view.bounds.size) {
            if isBuilt, let loaded { work?(loaded); return }
            drawing.show(next)
            wakeIfNeeded()
        } else if sketchesItself, hydration.isMoving {
            isSketch = true
            isBuilt = false
            wake()
            hydration.enqueueAtRest(ticket, in: view) { [weak self] in
                self?.isSketch = false
                self?.isBuilt = false
                self?.wake()
            }
        } else {
            isBuilt = false
            wake()
        }
    }

    private func wakeIfNeeded() {
        let hydration = ScrollHydration.shared
        guard keepsControls || isSelected || hydration.needsControls() else { return }
        guard hydration.isMoving else { wake(); return }
        hydration.enqueueAtRest(ticket, in: view) { [weak self] in self?.wake() }
    }

    @discardableResult private func wake() -> Content {
        if isBuilt, let loaded { return loaded }
        ticket.cancel()
        let content = loaded ?? SpareCards.take(Content.self, kind: spareKind) ?? makeContent()
        isBuilt = true
        if loaded == nil {
            loaded = content
            content.frame = view.bounds
            content.autoresizingMask = [.width, .height]
            didTake(content)
            view.addSubview(content)
        }
        content.isHidden = false
        work?(content)
        drawing.isResting = false
        if sketch != nil, let card = content as? HydratedCard {
            card.onIdle = { [weak self] in self?.sleepSoon() }
            sleepSoon()
        }
        return content
    }

    /// Espera a que terminen las transiciones del puntero antes de volver al dibujo.
    private func sleepSoon() {
        guard !isSleepScheduled else { return }
        isSleepScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.restingDelay) { [weak self] in
            guard let self else { return }
            self.isSleepScheduled = false
            self.sleep()
        }
    }

    private func sleep() {
        guard isBuilt, let card = loaded as? HydratedCard, card.isIdle, !keepsControls, !isSelected,
              !ScrollHydration.shared.needsControls() else { return }
        // Con un menú abierto o en pleno desplazamiento no se toca nada.
        guard RunLoop.current.currentMode != .eventTracking, !ScrollHydration.shared.isMoving else { sleepSoon(); return }
        guard let next = sketch?(view.bounds.size) else { return }
        drawing.show(next)
        dropControls()
    }

    func sleepForTesting() { sleep() }

    private func dropControls() {
        isBuilt = false
        guard let loaded else { return }
        self.loaded = nil
        (loaded as? HydratedCard)?.onIdle = nil
        loaded.prepareForReuse()
        loaded.removeFromSuperview()
        SpareCards.give(loaded, kind: spareKind)
    }

    /// Salió de pantalla: lo que faltaba armar ya no hace falta.
    func release() {
        ticket.cancel()
        if sketch != nil { dropControls() }
        drawing.clear()
        drawing.memoryKey = nil
        isSketch = false
        isReady = false
        isBuilt = false
        id = nil
        sketch = nil
        work = nil
        keepsControls = false
    }

    override var isSelected: Bool { didSet { if isSelected, isReady { wakeIfNeeded() } } }
    override func prepareForReuse() { super.prepareForReuse(); release() }
}

/// El dibujo de una tarjeta más lo que hace falta para usarla sin que existan sus controles.
private final class HydratedItemView: CardSketchView {
    var onPress: (() -> HydratedCard?)?

    /// Un clic sobre un dibujo le toca a la tarjeta de verdad.
    override func hitTest(_ point: NSPoint) -> NSView? {
        switch NSApp.currentEvent?.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: if frame.contains(point) { _ = onPress?() }
        default: break
        }
        return super.hitTest(point)
    }

    override func isAccessibilityElement() -> Bool { isResting }
    override func accessibilityRole() -> NSAccessibility.Role? { isResting ? .button : super.accessibilityRole() }
    override func accessibilityLabel() -> String? { isResting ? sketch?.label : super.accessibilityLabel() }
    override func accessibilityPerformPress() -> Bool {
        guard isResting, let card = onPress?() else { return false }
        card.press()
        return true
    }
    override func accessibilityPerformShowMenu() -> Bool {
        guard isResting, let card = onPress?() else { return false }
        card.showMenu()
        return true
    }
}

/// Filas ya armadas de una lista larga: volver a pasar por una no la reconstruye. Guarda un máximo y recicla la que
/// hace más que no se usa. Quieta, deja algunas vacías de reserva: al desplazar sólo hay que llenarlas.
@MainActor
final class RetainedRows<Key: Hashable, Row: NSView> {
    private let limit: Int
    private var rows: [Key: Row] = [:]
    private var order: [Key] = []
    private static var maximumSpare: Int { 6 }
    private var spare: [Row] = []
    private let ticket = ScrollHydration.Ticket()

    init(limit: Int) { self.limit = limit }

    var all: [Row] { Array(rows.values) }
    func contains(_ key: Key) -> Bool { rows[key] != nil }

    /// La fila de esa clave, o una reciclada o nueva para configurar.
    func row(for key: Key, make: @escaping () -> Row) -> Row {
        if let row = rows[key] {
            if order.last != key { order.removeAll { $0 == key }; order.append(key) }
            return row
        }
        var row: Row?
        if rows.count >= limit, let index = order.firstIndex(where: { rows[$0]?.superview == nil }) {
            row = rows.removeValue(forKey: order.remove(at: index))
        }
        let result = row ?? spare.popLast() ?? make()
        rows[key] = result
        order.append(key)
        stock(make)
        return result
    }

    private func stock(_ make: @escaping () -> Row) {
        guard !ticket.isPending, spare.count < min(Self.maximumSpare, limit - rows.count) else { return }
        ScrollHydration.shared.enqueueAtRest(ticket) { [weak self] in
            guard let self, self.spare.count < self.limit - self.rows.count else { return }
            self.spare.append(make())
            self.stock(make)
        }
    }

    func removeAll() { rows.removeAll(); order.removeAll(); spare.removeAll(); ticket.cancel() }
}

/// Fila o tarjeta de SwiftUI: si llega en movimiento, primero ocupa su lugar y se arma después.
struct HydratedContent<Content: View, Placeholder: View>: View {
    private let content: () -> Content
    private let placeholder: () -> Placeholder
    private enum Phase { case place, sketch, ready }
    @State private var phase: Phase
    @State private var ticket = ScrollHydration.Ticket()

    init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.content = content
        self.placeholder = placeholder
        _phase = State(initialValue: Self.current)
    }

    private static var current: Phase {
        ScrollHydration.shared.isFast ? .place : (ScrollHydration.shared.isMoving ? .sketch : .ready)
    }

    var body: some View {
        if phase == .place {
            placeholder()
                .accessibilityHidden(true)
                .onAppear { ScrollHydration.shared.enqueue(ticket) { phase = Self.current } }
                .onDisappear { ticket.cancel() }
        } else {
            content()
                .environment(\.isCardSketch, phase == .sketch)
                .onAppear { if phase == .sketch { ScrollHydration.shared.enqueueAtRest(ticket) { phase = .ready } } }
                .onDisappear { ticket.cancel() }
        }
    }
}

extension HydratedContent where Placeholder == HydrationPlace {
    /// Fila con carátula chica a la izquierda.
    init(row side: CGFloat, height: CGFloat, leading: CGFloat = 0, isRound: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.init(content: content) { HydrationPlace(artwork: CGSize(width: side, height: side), height: height, leading: leading, isRound: isRound, isRow: true) }
    }
    /// Tarjeta con la carátula arriba y el texto debajo. Sin ancho ocupa el de su columna.
    init(card width: CGFloat?, height: CGFloat? = nil, textHeight: CGFloat = 0, isRound: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.init(content: content) {
            HydrationPlace(artwork: width.map { CGSize(width: $0, height: height ?? $0) }, height: textHeight, leading: 0, isRound: isRound, isRow: false)
        }
    }
}

/// Lugar vacío de un elemento de SwiftUI: la forma de la carátula y el mismo tamaño que tendrá, sin texto.
struct HydrationPlace: View {
    let artwork: CGSize?
    let height: CGFloat
    let leading: CGFloat
    let isRound: Bool
    let isRow: Bool
    private var radius: CGFloat {
        isRound ? (artwork?.height ?? 400) / 2 : (isRow ? AppTheme.artworkThumbnailRadius : AppTheme.artworkCardRadius)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.white.opacity(0.06))
        if isRow {
            shape.frame(width: artwork?.width, height: artwork?.height).padding(.leading, leading)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
        } else if let artwork {
            shape.frame(width: artwork.width, height: artwork.height).padding(.bottom, height)
        } else {
            shape.aspectRatio(1, contentMode: .fit).padding(.bottom, height)
        }
    }
}

/// Lugares vacíos de una fila de página: sólo la forma de las carátulas, sin texto.
@MainActor
final class ArtworkPlaceholderView: NSView {
    enum Kind: Equatable {
        case row(side: CGFloat)
        case strip(side: CGFloat, spacing: CGFloat, top: CGFloat, isRound: Bool)
        case grid(columns: Int, rows: Int, rowHeight: CGFloat, spacing: CGFloat, side: CGFloat)
    }
    static let identifier = NSUserInterfaceItemIdentifier("HydrationPlace")
    static let color = NSColor.white.withAlphaComponent(0.06).cgColor
    let ticket = ScrollHydration.Ticket()
    var kind: Kind? { didSet { if oldValue != kind { needsLayout = true } } }
    var insets = NSEdgeInsets() { didSet { needsLayout = true } }
    private let shape = CAShapeLayer()
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        shape.fillColor = Self.color
        shape.actions = ["path": NSNull(), "position": NSNull(), "bounds": NSNull()]
        layer?.addSublayer(shape)
        setAccessibilityHidden(true)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func prepareForReuse() { super.prepareForReuse(); ticket.cancel() }

    override func layout() {
        super.layout()
        let path = CGMutablePath()
        let width = bounds.width - insets.left - insets.right
        switch kind {
        case nil: break
        case .row(let side):
            add(CGRect(x: insets.left, y: (bounds.height - side) / 2, width: side, height: side), radius: AppTheme.artworkThumbnailRadius, to: path)
        case .strip(let side, let spacing, let top, let isRound):
            for x in stride(from: insets.left, to: bounds.width, by: side + spacing) {
                add(CGRect(x: x, y: top, width: side, height: side), radius: isRound ? side / 2 : AppTheme.artworkCardRadius, to: path)
            }
        case .grid(let columns, let rows, let rowHeight, let spacing, let side):
            let column = (width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
            for index in 0..<(columns * rows) {
                let x = insets.left + CGFloat(index / rows) * (column + spacing)
                let y = CGFloat(index % rows) * rowHeight + (rowHeight - side) / 2
                add(CGRect(x: x, y: y, width: side, height: side), radius: AppTheme.artworkThumbnailRadius, to: path)
            }
        }
        shape.frame = bounds
        shape.path = path
    }

    private func add(_ rect: CGRect, radius: CGFloat, to path: CGMutablePath) {
        path.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
    }
}
