import AppKit
import SwiftUI

/// Superficies y medidas de la ventana de Configuración. Los fondos son sólidos: el contenido de atrás nunca se
/// transparenta por debajo del texto.
enum SettingsPresentation {
    static let sidebarSurface = Color(red: 17/255, green: 17/255, blue: 21/255)
    static let detailSurface = Color(red: 25/255, green: 25/255, blue: 30/255)

    static let minimumSize = CGSize(width: 780, height: 520)
    static let maximumSize = CGSize(width: 1120, height: 820)
    /// Aire a cada lado: siempre se ve un borde de la ventana oscurecida alrededor.
    static let outerMargin = CGSize(width: 56, height: 48)

    static func panelSize(window: CGSize) -> CGSize {
        CGSize(width: min(maximumSize.width, max(minimumSize.width, window.width - outerMargin.width * 2)),
               height: min(maximumSize.height, max(minimumSize.height, window.height - outerMargin.height * 2)))
    }
}

/// Medida de la ventana. Sólo la lee la hoja abierta: redimensionar no vuelve a evaluar la raíz.
@MainActor @Observable final class SettingsWindowGeometry {
    var window = CGSize(width: 1200, height: 800)
}

struct SettingsPanelFrame: ViewModifier {
    let geometry: SettingsWindowGeometry

    func body(content: Content) -> some View {
        let size = SettingsPresentation.panelSize(window: geometry.window)
        content.frame(width: size.width, height: size.height)
    }
}

/// Velo de toda la ventana mientras Configuración está abierta.
struct SettingsBackdrop: View {
    var body: some View {
        Color(red: 6/255, green: 6/255, blue: 9/255).opacity(0.55)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// Una hoja nativa no se cierra al hacer clic afuera. Se observa sólo la ventana que la presenta, y el clic se consume
/// para que no active lo que hay debajo.
struct SettingsOutsideClick: NSViewRepresentable {
    let onClose: () -> Void

    func makeNSView(context: Context) -> SettingsOutsideClickView { SettingsOutsideClickView() }
    func updateNSView(_ view: SettingsOutsideClickView, context: Context) { view.onClose = onClose }
    static func dismantleNSView(_ view: SettingsOutsideClickView, coordinator: ()) { view.stop() }
}

final class SettingsOutsideClickView: NSView {
    var onClose: (() -> Void)?
    private var monitor: Any?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, self.closesSettings(clickIn: event.window, at: event.locationInWindow) else { return event }
            self.onClose?()
            return nil
        }
    }

    /// Los botones de ventana y el arrastre desde la barra de título siguen siendo del sistema.
    func closesSettings(clickIn clicked: NSWindow?, at point: NSPoint) -> Bool {
        guard let sheet = window, let parent = sheet.sheetParent, clicked === parent,
              sheet.attachedSheet == nil else { return false }
        return parent.contentLayoutRect.contains(point)
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
}
