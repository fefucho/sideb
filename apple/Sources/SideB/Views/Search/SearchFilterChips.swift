import SwiftUI
import SideBCore

/// Tira horizontal de categorías. Llega a ambos bordes del área de páginas y se corta ahí, sin desvanecimiento
/// (FIX-362, reemplaza la máscara de FIX-246): `edgeBleed` anula el margen de la página y lo repone dentro del scroll.
struct SearchFilterChips: View {
    let chips: [SearchChipRecord]
    var gestureRegionActive = true
    /// Margen lateral de la página a anular a cada lado (se repone dentro del contenido del scroll).
    var edgeBleed: CGFloat = 0
    let onSelect: (SearchChipRecord) -> Void

    /// El filtro que vuelve a mostrar todo llega sin nombre.
    static func title(of chip: SearchChipRecord) -> String {
        chip.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.text("search.filter.all") : ProviderText.label(chip.title)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SideBControlMetrics.categorySpacing) {
                ForEach(chips, id: \.id) { chip in
                    Button(Self.title(of: chip)) { onSelect(chip) }
                        .buttonStyle(SideBControlStyle(size: .category, selected: chip.selected))
                        .accessibilityAddTraits(chip.selected ? .isSelected : [])
                }
            }.padding(.vertical, 4)
            .padding(.horizontal, edgeBleed)
        }
        .horizontalBleed(edgeBleed)
        // Sombras y anillo de foco de las cápsulas no se recortan contra el scroll; el área de páginas corta a los costados.
        .scrollClipDisabled()
        .windowGestureRegion(.horizontalContent, active: gestureRegionActive)
        .frame(height: chips.isEmpty ? 0 : SideBControlMetrics.categoryHeight + 8)
        .accessibilityIdentifier("search-filter-chips")
    }
}
