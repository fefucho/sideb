import AppKit
import SideBCore
import SwiftUI
import Testing
@testable import SideB

private func record(_ kind: String, title: String = "Afterlife", subtitle: String? = "Vandelux", artists: String? = nil,
                    artistRuns: [HomeArtistRunRecord] = [], album: String? = nil, albumId: String? = nil, rating: ContentRating = .unknown) -> HomeItemRecord {
    HomeItemRecord(kind: kind, id: "id", title: title, subtitle: subtitle, thumbnail: "https://lh3.googleusercontent.com/dibujo=w60-h60",
                   duration: nil, artists: artists, artistId: nil, album: album, albumId: albumId, artistRuns: artistRuns,
                   explicit: rating == .explicit, contentRating: rating)
}

@MainActor
@Suite struct CardSketchTests {
    struct Case: CustomTestStringConvertible {
        let name: String
        let record: HomeItemRecord
        var isCompact = false
        var links = false
        var width: CGFloat = 160
        var testDescription: String { name }
    }

    nonisolated static var cases: [Case] {
        let long = "Delerium feat. Sarah McLachlan - Silence (Ersin AVCI Remix) SUPPORT BY Delerium"
        let names = "Delerium, Sarah McLachlan, Ersin AVCI y alguien más con un nombre largo"
        return [
            Case(name: "álbum", record: record("album", subtitle: "Álbum • Vandelux")),
            Case(name: "álbum largo explícito", record: record("album", title: long, subtitle: "Álbum • " + names, rating: .explicit)),
            Case(name: "artista", record: record("artist", subtitle: "1 M de oyentes")),
            Case(name: "lista", record: record("playlist", title: "Para manejar de noche", subtitle: "Lista • 120 canciones")),
            Case(name: "canción", record: record("song", artists: "Vandelux")),
            Case(name: "canción con enlaces", record: record("song", title: long, artists: names, rating: .explicit), links: true, width: 188),
            Case(name: "fila", record: record("song", artists: "Vandelux", album: "Movin'"), isCompact: true, width: 300),
            Case(name: "fila con álbum", record: record("song", artists: "Vandelux", album: "Un nombre de álbum", albumId: "MPRE"),
                 isCompact: true, links: true, width: 300),
            Case(name: "fila con enlaces", record: record("song", title: long, artists: names, album: "Un álbum", rating: .explicit),
                 isCompact: true, links: true, width: 300),
        ]
    }

    @Test(arguments: cases) func looksLikeTheRealCard(_ test: Case) throws {
        let style: HomeSectionStyle = test.isCompact ? .compactSong : .largeCard
        let frame = NSRect(x: 0, y: 0, width: test.width, height: test.isCompact ? 56 : test.width + 94)
        let window = RetinaWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        let card = HomeItemView(frame: frame), drawing = CardSketchView(frame: frame)
        let container = NSView(frame: frame)
        window.contentView = container
        container.addSubview(card); container.addSubview(drawing)
        card.artworkLoader = { _, _ in nil }
        card.configure(record: test.record, style: style, currentTrackID: nil, isPlaying: false, onCard: {}, onCover: {}, onTitle: {},
                       onArtist: {}, onFeatured: test.links ? { _, _ in } : nil, onAlbum: {}, menuProvider: { nil })
        drawing.show(try #require(HomeItemView.sketch(record: test.record, style: style, width: test.width, linksArtists: test.links)))
        container.layoutSubtreeIfNeeded()
        let expected = snapshot(card), actual = snapshot(drawing)
        if let folder = ProcessInfo.processInfo.environment["SIDEB_ROW_SNAPSHOTS"] {
            let name = test.name.replacingOccurrences(of: " ", with: "-")
            try expected.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/tarjeta-\(name)-1.png"))
            try actual.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/tarjeta-\(name)-2.png"))
        }
        // En la foto, una etiqueta de una línea no pone los puntos suspensivos que sí pone en pantalla.
        let cutTitle = CGRect(x: 58, y: 5, width: test.width - 96, height: 23)
        let changed = difference(expected, actual, ignoring: test.isCompact && test.record.title.count > 40 ? cutTitle : .null)
        #expect(changed < 0.03, "\(test.name): \(changed)")
    }

    /// Las dos vistas en una ventana del mismo tamaño, la segunda sin nada: la dibuja cada prueba.
    private func compare(_ name: String, _ size: CGSize, card: NSView, sketch: CardSketch, ignoring: CGRect = .null) throws -> Double {
        let frame = NSRect(origin: .zero, size: size)
        let window = RetinaWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        let container = NSView(frame: frame), drawing = CardSketchView(frame: frame)
        window.contentView = container
        card.frame = frame
        container.addSubview(card); container.addSubview(drawing)
        drawing.show(sketch)
        container.layoutSubtreeIfNeeded()
        let expected = snapshot(card), actual = snapshot(drawing)
        if let folder = ProcessInfo.processInfo.environment["SIDEB_ROW_SNAPSHOTS"] {
            let file = name.replacingOccurrences(of: " ", with: "-")
            try expected.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/\(file)-1.png"))
            try actual.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/\(file)-2.png"))
        }
        return difference(expected, actual, ignoring: ignoring)
    }

    @Test(arguments: [HomeMosaicSize.small, .wide, .large], ["Afterlife", "Silence (Ersin AVCI Remix) SUPPORT BY Delerium feat. Sarah"])
    func aMosaicSongLooksTheSame(size: HomeMosaicSize, title: String) throws {
        let side = HomeMosaicMetrics.cellSize, gap = HomeMosaicMetrics.spacing
        let frame = CGSize(width: size == .small ? side : side * 2 + gap, height: size == .large ? side * 2 + gap : side)
        let song = record("song", title: title, artists: "Vandelux y alguien más")
        let card = HomeItemView(frame: NSRect(origin: .zero, size: frame))
        card.artworkLoader = { _, _ in nil }
        card.featuredSong = true
        card.mosaicSize = size
        card.coverSession = "prueba"
        card.configure(record: song, style: .largeCard, currentTrackID: nil, isPlaying: false, onCard: {}, onCover: {}, onTitle: {},
                       onArtist: {}, onAlbum: {}, menuProvider: { nil })
        card.applyFeaturedLayout(song: true)
        let sketch = try #require(HomeItemView.featuredSketch(record: song, size: frame, mosaic: size, finish: .tinted, summary: "", session: "prueba"))
        let changed = try compare("mosaico \(size) \(title.count)", frame, card: card, sketch: sketch)
        #expect(changed < 0.03, "\(size): \(changed)")
    }

    @Test(arguments: [HomeAlbumCardStyle.white, .tinted], ["album", "playlist"])
    func aCollectionCardLooksTheSame(finish: HomeAlbumCardStyle, kind: String) throws {
        let frame = CGSize(width: 220, height: HomeCollectionCardMetrics.cardHeight(cardWidth: 220))
        let album = record(kind, title: "Un título bastante largo para una sola línea", subtitle: "Álbum • Vandelux")
        let summary = "2026 · 12 canciones · 1 h 2 min y algo más para que ocupe dos líneas enteras"
        let card = HomeItemView(frame: NSRect(origin: .zero, size: frame))
        card.artworkLoader = { _, _ in nil }
        card.featuredCollection = true
        card.albumCardStyle = finish
        card.coverSession = "prueba"
        card.configure(record: album, style: .largeCard, currentTrackID: nil, isPlaying: false, onCard: {}, onCover: {}, onTitle: {},
                       onArtist: {}, onAlbum: {}, menuProvider: { nil })
        card.applyFeaturedLayout(song: false, summary: summary)
        let sketch = try #require(HomeItemView.featuredSketch(record: album, size: frame, mosaic: nil, finish: finish, summary: summary, session: "prueba"))
        let changed = try compare("coleccion \(finish) \(kind)", frame, card: card, sketch: sketch)
        #expect(changed < 0.03, "\(finish) \(kind): \(changed)")
    }

    @Test(arguments: [false, true], [false, true]) func aLibraryItemLooksTheSame(list: Bool, pinned: Bool) throws {
        let frame = list ? CGSize(width: 700, height: 68) : CGSize(width: 180, height: 180 + 94 + 24)
        let card = BrowseCardRecord(kind: "playlist", id: "VL1", title: "Para manejar de noche", subtitle: "Lista • 120 canciones",
                                    thumbnail: "https://lh3.googleusercontent.com/dibujo=w60-h60", duration: nil, contentRating: .explicit)
        let cell = LibraryCollectionCell(frame: NSRect(origin: .zero, size: frame))
        cell.cardView.artworkLoader = { _, _ in nil }
        cell.configure(card: card, list: list, pinned: pinned, onOpen: {}, onPlay: {}, onPin: {}, menuProvider: { nil })
        cell.updatePlayback(isPlaying: false, queueContext: nil, loading: false)
        let sketch = try #require(list ? LibraryCollectionRow.sketch(card, pinned: pinned, size: frame)
                                  : LibraryCollectionCell.sketch(card, pinned: pinned, size: frame))
        // La fila muestra un ícono mientras no llega la carátula; el dibujo, su lugar.
        let changed = try compare("biblioteca \(list) \(pinned)", frame, card: cell, sketch: sketch,
                                  ignoring: list ? CGRect(x: 0, y: 0, width: 66, height: 68) : .null)
        #expect(changed < 0.03, "lista \(list), pin \(pinned): \(changed)")
    }
}

/// Los controles de una tarjeta existen sólo en la que se está usando. macOS los revisa a todos en cada cuadro de un
/// desplazamiento, y eso era lo que trababa Inicio aunque estuviera todo cargado.
@MainActor
@Suite(.serialized) struct RestingCardTests {
    init() {
        ScrollHydration.shared.finishForTesting()
        ScrollHydration.shared.needsControls = { false }
        CardSketchMemory.removeAll()
    }

    /// Volver rápido a algo ya visto no muestra lugares vacíos, y si mientras tanto cambió, al frenar se corrige.
    @Test func whatWasAlreadySeenComesBackAtOnce() throws {
        let item = album(), drawing = try #require(item.view as? CardSketchView), seen = try #require(drawing.sketch)
        item.release()
        #expect(!drawing.isResting && drawing.sketch == nil)
        move(speed: 9_000)
        #expect(ScrollHydration.shared.isFast)
        hydrate(item)
        #expect(drawing.isResting && drawing.sketch == seen && drawing.visibleLayerCountForTesting == 2)
        ScrollHydration.shared.stepForTesting()
        #expect(item.isWaiting, "se comprueba al frenar")
        hydrate(item, title: "Nunca vista")
        #expect(!drawing.isResting && drawing.sketch == nil, "una nueva sólo ocupa su lugar")
        ScrollHydration.shared.finishForTesting()
        #expect(drawing.isResting && drawing.sketch?.label.contains("Nunca vista") == true)
    }

    private func album(_ keepsControls: Bool = false, title: String = "Afterlife", opened: @escaping () -> Void = {}) -> HomeCollectionItem {
        let item = HomeCollectionItem()
        item.view.frame = NSRect(x: 0, y: 0, width: 160, height: 254)
        hydrate(item, keepsControls, title: title, opened: opened)
        return item
    }
    private func hydrate(_ item: HomeCollectionItem, _ keepsControls: Bool = false, title: String = "Afterlife", opened: @escaping () -> Void = {}) {
        let album = record("album", title: title)
        item.hydrateCard(id: title, kind: "album", width: 160, keepsControls: keepsControls,
                         sketch: { HomeItemView.sketch(record: album, style: .largeCard, width: $0.width, linksArtists: false) }) {
            $0.artworkLoader = { _, _ in nil }
            $0.configure(record: album, style: .largeCard, currentTrackID: nil, isPlaying: false, onCard: opened, onCover: {}, onTitle: {},
                         onArtist: {}, onAlbum: {}, menuProvider: { nil })
        }
    }
    private func move(speed: CGFloat = 800) {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 300))
        for step in 0..<30 { ScrollHydration.shared.moveForTesting(scroll, by: speed, now: 100 + Double(step) / 60) }
    }

    @Test func aCardAtRestHasNoControls() throws {
        let item = album(), drawing = try #require(item.view as? CardSketchView)
        #expect(item.loaded == nil && !item.isWaiting && item.view.subviews.isEmpty)
        #expect(drawing.isResting && drawing.visibleLayerCountForTesting == 2)
    }

    @Test func thePointerBringsTheControlsAndTakesThemBack() async throws {
        let item = album(), drawing = try #require(item.view as? CardSketchView)
        item.content.setHovered(true, localPoint: NSPoint(x: 80, y: 80))
        #expect(item.loaded != nil && !drawing.isResting && drawing.visibleLayerCountForTesting == 0)
        item.sleepForTesting()
        #expect(item.loaded != nil, "con el puntero encima no se va")
        item.loaded?.setHovered(false)
        try await Task.sleep(for: .milliseconds(500))
        #expect(item.loaded == nil && item.view.subviews.isEmpty && drawing.isResting)
    }

    @Test func whatIsPlayingLoadingOrSelectedKeepsItsControls() {
        let item = album(true)
        #expect(item.loaded != nil)
        item.sleepForTesting()
        #expect(item.loaded != nil)
        item.update(keepsControls: false) { _ in }
        item.sleepForTesting()
        #expect(item.loaded == nil)
        item.isSelected = true
        #expect(item.loaded?.isSelectedInFeed == true)
        item.isSelected = false
        item.sleepForTesting()
        #expect(item.loaded == nil)
    }

    /// Moverse y frenar no cambia nada en una tarjeta que ya se ve: ni al llegar ni al quedar quieta.
    @Test func stoppingDoesNotTouchWhatIsAlreadyOnScreen() throws {
        move()
        #expect(ScrollHydration.shared.isMoving && !ScrollHydration.shared.isFast)
        let item = album(), drawing = try #require(item.view as? CardSketchView)
        #expect(!drawing.isResting && item.isWaiting, "en movimiento espera su turno")
        ScrollHydration.shared.stepForTesting()
        #expect(drawing.isResting && !item.isWaiting && item.loaded == nil)
        ScrollHydration.shared.finishForTesting()
        #expect(drawing.isResting && item.loaded == nil)
    }

    @Test func aChangeRedrawsAndTheSameDataDoesNot() throws {
        let item = album(), drawing = try #require(item.view as? CardSketchView)
        let before = drawing.sketch
        hydrate(item)
        #expect(drawing.sketch == before)
        hydrate(item, title: "Otra")
        #expect(drawing.sketch != before && item.loaded == nil)
        item.view.setFrameSize(NSSize(width: 200, height: 294))
        #expect(drawing.sketch?.artwork.width == 200)
    }

    @Test func aDrawingCanBeReadAndPressedWithoutItsControls() {
        var opened = 0
        let item = album(opened: { opened += 1 })
        #expect(item.view.isAccessibilityElement() && item.view.accessibilityRole() == .button)
        #expect(item.view.accessibilityLabel()?.contains("Afterlife") == true)
        #expect(item.view.accessibilityPerformPress() && opened == 1)
        #expect(!item.view.isAccessibilityElement(), "con controles, los lee VoiceOver uno por uno")
    }

    @Test func voiceOverAndTheKeyboardGetEveryControl() {
        ScrollHydration.shared.needsControls = { true }
        defer { ScrollHydration.shared.needsControls = { false } }
        let item = album()
        item.sleepForTesting()
        #expect(item.loaded != nil)
    }

    @Test func aCardThatLeftTheScreenGivesItsControlsToTheNextOne() {
        let first = album(), content = first.content
        first.prepareForReuse()
        #expect(first.loaded == nil)
        #expect(album().content === content)
    }
}

/// Las tarjetas de SwiftUI se dibujan solas sin controles: tiene que verse igual y ocupar lo mismo.
@MainActor
@Suite struct SwiftUICardSketchTests {
    private static let card = BrowseCardRecord(kind: "album", id: "MPRE", title: "Afterlife y otros temas de noche", subtitle: "Álbum • Vandelux",
                                               thumbnail: nil, duration: nil, contentRating: .explicit)
    private static let song = SongItemRecord(videoId: "v", title: "Movin' To The Sun", artists: "Vandelux", album: "Afterlife", duration: "2:23",
                                             thumbnail: nil, artistId: nil, albumId: nil, setVideoId: nil, isVideo: false, isUpload: false,
                                             library: nil, artistRuns: [], contentRating: .unknown, playCount: nil)

    static let views: [(name: String, size: CGSize, view: AnyView)] = [
        ("tarjeta", CGSize(width: 160, height: 240), AnyView(ProviderSearchCarouselCard(card: card, isActive: false, isPlaying: false, onOpen: {},
                                                                                        onPlay: {}, menuProvider: { nil }))),
        ("fila de álbum", CGSize(width: 600, height: 58), AnyView(QuickResultCardRow(card: card, onPlay: {}, menuProvider: { nil }, onSelect: {}))),
        ("fila de canción", CGSize(width: 600, height: 58), AnyView(QuickResultSongRow(song: song, onFeatured: { _, _ in }, onAlbum: {},
                                                                                       menuProvider: { nil }, onSelect: {}))),
    ]

    private func host(_ view: AnyView, _ size: CGSize, sketch: Bool) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: AnyView(view.environment(\.isCardSketch, sketch).preferredColorScheme(.dark)
            .frame(width: size.width, height: size.height, alignment: .topLeading)))
        host.frame = NSRect(origin: .zero, size: size)
        let window = RetinaWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        return host
    }
    private func count(_ view: NSView) -> Int { view.subviews.reduce(view.subviews.count) { $0 + count($1) } }

    @Test(arguments: 0..<3) func looksTheSameWithoutItsControls(index: Int) throws {
        let test = Self.views[index]
        let full = host(test.view, test.size, sketch: false), sketch = host(test.view, test.size, sketch: true)
        let expected = snapshot(full), actual = snapshot(sketch)
        if let folder = ProcessInfo.processInfo.environment["SIDEB_ROW_SNAPSHOTS"] {
            try expected.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/swiftui-\(index)-1.png"))
            try actual.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/swiftui-\(index)-2.png"))
        }
        let changed = difference(expected, actual, ignoring: .null)
        #expect(changed < 0.03, "\(test.name): \(changed)")
        #expect(count(sketch) * 2 < count(full), "\(test.name): \(count(sketch)) de \(count(full)) vistas")
    }
}
