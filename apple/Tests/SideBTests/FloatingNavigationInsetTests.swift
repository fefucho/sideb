import AppKit
import SideBCore
import SwiftUI
import XCTest
@testable import SideB

/// FIX-361: las páginas ya no reciben un margen externo bajo la barra de navegación flotante; lo llevan dentro de su
/// scroll, de modo que el contenido empieza debajo de la barra y al desplazar pasa por detrás en vez de cortarse.
@MainActor
final class FloatingNavigationInsetTests: XCTestCase {
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

    private func track(_ id: String) -> SongItemRecord {
        SongItemRecord(videoId: id, title: "Tema \(id)", artists: "Artista", album: "Álbum", duration: "3:00",
                       thumbnail: nil, artistId: nil, albumId: nil, setVideoId: nil, isVideo: false,
                       isUpload: false, library: nil, artistRuns: [])
    }

    func testTrackTableWithTopInsetRestsBelowTheBarAndFollowsInsetChanges() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let tracks = (0..<80).map { track("song-\($0)") }
        func table(inset: CGFloat) -> NativeTrackTableView {
            NativeTrackTableView(sections: [TrackTableSection(id: "hoy", title: "Hoy", tracks: tracks)],
                                 onPlayTrack: { _ in },
                                 contentInsets: NSEdgeInsets(top: inset, left: 0, bottom: 120, right: 0),
                                 scrollingHeader: AnyView(Text("Historial")), scrollingHeaderHeight: 130)
        }
        let host = NSHostingView(rootView: table(inset: 86))
        host.frame = NSRect(x: 0, y: 0, width: 900, height: 700)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first {
            $0.documentView is NativeTrackTableViewInternal
        })
        XCTAssertEqual(scroll.contentInsets.top, 86, accuracy: 0.5)
        // Reposo inicial en -top: la cabecera desplazable empieza debajo de la barra, no detrás.
        XCTAssertEqual(scroll.contentView.bounds.minY, -86, accuracy: 0.5)

        host.rootView = table(inset: 94)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentInsets.top, 94, accuracy: 0.5)
        XCTAssertEqual(scroll.contentView.bounds.minY, -94, accuracy: 0.5, "en reposo sigue al nuevo margen")

        // Lejos del inicio no se fuerza el reposo: AppKit conserva la fila que queda justo debajo de la barra.
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 900))
        scroll.reflectScrolledClipView(scroll.contentView)
        host.rootView = table(inset: 86)
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY + scroll.contentInsets.top, 900 + 94, accuracy: 0.5)
    }

    func testTrackTablesWithoutTopInsetKeepTheirOrigin() throws {
        let host = NSHostingView(rootView: NativeTrackTableView(tracks: (0..<40).map { track("plain-\($0)") },
                                                                onPlayTrack: { _ in }))
        host.frame = NSRect(x: 0, y: 0, width: 900, height: 700)
        host.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? NSScrollView }.first {
            $0.documentView is NativeTrackTableViewInternal
        })
        XCTAssertEqual(scroll.contentInsets.top, 0, accuracy: 0.5)
        XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 0.5)
    }

    func testArtistProfileRemeasuresItsHeaderWhenTheBarInsetChanges() async throws {
        let artist = ArtistDetailRecord(channelId: "artist", name: "Artista", thumbnail: nil, description: nil,
            subscribers: nil, monthlyListeners: nil, subscribed: false, radioPlaylistId: nil,
            topSongs: [], topSongsId: nil, sections: [])
        func viewport(inset: CGFloat) -> ArtistProfileViewport {
            ArtistProfileViewport(artist: artist, headerTopInset: inset,
                header: AnyView(Color.clear.frame(height: 180 + inset)),
                makeCard: { AnyView(Text($0.title)) }, onMore: { _ in })
        }
        let first = viewport(inset: 0)
        let coordinator = first.makeCoordinator()
        let scroll = first.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = scroll
        defer { ArtistProfileViewport.dismantleNSView(scroll, coordinator: coordinator); window.close() }
        let table = try XCTUnwrap(scroll.documentView as? NSTableView)

        func settle(until height: CGFloat) async {
            for _ in 0..<40 {
                scroll.layoutSubtreeIfNeeded()
                descendants(scroll).forEach { $0.layoutSubtreeIfNeeded() }
                if abs(table.rect(ofRow: 0).height - height) < 0.5 { return }
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
        await settle(until: 180)
        XCTAssertEqual(table.rect(ofRow: 0).height, 180, accuracy: 0.5)

        viewport(inset: 80).update(scroll, coordinator: coordinator)
        await settle(until: 260)
        XCTAssertEqual(table.rect(ofRow: 0).height, 260, accuracy: 0.5,
                       "la cabecera con el margen nuevo se vuelve a medir aunque el artista no cambie")
    }
}
