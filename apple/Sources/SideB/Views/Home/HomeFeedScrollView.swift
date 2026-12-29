import AppKit

/// Scroll view for Home feed content that must never expose a horizontal scroller.
/// AppKit may tile a scroll view again and recreate its scrollers, so enforce the
/// invariant at both the public setters and the end of tiling.
@MainActor
class HomeFeedScrollView: NSScrollView {
    var onViewportLayout: (() -> Void)?
    /// Sólo las filas: sin barra horizontal AppKit ignora `scrollToItems` y les quita las acciones de VoiceOver.
    var needsHorizontalScroller: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        scrollerStyle = .overlay
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    /// Con un mouse común, o con «Mostrar siempre» en Ajustes del Sistema, macOS usa la barra clásica: ocupa 17 puntos y
    /// achicaba la página y las tarjetas, incluso donde la barra no se muestra (FIX-450). También se aplica si el ajuste
    /// cambia con la app abierta.
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { super.scrollerStyle = .overlay }
    }

    override func layout() {
        super.layout()
        onViewportLayout?()
    }

    override var hasHorizontalScroller: Bool {
        get { needsHorizontalScroller }
        set { if super.hasHorizontalScroller != needsHorizontalScroller { super.hasHorizontalScroller = needsHorizontalScroller } }
    }

    override var horizontalScroller: NSScroller? {
        get { needsHorizontalScroller ? super.horizontalScroller : nil }
        set {
            if needsHorizontalScroller { if let newValue { super.horizontalScroller = newValue } }
            else if super.horizontalScroller != nil { super.horizontalScroller = nil }
        }
    }

    override func tile() {
        super.tile()
        if super.hasHorizontalScroller != needsHorizontalScroller { super.hasHorizontalScroller = needsHorizontalScroller }
        if !needsHorizontalScroller, super.horizontalScroller != nil { super.horizontalScroller = nil }
    }
}

/// Fila horizontal dentro de una página.
///
/// macOS desplaza en un hilo aparte, a la velocidad de la pantalla, sólo las áreas que no intervienen los eventos. Una
/// fila tiene que intervenir: AppKit no le pasa a la página el gesto vertical que empieza sobre la fila, se lo traga. Por
/// eso declara que sigue siendo compatible; sin esa declaración macOS la desplaza en el modo antiguo y salta cuadros
/// (FIX-445).
@MainActor
class RailScrollView: HomeFeedScrollView, HorizontalNavigationGestureOwner {
    var ownsHorizontalNavigationGesture: Bool { true }
    override class var isCompatibleWithResponsiveScrolling: Bool { true }
    override var needsHorizontalScroller: Bool { true }
    /// La fila muestra su barra mientras se mueve; si no, existe pero no se dibuja.
    var showsScroller: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        verticalScrollElasticity = .none
        horizontalScrollElasticity = .allowed
        if !showsScroller { horizontalScroller = InvisibleScroller() }
        hasHorizontalScroller = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    /// Se decide evento por evento y sin recordar nada. Los que no se mueven (apoyar los dedos, soltar) son siempre de la
    /// fila: si recibe el comienzo y no el final queda esperando y se traga los gestos siguientes. Recordar el eje de todo
    /// el gesto perdía uno de cada tres; así, ninguno de 56 seguidos. AppKit igual sigue el gesto entero con quien recibió
    /// el primer movimiento.
    override func scrollWheel(with event: NSEvent) {
        guard abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) else { return super.scrollWheel(with: event) }
        if let page = enclosingVerticalScrollView() { page.scrollWheel(with: event) } else { nextResponder?.scrollWheel(with: event) }
    }

    func enclosingVerticalScrollView() -> NSScrollView? {
        var outer = superview?.enclosingScrollView
        while let rail = outer as? RailScrollView { outer = rail.superview?.enclosingScrollView }
        return outer
    }
}

/// La misma fila con su barra a la vista mientras se mueve.
final class IndicatedRailScrollView: RailScrollView {
    override var showsScroller: Bool { true }
}

/// Está para AppKit y VoiceOver; en pantalla no se ve ni recibe clics.
private final class InvisibleScroller: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { self == InvisibleScroller.self }
    override func draw(_ dirtyRect: NSRect) {}
    override func drawKnob() {}
    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
