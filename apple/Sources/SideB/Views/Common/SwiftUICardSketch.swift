import AppKit
import SwiftUI

/// El equivalente de `CardSketch` para tarjetas y filas de SwiftUI. La tarjeta es la misma, con la misma carátula y
/// los mismos textos, pero sin lo que la hace interactiva: botones, foco, menús y avisos del puntero. Eso es casi todo
/// lo que cuesta crearla. Lo aplican las piezas compartidas (`MediaArtworkControls`, `mediaCard…`, los menús), así que
/// una tarjeta nueva hecha con ellas ya lo tiene.
private struct CardSketchKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var isCardSketch: Bool {
        get { self[CardSketchKey.self] }
        set { self[CardSketchKey.self] = newValue }
    }
}

private struct CardMenu: ViewModifier {
    @Environment(\.isCardSketch) private var isSketch
    let provider: () -> NSMenu?
    func body(content: Content) -> some View {
        if isSketch { content } else { content.overlay { NativeContextMenuOverlay(menuProvider: provider) } }
    }
}

private struct CardContextMenu<Items: View>: ViewModifier {
    @Environment(\.isCardSketch) private var isSketch
    @ViewBuilder let items: () -> Items
    func body(content: Content) -> some View {
        if isSketch { content } else { content.contextMenu(menuItems: items) }
    }
}

extension View {
    func cardMenu(_ provider: @escaping () -> NSMenu?) -> some View { modifier(CardMenu(provider: provider)) }
    func cardContextMenu<Items: View>(@ViewBuilder _ items: @escaping () -> Items) -> some View {
        modifier(CardContextMenu(items: items))
    }
}
