import AppKit
import SideBCore
import Testing
@testable import SideB

private func lightRowTrack(_ id: String = "v", title: String = "Movin' To The Sun", artist: String = "Vandelux",
                           album: String? = "Movin' To The Sun", duration: String? = "2:23",
                           plays: String? = nil, rating: ContentRating = .unknown) -> SongItemRecord {
    SongItemRecord(videoId: id, title: title, artists: artist, album: album, duration: duration, thumbnail: nil,
                   artistId: nil, albumId: nil, setVideoId: nil, isVideo: false, isUpload: false, library: nil,
                   artistRuns: [], contentRating: rating, playCount: plays)
}

@MainActor
private func labels(in view: NSView) -> [NSTextField] {
    view.subviews.flatMap { ($0 as? NSTextField).map { [$0] } ?? labels(in: $0) }
}

/// The pictures below have two pixels per point, so the views are laid out for that too: on a machine without a Retina
/// display (the CI) texts would land on whole points and look moved or blurred in a picture that is twice as fine.
final class RetinaWindow: NSWindow {
    override var backingScaleFactor: CGFloat { 2 }
}

/// A picture of the view. Labels are drawn apart: AppKit keeps their text in a layer of its own and draws
/// it again when asked for a picture, which shows it twice as solid as the screen does.
@MainActor
func snapshot(_ view: NSView) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2, pixelsHigh: Int(view.bounds.height) * 2,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = view.bounds.size
    let labels = labels(in: view).filter { !$0.isHiddenOrHasHiddenAncestor }
    let frames = labels.map { $0.convert($0.bounds, to: view) }
    labels.forEach { $0.alphaValue = 0 }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    for (label, frame) in zip(labels, frames) {
        NSGraphicsContext.saveGraphicsState()
        let top = view.isFlipped ? frame.minY : view.bounds.height - frame.maxY
        let context = NSGraphicsContext.current!.cgContext
        context.translateBy(x: frame.minX, y: view.bounds.height - top)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            label.cell?.drawInterior(withFrame: label.bounds, in: label)
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}

/// Share of the inked pixels of `expected` that differ clearly in `actual`.
@MainActor
func difference(_ expected: NSBitmapImageRep, _ actual: NSBitmapImageRep, ignoring skipped: CGRect) -> Double {
    let count = expected.bytesPerRow * expected.pixelsHigh
    guard let a = expected.bitmapData, let b = actual.bitmapData, count == actual.bytesPerRow * actual.pixelsHigh else { return 1 }
    var inked = 0, different = 0
    for pixel in stride(from: 0, to: count, by: 4) {
        let point = CGPoint(x: Double(pixel % expected.bytesPerRow) / 8, y: Double(pixel / expected.bytesPerRow) / 2)
        if skipped.contains(point) { continue }
        let alphaA = Int(a[pixel + 3]), alphaB = Int(b[pixel + 3])
        if max(alphaA, alphaB) > 24 { inked += 1 }
        if (0..<4).contains(where: { abs(Int(a[pixel + $0]) - Int(b[pixel + $0])) > 48 }) { different += 1 }
    }
    return inked == 0 ? 0 : Double(different) / Double(inked)
}

@MainActor
@Suite struct TrackRowLightCellTests {
    struct Case: CustomTestStringConvertible {
        let name: String
        let presentation: TrackTablePresentation
        let width: CGFloat
        var rowHeight: CGFloat = 58
        var hideAlbum = false
        var inlineAlbum = false
        var isCurrent = false
        var isLiked = false
        let track: SongItemRecord
        var testDescription: String { name }
    }

    nonisolated static var cases: [Case] {
        let long = lightRowTrack(title: "Delerium feat. Sarah McLachlan - Silence (Ersin AVCI Remix) **SUPPORT BY Delerium** extended",
                                 artist: "Delerium, Sarah McLachlan, Ersin AVCI & Someone With A Long Name", album: "A Very Long Album Name That Cannot Fit")
        return [
            Case(name: "playlist", presentation: .collectionPlaylist, width: 1000, track: lightRowTrack()),
            Case(name: "playlist larga", presentation: .collectionPlaylist, width: 720, track: long),
            Case(name: "playlist explícita y con me gusta", presentation: .collectionPlaylist, width: 1000, isLiked: true, track: lightRowTrack(rating: .explicit)),
            Case(name: "playlist sonando", presentation: .collectionPlaylist, width: 1000, isCurrent: true, track: lightRowTrack()),
            Case(name: "álbum", presentation: .collectionAlbum, width: 900, hideAlbum: true, track: lightRowTrack(plays: "53M")),
            Case(name: "biblioteca", presentation: .standard, width: 900, rowHeight: 52, track: lightRowTrack()),
            Case(name: "biblioteca larga", presentation: .standard, width: 640, rowHeight: 60, track: long),
            Case(name: "biblioteca compacta", presentation: .standard, width: 640, rowHeight: 46, track: lightRowTrack(rating: .explicit)),
            Case(name: "búsqueda", presentation: .standard, width: 900, rowHeight: 56, inlineAlbum: true, track: lightRowTrack()),
            Case(name: "búsqueda larga sonando", presentation: .standard, width: 700, rowHeight: 56, inlineAlbum: true, isCurrent: true, track: long),
            Case(name: "sin álbum", presentation: .standard, width: 900, rowHeight: 52, hideAlbum: true, track: lightRowTrack(album: nil))
        ]
    }

    @Test(arguments: cases) func looksLikeTheInteractiveRow(_ test: Case) throws {
        let frame = NSRect(x: 0, y: 0, width: test.width, height: test.rowHeight)
        let window = RetinaWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        let full: any NSView & NativeTrackCellPresenting = test.presentation == .standard
            ? NativeTrackCellView(frame: frame) : NativeCollectionTrackCellView(showsAlbum: test.presentation == .collectionPlaylist)
        let light = NativeTrackLightCellView(frame: frame)
        full.frame = frame
        let container = NSView(frame: frame)
        window.contentView = container
        container.addSubview(full); container.addSubview(light)
        full.configure(track: test.track, index: 1233, isCurrentTrack: test.isCurrent, isPlaying: test.isCurrent, isLiked: test.isLiked,
                       hideAlbum: test.hideAlbum, showAlbumInSubtitle: test.inlineAlbum, isReorderable: false, rowHeight: test.rowHeight)
        light.show(TrackRowAppearance(track: test.track, index: 1233, isCurrentTrack: test.isCurrent, isPlaying: test.isCurrent,
                                      isLiked: test.isLiked, hideAlbum: test.hideAlbum, showAlbumInSubtitle: test.inlineAlbum,
                                      rowHeight: test.rowHeight), presentation: test.presentation)
        container.layoutSubtreeIfNeeded()
        let expected = snapshot(full), actual = snapshot(light)
        if let folder = ProcessInfo.processInfo.environment["SIDEB_ROW_SNAPSHOTS"] {
            let name = test.name.replacingOccurrences(of: " ", with: "-")
            try expected.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/\(name)-1.png"))
            try actual.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/\(name)-2.png"))
        }
        // The outlined heart is translucent and, like the text, doubled in the picture of the real cell.
        // The filled one is opaque, so the liked row checks its place and size.
        let heart = CollectionTrackColumnLayout.make(width: test.width, height: test.rowHeight,
                                                     showsAlbum: test.presentation == .collectionPlaylist).like
        let changed = difference(expected, actual, ignoring: test.presentation == .standard || test.isLiked ? .null : heart)
        #expect(changed < 0.03, "\(test.name): \(changed)")
    }
}

/// Una fila es un dibujo salvo donde alguien la usa.
@MainActor
@Suite struct TrackTableControlsTests {
    @MainActor private final class Fixture {
        // Fuera de la pantalla: con el cursor de verdad encima, la fila de abajo cuenta como en uso.
        let window = NSWindow(contentRect: NSRect(x: -4_000, y: 0, width: 900, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        let table = NativeTrackTableViewInternal(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
        let coordinator: NativeTrackTableView.Coordinator
        var played: [Int] { log.played }
        private let log: Log
        private final class Log { var played: [Int] = [] }

        init(current: String? = nil) {
            let log = Log()
            self.log = log
            let tracks = (0..<400).map { lightRowTrack("song-\($0)", title: "Song \($0)") }
            coordinator = NativeTrackTableView(tracks: tracks, currentTrackVideoId: current, isPlaying: current != nil,
                                               rowHeight: 52, onPlayTrack: { log.played.append($0) }).makeCoordinator()
            coordinator.needsEveryControl = { false }
            window.isReleasedWhenClosed = false
            table.headerView = nil
            table.style = .plain
            table.rowHeight = 52
            table.addTableColumn(NSTableColumn(identifier: .init("track")))
            table.dataSource = coordinator; table.delegate = coordinator
            table.coordinator = coordinator; coordinator.tableView = table
            scroll.documentView = table
            window.contentView = scroll
            table.reloadData()
            table.layoutSubtreeIfNeeded()
        }

        func cell(_ row: Int) -> NSView? { table.view(atColumn: 0, row: row, makeIfNecessary: false) }
        /// Filas con controles, sin contar los dibujos.
        var interactive: [Int] { (0..<table.numberOfRows).filter { cell($0) is NativeTrackCellView } }
        func close() { coordinator.stop(); window.close() }
    }

    @Test func onlyTheRowInUseHasControls() {
        let fixture = Fixture()
        defer { fixture.close() }
        #expect(fixture.interactive.isEmpty && fixture.cell(3) is NativeTrackLightCellView)
        fixture.table.hoveredRowIndex = 3
        #expect(fixture.interactive == [3])
        fixture.table.hoveredRowIndex = 4
        fixture.table.selectRowIndexes(IndexSet(integer: 6), byExtendingSelection: false)
        #expect(fixture.interactive == [3, 4, 6])
        fixture.coordinator.putRowsToSleep()
        #expect(fixture.interactive == [4, 6])
        fixture.table.hoveredRowIndex = -1
        fixture.table.deselectAll(nil)
        fixture.coordinator.putRowsToSleep()
        #expect(fixture.interactive.isEmpty)
        #expect((fixture.cell(4) as? NativeTrackLightCellView)?.appearanceState.track?.videoId == "song-4")
    }

    @Test func thePlayingRowKeepsItsControls() {
        let fixture = Fixture(current: "song-2")
        defer { fixture.close() }
        fixture.coordinator.putRowsToSleep()
        #expect(fixture.interactive == [2])
    }

    @Test func scrollingNeverBuildsControls() {
        let fixture = Fixture(current: "song-118")
        defer { fixture.close() }
        fixture.table.hoveredRowIndex = 1
        let clip = fixture.scroll.contentView, motion = fixture.coordinator.motion
        var now = CACurrentMediaTime()
        motion.moved(to: 0, viewport: 600, now: now)
        for step in 1...60 {
            now += 1.0 / 120
            clip.scroll(to: NSPoint(x: 0, y: CGFloat(step) * 100))
            motion.moved(to: clip.bounds.minY, viewport: 600, now: now)
            fixture.table.layoutSubtreeIfNeeded()
            motion.step(now: now)
        }
        #expect(motion.isMoving && fixture.cell(118) is NativeTrackLightCellView)
        for _ in 0..<20 { now += 0.1; motion.step(now: now) }
        #expect(!motion.isMoving && fixture.cell(118) is NativeTrackCellView)
    }

    @Test func aDrawnRowAnswersToToolsThatReadTheWindow() throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let row = try #require(fixture.cell(5) as? NativeTrackLightCellView)
        #expect(row.isAccessibilityElement() && row.accessibilityLabel()?.hasPrefix("Song 5, Vandelux") == true)
        #expect(row.accessibilityPerformPress() && fixture.played == [5])
    }

    @Test func voiceOverGetsEveryControl() {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.coordinator.needsEveryControl = { true }
        fixture.table.reloadData()
        for row in 0..<10 { #expect(fixture.table.view(atColumn: 0, row: row, makeIfNecessary: true) is NativeTrackCellView) }
        fixture.coordinator.putRowsToSleep()
        #expect(fixture.interactive.count >= 10 && fixture.coordinator.visibleLightCells.isEmpty)
    }
}
