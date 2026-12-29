import AppKit
import SwiftUI
import Testing
import XCTest
@testable import SideB

// MARK: - Detector único

@MainActor private func wheel(_ delta: Int32, horizontal: Bool = false) throws -> NSEvent {
    let event = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                     wheel1: horizontal ? 0 : -delta, wheel2: horizontal ? -delta : 0, wheel3: 0))
    return try #require(NSEvent(cgEvent: event))
}

@MainActor private func window(_ content: NSView, width: CGFloat = 400, height: CGFloat = 300) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = content
    content.frame = NSRect(x: 0, y: 0, width: width, height: height)
    content.layoutSubtreeIfNeeded()
    return window
}

@MainActor private func views<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
    (view as? T).map { [$0] } ?? view.subviews.flatMap { views(type, in: $0) }
}

/// Todo el diseño depende de esto: el desplazamiento de una persona avisa solo, en AppKit y en SwiftUI, en los dos ejes.
///
/// Es de XCTest a propósito. Al recibir un gesto AppKit deja pendiente un `CFRunLoopStop` del hilo principal; si cae
/// después de la prueba, Swift Testing termina el proceso con código 0 y las que faltan no corren sin que nadie avise.
final class UserScrollNotificationTests: XCTestCase {
    @MainActor func testEveryScrollAreaReportsUserScrolling() throws {
        for horizontal in [false, true] { try check(horizontal: horizontal) }
    }

    @MainActor private func check(horizontal: Bool) throws {
        let native = NSScrollView()
        native.hasVerticalScroller = !horizontal
        native.hasHorizontalScroller = horizontal
        native.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: horizontal ? 40_000 : 300, height: horizontal ? 200 : 40_000))
        let hosted = NSHostingView(rootView: ScrollView(horizontal ? .horizontal : .vertical) {
            Color.red.frame(width: horizontal ? 40_000 : 300, height: horizontal ? 200 : 40_000)
        })
        for (name, content) in [("AppKit", native as NSView), ("SwiftUI", hosted)] {
            let window = window(content)
            defer { window.orderOut(nil) }
            let scroll = try XCTUnwrap(views(NSScrollView.self, in: content).first, "\(name) no usa NSScrollView")
            var count = 0
            let token = NotificationCenter.default.addObserver(forName: NSScrollView.didLiveScrollNotification, object: scroll, queue: nil) { _ in count += 1 }
            defer { NotificationCenter.default.removeObserver(token) }
            for _ in 0..<6 {
                scroll.scrollWheel(with: try wheel(60, horizontal: horizontal))
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            let bounds = scroll.contentView.bounds
            XCTAssertGreaterThan(horizontal ? bounds.minX : bounds.minY, 0, "\(name) no se movió")
            XCTAssertGreaterThan(count, 0, "\(name) no avisa el desplazamiento")
        }
        ScrollHydration.shared.finishForTesting()
    }
}

@Test @MainActor func aShelfInsideAPageIsMeasuredOnItsOwn() {
    let motion = ScrollMotion()
    defer { motion.stop() }
    let page = ObjectIdentifier(NSView.self), shelf = ObjectIdentifier(NSScrollView.self)
    let size = CGSize(width: 900, height: 700)
    var now = 1.0
    motion.moved(to: CGPoint(x: 0, y: 9_000), viewport: size, source: page, now: now)
    motion.moved(to: .zero, viewport: size, source: shelf, now: now)
    // Pasar de medir la página a medir el estante no puede leerse como un salto de 9.000 puntos.
    for frame in 1...30 {
        now += 1.0 / 120
        motion.moved(to: CGPoint(x: CGFloat(frame) * 8, y: 0), viewport: size, source: shelf, now: now)
        motion.moved(to: CGPoint(x: 0, y: 9_000), viewport: size, source: page, now: now)
    }
    #expect(motion.isMoving && !motion.isFast)
    for frame in 1...60 {
        now += 1.0 / 120
        motion.moved(to: CGPoint(x: 240 + CGFloat(frame) * 80, y: 0), viewport: size, source: shelf, now: now)
    }
    #expect(motion.isFast)
}

// MARK: - Piezas

private final class FlippedView: NSView { override var isFlipped: Bool { true } }

private final class CountingView: NSView {
    nonisolated(unsafe) static var made = 0
    override init(frame: NSRect) { super.init(frame: frame); Self.made += 1 }
    required init?(coder: NSCoder) { nil }
}

@MainActor private func scrollFast(_ body: () throws -> Void) rethrows {
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
    let start = CACurrentMediaTime()
    for frame in 0..<40 { ScrollHydration.shared.moveForTesting(scroll, by: 12_000, now: start - 0.33 + Double(frame) / 120) }
    defer { ScrollHydration.shared.finishForTesting() }
    try body()
}

@Suite(.serialized) @MainActor struct ScrollHydrationPieces {
    init() { ScrollHydration.shared.finishForTesting() }

    @Test func aCardBuildsNothingWhileScrollingFast() {
        CountingView.made = 0
        let item = HydratedCollectionItem<CountingView>()
        var worked: [String] = []
        scrollFast {
            #expect(ScrollHydration.shared.isFast)
            item.hydrate(id: "a", artwork: .zero, radius: 0) { _ in worked.append("a") }
            #expect(item.loaded == nil && item.isWaiting && CountingView.made == 0)
            // Se recicló para otra tarjeta antes de armarse: la primera ya no se arma.
            item.prepareForReuse()
            item.hydrate(id: "b", artwork: .zero, radius: 0) { _ in worked.append("b") }
            #expect(worked.isEmpty)
        }
        #expect(worked == ["b"] && CountingView.made == 1 && item.loaded?.isHidden == false)
        item.hydrate(id: "c", artwork: .zero, radius: 0) { _ in worked.append("c") }
        #expect(worked == ["b", "c"] && CountingView.made == 1)
    }

    @Test func aCardThatLeavesTheScreenIsNeverBuilt() {
        let item = HydratedCollectionItem<CountingView>()
        var worked = false
        scrollFast {
            item.hydrate(id: "a", artwork: .zero, radius: 0) { _ in worked = true }
            item.release()
        }
        #expect(!worked)
    }

    @Test func aTableRowKeepsItsPlaceAndThenAsksForTheRealRow() {
        final class Source: NSObject, NSTableViewDataSource, NSTableViewDelegate {
            var built: [Int] = []
            func numberOfRows(in tableView: NSTableView) -> Int { 3 }
            func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
                if let place = ScrollHydration.shared.place(in: tableView, kind: .row(side: 40)) { return place }
                built.append(row)
                return NSTextField(labelWithString: "\(row)")
            }
        }
        let source = Source(), table = NSTableView(frame: NSRect(x: 0, y: 0, width: 300, height: 120))
        table.addTableColumn(NSTableColumn(identifier: .init("only")))
        table.dataSource = source
        table.delegate = source
        scrollFast {
            table.reloadData()
            for row in 0..<3 { #expect(table.view(atColumn: 0, row: row, makeIfNecessary: true) is ArtworkPlaceholderView) }
            #expect(source.built.isEmpty)
        }
        for row in 0..<3 { #expect(table.view(atColumn: 0, row: row, makeIfNecessary: true) is NSTextField) }
        #expect(Set(source.built) == [0, 1, 2])
    }

    @Test func retainedRowsRecycleTheOldestOneOutOfSight() {
        let rows = RetainedRows<Int, NSView>(limit: 3), parent = NSView()
        let first = rows.row(for: 1) { NSView() }
        parent.addSubview(first)
        let second = rows.row(for: 2) { NSView() }
        _ = rows.row(for: 3) { NSView() }
        #expect(rows.row(for: 1) { NSView() } === first)
        // La 1 está a la vista: se recicla la 2.
        #expect(rows.row(for: 4) { NSView() } === second)
        #expect(rows.all.count == 3 && rows.all.contains { $0 === first })
        #expect(rows.row(for: 2) { NSView() } !== second)
    }

    /// Volver a enganchar una fila de SwiftUI cuesta casi tanto como armarla: rápido, tampoco se hace.
    @Test func aFinishedSearchRowAlsoWaitsAndComesBackUntouched() throws {
        var built = 0
        let view = ProviderSearchViewport(entries: (0..<200).map { ProviderSearchViewportEntry(id: "\($0)", kind: .row, height: 58) },
                                          resetIdentity: AnyHashable("q"), snapshotRevision: AnyHashable(1),
                                          rowContent: { _, _ in built += 1; return AnyView(Color.clear) })
        let coordinator = view.makeCoordinator(), scroll = coordinator.makeScrollView()
        let window = window(scroll)
        defer { coordinator.dismantle(); window.orderOut(nil) }
        scroll.layoutSubtreeIfNeeded()
        coordinator.updateGeometryForTesting()
        let table = try #require(coordinator.tableForTesting)
        let row = try #require(table.view(atColumn: 0, row: 0, makeIfNecessary: true))
        #expect(!(row is ArtworkPlaceholderView))
        let before = built
        scrollFast {
            table.reloadData()
            #expect(table.view(atColumn: 0, row: 0, makeIfNecessary: true) is ArtworkPlaceholderView)
        }
        #expect(table.view(atColumn: 0, row: 0, makeIfNecessary: true) === row && built == before)
    }

    @Test func artworkWaitsWhileScrollingFast() async {
        scrollFast { }
        #expect(ImageCache.shared.gate.waitingCount == 0)
        let gate = ImageLoadGate(limit: 1)
        gate.setPaused(true)
        let log = OrderLog()
        var tasks: [Task<Void, Never>] = []
        for name in ["vieja", "cancelada", "nueva"] {
            tasks.append(Task.detached {
                guard await gate.enter() else { log.add("no " + name); return }
                log.add(name)
                gate.leave()
            })
            while gate.waitingCount < tasks.count { await Task.yield() }
        }
        #expect(log.entries.isEmpty)
        tasks[1].cancel()
        await tasks[1].value
        gate.setPaused(false)
        for task in tasks { await task.value }
        // Primero lo último que entró en pantalla; lo cancelado no ocupa lugar.
        #expect(log.entries == ["no cancelada", "nueva", "vieja"])
    }
}

private final class OrderLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []
    var entries: [String] { lock.withLock { values } }
    func add(_ value: String) { lock.withLock { values.append(value) } }
}

// MARK: - Ninguna lista queda afuera

/// Una lista nueva tiene que usar la pieza común. Si esta prueba falla, envolvé sus elementos en `HydratedContent`
/// (SwiftUI), heredá de `HydratedCollectionItem` (tarjetas) o usá `ScrollHydration.shared.place` (filas de tabla).
@Test func everyListUsesTheSharedLoadingRule() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/SideB")
    /// Listas cortas y acotadas, sólo de texto o de pocas filas, donde no hay nada que postergar.
    let bounded: Set<String> = [
        "QuickSearchContentView.swift", // sugerencias: una docena de filas
        "GeniusPanelView.swift",        // texto de letras y anotaciones, sin carátulas
        "SettingsModalView.swift",      // leyenda del almacenamiento
        "ExploreView.swift"             // categorías fijas; las tarjetas de listas usan `CatalogCardView`
    ]
    let hydratedCells = ["CatalogCardView(", "PlaylistCreatorSongRow(", "HydratedContent("]
    var problems: [String] = []
    let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
    for case let file as URL in files where file.pathExtension == "swift" {
        let name = file.lastPathComponent
        let text = try String(contentsOf: file, encoding: .utf8)
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if has(#"\bLazy(V|H)(Stack|Grid)\b"#), !bounded.contains(name), !hydratedCells.contains(where: text.contains) {
            problems.append("\(name): lista de SwiftUI sin HydratedContent")
        }
        if has(#"class \w+: NSCollectionViewItem\b"#), !text.contains("ScrollHydration.shared.enqueue("),
           !["ScrollHydration.swift", "HomeFeedCollectionView.swift"].contains(name) {
            problems.append("\(name): tarjeta que no hereda de HydratedCollectionItem")
        }
        if has(#"func tableView\(_ \w+: NSTableView, viewFor "#), !text.contains("ScrollHydration.shared.place("), !text.contains("ScrollMotion()") {
            problems.append("\(name): tabla sin ScrollHydration.shared.place")
        }
        if has(#"[^d]AsyncImage\("#), name != "SettingsModalView.swift" { problems.append("\(name): imagen fuera de ImageCache") }
    }
    #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
}
