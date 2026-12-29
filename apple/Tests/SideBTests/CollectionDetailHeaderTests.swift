import Testing
import SwiftUI
import AppKit
import Observation
@testable import SideB

@MainActor private func detailHeaderFixture(playlist: Bool, query: Binding<String> = .constant("")) -> CollectionDetailHeaderView {
    CollectionDetailHeaderView(kind: playlist ? "PLAYLIST" : "ÁLBUM", title: "Mr. Morale & The Big Steppers",
                               thumbnail: nil, artworkSymbol: "opticaldisc",
                               credit: "Kendrick Lamar", metadata: ["19 canciones · 1 h 13 min · 2022"],
                               onExpandDescription: {}, onPlay: {}, onShuffle: {}, showsSave: !playlist, onSave: {},
                               additionalActions: AnyView(Image(systemName: "ellipsis").sidebControlLabel(iconOnly: true)),
                               query: query, selectedOrder: playlist ? .custom : nil,
                               canSort: { _ in true }, onSelectOrder: { _ in })
}

@MainActor private func mountedHeader(playlist: Bool, width: CGFloat, query: Binding<String> = .constant("")) async throws
    -> (window: NSWindow, host: NSView) {
    let header = detailHeaderFixture(playlist: playlist, query: query)
        .frame(width: width)
        .background(Color(red: 0.08, green: 0.08, blue: 0.09))
        .environment(\.colorScheme, .dark)
    let host = NSHostingView(rootView: header)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 700), styleMask: .borderless,
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .darkAqua)
    let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 700))
    window.contentView = container
    container.addSubview(host)
    try await settle(host, width: width)
    return (window, host)
}

@MainActor private func settle(_ host: NSView, width: CGFloat) async throws {
    for _ in 0..<8 {
        host.frame = NSRect(x: 0, y: 0, width: width, height: host.fittingSize.height)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor private func writePreview(_ host: NSView, name: String) throws {
    guard let directory = ProcessInfo.processInfo.environment["SIDEB_DETAIL_PREVIEW_DIR"],
          let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try bitmap.representation(using: .png, properties: [:])?
        .write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).png"))
}

@MainActor private func descendant<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
    if let found = view as? T { return found }
    for child in view.subviews { if let found = descendant(type, in: child) { return found } }
    return nil
}

/// FIX-386 en macOS: las acciones cierran sobre el borde inferior de la carátula; nada baja a una fila propia.
@Test @MainActor func collectionHeaderKeepsItsActionsBesideTheArtworkAtEveryWidth() async throws {
    for isPlaylist in [true, false] {
        for width: CGFloat in [480, 620, 780, 1100] {
            let (window, host) = try await mountedHeader(playlist: isPlaylist, width: width)
            defer { window.close() }
            let metrics = headerMetrics(width: width, playlist: isPlaylist)
            // Margen superior + carátula + separador + margen inferior: una fila de acciones aparte sumaría más de 50 pt.
            let expected = 33.6 + metrics.cover + 24 + 1 + 20
            #expect(host.frame.height >= expected - 2)
            // En páginas angostas la carátula baja a 124 pt y los textos la pasan por poco; a 480 el título suma un renglón.
            let extra = (width < 700 ? 24 : 0) + (width < 600 ? metrics.titleFontSize * 1.3 : 0)
            #expect(host.frame.height < expected + 12 + extra, "\(isPlaylist) \(width): \(host.frame.height)")
            let field = try #require(descendant(CollectionSearchTextField.self, in: host))
            // La búsqueda comparte fila con las acciones: toda la fila está a la derecha de la carátula.
            let fieldFrame = field.convert(field.bounds, to: host)
            #expect(fieldFrame.minX >= CollectionHeaderMetrics.margin + metrics.cover + metrics.gap - 1)
            #expect(field.isHidden == !metrics.showsSearchField)
            try writePreview(host, name: "\(isPlaylist ? "playlist" : "album")-\(Int(width))")
        }
    }
}

private func headerMetrics(width: CGFloat, playlist: Bool = true) -> CollectionHeaderMetrics {
    CollectionHeaderMetrics(width: width, playTitle: "Reproducir", shuffleTitle: "Aleatorio",
                            secondaryButtons: playlist ? 1 : 2, hasOrder: playlist)
}

@Test func collectionHeaderShrinksContinuouslyAndGivesWayInOrder() {
    let widths = stride(from: CGFloat(480), through: 1600, by: 4).map { headerMetrics(width: $0) }
    #expect(widths.first?.cover == 124)
    #expect(widths.last?.cover == 216)
    #expect(widths.last?.titleFontSize == 40)
    for (narrow, wide) in zip(widths, widths.dropFirst()) {
        #expect(wide.cover >= narrow.cover && wide.cover - narrow.cover <= 2)
        #expect(wide.titleFontSize >= narrow.titleFontSize)
        // Nunca vuelve un rótulo mientras el campo o el rótulo anterior sigan plegados.
        #expect(!wide.showsSearchField || wide.showsShuffleTitle)
        #expect(!wide.showsShuffleTitle || wide.showsPlayTitle)
        #expect(!narrow.showsSearchField || wide.showsSearchField)
        #expect(!narrow.showsPlayTitle || wide.showsPlayTitle)
    }
    #expect(widths.contains { !$0.showsSearchField && $0.showsShuffleTitle })
    #expect(widths.contains { !$0.showsShuffleTitle && $0.showsPlayTitle })
    // La página más angosta que deja la ventana con el reproductor lateral abierto.
    let tight = headerMetrics(width: PlaybackSidebarLayout.minimumContentWidth)
    #expect(4 * 40 + 4 * tight.spacing <= tight.column)
}

@Test @MainActor func collapsedSearchOpensOverTheSecondaryActionsAndKeepsItsEditor() async throws {
    let model = HeaderQuery()
    let (window, host) = try await mountedHeader(playlist: true, width: 560,
                                                 query: Binding(get: { model.query }, set: { model.query = $0 }))
    defer { window.close() }
    let field = try #require(descendant(CollectionSearchTextField.self, in: host))
    #expect(field.isHidden)
    let height = host.frame.height

    model.query = "sade"
    try await settle(host, width: 560)
    #expect(!field.isHidden)
    #expect(descendant(CollectionSearchTextField.self, in: host) === field)
    #expect(field.frame.width > 80)
    #expect(abs(host.frame.height - height) < 0.5)
    try writePreview(host, name: "playlist-560-search")

    // Con el foco puesto la lupa no se cierra al borrar; al salir sin texto vuelve a plegarse.
    #expect(window.makeFirstResponder(field))
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.insertText("s", replacementRange: NSRange(location: 0, length: 4))
    try await settle(host, width: 560)
    editor.insertText("", replacementRange: NSRange(location: 0, length: 1))
    try await settle(host, width: 560)
    #expect(model.query.isEmpty)
    #expect(!field.isHidden)
    window.makeFirstResponder(nil)
    try await settle(host, width: 560)
    #expect(field.isHidden)
}

@MainActor @Observable private final class HeaderQuery { var query = "" }
