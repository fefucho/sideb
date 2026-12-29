import SwiftUI

/// Cuadrícula corta para usar dentro de `PageScroll`: entran tantas columnas como permite el ancho mínimo.
///
/// Las cuadrículas y pilas perezosas de SwiftUI estiman su alto y lo corrigen al desplazarse dentro de un `ScrollView`. En `PageScroll` esa
/// corrección nunca llega: las filas quedaban encimadas (FIX-444).
struct TileGrid: Layout {
    var minimum: CGFloat
    var maximum: CGFloat = .infinity
    var spacing: CGFloat = 14
    var lineSpacing: CGFloat = 14

    private func columns(_ width: CGFloat) -> (count: Int, width: CGFloat) {
        let count = max(1, Int((width + spacing) / (minimum + spacing)))
        return (count, max(0, min(maximum, (width - spacing * CGFloat(count - 1)) / CGFloat(count))))
    }

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> (count: Int, tile: CGFloat, heights: [CGFloat]) {
        let (count, tile) = columns(width)
        let heights = stride(from: 0, to: subviews.count, by: count).map { start in
            subviews[start..<min(start + count, subviews.count)].map { $0.sizeThatFits(.init(width: tile, height: nil)).height }.max() ?? 0
        }
        return (count, tile, heights)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 800, height: 0)).width
        let heights = lines(width, subviews).heights
        return CGSize(width: width, height: heights.reduce(0, +) + lineSpacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (count, tile, heights) = lines(bounds.width, subviews)
        var y = bounds.minY
        for (line, height) in heights.enumerated() {
            for column in 0..<count where line * count + column < subviews.count {
                subviews[line * count + column].place(at: CGPoint(x: bounds.minX + CGFloat(column) * (tile + spacing), y: y),
                                                      anchor: .topLeading, proposal: .init(width: tile, height: height))
            }
            y += height + lineSpacing
        }
    }
}
