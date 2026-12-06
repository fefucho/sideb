import AppKit
import SideBCore
import SwiftUI
import XCTest
@testable import SideB

/// FIX-362: el área de páginas no tiene margen ni desvanecimiento a los costados, y los scrolls horizontales anulan el
/// margen de la página para llegar a ambos bordes (en reposo el contenido sigue alineado con la página).
@MainActor
final class HorizontalEdgeBleedTests: XCTestCase {
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

    private func frame(of identifier: String, in host: NSView) throws -> NSRect {
        let probe = try XCTUnwrap(descendants(host).first { $0.identifier?.rawValue == identifier })
        return probe.convert(probe.bounds, to: host)
    }

    func testContentFrameHasNoSideInsetAndKeepsTheVerticalOne() throws {
        let host = NSHostingView(rootView: EdgeProbe(identifier: "page")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentEdgeFrame())
        host.sizingOptions = []
        host.frame = NSRect(x: 0, y: 0, width: 900, height: 600)
        host.layoutSubtreeIfNeeded()
        let page = try frame(of: "page", in: host)
        XCTAssertEqual(page.minX, 0, accuracy: 0.5)
        XCTAssertEqual(page.maxX, 900, accuracy: 0.5)
        XCTAssertEqual(page.height, 600 - 2 * ShellLayout.contentFrameInset, accuracy: 0.5)
    }

    func testSearchCategoriesReachBothEdgesAndRestAlignedWithThePage() throws {
        let chips = ["Canciones", "Álbumes", "Videos"].enumerated().map {
            SearchChipRecord(id: "chip-\($0)", title: $1, params: "p\($0)", selected: $0 == 0)
        }
        let host = NSHostingView(rootView: SearchFilterChips(chips: chips, edgeBleed: 28, onSelect: { _ in })
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))
        host.sizingOptions = []
        host.frame = NSRect(x: 0, y: 0, width: 700, height: 80)
        host.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first)
        let viewport = scroll.convert(scroll.bounds, to: host)
        XCTAssertEqual(viewport.minX, 0, accuracy: 0.5, "el scroll llega al borde izquierdo")
        XCTAssertEqual(viewport.maxX, 700, accuracy: 0.5, "el scroll llega al borde derecho")
    }

    /// Mismo patrón que los rieles de Biblioteca, Búsqueda y Explorar: el scroll anula el margen y lo repone dentro.
    func testHorizontalBleedReachesBothEdgesAndKeepsTheRestingMargin() throws {
        let host = NSHostingView(rootView: VStack {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    EdgeProbe(identifier: "first-card").frame(width: 160, height: 40)
                    ForEach(0..<10, id: \.self) { _ in Color.clear.frame(width: 160, height: 40) }
                }
                .padding(.horizontal, 38.4)
            }
            .horizontalBleed(38.4)
        }
        .padding(.horizontal, 38.4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))
        host.sizingOptions = []
        host.frame = NSRect(x: 0, y: 0, width: 1000, height: 100)
        host.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first)
        let viewport = scroll.convert(scroll.bounds, to: host)
        XCTAssertEqual(viewport.minX, 0, accuracy: 0.5)
        XCTAssertEqual(viewport.maxX, 1000, accuracy: 0.5)
        XCTAssertEqual(try frame(of: "first-card", in: host).minX, 38.4, accuracy: 0.5,
                       "en reposo la primera tarjeta sigue alineada con la página")
    }
}

private struct EdgeProbe: NSViewRepresentable {
    let identifier: String
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.identifier = NSUserInterfaceItemIdentifier(identifier)
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
