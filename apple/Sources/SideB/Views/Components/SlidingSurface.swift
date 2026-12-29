import AppKit
import SwiftUI

/// Superficie grande que entra y sale: el panel Ahora suena, la pantalla completa, su fondo (FIX-447).
///
/// Animar desplazamiento y opacidad con SwiftUI hace que la app recalcule la superficie en cada cuadro, y con todo lo
/// que tiene adentro no llega. Acá el contenido se arma una vez, ya en su lugar final, y lo único que se mueve es su
/// capa: lo hace el sistema de ventanas, a la velocidad de la pantalla, aunque la app esté ocupada.
struct SlidingSurface<Content: View>: NSViewRepresentable {
    let isPresented: Bool
    /// De dónde viene al aparecer y hacia dónde se va.
    var travel = CGSize.zero
    /// Otra cosa ocupa la misma superficie: vuelve a entrar.
    var identity: AnyHashable = 0
    let content: Content

    init(isPresented: Bool, travel: CGSize = .zero, identity: AnyHashable = 0, @ViewBuilder content: () -> Content) {
        self.isPresented = isPresented
        self.travel = travel
        self.identity = identity
        self.content = content()
    }

    func makeNSView(context: Context) -> SlidingSurfaceView {
        let view = SlidingSurfaceView()
        apply(to: view, context: context)
        return view
    }

    func updateNSView(_ view: SlidingSurfaceView, context: Context) { apply(to: view, context: context) }

    private func apply(to view: SlidingSurfaceView, context: Context) {
        view.setContent(AnyView(content.environment(\.self, context.environment)))
        view.travel = context.environment.accessibilityReduceMotion ? .zero : travel
        view.present(isPresented, identity: identity, animated: !context.transaction.disablesAnimations)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SlidingSurfaceView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 800, height: 600))
    }

    static func dismantleNSView(_ view: SlidingSurfaceView, coordinator: ()) { view.setContent(AnyView(EmptyView())) }
}

enum SlidingSurfaceTiming {
    static let opening = 0.3
    static let closing = 0.18
}

@MainActor final class SlidingSurfaceView: NSView {
    private let host = NSHostingView(rootView: AnyView(EmptyView()))
    private(set) var isPresented = false
    private var identity: AnyHashable?
    private var generation = 0
    private var waitsForWindow = false
    var travel = CGSize.zero
    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        host.sizingOptions = []
        host.safeAreaRegions = []
        addSubview(host)
        isHidden = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    func setContent(_ content: AnyView) { host.rootView = content }

    override func layout() {
        super.layout()
        if host.frame != bounds { host.frame = bounds }
        // Fuera de la ventana una animación no corre: la entrada espera al primer cuadro en que ya está adentro.
        if waitsForWindow, window != nil { waitsForWindow = false; if isPresented { move(true) } }
    }

    func present(_ presented: Bool, identity: AnyHashable, animated: Bool) {
        let replaces = presented && isPresented && self.identity != nil && self.identity != identity
        self.identity = identity
        guard presented != isPresented || replaces else { return }
        isPresented = presented
        generation &+= 1
        let current = generation
        guard animated else {
            layer?.removeAllAnimations()
            isHidden = !presented
            return
        }
        if presented { isHidden = false }
        if presented, window == nil { waitsForWindow = true; needsLayout = true; return }
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == current, !presented else { return }
                self.isHidden = true
                self.layer?.removeAllAnimations()
            }
        }
        move(presented)
        CATransaction.commit()
    }

    /// La capa ya está en su lugar definitivo: la animación sólo cambia dónde se la ve mientras dura. Empieza recién
    /// cuando se publica el cuadro, así que lo que tarde en armarse el contenido no se come el movimiento.
    private func move(_ presented: Bool) {
        guard let layer else { return }
        let isDownward = layer.superlayer?.contentsAreFlipped() ?? true
        let hidden: [(String, CGFloat, CGFloat)] = [
            ("opacity", 0, 1),
            ("transform.translation.x", travel.width, 0),
            ("transform.translation.y", isDownward ? travel.height : -travel.height, 0)
        ]
        for (path, away, home) in hidden where away != home {
            let animation = CABasicAnimation(keyPath: path)
            animation.fromValue = presented ? away : home
            animation.toValue = presented ? home : away
            animation.duration = presented ? SlidingSurfaceTiming.opening : SlidingSurfaceTiming.closing
            animation.timingFunction = presented ? CAMediaTimingFunction(controlPoints: 0.25, 1, 0.5, 1) : CAMediaTimingFunction(name: .easeOut)
            animation.fillMode = .both
            animation.isRemovedOnCompletion = presented
            // Hasta la velocidad máxima de la pantalla.
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            layer.add(animation, forKey: path)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { isPresented ? super.hitTest(point) : nil }
    override func accessibilityChildren() -> [Any]? { isPresented ? [host] : [] }
}
