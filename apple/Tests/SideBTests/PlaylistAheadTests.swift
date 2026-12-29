import AVFoundation
import Foundation
import Testing
import SideBCore
@testable import SideB

/// `response` hace lo que YouTube: cada respuesta trae otros códigos para la misma canción.
private func aheadSongs(_ range: Range<Int>, response: String? = nil) -> [SongItemRecord] {
    range.map { index in
        SongItemRecord(videoId: "song-\(index)", title: "Song \(index)", artists: "Artist", album: nil, duration: nil,
                       thumbnail: nil, artistId: nil, albumId: nil, setVideoId: nil, isVideo: false, isUpload: false,
                       library: response.map { LibraryToggleRecord(inLibrary: false, addToken: "\($0)-\(index)", removeToken: nil) })
    }
}

private func aheadPlaylist(_ items: [SongItemRecord], total: Int, id: String = "PL-ahead") -> PlaylistDetailRecord {
    PlaylistDetailRecord(id: id, title: "Ahead", subtitle: nil, thumbnail: nil, description: nil, items: items, continuation: "rest",
                         owned: false, inLibrary: false, privacy: nil, collaborative: false, sort: nil, sortEditable: false,
                         trackCount: UInt32(total), nextRow: UInt32(items.count))
}

/// Una playlist en memoria que anota cada pedido.
private final class AheadCore: SideBCore, @unchecked Sendable {
    private let lock = NSLock()
    private let songs: [SongItemRecord]
    private var log: [String] = []
    private var held: [CheckedContinuation<Void, Never>] = []
    private var holdsRest = false
    private var holdsPages = false
    enum Failure { case error, empty }
    private var failures: [Failure] = []
    var requests: [String] { lock.withLock { log } }

    required init(unsafeFromRawPointer pointer: UnsafeMutableRawPointer) {
        songs = []
        super.init(unsafeFromRawPointer: pointer)
    }
    init(songs: [SongItemRecord], holdsRest: Bool = false, holdsPages: Bool = false, failures: [Failure] = []) {
        self.songs = songs
        self.holdsRest = holdsRest
        self.holdsPages = holdsPages
        self.failures = failures
        super.init(noPointer: .init())
    }

    func releaseRest() {
        let waiting = lock.withLock { holdsRest = false; holdsPages = false; defer { held = [] }; return held }
        waiting.forEach { $0.resume() }
    }

    override func isLoggedIn() -> Bool { false }
    override func getSetting(key: String) -> String? { nil }
    override func getGeniusCached(track: GeniusTrackRecord) async -> GeniusResolutionRecord? { nil }
    override func getLyrics(videoId: String, title: String, artist: String, album: String?, durationSecs: UInt64?) async throws -> LyricsInfo? { nil }
    override func getPlaylist(playlistId: String) async throws -> PlaylistDetailRecord {
        lock.withLock { log.append("open") }
        return aheadPlaylist(Array(songs.prefix(100)), total: songs.count, id: playlistId)
    }
    override func getPlaylistContinuation(token: String) async throws -> PlaylistContinuationRecord {
        lock.withLock { log.append("next") }
        return PlaylistContinuationRecord(items: Array(songs[100..<200]), continuation: "after", nextRow: 200)
    }
    override func getPlaylistPageAt(token: String, row: UInt32) async throws -> PlaylistContinuationRecord? {
        let failure = lock.withLock { log.append("page@\(row)"); return failures.isEmpty ? nil : failures.removeFirst() }
        await withCheckedContinuation { continuation in
            let waits = lock.withLock { if holdsPages { held.append(continuation) }; return holdsPages }
            if !waits { continuation.resume() }
        }
        switch failure {
        case .error: throw URLError(.networkConnectionLost)
        case .empty: return PlaylistContinuationRecord(items: [], continuation: nil, nextRow: nil)
        case nil: break
        }
        let start = Int(row), end = min(songs.count, start + 100)
        return PlaylistContinuationRecord(items: Array(songs[start..<end]), continuation: nil, nextRow: end < songs.count ? UInt32(end) : nil)
    }
    override func getPlaylistRest(token: String, trackCount: UInt32?) async throws -> PlaylistContinuationRecord {
        lock.withLock { log.append("rest") }
        await withCheckedContinuation { continuation in
            let waits = lock.withLock { if holdsRest { held.append(continuation) }; return holdsRest }
            if !waits { continuation.resume() }
        }
        return PlaylistContinuationRecord(items: Array(songs.dropFirst(100)), continuation: nil)
    }
    override func resolveStream(videoId: String, isUpload: Bool) async throws -> StreamPlaybackInfo {
        StreamPlaybackInfo(videoId: videoId, streamUrl: URL(fileURLWithPath: "/tmp/sideb-ahead-\(videoId).m4a").absoluteString,
            itag: 140, loudnessDb: nil, expiresInSeconds: 3_600, isVideo: false, streamClient: "test",
            title: videoId, artists: "Artist", duration: "120", thumbnail: nil, headers: [:])
    }
}

@MainActor private func aheadPlayer(_ core: SideBCore, catalog: PlaylistCatalog) -> PlayerViewModel {
    let audio = AudioPlayerService(preferences: UserDefaults(suiteName: "PlaylistAhead.\(UUID())")!, preferencePrefix: "test")
    return PlayerViewModel(rustCore: core, audioService: audio,
        playbackStore: PlaybackStateStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
        playlistCatalog: catalog)
}

private func ids(_ tracks: [SongItemRecord]) -> [String] { tracks.map(\.videoId) }

// MARK: - Páginas salteadas

@Test func aheadPagesKeepEverySongInItsPlaceAndNeverOverlap() {
    var pages = PlaylistAheadPages()
    pages.insert(start: 500, next: 600, items: aheadSongs(500..<600))
    pages.insert(start: 550, next: 650, items: aheadSongs(550..<650))
    pages.insert(start: 460, next: 560, items: aheadSongs(460..<560))
    #expect(pages.tail(after: 100, total: 1_000) == [
        .pending(360), .loaded(aheadSongs(460..<500)), .loaded(aheadSongs(500..<600)), .loaded(aheadSongs(600..<650)), .pending(350)
    ])
    #expect(pages.location(at: 0, after: 100, total: 1_000) == .missing(row: 100, gap: 100..<460))
    #expect(pages.location(at: 410, after: 100, total: 1_000) == .loaded(page: aheadSongs(500..<600), index: 10))
    #expect(pages.location(at: 899, after: 100, total: 1_000) == .missing(row: 999, gap: 650..<1_000))
    #expect(pages.location(at: 900, after: 100, total: 1_000) == nil)
    // Lo cargado desde el principio alcanza a la página: no se repite ninguna canción.
    #expect(pages.tail(after: 520, total: 650) == [.loaded(aheadSongs(520..<600)), .loaded(aheadSongs(600..<650))])
}

@Test func unavailableSongsShrinkTheListInsteadOfMovingTheRest() {
    var pages = PlaylistAheadPages()
    // La página cubre 100 filas de YouTube, pero 3 canciones no están disponibles.
    pages.insert(start: 200, next: 300, items: aheadSongs(0..<97))
    #expect(pages.tail(after: 100, total: 400).map(\.count) == [100, 97, 100])
    #expect(pages.location(at: 197, after: 100, total: 400) == .missing(row: 300, gap: 300..<400))
}

// MARK: - Filas

@Test func rowsKnowEverySongWithoutLoadingThem() {
    let loaded = aheadSongs(0..<100)
    let rows = TrackTableRows(sections: [TrackTableSection(tracks: loaded, tail: [.pending(4_900)])],
                              hasFooter: true, hasScrollingHeader: true, hasColumnLabels: true)
    #expect(rows.count == 5_003 && rows.songCount == 5_000 && rows.contiguousCount == 100)
    #expect(rows[0] == .scrollingHeader && rows[1] == .columnLabels && rows[5_002] == .footer)
    #expect(rows[101] == .track(track: loaded[99], overallIndex: 99, sectionIndex: 0, itemIndex: 99))
    #expect(rows[102] == .placeholder(overallIndex: 100) && rows[5_001] == .placeholder(overallIndex: 4_999))
    #expect(rows.loadedTracks == loaded)
}

@Test func arrivingPageOnlyChangesItsOwnRows() throws {
    func rows(_ tail: [TrackTableSpan]) -> TrackTableRows {
        TrackTableRows(sections: [TrackTableSection(tracks: aheadSongs(0..<100), tail: tail)],
                       hasFooter: false, hasScrollingHeader: true, hasColumnLabels: false)
    }
    let empty = rows([.pending(900)])
    #expect(empty.change(to: rows([.pending(900)])) == nil)
    let full = try #require(empty.change(to: rows([.pending(400), .loaded(aheadSongs(500..<600)), .pending(400)])))
    #expect(full.old == 501..<601 && full.new == 501..<601 && full.inserted == 0)
    let short = try #require(empty.change(to: rows([.pending(400), .loaded(aheadSongs(500..<597)), .pending(400)])))
    #expect(short.inserted == -3 && short.new.lowerBound == 501)
}

// MARK: - Movimiento

@Test @MainActor func motionSeparatesReadingFastScrollAndRest() {
    let motion = ScrollMotion()
    defer { motion.stop() }
    motion.moved(to: 0, viewport: 800, now: 0)
    motion.moved(to: 40, viewport: 800, now: 1)
    #expect(!motion.isMoving)
    var now = 1.0, offset: CGFloat = 40
    func scroll(_ speed: CGFloat, frames: Int) {
        for _ in 0..<frames { now += 1.0 / 120; offset += speed / 120; motion.moved(to: offset, viewport: 800, now: now) }
    }
    scroll(1_500, frames: 60)
    #expect(motion.isMoving && !motion.isFast)
    scroll(9_000, frames: 60)
    #expect(motion.isFast)
    scroll(2_500, frames: 60)
    #expect(motion.isFast)
    scroll(1_500, frames: 60)
    #expect(motion.isMoving && !motion.isFast)
    motion.step(now: now + 0.04)
    #expect(motion.isMoving)
    motion.step(now: now + 0.09)
    #expect(!motion.isMoving && !motion.isFast)
    // Un salto suelto de más de una pantalla también se completa de a poco.
    motion.moved(to: offset + 50_000, viewport: 800, now: now + 5)
    #expect(motion.isMoving && !motion.isFast)
}

// MARK: - Pedidos

@Test @MainActor func jumpingFarOnlyLoadsThePageOnScreen() async {
    let songs = aheadSongs(0..<2_000)
    let core = AheadCore(songs: songs)
    let model = PlaylistDetailViewModel(playlistCatalog: PlaylistCatalog())
    await model.loadPlaylist(core: core, playlistId: "PL-ahead")
    #expect(model.displayedTail == [.pending(1_900)])
    #expect(core.requests == ["open"])

    await model.loadVisible(1_200..<1_216, core: core)
    #expect(core.requests == ["open", "page@1180"])
    #expect(model.displayedTail == [.pending(1_080), .loaded(Array(songs[1_180..<1_280])), .pending(720)])
    #expect(ids(model.displayedTracks) == ids(Array(songs.prefix(100))))

    await model.loadVisible(1_200..<1_216, core: core)
    await model.loadVisible(20..<36, core: core)
    #expect(core.requests == ["open", "page@1180"])

    await model.loadVisible(95..<111, core: core)
    #expect(core.requests == ["open", "page@1180", "next"])
    #expect(ids(model.displayedTracks) == ids(Array(songs.prefix(200))))
}

@Test func pagesWithUnavailableSongsNeitherRepeatNorLoseAny() {
    // YouTube cuenta 100 filas por página, pero faltan las canciones 105, 150 y 250.
    func page(_ range: Range<Int>) -> [SongItemRecord] { aheadSongs(range).filter { !["song-105", "song-150", "song-250"].contains($0.videoId) } }
    func shown(_ pages: PlaylistAheadPages, after row: Int, last: SongItemRecord? = nil) -> [String] {
        pages.tail(after: row, total: 400, last: last).flatMap { span -> [String] in
            if case .loaded(let songs) = span { return ids(songs) } else { return ["hueco"] }
        }
    }
    for order in [[100, 160, 230], [230, 160, 100], [160, 100, 230], [230, 100, 160]] {
        var pages = PlaylistAheadPages()
        for start in order { pages.insert(start: start, next: start + 100, items: page(start..<start + 100)) }
        #expect(shown(pages, after: 100) == ids(page(100..<330)) + ["hueco"], "\(order)")
        // Lo cargado desde el principio alcanza a la página por la mitad.
        #expect(shown(pages, after: 200, last: page(100..<200).last) == ids(page(200..<330)) + ["hueco"], "\(order)")
    }
}

@Test func aGapWithOnlyUnavailableSongsIsNotRequestedForever() {
    var pages = PlaylistAheadPages()
    pages.insert(start: 100, next: 200, items: aheadSongs(100..<200))
    pages.insert(start: 202, next: 302, items: aheadSongs(202..<302))
    #expect(pages.tail(after: 100, total: 302).count == 3)
    // Las filas 200 y 201 no están disponibles: la página que las cubre empieza en la canción 202.
    pages.insert(start: 200, next: 300, items: aheadSongs(202..<300))
    #expect(pages.tail(after: 100, total: 302) == [.loaded(aheadSongs(100..<200)), .loaded(aheadSongs(202..<302))])
}

/// Me gusta se baja entera al iniciar y YouTube manda otros códigos en cada respuesta: la lista tiene que mostrarse igual.
@Test @MainActor func aListAlreadyReadByAnotherRequestIsShownWhole() async throws {
    let catalog = PlaylistCatalog()
    let hydrated = AheadCore(songs: aheadSongs(0..<2_000, response: "inicio"))
    let opened = AheadCore(songs: aheadSongs(0..<2_000, response: "pantalla"))
    let model = PlaylistDetailViewModel(playlistCatalog: catalog)
    await model.loadPlaylist(core: opened, playlistId: "PL-ahead")
    #expect(model.displayedTail == [.pending(1_900)])
    _ = try await catalog.load(id: "PL-ahead", core: hydrated)
    await model.loadVisible(1_200..<1_216, core: opened)
    #expect(opened.requests == ["open"])
    #expect(model.displayedTail.isEmpty && ids(model.displayedTracks) == ids(aheadSongs(0..<2_000)))
    #expect(model.displayedTracks[0].library?.addToken == "pantalla-0")

    let reopened = PlaylistDetailViewModel(playlistCatalog: catalog)
    await reopened.loadPlaylist(core: opened, playlistId: "PL-ahead")
    #expect(reopened.displayedTracks.count == 2_000 && reopened.displayedTail.isEmpty)
}

/// Si la copia entera ya no coincide, se piden las páginas: nunca queda vacía.
@Test @MainActor func aStaleWholeListNeverLeavesTheScreenEmpty() async throws {
    let catalog = PlaylistCatalog()
    _ = try await catalog.load(id: "PL-ahead", core: AheadCore(songs: aheadSongs(5..<2_005)))
    let songs = aheadSongs(0..<2_000), core = AheadCore(songs: songs)
    let model = PlaylistDetailViewModel(playlistCatalog: catalog)
    await model.loadPlaylist(core: core, playlistId: "PL-ahead")
    await model.loadVisible(1_200..<1_216, core: core)
    #expect(core.requests == ["open", "page@1180"])
    #expect(model.displayedTail == [.pending(1_080), .loaded(Array(songs[1_180..<1_280])), .pending(720)])
}

@Test @MainActor func stoppingFarAwayLoadsEvenWithOldRequestsOnTheWay() async {
    let songs = aheadSongs(0..<3_000), core = AheadCore(songs: songs, holdsPages: true)
    let model = PlaylistDetailViewModel(playlistCatalog: PlaylistCatalog())
    await model.loadPlaylist(core: core, playlistId: "PL-ahead")
    let passing = [400, 800, 1_200].map { row in Task { await model.loadVisible(row..<row + 16, core: core) } }
    for _ in 0..<2_000 where core.requests.count < 4 { await Task.yield() }
    let stopped = Task { await model.loadVisible(2_500..<2_516, core: core) }
    for _ in 0..<2_000 where core.requests.count < 5 { await Task.yield() }
    #expect(core.requests.last == "page@2480")
    core.releaseRest()
    for task in passing + [stopped] { await task.value }
    #expect(core.requests.count == 5)
    #expect(model.displayedTail.contains(.loaded(Array(songs[2_480..<2_580]))))
}

@Test @MainActor func aFailedOrEmptyPageIsAskedForAgain() async throws {
    let songs = aheadSongs(0..<2_000), core = AheadCore(songs: songs, failures: [.error, .empty])
    let model = PlaylistDetailViewModel(playlistCatalog: PlaylistCatalog())
    model.retryDelay = .milliseconds(5)
    await model.loadPlaylist(core: core, playlistId: "PL-ahead")
    await model.loadVisible(1_200..<1_216, core: core)
    #expect(model.displayedTail == [.pending(1_900)])
    for _ in 0..<200 where core.requests.count < 4 || model.displayedTail.count < 3 { try await Task.sleep(for: .milliseconds(5)) }
    #expect(core.requests == ["open", "page@1180", "page@1180", "page@1180"])
    #expect(model.displayedTail == [.pending(1_080), .loaded(Array(songs[1_180..<1_280])), .pending(720)])
}

@Test @MainActor func searchingNeedsTheWholePlaylistAndForgetsLoosePages() async {
    let songs = aheadSongs(0..<1_000)
    let core = AheadCore(songs: songs)
    let model = PlaylistDetailViewModel(playlistCatalog: PlaylistCatalog())
    await model.loadPlaylist(core: core, playlistId: "PL-ahead")
    await model.loadVisible(600..<616, core: core)
    model.searchQuery = "Song 987"
    await model.prepareDisplayedTracks(core: core)
    #expect(core.requests == ["open", "page@580", "rest"])
    #expect(ids(model.displayedTracks) == ["song-987"])
    model.searchQuery = ""
    #expect(model.displayedTracks.count == 1_000 && model.displayedTail.isEmpty)
}

// MARK: - Cola

@Test @MainActor func songFromAFarPagePlaysAtOnceAndTheQueueFillsOnBothSides() async {
    let songs = aheadSongs(0..<1_500)
    let core = AheadCore(songs: songs, holdsRest: true)
    let catalog = PlaylistCatalog()
    let player = aheadPlayer(core, catalog: catalog)
    let model = PlaylistDetailViewModel(playlistCatalog: catalog)
    await model.loadPlaylist(core: core, playlistId: "PL-ahead")
    await model.loadVisible(1_000..<1_016, core: core)

    model.playDisplayedTrack(at: 1_005, player: player)
    #expect(player.currentTrack?.videoId == "song-1005")
    #expect(ids(player.queueManager.queue) == ids(Array(songs[980..<1_080])))
    let occurrence = player.queueManager.currentOccurrenceID, token = player.queueManager.queueToken
    for _ in 0..<2_000 where player.streamInfo?.videoId != "song-1005" { await Task.yield() }
    let item = player.audioService.avPlayer.currentItem
    #expect(item != nil)

    core.releaseRest()
    for _ in 0..<5_000 where player.queueManager.queue.count < 1_500 { await Task.yield() }
    #expect(ids(player.queueManager.queue) == ids(songs))
    #expect(player.queueManager.currentIndex == 1_005)
    #expect(player.queueManager.currentOccurrenceID == occurrence && player.queueManager.queueToken == token)
    #expect(player.audioService.avPlayer.currentItem === item)
    #expect(player.queueManager.continuationToken == nil && !player.isLoadingPlaylistContinuation)

    // La pantalla aprovecha la lista que ya se trajo para la cola, sin pedir nada más.
    let before = core.requests
    await model.loadVisible(500..<516, core: core)
    #expect(core.requests == before && model.displayedTracks.count == 1_500)
    player.audioService.stop()
}

@Test @MainActor func aRunOfSongsIsFoundNearWhereItWasSeen() {
    let songs = aheadSongs(0..<10)
    let repeated = songs + aheadSongs(50..<60) + songs + aheadSongs(60..<70) + songs
    #expect(PlayerViewModel.position(of: songs, near: 0, in: repeated) == 0)
    #expect(PlayerViewModel.position(of: songs, near: 23, in: repeated) == 20)
    #expect(PlayerViewModel.position(of: songs, near: 400, in: repeated) == 40)
    #expect(PlayerViewModel.position(of: aheadSongs(5..<12), near: 5, in: repeated) == nil)
    #expect(PlayerViewModel.position(of: [], near: 0, in: repeated) == nil)
}

@Test @MainActor func completingAroundTheCurrentSongKeepsManualChoices() {
    let songs = aheadSongs(0..<1_200)
    let manager = QueueManager()
    manager.replaceQueue(with: Array(songs[600..<700]), startingAt: 40, context: .playlist(browseId: "PL", title: "PL"))
    let active = manager.currentOccurrenceID
    let next = aheadSongs(9_000..<9_001), last = aheadSongs(9_001..<9_002)
    manager.playNext(next[0])
    manager.addTrackToQueue(last[0])
    manager.completePlaylistSource(Array(songs[700...]), before: Array(songs[..<600]))
    #expect(ids(manager.queue) == ids(Array(songs[...640]) + next + Array(songs[641...]) + last))
    #expect(manager.currentIndex == 640 && manager.currentOccurrenceID == active)
    #expect(Set(manager.occurrenceIDs).count == 1_202)
}

@Test @MainActor func shuffleDrawsFromTheWholePlaylistOnceItIsComplete() {
    let songs = aheadSongs(0..<2_000)
    let manager = QueueManager()
    manager.replaceQueue(with: Array(songs[900..<1_000]), startingAt: 40, context: .playlist(browseId: "PL", title: "PL"))
    manager.setShuffle(true, seed: 11)
    let active = manager.currentOccurrenceID
    manager.completePlaylistSource(Array(songs[1_000...]), before: Array(songs[..<900]))
    #expect(manager.currentOccurrenceID == active && manager.currentTrack == songs[940])
    #expect(manager.queue.count == 2_000 && Set(ids(manager.queue)) == Set(ids(songs)))
    // De 100 próximas, sólo unas 3 deberían salir de la página que se cargó primero.
    let firstPage = Set(ids(Array(songs[900..<1_000])))
    let upcoming = manager.queue[(manager.currentIndex + 1)...].prefix(100)
    #expect(upcoming.filter { firstPage.contains($0.videoId) }.count < 25)
    #expect(upcoming.contains { Int($0.videoId.dropFirst(5))! < 900 } && upcoming.contains { Int($0.videoId.dropFirst(5))! >= 1_000 })
    manager.setShuffle(false)
    #expect(manager.queue == songs && manager.currentIndex == 940 && manager.currentOccurrenceID == active)
}
