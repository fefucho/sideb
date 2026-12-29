import SwiftUI

/// Cuánto mide cada cosa mientras se mueve la barra lateral (FIX-447, FIX-448).
///
/// Al abrir o cerrar la barra, macOS cambia el ancho de su columna en cada cuadro. Si la página lo sigue, vuelve a
/// acomodarse y a dibujar todos sus textos en cada uno. Acá la página cambia de ancho una sola vez y durante la animación
/// sólo se corre de lugar. Lo que va por encima (pantalla completa, su fondo, el panel) mide siempre la ventana entera.
@MainActor @Observable final class PageWidthHold {
    /// Ancho fijo durante una transición; `nil` sigue a su columna, como al arrastrar un borde.
    private(set) var width: CGFloat?
    /// Parte de `width` que va a terminar fuera de la ventana. Los carriles la siguen ocupando, así que al abrir la
    /// barra no queda una franja vacía a la derecha; lo demás ya se acomodó al ancho final.
    private(set) var overlap: CGFloat = 0
    /// Con la pantalla completa entrando o saliendo la página no se mueve: se apoya en el borde derecho, que está quieto.
    private(set) var isTrailing = false
    /// Ancho de la ventana.
    private(set) var full: CGFloat = 0
    /// Lugar que la pantalla completa le deja a la barra lateral. Cambia en cada cuadro, a la par de su borde: leerlo
    /// sólo en la vista más chica posible.
    private(set) var reserve: CGFloat = 0
    /// Ancho de la columna cuando está quieta, en pasos gruesos: lo lee la ventana entera.
    private(set) var settledColumn: CGFloat = 0

    @ObservationIgnored private var column: CGFloat = 0
    @ObservationIgnored private var sidebar: CGFloat = 0
    @ObservationIgnored private var isExpanded = true
    @ObservationIgnored private var isCovered = false
    @ObservationIgnored private var start: (column: CGFloat, reserve: CGFloat) = (0, 0)
    @ObservationIgnored private var deadline: Task<Void, Never>?
    /// La animación más larga dura 0,42 s. Pasado esto manda el ancho real, haya terminado como haya terminado.
    @ObservationIgnored private let limit: Duration

    init(limit: Duration = .milliseconds(700)) { self.limit = limit }

    private var isMoving: Bool { deadline != nil }
    /// Ancho de la columna cuando la barra termine de moverse.
    private var target: CGFloat { full - (isExpanded ? sidebar : 0) }

    func report(window width: CGFloat) {
        if width > 1, width != full { withoutAnimation { full = width } }
    }

    /// Cada cambio de ancho de la columna.
    func report(column width: CGFloat) {
        guard width > 1 else { return }
        column = width
        guard isMoving else {
            measureSidebar()
            if isCovered { follow(isExpanded ? sidebar : 0) } else { settle() }
            return
        }
        if isCovered {
            let distance = target - start.column
            let progress = abs(distance) < 0.05 ? 1 : min(1, max(0, (column - start.column) / distance))
            follow(start.reserve + ((isExpanded ? sidebar : 0) - start.reserve) * progress)
        }
        // Sólo al llegar justo: soltarla un punto antes la haría seguir a la columna en los últimos cuadros.
        if abs(column - target) < 0.05 { finish() }
    }

    /// Se abrió o se cerró la barra lateral. `sidebar`: lo que ocupa abierta.
    func sidebarChanged(expanded: Bool, sidebar: CGFloat) {
        if self.sidebar == 0 { self.sidebar = sidebar }
        guard expanded != isExpanded else { return }
        isExpanded = expanded
        guard column > 1, full > 1 else { return }
        if !isCovered { hold(full, overlap: expanded ? self.sidebar : 0) }
        begin()
    }

    /// El reproductor a pantalla completa tapa la página y cierra la barra lateral; al salir, la barra vuelve a como estaba.
    func covered(_ covered: Bool) {
        guard covered != isCovered, column > 1, full > 1 else { isCovered = covered; return }
        isCovered = covered
        hold(covered && !isMoving ? column : target, isTrailing: true)
        if covered { follow(0) }
        begin()
    }

    private func hold(_ width: CGFloat?, overlap: CGFloat = 0, isTrailing: Bool = false) {
        withoutAnimation {
            if self.width != width { self.width = width }
            if self.overlap != overlap { self.overlap = overlap }
            if self.isTrailing != isTrailing { self.isTrailing = isTrailing }
        }
    }

    private func follow(_ value: CGFloat) {
        if reserve != value { reserve = value }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    private func begin() {
        start = (column, reserve)
        deadline?.cancel()
        deadline = Task { [weak self, limit] in
            try? await Task.sleep(for: limit)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func finish() {
        deadline?.cancel()
        deadline = nil
        measureSidebar()
        // Tapada, la página conserva su ancho. Destapada, la pantalla completa ya no está y no reserva nada.
        guard !isCovered else { return follow(isExpanded ? sidebar : 0) }
        hold(nil)
        follow(0)
        settle()
    }

    /// Lo que de verdad ocupa la barra, para acertarle a la próxima.
    private func measureSidebar() {
        if isExpanded, full > column { sidebar = full - column }
    }

    private func settle() {
        let stepped = (column / 8).rounded(.down) * 8
        if settledColumn != stepped { settledColumn = stepped }
    }
}

/// La página con el ancho que le da `PageWidthHold`.
struct HeldPageWidth: ViewModifier {
    let hold: PageWidthHold

    func body(content: Content) -> some View {
        HeldWidthLayout(width: hold.width, isTrailing: hold.isTrailing) {
            content.environment(\.sideBTrailingOverlap, hold.overlap)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { hold.report(column: $0) }
    }
}

/// Lo que va por encima de la página mide siempre la ventana entera y pasa por debajo de la barra lateral: abrirla o
/// cerrarla no lo mueve ni lo vuelve a acomodar.
struct WindowWideSurface: ViewModifier {
    let hold: PageWidthHold

    func body(content: Content) -> some View {
        HeldWidthLayout(width: hold.full > 1 ? hold.full : nil, isTrailing: true) { content }
    }
}

/// Lo único que se reevalúa mientras la barra lateral se mueve sobre la pantalla completa.
struct SidebarReserveReader<Content: View>: View {
    let hold: PageWidthHold?
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View { content(hold?.reserve ?? 0) }
}

private struct HeldWidthLayout: Layout {
    let width: CGFloat?
    var isTrailing = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 800, height: 600))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let origin = isTrailing ? CGPoint(x: bounds.maxX, y: bounds.minY) : bounds.origin
        for view in subviews {
            view.place(at: origin, anchor: isTrailing ? .topTrailing : .topLeading,
                       proposal: .init(width: width ?? bounds.width, height: bounds.height))
        }
    }
}
