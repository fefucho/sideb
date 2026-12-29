import AppKit
import SideBCore
import SwiftUI
import XCTest
@testable import SideB

/// FIX-433: la página sigue por debajo del reproductor lateral y todo se puede desplazar hasta quedar a la vista.
@MainActor final class PlaybackOverlapTests: XCTestCase {
    private final class Probe { var overlap: CGFloat = -1; var width: CGFloat = -1; var frame = CGRect.null }

    private struct ReserveProbe: View {
        let probe: Probe
        @Environment(\.sideBTrailingOverlap) private var overlap
        var body: some View {
            Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { [overlap] in
                probe.width = $0; probe.overlap = overlap
            }
        }
    }

    private func host<V: View>(_ view: V, size: NSSize) async -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -3000), size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        window.contentView = hosting
        window.orderFrontRegardless()
        for _ in 0..<12 { hosting.layoutSubtreeIfNeeded(); try? await Task.sleep(for: .milliseconds(15)) }
        return window
    }

    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

    func testOverlapOnlyExistsWhileThePanelReservesSpace() {
        XCTAssertEqual(PlaybackSidebarLayout.contentOverlap(reserve: 0), 0)
        XCTAssertEqual(PlaybackSidebarLayout.contentOverlap(reserve: 392), PlaybackSidebarLayout.pageOverlap)
        XCTAssertEqual(PlaybackSidebarLayout.contentOverlap(reserve: 10), 10)
    }

    func testPageReachesUnderThePanelByTheSameAmountItPublishes() async {
        for presented in [true, false] {
            let probe = Probe()
            let window = await host(ReserveProbe(probe: probe).modifier(PlaybackPageReserve(model: PlaybackPanelResizeModel(),
                storedWidth: 380, windowWidth: 1400, mode: presented ? .sidebar : .bar)), size: NSSize(width: 1400, height: 200))
            defer { window.contentView = nil; window.close() }
            let reserve = PlaybackSidebarLayout.contentReserve(windowWidth: 1400, leftReserve: 0, presented: presented, panelWidth: 380)
            XCTAssertEqual(probe.overlap, presented ? PlaybackSidebarLayout.pageOverlap : 0)
            XCTAssertEqual(probe.width, 1400 - reserve + probe.overlap, accuracy: 0.5)
        }
    }

    func testHorizontalRailCrossesThePanelAndItsLastCardEndsBeforeIt() async throws {
        let overlap: CGFloat = 24, inset: CGFloat = 28, width: CGFloat = 600
        let rail = ScrollView(.horizontal) {
            HStack(spacing: 10) { ForEach(0..<12, id: \.self) { _ in Color.red.frame(width: 100, height: 80) } }
                .padding(.horizontal, inset)
        }
        .horizontalBleed(inset)
        .padding(.leading, inset).padding(.trailing, inset + overlap)
        .environment(\.sideBTrailingOverlap, overlap)
        let window = await host(rail, size: NSSize(width: width, height: 120))
        defer { window.contentView = nil; window.close() }
        let root = try XCTUnwrap(window.contentView)
        let scroll = try XCTUnwrap(descendants(root).compactMap { $0 as? NSScrollView }.first)
        XCTAssertEqual(scroll.convert(scroll.bounds, to: root).maxX, width, accuracy: 0.5)
        let document = try XCTUnwrap(scroll.documentView)
        let cards: CGFloat = 12 * 100 + 11 * 10 + 2 * inset
        // El recorrido total alcanza para que el margen final de la última tarjeta quede antes del panel.
        let travel = document.frame.width + scroll.contentInsets.right - scroll.contentView.bounds.width
        XCTAssertGreaterThanOrEqual(travel + 0.5, cards - (width - overlap))
    }

    func testFixedPagesGiveTheOverlapBack() async {
        let probe = Probe()
        let window = await host(ReserveProbe(probe: probe).clearsTrailingOverlap().environment(\.sideBTrailingOverlap, 24),
                                size: NSSize(width: 700, height: 100))
        defer { window.contentView = nil; window.close() }
        XCTAssertEqual(probe.overlap, 0)
        XCTAssertEqual(probe.width, 676, accuracy: 0.5)
    }

    func testFeaturedRailEndsBeforeThePanelAndKeepsItsArrowReachable() throws {
        XCTAssertEqual(HomeFeaturedLayout.trailingInset(overlap: 0), HomeFeaturedLayout.horizontalInset)
        let overlap: CGFloat = 24, width: CGFloat = 900
        let trailing = HomeFeaturedLayout.trailingInset(overlap: overlap)
        let records = (0..<20).map {
            HomeItemRecord(kind: "album", id: "a\($0)", title: "Album", subtitle: "Artist", thumbnail: nil, duration: nil,
                           artists: "Artist", artistId: "UC", album: nil, albumId: nil, artistRuns: [], explicit: false)
        }
        let rail = HomeFeaturedRailView(frame: NSRect(x: 0, y: 0, width: width, height: 320))
        rail.reducesMotion = { true }
        rail.apply(HomeFeaturedNativeRail(records: records, leadingInset: 28, trailingInset: trailing, trailingOverlap: overlap,
                                          session: "s", playback: nil, playing: false, onOpen: { _ in }, onPlay: { _ in }, menu: nil))
        rail.layoutSubtreeIfNeeded(); rail.collection.layoutSubtreeIfNeeded(); rail.layoutSubtreeIfNeeded()
        defer { rail.stop() }
        XCTAssertEqual(rail.scrollFrameForTesting.maxX, width, accuracy: 0.5)
        XCTAssertLessThanOrEqual(rail.nextArrowFrameForTesting.maxX, width - overlap)
        let layout = try XCTUnwrap(rail.collection.collectionViewLayout)
        let last = try XCTUnwrap(layout.layoutAttributesForItem(at: IndexPath(item: 19, section: 0)))
        XCTAssertGreaterThanOrEqual(layout.collectionViewContentSize.width - last.frame.maxX, overlap)
    }

    func testArtistShelfKeepsItsHeaderOutsideThePanelAndExtendsItsScroll() throws {
        let shelf = ArtistProfileShelf(frame: NSRect(x: 0, y: 0, width: 800, height: 260))
        let section = ArtistCarouselRecord(title: "Álbumes", items: (0..<30).map {
            BrowseCardRecord(kind: "album", id: "\($0)", title: "Item", subtitle: "Artista", thumbnail: nil, duration: nil)
        }, moreBrowseId: "more", moreParams: nil)
        shelf.configure(section: section, offset: 0, active: false, makeCard: { AnyView(Text($0.title)) }, onMore: {}, offsetChanged: { _ in })
        func measure() throws -> (scroll: CGFloat, more: CGFloat, tail: CGFloat) {
            shelf.needsLayout = true
            shelf.layoutSubtreeIfNeeded(); shelf.collection.layoutSubtreeIfNeeded()
            let scroll = try XCTUnwrap(shelf.collection.enclosingScrollView)
            let more = try XCTUnwrap(shelf.subviews.compactMap { $0 as? NSButton }.first)
            let layout = try XCTUnwrap(shelf.collection.collectionViewLayout)
            let last = try XCTUnwrap(layout.layoutAttributesForItem(at: IndexPath(item: 29, section: 0)))
            return (scroll.frame.maxX, more.frame.maxX, layout.collectionViewContentSize.width - last.frame.maxX)
        }
        let closed = try measure()
        shelf.trailingOverlap = 24
        let open = try measure()
        XCTAssertEqual(open.scroll, closed.scroll, accuracy: 0.5)
        XCTAssertEqual(open.more, closed.more - 24, accuracy: 0.5)
        XCTAssertEqual(open.tail, closed.tail + 24, accuracy: 0.5)
    }

    private struct AlbumFixture: View {
        let revision: Int
        let overlap: CGFloat
        var body: some View {
            NativeTrackTableView(tracks: [collectionDetailFixtureTrack("a"), collectionDetailFixtureTrack("b")], presentation: .collectionAlbum,
                rowHeight: CollectionTrackMetrics.rowHeight, onPlayTrack: { _ in },
                contentInsets: NSEdgeInsets(top: 0, left: 0, bottom: 0, right: overlap),
                scrollingHeader: AnyView(Text("Header \(revision)")), scrollingHeaderHeight: 100,
                footer: AnyView(ScrollView(.horizontal) {
                    HStack(spacing: 0) { ForEach(0..<20, id: \.self) { _ in Color.red.frame(width: 100, height: 100) } }
                }.horizontalBleed(0).environment(\.sideBTrailingOverlap, overlap)), footerHeight: 120)
        }
    }

    /// Las filas de un álbum terminan antes del panel también después de actualizarse; el carril del pie llega al borde y se dibuja ahí.
    func testAlbumRowsEndBeforeThePanelAndTheFooterRailCrossesIt() async throws {
        let window = await host(AlbumFixture(revision: 0, overlap: 24), size: NSSize(width: 800, height: 500))
        defer { window.contentView = nil; window.close() }
        let root = try XCTUnwrap(window.contentView as? NSHostingView<AlbumFixture>)
        for (revision, overlap) in [(1, CGFloat(24)), (2, 0), (3, 24)] {
            root.rootView = AlbumFixture(revision: revision, overlap: overlap)
            for _ in 0..<12 { root.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(15)) }
            let table = try XCTUnwrap(descendants(root).compactMap { $0 as? NSTableView }.first)
            XCTAssertEqual(table.rect(ofRow: 1).width, 800 - overlap, accuracy: 1, "revisión \(revision)")
            XCTAssertEqual(try XCTUnwrap(table.tableColumns.first).width, 800 - overlap, accuracy: 1, "revisión \(revision)")
            let rail = try XCTUnwrap(descendants(table).compactMap { $0 as? NSScrollView }.first)
            let frame = rail.convert(rail.bounds, to: root)
            XCTAssertEqual(frame.maxX, 800, accuracy: 1, "revisión \(revision)")
            let bitmap = try XCTUnwrap(root.bitmapImageRepForCachingDisplay(in: root.bounds))
            root.cacheDisplay(in: root.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / root.bounds.width
            let color = bitmap.colorAt(x: bitmap.pixelsWide - 6, y: Int((root.isFlipped ? frame.midY : root.bounds.height - frame.midY) * scale))
            XCTAssertGreaterThan(color?.redComponent ?? 0, 0.6, "El carril no se dibuja debajo del panel, revisión \(revision)")
        }
    }

    func testSearchRowsEndBeforeThePanelWhileTheTableReachesItsEdge() throws {
        var lastWidth: CGFloat?
        let view = ProviderSearchViewport(entries: (0..<10).map { ProviderSearchViewportEntry(id: "\($0)", kind: .row, height: 58) },
            resetIdentity: AnyHashable("q"), snapshotRevision: AnyHashable(1), trailingOverlap: 24,
            rowContent: { _, width in lastWidth = width; return AnyView(Color.clear) })
        let coordinator = view.makeCoordinator()
        let scroll = coordinator.makeScrollView()
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -3000, width: 900, height: 400),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = scroll
        defer { coordinator.dismantle(); window.contentView = nil; window.close() }
        scroll.layoutSubtreeIfNeeded()
        coordinator.updateGeometryForTesting()
        let table = try XCTUnwrap(coordinator.tableForTesting)
        _ = table.view(atColumn: 0, row: 0, makeIfNecessary: true)
        XCTAssertEqual(table.frame.width, scroll.contentView.bounds.width, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(lastWidth), 900 - 2 * ProviderSearchViewport.sideMargin - 24, accuracy: 0.5)
    }
}
