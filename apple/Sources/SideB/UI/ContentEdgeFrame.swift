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

extension View {
    /// Extiende el viewport de un scroll horizontal hasta el borde izquierdo del detalle (contra la sidebar nativa)
    /// anulando el margen de la pagina; ese margen debe reponerse como padding inicial DENTRO del contenido.
    func leadingBleed(_ inset: CGFloat) -> some View { padding(.leading, -inset) }

    /// Extiende el viewport de un scroll horizontal hasta ambos bordes del área de páginas anulando el margen lateral
    /// de la página (FIX-362). El margen se repone como padding horizontal DENTRO del contenido desplazable: en reposo
    /// la primera tarjeta queda alineada con la página y al desplazar el contenido llega al borde y pasa por debajo.
    func horizontalBleed(_ inset: CGFloat) -> some View { padding(.horizontal, -inset) }

    func contentEdgeFrame() -> some View { modifier(ContentEdgeFrame()) }
}
