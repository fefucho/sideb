import SwiftUI

/// Área de páginas. A los costados no hay margen ni desvanecimiento (FIX-362): lo que se desplaza en horizontal llega
/// hasta el borde de la ventana, de la sidebar nativa o del panel Ahora suena y se corta ahí, como si pasara por
/// debajo del borde. Arriba y abajo se conserva el margen de 6 pt del marco de FIX-354; el borde opcional
/// (`ContentBorderStyle`) sólo se dibuja en esos dos lados, porque a los costados no queda un panel que delimitar.
struct ContentEdgeFrame: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage(HomeAppearance.contentBorderKey, store: HomeAppearance.preferences) private var borderRaw = ContentBorderStyle.default.rawValue

    func body(content: Content) -> some View {
        let opacity = ContentBorderStyle.resolve(borderRaw)
            .strokeOpacity(highContrast: reduceTransparency || contrast == .increased)
        content
            .clipped()
            .overlay(alignment: .top) { hairline(opacity) }
            .overlay(alignment: .bottom) { hairline(opacity) }
            .padding(.vertical, ShellLayout.contentFrameInset)
    }

    @ViewBuilder private func hairline(_ opacity: Double) -> some View {
        if opacity > 0 {
            Rectangle().fill(.white.opacity(opacity)).frame(height: 0.5)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct TrailingOverlapKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// Ancho de la página que queda tapado por el reproductor lateral; 0 con el panel cerrado o superpuesto.
    var sideBTrailingOverlap: CGFloat {
        get { self[TrailingOverlapKey.self] }
        set { self[TrailingOverlapKey.self] = newValue }
    }
}

private struct HorizontalBleed: ViewModifier {
    let inset: CGFloat
    @Environment(\.sideBTrailingOverlap) private var overlap

    func body(content: Content) -> some View {
        content
            .contentMargins(.trailing, overlap > 0 ? overlap : nil, for: .scrollContent)
            .padding(.leading, -inset)
            .padding(.trailing, -(inset + overlap))
    }
}

private struct TrailingOverlapClearance: ViewModifier {
    @Environment(\.sideBTrailingOverlap) private var overlap

    func body(content: Content) -> some View {
        content
            .environment(\.sideBTrailingOverlap, 0)
            .padding(.trailing, overlap)
    }
}

private struct TrailingOverlapPadding: ViewModifier {
    @Environment(\.sideBTrailingOverlap) private var overlap

    func body(content: Content) -> some View { content.padding(.trailing, overlap) }
}

extension View {
    /// Extiende el viewport de un scroll horizontal hasta ambos bordes del área de páginas anulando el margen lateral
    /// de la página (FIX-362). El margen se repone como padding horizontal DENTRO del contenido desplazable: en reposo
    /// la primera tarjeta queda alineada con la página y al desplazar el contenido llega al borde y pasa por debajo.
    /// Con el reproductor lateral abierto cruza además por debajo del panel, y el final del recorrido suma ese tramo
    /// para que la última tarjeta termine a la vista (FIX-433).
    func horizontalBleed(_ inset: CGFloat) -> some View { modifier(HorizontalBleed(inset: inset)) }

    /// Páginas sin carriles horizontales: nada de lo suyo tiene que pasar por debajo del reproductor lateral, así que
    /// devuelven el tramo solapado y su contenido termina antes del panel.
    func clearsTrailingOverlap() -> some View { modifier(TrailingOverlapClearance()) }

    /// Contenido fijo dentro de una página con carriles: conserva el margen real sin tocar el valor que leen los carriles.
    func trailingOverlapPadding() -> some View { modifier(TrailingOverlapPadding()) }

    func contentEdgeFrame() -> some View { modifier(ContentEdgeFrame()) }
}
