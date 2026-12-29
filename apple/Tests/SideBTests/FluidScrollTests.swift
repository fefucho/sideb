import AppKit
import SideBCore
import SwiftUI
import Testing
import XCTest
@testable import SideB

@MainActor private func hostWindow(_ content: NSView, width: CGFloat = 400, height: CGFloat = 300) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: -4000, y: -3000, width: width, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = content
    content.frame = NSRect(x: 0, y: 0, width: width, height: height)
    window.orderFrontRegardless()
    content.layoutSubtreeIfNeeded()
    return window
}

@MainActor private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
    ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { find(type, in: $0) }
}

@MainActor private func settle(_ view: NSView) async {
    for _ in 0..<10 { view.layoutSubtreeIfNeeded(); try? await Task.sleep(for: .milliseconds(8)) }
}

private func overrides(_ type: AnyClass, _ selector: Selector, below base: AnyClass) -> Bool {
    class_getMethodImplementation(type, selector) != class_getMethodImplementation(base, selector)
}

// MARK: - Desplazamiento fluido (FIX-444 y FIX-445)

/// macOS desplaza en un hilo aparte sólo si el área no interviene la rueda o declara que es compatible, y si su contenido
/// sabe prepararse por adelantado. Sin una de las dos, Inicio y Biblioteca iban a la mitad de cuadros por segundo.
@Test @MainActor func scrollAreasLetTheSystemScrollThem() throws {
    #expect(RailScrollView.isCompatibleWithResponsiveScrolling)
    #expect(HomeFeedScrollView.isCompatibleWithResponsiveScrolling)
    for axis in [Axis.vertical, .horizontal] {
        let scroll = PageScrollHost(axis: axis, showsIndicators: true).scroll
        let document = try #require(scroll.documentView)
        #expect(type(of: scroll).isCompatibleWithResponsiveScrolling)
        #expect(overrides(type(of: document), #selector(NSView.prepareContent(in:)), below: NSView.self))
    }
}

/// Un área nueva que redefina `scrollWheel` sin declararse compatible vuelve al desplazamiento viejo sin que nada falle a
/// la vista. Las páginas van con `PageScroll` o con una lista nativa; un `ScrollView` de SwiftUI necesita un motivo.
@Test func noNewScrollAreaFallsBackToTheSlowPath() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/SideB")
    let allowed: Set<String> = [
        // Hojas, paneles y globos chicos.
        "SettingsModalView.swift", "HomeSettingsPanel.swift", "QuickSearchContentView.swift", "UpdateModalSheet.swift",
        "DescriptionCardModal.swift", "PlaylistCreatorSheet.swift", "GeniusPanelView.swift", "JamPanelContent.swift",
        "JamDebugPanel.swift", "FullscreenNowPlayingView.swift", "ExperimentalLyricsPanel.swift",
        // Fila de pestañas o filtros: una docena de botones.
        "SearchFilterChips.swift", "ProviderSearchPageView.swift", "ExploreView.swift", "LibraryView.swift", "HomeView.swift",
        // Estados de carga y de error, que no se desplazan.
        "ArtistDetailView.swift", "AlbumDetailView.swift", "PlaylistDetailView.swift", "RecommendedContentView.swift", "SearchView.swift"
    ]
    var problems: [String] = []
    let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
    for case let file as URL in files where file.pathExtension == "swift" {
        let name = file.lastPathComponent
        let text = try String(contentsOf: file, encoding: .utf8)
        for part in text.components(separatedBy: "\nclass ").dropFirst() + text.components(separatedBy: " class ").dropFirst() {
            let isScroll = part.prefix(while: { $0 != "{" }).contains("ScrollView")
            let body = part.components(separatedBy: "\n}\n")[0]
            if isScroll, body.contains("override func scrollWheel"), !body.contains("isCompatibleWithResponsiveScrolling") {
                problems.append("\(name): redefine scrollWheel sin isCompatibleWithResponsiveScrolling")
            }
        }
        let code = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        if code.range(of: #"(?<![A-Za-z])ScrollView(\(\.| \{|\(\[|\(\))"#, options: .regularExpression) != nil, !allowed.contains(name) {
            problems.append("\(name): ScrollView de SwiftUI; usá PageScroll o una lista nativa")
        }
    }
    #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
}

@MainActor @Observable private final class TypingModel { var text = "" }

@Suite(.serialized) @MainActor struct PageScrollTests {
    private struct Page: View {
        var identity = 0, offset: CGFloat = 0, height: CGFloat = 2_000
        var onRest: (CGFloat) -> Void = { _ in }
        var body: some View {
            PageScroll(resetIdentity: identity, initialOffset: offset, onRest: onRest) { Color.red.frame(height: height) }
        }
    }

    @Test func keepsItsPlaceAndGoesBackToTheTopOnANewPage() async throws {
        let host = NSHostingView(rootView: Page(offset: 700))
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let scroll = try #require(find(HomeFeedScrollView.self, in: host).first)
        #expect(scroll.documentView?.frame.size == CGSize(width: 400, height: 2_000))
        #expect(abs(scroll.contentView.bounds.minY - 700) < 1)
        host.rootView = Page(offset: 0, height: 2_600)
        await settle(host)
        #expect(scroll.documentView?.frame.height == 2_600)
        #expect(abs(scroll.contentView.bounds.minY - 700) < 1, "cambiar el contenido no mueve la página")
        host.rootView = Page(identity: 1, height: 2_600)
        await settle(host)
        #expect(scroll.contentView.bounds.minY == 0)
    }

    /// FIX-450: con un mouse común macOS usa la barra clásica, que ocupa 17 puntos.
    @Test func aMouseDoesNotNarrowThePage() {
        for scroll in [HomeFeedScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 300)),
                       RailScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))] {
            scroll.hasVerticalScroller = !scroll.needsHorizontalScroller
            scroll.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 2_000, height: 2_000))
            // Es lo que hace el sistema al enchufar un mouse con la app abierta.
            scroll.scrollerStyle = .legacy
            scroll.tile()
            #expect(scroll.scrollerStyle == .overlay)
            #expect(scroll.contentView.frame.size == CGSize(width: 400, height: 300))
        }
    }

    @Test func remembersWhereItStoppedAndWhereItWasLeft() async throws {
        var rests: [CGFloat] = []
        let host = NSHostingView(rootView: AnyView(Page(onRest: { rests.append($0) })))
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let scroll = try #require(find(HomeFeedScrollView.self, in: host).first)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 320))
        NotificationCenter.default.post(name: ScrollHydration.didRest, object: nil)
        #expect(rests.last == 320)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 410))
        host.rootView = AnyView(EmptyView())
        await settle(host)
        #expect(rests.last == 410, "al irse de la página se guarda aunque no haya terminado de frenar")
    }

    @Test func aRowTakesTheHeightOfItsContent() async throws {
        let host = NSHostingView(rootView: VStack(spacing: 0) {
            PageScroll(.horizontal, showsIndicators: false) { Color.red.frame(width: 3_000, height: 140) }
            Spacer(minLength: 0)
        })
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let rail = try #require(find(RailScrollView.self, in: host).first)
        #expect(abs(rail.frame.height - 140) < 1)
        #expect(rail.documentView?.frame.width == 3_000)
        #expect(rail.ownsHorizontalNavigationGesture && rail.contentView.frame.height == rail.frame.height, "la barra no ocupa lugar")
    }

    /// Las filas de «Explorá por género» quedaban encimadas.
    @Test func aGridInsideAPageKeepsItsRowsApart() async throws {
        final class Tops: @unchecked Sendable { var frames: [Int: CGRect] = [:] }
        let tops = Tops()
        let host = NSHostingView(rootView: PageScroll {
            VStack(spacing: 0) {
                Color.red.frame(height: 900)
                TileGrid(minimum: 100, spacing: 10, lineSpacing: 12) {
                    ForEach(0..<8, id: \.self) { index in
                        Color.blue.frame(height: index == 1 ? 90 : 60)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { tops.frames[index] = $0 }
                    }
                }
            }
        })
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let scroll = try #require(find(HomeFeedScrollView.self, in: host).first)
        #expect(scroll.documentView?.frame.height == CGFloat(1_134), "900 de arriba y tres filas de 90, 60 y 60")
        let first = try #require(tops.frames[0]), fourth = try #require(tops.frames[3]), last = try #require(tops.frames[7])
        #expect(first.width > 100 && fourth.minY - first.minY == 102 && last.minY - fourth.minY == 72)
    }

    /// Lo perezoso de SwiftUI necesita un `ScrollView` para corregir su alto.
    @Test func pagesDoNotUseLazyContainers() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/SideB").standardizedFileURL
        let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        for case let file as URL in files where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            guard source.contains("PageScroll(") || source.contains("PageScroll {") else { continue }
            #expect(source.range(of: #"Lazy[VH](Grid|Stack)\("#, options: .regularExpression) == nil, "\(file.lastPathComponent): usar TileGrid o VStack")
        }
    }

    /// Sin barra horizontal AppKit ignora `scrollToItems`: las flechas y el teclado dejaban la fila quieta.
    @Test func aRowJumpsToACard() async throws {
        final class Items: NSObject, NSCollectionViewDataSource {
            func collectionView(_ view: NSCollectionView, numberOfItemsInSection section: Int) -> Int { 400 }
            func collectionView(_ view: NSCollectionView, itemForRepresentedObjectAt path: IndexPath) -> NSCollectionViewItem {
                let item = NSCollectionViewItem(); item.view = NSView(); return item
            }
        }
        let items = Items(), collection = NSCollectionView(), layout = NSCollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = NSSize(width: 160, height: 190)
        collection.collectionViewLayout = layout
        collection.dataSource = items
        for rail in [RailScrollView(), IndicatedRailScrollView(), SidebarArtistShelfScrollView()] {
            rail.documentView = collection
            // Así lo piden las filas; igual la conservan.
            rail.hasHorizontalScroller = false
            rail.horizontalScroller = nil
            let window = hostWindow(rail)
            defer { window.close() }
            rail.layoutSubtreeIfNeeded(); collection.layoutSubtreeIfNeeded()
            collection.scrollToItems(at: [IndexPath(item: 300, section: 0)], scrollPosition: .left)
            #expect(rail.contentView.bounds.minX > 40_000)
            rail.documentView = nil
        }
    }

    /// Un campo dentro de la página sigue escribiendo aunque la página se vuelva a evaluar con cada letra.
    @Test func typingInsideAPageKeepsTheFocus() async throws {
        struct Form: View {
            @Bindable var model: TypingModel
            var body: some View {
                PageScroll { VStack { TextField("Buscar", text: $model.text); Text(model.text); Color.red.frame(height: 900) } }
            }
        }
        let model = TypingModel()
        let host = NSHostingView(rootView: Form(model: model))
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let field = try #require(find(NSTextField.self, in: host).first { $0.isEditable })
        #expect(window.makeFirstResponder(field))
        for letter in ["h", "o", "l", "a"] {
            (window.firstResponder as? NSTextView)?.insertText(letter, replacementRange: NSRange(location: NSNotFound, length: 0))
            await settle(host)
        }
        #expect(model.text == "hola")
        #expect((window.firstResponder as? NSTextView)?.delegate === field)
    }
}

// MARK: - Barra lateral (FIX-446)

@Suite(.serialized) @MainActor struct SidebarCollectionListTests {
    private func cards(_ count: Int) -> [BrowseCardRecord] {
        (0..<count).map { BrowseCardRecord(kind: "playlist", id: "p\($0)", title: "Lista \($0)", subtitle: "Playlist • 24 songs", thumbnail: nil, duration: nil) }
    }

    @Test(arguments: [false, true]) func aHugeCollectionOnlyBuildsWhatIsVisible(isCover: Bool) async throws {
        var opened: [String] = []
        let host = NSHostingView(rootView: SidebarCollectionList(cards: cards(3_000), isCover: isCover, selectedID: "p1",
            onOpen: { opened.append($0.id) }, menuProvider: { _ in NSMenu() }))
        let window = hostWindow(host, width: 229, height: 500)
        defer { window.close() }
        await settle(host)
        let scroll = try #require(find(HomeFeedScrollView.self, in: host).first)
        let shown = find(SidebarCardView.self, in: host).filter { !$0.isHidden }
        #expect(shown.count < 45, "\(shown.count) elementos armados")
        let height = isCover ? 1_500 * (100 + 38 + 18) : 3_000 * 48
        #expect(abs((scroll.documentView?.frame.height ?? 0) - CGFloat(height)) < 60)
        let selected = shown.filter { $0.isAccessibilitySelected() }
        #expect(selected.count == 1 && selected.first?.accessibilityLabel()?.hasPrefix("Lista 1,") == true)
        #expect(selected.first?.accessibilityPerformPress() == true && opened == ["p1"])
        #expect(shown.allSatisfy { $0.subviews.isEmpty }, "es un dibujo: no tiene controles adentro")
    }

    @Test func changingTabStartsFromTheTopAndRenamingDoesNot() async throws {
        func list(_ cards: [BrowseCardRecord], _ tab: LibraryTab = .playlists) -> SidebarCollectionList {
            SidebarCollectionList(cards: cards, isCover: false, tab: tab, onOpen: { _ in }, menuProvider: { _ in nil })
        }
        let host = NSHostingView(rootView: list(cards(300)))
        let window = hostWindow(host, width: 229, height: 500)
        defer { window.close() }
        await settle(host)
        let scroll = try #require(find(HomeFeedScrollView.self, in: host).first)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 960))
        await settle(host)
        var renamed = cards(300)
        renamed[21] = BrowseCardRecord(kind: "playlist", id: "p21", title: "Otro nombre", subtitle: nil, thumbnail: nil, duration: nil)
        host.rootView = list(renamed)
        await settle(host)
        #expect(scroll.contentView.bounds.minY == 960)
        #expect(find(SidebarCardView.self, in: host).contains { !$0.isHidden && $0.accessibilityLabel() == "Otro nombre" })
        host.rootView = list(renamed, .albums)
        await settle(host)
        #expect(scroll.contentView.bounds.minY == 0)
    }

    @Test func theGridShowsTheSongCountInsteadOfTheOwner() {
        #expect(SidebarCardView.songCount(in: "Playlist • Stefano • 1,204 songs") == "1,204 songs")
        #expect(SidebarCardView.songCount(in: "Album • Artista") == nil)
    }
}

// MARK: - Animaciones (FIX-447)

@Suite(.serialized) @MainActor struct PageWidthHoldTests {
    private func hold(_ full: CGFloat = 1_500, sidebar: CGFloat = 250) -> PageWidthHold {
        let hold = PageWidthHold(limit: .milliseconds(60))
        hold.report(window: full)
        hold.report(column: full - sidebar)
        hold.sidebarChanged(expanded: true, sidebar: sidebar)
        return hold
    }

    @Test func theSidebarChangesThePageWidthOnlyOnce() {
        let hold = hold()
        #expect(hold.width == nil && hold.settledColumn == 1_248)
        hold.sidebarChanged(expanded: false, sidebar: 250)
        for column in stride(from: CGFloat(1_250), to: 1_500, by: 9) {
            hold.report(column: column)
            #expect(hold.width == 1_500 && hold.overlap == 0, "durante la animación la página ya tiene su ancho final")
        }
        #expect(hold.settledColumn == 1_248, "la ventana no se reevalúa en el medio")
        hold.report(column: 1_500)
        #expect(hold.width == nil && hold.settledColumn == 1_496)
    }

    /// Al abrirla, la página se acomoda ya al ancho final pero sigue llegando al borde de la ventana: sin franja vacía.
    @Test func openingTheSidebarLeavesNoGapOnTheRight() {
        let hold = hold()
        hold.sidebarChanged(expanded: false, sidebar: 250)
        hold.report(column: 1_500)
        hold.sidebarChanged(expanded: true, sidebar: 250)
        for column in stride(from: CGFloat(1_500), to: 1_250, by: -9) {
            hold.report(column: column)
            #expect(hold.width == 1_500 && hold.overlap == 250 && !hold.isTrailing)
        }
        // Arrepentirse a mitad de camino.
        hold.sidebarChanged(expanded: false, sidebar: 250)
        #expect(hold.width == 1_500 && hold.overlap == 0)
        hold.sidebarChanged(expanded: true, sidebar: 250)
        hold.report(column: 1_250)
        #expect(hold.width == nil && hold.overlap == 0)
    }

    @Test func aWrongGuessEndsInTheRealWidth() async throws {
        let hold = hold()
        hold.sidebarChanged(expanded: false, sidebar: 250)
        hold.report(column: 1_500)
        hold.sidebarChanged(expanded: true, sidebar: 250)
        hold.report(column: 1_230)
        for _ in 0..<200 where hold.width != nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(hold.width == nil && hold.settledColumn == 1_224)
        // La próxima vez acierta: ya sabe cuánto ocupa.
        hold.sidebarChanged(expanded: false, sidebar: 250)
        hold.report(column: 1_500)
        hold.sidebarChanged(expanded: true, sidebar: 250)
        #expect(hold.overlap == 270)
    }

    @Test func fullscreenDoesNotMoveThePageItCovers() {
        let hold = hold()
        hold.covered(true)
        hold.sidebarChanged(expanded: false, sidebar: 250)
        for column in stride(from: CGFloat(1_250), through: 1_500, by: 25) {
            hold.report(column: column)
            #expect(hold.width == 1_250 && hold.isTrailing, "queda quieta contra el borde derecho")
            #expect(hold.reserve == 0, "la pantalla completa se arma ya en su lugar definitivo")
        }
        #expect(hold.width == 1_250, "sigue tapada")
        hold.sidebarChanged(expanded: true, sidebar: 250)
        hold.covered(false)
        for column in stride(from: CGFloat(1_500), to: 1_250, by: -25) {
            hold.report(column: column)
            #expect(hold.width == 1_250 && hold.isTrailing && hold.reserve == 0)
        }
        hold.report(column: 1_250)
        #expect(hold.width == nil && !hold.isTrailing)
    }

    /// FIX-448: la carátula acompañaba tarde a la barra y pegaba un salto al final (o al principio, al cerrarla).
    @Test func fullscreenFollowsTheSidebarEdgeWithoutJumps() async throws {
        let hold = hold()
        hold.covered(true)
        hold.sidebarChanged(expanded: false, sidebar: 250)
        hold.report(column: 1_500)
        hold.sidebarChanged(expanded: true, sidebar: 250)
        #expect(hold.reserve == 0, "no se adelanta")
        for column in stride(from: CGFloat(1_500), through: 1_250, by: -10) {
            hold.report(column: column)
            #expect(abs(hold.reserve - (1_500 - column)) < 0.01, "justo hasta el borde de la barra")
            #expect(hold.width == 1_250, "la página de abajo no se entera")
        }
        for _ in 0..<12 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(hold.reserve == 250, "y al terminar no salta")
        // Arrastrar el borde de la barra también la mueve.
        hold.report(column: 1_200)
        #expect(hold.reserve == 300)
        hold.sidebarChanged(expanded: false, sidebar: 300)
        #expect(hold.reserve == 300)
        for column in stride(from: CGFloat(1_200), through: 1_500, by: 10) {
            hold.report(column: column)
            #expect(abs(hold.reserve - (1_500 - column)) < 0.01)
        }
    }

    @Test func draggingAnEdgeIsFollowedLive() {
        let hold = hold()
        for column in [CGFloat(1_240), 1_200, 1_160] { hold.report(column: column); #expect(hold.width == nil) }
        #expect(hold.settledColumn == 1_160)
    }
}

@Suite(.serialized) @MainActor struct SlidingSurfaceTests {
    private func surface(_ presented: Bool, _ identity: Int = 0) -> SlidingSurface<Text> {
        SlidingSurface(isPresented: presented, travel: CGSize(width: 24, height: 0), identity: identity) { Text("Ahora suena") }
    }

    @Test func movesItsLayerAndLeavesTheContentInPlace() async throws {
        let host = NSHostingView(rootView: surface(false))
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let view = try #require(find(SlidingSurfaceView.self, in: host).first)
        #expect(view.isHidden && view.accessibilityChildren()?.isEmpty == true)
        host.rootView = surface(true)
        host.layoutSubtreeIfNeeded()
        #expect(!view.isHidden && view.hitTest(NSPoint(x: 10, y: 10)) != nil)
        let moving = view.layer?.animationKeys() ?? []
        // Con «Reducir movimiento» (así está el CI) aparece en su lugar, sin recorrido.
        #expect(moving.contains("opacity"))
        #expect(moving.contains("transform.translation.x") != NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        #expect(view.subviews.first?.frame == view.bounds)
        try await Task.sleep(for: .milliseconds(450))
        #expect(view.layer?.animationKeys()?.isEmpty != false)
        host.rootView = surface(false)
        host.layoutSubtreeIfNeeded()
        #expect(!view.isHidden, "todavía se está yendo")
        #expect(view.hitTest(NSPoint(x: 10, y: 10)) == nil, "pero ya no recibe clics")
        try await Task.sleep(for: .milliseconds(350))
        #expect(view.isHidden)
    }

    @Test func openingAgainWhileItLeavesKeepsItOnScreen() async throws {
        let host = NSHostingView(rootView: surface(true))
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let view = try #require(find(SlidingSurfaceView.self, in: host).first)
        host.rootView = surface(false); host.layoutSubtreeIfNeeded()
        host.rootView = surface(true); host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(450))
        #expect(!view.isHidden && view.isPresented)
    }

    @Test func aGestureThatAlreadyMovedItAwayDoesNotAnimateAgain() async throws {
        let host = NSHostingView(rootView: surface(true))
        let window = hostWindow(host)
        defer { window.close() }
        await settle(host)
        let view = try #require(find(SlidingSurfaceView.self, in: host).first)
        var still = Transaction(animation: nil)
        still.disablesAnimations = true
        withTransaction(still) { host.rootView = surface(false) }
        view.present(false, identity: 0, animated: false)
        #expect(view.isHidden && view.layer?.animationKeys()?.isEmpty != false)
    }
}

/// En XCTest porque un evento de desplazamiento frena el bucle principal, y Swift Testing termina ahí sin avisar.
@MainActor final class RailGestureTests: XCTestCase {
    /// Con el puntero sobre una fila horizontal, el gesto vertical es de la página.
    func testAVerticalGestureOverARowMovesThePage() throws {
        let host = NSHostingView(rootView: PageScroll {
            VStack(spacing: 0) {
                PageScroll(.horizontal, showsIndicators: false) { Color.red.frame(width: 3_000, height: 200) }
                Color.blue.frame(height: 2_000)
            }
        })
        let window = hostWindow(host)
        defer { window.close(); ScrollHydration.shared.finishForTesting() }
        func pump(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)); host.layoutSubtreeIfNeeded() }
        for _ in 0..<5 { pump(0.03) }
        let rail = try XCTUnwrap(find(RailScrollView.self, in: host).first)
        let page = try XCTUnwrap(find(HomeFeedScrollView.self, in: host).first { !($0 is RailScrollView) })
        for _ in 0..<6 {
            let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: -40, wheel2: 0, wheel3: 0))
            rail.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: event)))
            pump(0.01)
        }
        XCTAssertGreaterThan(page.contentView.bounds.minY, 0)
        XCTAssertEqual(rail.contentView.bounds.minX, 0)
    }
    /// Lo que no se mueve queda en la fila aunque el gesto sea de la página: si no recibe el final se traba.
    func testARowAlwaysGetsTheEndOfTheGesture() throws {
        final class Page: NSScrollView {
            var steps: [CGFloat] = []
            override func scrollWheel(with event: NSEvent) { steps.append(event.scrollingDeltaY) }
        }
        let page = Page(frame: NSRect(x: 0, y: 0, width: 400, height: 300)), content = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 900))
        // La misma clase para todas las filas, también la de artistas del panel.
        let rail = SidebarArtistShelfScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        rail.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 2_000, height: 200))
        content.addSubview(rail)
        page.documentView = content
        XCTAssertTrue(rail.enclosingVerticalScrollView() === page)
        // Vertical torcido con su inercia, y después uno horizontal.
        for (y, x, phase, momentum) in [(0, 0, 128, 0), (-18, 2, 1, 0), (-42, -9, 2, 0), (0, 0, 4, 0), (-24, 0, 0, 2), (0, 0, 0, 3),
                                        (2, -20, 1, 0), (-6, -44, 2, 0), (0, 0, 4, 0)] as [(Int32, Int32, Int64, Int64)] {
            let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0))
            event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
            event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
            rail.scrollWheel(with: try XCTUnwrap(NSEvent(cgEvent: event)))
        }
        XCTAssertEqual(page.steps, [-18, -42, -24])
        XCTAssertEqual(rail.contentView.bounds.minY, 0)
    }
}
