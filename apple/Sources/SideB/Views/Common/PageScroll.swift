import AppKit
import SwiftUI

/// Página corta de SwiftUI, o fila horizontal corta, con el desplazamiento nativo de macOS.
///
/// El `ScrollView` de SwiftUI espera al hilo principal en cada cuadro, y ese tiene que recalcular disposición, foco y
/// zonas de arrastre de la ventana: con la app real maximizada, Biblioteca quedaba en 62 cuadros por segundo y la barra
/// lateral en 68 (FIX-444). Acá el contenido se acomoda una sola vez y macOS desplaza la capa ya dibujada en un hilo
/// aparte, sin esperar a la app.
///
/// Arma todo su contenido de entrada, así que sirve para lo que tiene un tamaño corto y conocido. Lo que puede crecer
/// con la biblioteca usa las cuadrículas y tablas nativas, que sólo arman lo que se ve.
struct PageScroll<Content: View>: NSViewRepresentable {
    var axis: Axis = .vertical
    var showsIndicators = true
    /// Al cambiar vuelve al principio.
    var resetIdentity: AnyHashable = 0
    /// Tramo tapado por el reproductor lateral: la barra de desplazamiento termina antes.
    var trailingOverlap: CGFloat = 0
    /// Dónde empieza la primera vez.
    var initialOffset: CGFloat = 0
    /// Dónde quedó, cuando se detiene.
    var onRest: ((CGFloat) -> Void)?
    /// Se evalúa en el cuerpo de quien la usa: así SwiftUI sabe de qué datos depende.
    let content: Content

    init(_ axis: Axis = .vertical, showsIndicators: Bool = true, resetIdentity: AnyHashable = 0, trailingOverlap: CGFloat = 0,
         initialOffset: CGFloat = 0, onRest: ((CGFloat) -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.axis = axis
        self.showsIndicators = showsIndicators
        self.resetIdentity = resetIdentity
        self.trailingOverlap = trailingOverlap
        self.initialOffset = initialOffset
        self.onRest = onRest
        self.content = content()
    }

    func makeCoordinator() -> PageScrollHost { PageScrollHost(axis: axis, showsIndicators: showsIndicators) }

    func makeNSView(context: Context) -> HomeFeedScrollView {
        let page = context.coordinator
        page.pendingOffset = initialOffset
        page.resetIdentity = resetIdentity
        update(page, environment: context.environment)
        return page.scroll
    }

    func updateNSView(_ scroll: HomeFeedScrollView, context: Context) {
        let page = context.coordinator
        update(page, environment: context.environment)
        if page.resetIdentity != resetIdentity {
            page.resetIdentity = resetIdentity
            page.scrollToStart()
        }
    }

    private func update(_ page: PageScrollHost, environment: EnvironmentValues) {
        page.onRest = onRest
        if axis == .vertical, page.scroll.scrollerInsets.right != trailingOverlap { page.scroll.scrollerInsets.right = trailingOverlap }
        // La vista alojada empieza otro árbol: sin esto perdería el idioma, la página activa y el resto del entorno.
        page.setContent(AnyView(content.environment(\.self, environment)))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: HomeFeedScrollView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 800,
               height: axis == .horizontal ? max(1, context.coordinator.measured.height) : proposal.height ?? 600)
    }

    static func dismantleNSView(_ scroll: HomeFeedScrollView, coordinator: PageScrollHost) { coordinator.dismantle() }
}

/// Lo que hay detrás de `PageScroll`: el documento es una sola vista de SwiftUI del tamaño de todo el contenido.
@MainActor
final class PageScrollHost: NSObject {
    let scroll: HomeFeedScrollView
    private let axis: Axis
    private let document = PageScrollDocument()
    private let host = PageHostingView(rootView: AnyView(EmptyView()))
    private(set) var measured = CGSize.zero
    fileprivate var resetIdentity: AnyHashable = 0
    /// Posición pedida antes de que el contenido tenga su alto.
    var pendingOffset: CGFloat = 0
    var onRest: ((CGFloat) -> Void)?

    init(axis: Axis, showsIndicators: Bool) {
        self.axis = axis
        scroll = axis == .vertical ? HomeFeedScrollView() : RailScrollView()
        super.init()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = axis == .vertical && showsIndicators
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.verticalScrollElasticity = axis == .vertical ? .allowed : .none
        scroll.horizontalScrollElasticity = axis == .horizontal ? .allowed : .none
        host.sizingOptions = []
        host.safeAreaRegions = []
        document.addSubview(host)
        scroll.documentView = document
        scroll.onViewportLayout = { [weak self] in self?.arrange() }
        NotificationCenter.default.addObserver(self, selector: #selector(didRest), name: ScrollHydration.didRest, object: nil)
    }

    func setContent(_ content: AnyView) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            host.rootView = AnyView(content
                .fixedSize(horizontal: axis == .horizontal, vertical: true)
                .frame(maxWidth: axis == .vertical ? .infinity : nil, alignment: .topLeading)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] size in self?.contentMeasured(size) }
                // El mínimo en cero la deja apoyada arriba aunque todavía no se sepa su alto; sin él quedaría centrada.
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading))
        }
    }

    private func contentMeasured(_ size: CGSize) {
        guard size.height > 0, abs(size.height - measured.height) > 0.5 || abs(size.width - measured.width) > 0.5 else { return }
        let changesHeight = abs(size.height - measured.height) > 0.5
        measured = size
        arrange()
        if axis == .horizontal, changesHeight { scroll.invalidateIntrinsicContentSize() }
    }

    private func arrange() {
        let viewport = scroll.contentView.bounds.size
        guard viewport.width > 1, viewport.height > 1 else { return }
        let size = axis == .vertical
            ? CGSize(width: viewport.width, height: max(viewport.height, measured.height.rounded(.up)))
            : CGSize(width: max(viewport.width, measured.width.rounded(.up)), height: viewport.height)
        if document.frame.size != size {
            document.setFrameSize(size)
            host.frame = document.bounds
        }
        guard pendingOffset > 0, measured.height > 0 else { return }
        let offset = pendingOffset
        pendingOffset = 0
        move(to: offset)
    }

    func scrollToStart() { pendingOffset = 0; move(to: 0) }

    private func move(to offset: CGFloat) {
        let clip = scroll.contentView
        let target = axis == .vertical ? NSPoint(x: 0, y: offset) : NSPoint(x: offset, y: 0)
        clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: target, size: clip.bounds.size)).origin)
        scroll.reflectScrolledClipView(clip)
    }

    @objc private func didRest() {
        let origin = scroll.contentView.bounds.origin
        onRest?(axis == .vertical ? origin.y : origin.x)
    }

    func dismantle() {
        didRest()
        NotificationCenter.default.removeObserver(self)
        scroll.onViewportLayout = nil
        onRest = nil
        host.rootView = AnyView(EmptyView())
    }
}

/// En cada cuadro de un desplazamiento macOS le pregunta a lo que pasa bajo la barra de título si acepta el foco, para
/// saber por dónde se arrastra la ventana. SwiftUI contesta recorriendo toda la página: en movimiento vale la última
/// respuesta, que no puede cambiar porque nadie está usando los controles.
@MainActor final class PageHostingView: NSHostingView<AnyView> {
    private var acceptsFocus: Bool?
    override var acceptsFirstResponder: Bool {
        if ScrollHydration.shared.isMoving, let acceptsFocus { return acceptsFocus }
        let answer = super.acceptsFirstResponder
        acceptsFocus = answer
        return answer
    }
}

@MainActor private final class PageScrollDocument: NSView {
    override var isFlipped: Bool { true }
    /// Todo el contenido ya está armado. Sin redefinir esto macOS no lo sabe y cada paso espera al hilo principal: es la
    /// diferencia entre 62 y 120 cuadros por segundo. Las tablas y cuadrículas nativas ya lo hacen por su cuenta.
    override func prepareContent(in rect: NSRect) { super.prepareContent(in: bounds) }
}
