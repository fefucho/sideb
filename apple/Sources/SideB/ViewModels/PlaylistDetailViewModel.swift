import Foundation
import Observation
import SideBCore

@MainActor
@Observable
final class PlaylistDetailViewModel {
    var playlist: PlaylistDetailRecord?
    var inLibrary: Bool = false
    var isLoading: Bool = false
    var isLoadingMore: Bool = false
    var isMovingTrack: Bool = false
    var isChangingOrder: Bool = false
    private var errorDescriptor: AppMessage?
    var errorMessage: String? {
        get { errorDescriptor?.text }
        set { errorDescriptor = newValue.map { AppMessage(verbatim: $0) } }
    }
    var searchQuery: String = ""
    var selectedOrder: DetailTrackOrder = .custom
    var isCompletingCatalog: Bool = false
    public static var recentlyLikedTracks: [SongItemRecord] = []
    @ObservationIgnored private var loadGeneration: UInt = 0
    @ObservationIgnored private var projectionGeneration: UInt = 0
    @ObservationIgnored private var orderMutationID: UUID?
    @ObservationIgnored private var moveMutationID: UUID?
    @ObservationIgnored private var catalogTracks: [SongItemRecord]?
    @ObservationIgnored private var catalogPlaylistID: String?
    @ObservationIgnored private var projectionCacheTracks: [SongItemRecord]?
    @ObservationIgnored private var projectionCacheQuery: String?
    @ObservationIgnored private var projectionCacheOrder: DetailTrackOrder?
    @ObservationIgnored private var cachedDisplayedEntries: [DetailTrackEntry] = []
    @ObservationIgnored private var cachedDisplayedTracks: [SongItemRecord] = []
    /// Lo que se cargó salteado mientras la lista completa todavía no está.
    private var aheadPages = PlaylistAheadPages()
    @ObservationIgnored private var aheadRequests: Set<Int> = []
    /// Lo último que se estuvo mirando: cada pedido que termina, bien o mal, vuelve a fijarse si ahí falta algo.
    @ObservationIgnored private var visiblePositions: Range<Int>?
    @ObservationIgnored private var failedRequests = 0
    @ObservationIgnored private var warnedAboutLoading = false
    @ObservationIgnored private var retry: Task<Void, Never>?
    /// Espera antes de volver a pedir lo que falló. Las pruebas la achican.
    @ObservationIgnored var retryDelay: Duration = .milliseconds(600)

    private var sourceTracks: [SongItemRecord] {
        guard let playlist, catalogPlaylistID == playlist.id, let catalogTracks else { return playlist?.items ?? [] }
        return catalogTracks
    }

    var displayedEntries: [DetailTrackEntry] {
        let tracks = sourceTracks
        if projectionCacheTracks == tracks, projectionCacheQuery == searchQuery, projectionCacheOrder == selectedOrder {
            return cachedDisplayedEntries
        }
        let result = DetailTrackProjection.make(tracks: tracks, query: searchQuery, order: selectedOrder)
        projectionCacheTracks = tracks
        projectionCacheQuery = searchQuery
        projectionCacheOrder = selectedOrder
        cachedDisplayedEntries = result
        cachedDisplayedTracks = result.map(\.track)
        return result
    }
    var displayedTracks: [SongItemRecord] { _ = displayedEntries; return cachedDisplayedTracks }

    /// Hasta dónde llega lo cargado y cuántas canciones hay, si la lista se ve en su propio orden y falta una parte.
    private var knownExtent: (nextRow: Int, total: Int)? {
        guard let playlist, catalogTracks == nil, playlist.continuation?.isEmpty == false,
              let next = playlist.nextRow, let total = playlist.trackCount, total > next,
              searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        switch selectedOrder {
        case .custom, .recentlyAdded, .oldestAdded: return (Int(next), Int(total))
        case .title, .artist, .album, .duration: return nil
        }
    }

    /// Lo que sigue a `displayedTracks`: lugares reservados y, si se saltó hasta ahí, las canciones ya pedidas.
    var displayedTail: [TrackTableSpan] {
        guard let extent = knownExtent else { return [] }
        return aheadPages.tail(after: extent.nextRow, total: extent.total, last: playlist?.items.last)
    }
    var canReorderDisplayedTracks: Bool {
        guard let playlist, playlist.owned, playlist.sortEditable,
              MenuIDNormalizer.canonicalPlaylistId(playlist.id) != "LM",
              (playlist.sort == nil || playlist.sort == "default"),
              playlist.continuation?.isEmpty != false,
              searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              selectedOrder == .custom, !isMovingTrack, !isChangingOrder,
              !isLoadingMore, !isCompletingCatalog,
              !displayedEntries.isEmpty else { return false }
        let ids = displayedEntries.compactMap { $0.track.setVideoId }.filter { !$0.isEmpty }
        return ids.count == displayedEntries.count && Set(ids).count == ids.count
    }

    @ObservationIgnored private let playlistCatalog: PlaylistCatalog

    init(playlistCatalog: PlaylistCatalog = .shared) { self.playlistCatalog = playlistCatalog }

    var needsCompletePlaybackOrder: Bool {
        switch selectedOrder {
        case .title, .artist, .album, .duration: playlist?.continuation?.isEmpty == false
        default: false
        }
    }

    private var playbackEntries: [DetailTrackEntry] {
        DetailTrackProjection.make(tracks: sourceTracks, query: "", order: selectedOrder)
    }

    func resetForSession() {
        loadGeneration &+= 1; projectionGeneration &+= 1
        playlist = nil; catalogTracks = nil; catalogPlaylistID = nil
        searchQuery = ""; selectedOrder = .custom; errorMessage = nil
        forgetAheadPages()
        isCompletingCatalog = false; isLoadingMore = false; inLibrary = false
        isChangingOrder = false; orderMutationID = nil
        isMovingTrack = false; moveMutationID = nil
    }

    private func forgetAheadPages() {
        aheadPages.removeAll()
        aheadRequests = []
        visiblePositions = nil
        failedRequests = 0
        retry?.cancel()
        retry = nil
    }

    func loadPlaylist(core: SideBCore, playlistId: String, forceRefresh: Bool = false) async {
        if let current = self.playlist,
           MenuIDNormalizer.canonicalPlaylistId(current.id) != MenuIDNormalizer.canonicalPlaylistId(playlistId) {
            resetForSession()
        }
        projectionGeneration &+= 1
        catalogTracks = nil
        catalogPlaylistID = nil
        isCompletingCatalog = false
        isLoadingMore = false
        forgetAheadPages()
        if forceRefresh { playlistCatalog.invalidate(playlistId) }
        loadGeneration &+= 1
        let generation = loadGeneration
        self.isLoading = self.playlist == nil
        self.errorMessage = nil
        do {
            var detail = try await core.getPlaylist(playlistId: playlistId)
            guard generation == loadGeneration else { return }
            let isUserCached = AppContextMenuFactory.cachedUserPlaylists.contains(where: { $0.id == playlistId || $0.id == detail.id })
            self.inLibrary = detail.inLibrary || detail.owned || isUserCached
            // Si es la lista de Tus Me Gusta ("LM" / "VLLM"), fusionar al frente las pistas recientemente gustadas en sesión
            if playlistId == "LM" || playlistId == "VLLM" {
                for recent in Self.recentlyLikedTracks.reversed() {
                    if !detail.items.contains(where: { $0.videoId == recent.videoId }) {
                        detail.items.insert(recent, at: 0)
                    }
                }
            }
            if self.playlist == nil {
                switch detail.sort {
                case "newest": selectedOrder = .recentlyAdded
                case "oldest": selectedOrder = .oldestAdded
                case "title": selectedOrder = .title
                case "artist": selectedOrder = .artist
                case "album": selectedOrder = .album
                default: break
                }
            }
            self.playlist = detail
            // Ya se trajo entera (Me gusta al iniciar, o una que se reprodujo): no hay lugares que esperar.
            if let complete = playlistCatalog.cached(id: detail.id) { adopt(complete, replacing: detail) }
        } catch {
            guard generation == loadGeneration else { return }
            print("[PlaylistDetailViewModel] Error al cargar playlist \(playlistId): \(error)")
            self.errorMessage = error.localizedDescription
        }
        self.isLoading = false
    }

    func handleLibraryPlaylistToggled(playlistId: String, inLibrary: Bool) {
        if let pl = self.playlist, pl.id == playlistId {
            self.inLibrary = inLibrary
        }
    }

    func handleLikedTrackToggled(track: SongItemRecord, isLiked: Bool) {
        guard var current = self.playlist, current.id == "LM" || current.id == "VLLM" else { return }
        if isLiked {
            if !current.items.contains(where: { $0.videoId == track.videoId }) {
                current.items.insert(track, at: 0)
                Self.recentlyLikedTracks.removeAll(where: { $0.videoId == track.videoId })
                Self.recentlyLikedTracks.insert(track, at: 0)
            }
        } else {
            current.items.removeAll(where: { $0.videoId == track.videoId })
            Self.recentlyLikedTracks.removeAll(where: { $0.videoId == track.videoId })
        }
        self.playlist = current
        catalogTracks = nil
        catalogPlaylistID = nil
    }

    func loadMore(core: SideBCore) async {
        guard !isCompletingCatalog, !isMovingTrack else { return }
        guard let continuation = playlist?.continuation, !continuation.isEmpty, !isLoadingMore else { return }
        let playlistID = playlist?.id
        let generation = loadGeneration
        isLoadingMore = true
        defer { if generation == loadGeneration { isLoadingMore = false } }
        do {
            let res = try await core.getPlaylistContinuation(token: continuation)
            guard generation == loadGeneration else { return }
            guard res.continuation != continuation else {
                errorDescriptor = AppMessage(key: "queue.error.repeatedContinuation")
                isLoadingMore = false
                return
            }
            if var current = self.playlist,
               current.id == playlistID, current.continuation == continuation {
                current.items.append(contentsOf: res.items)
                current.continuation = res.continuation
                current.nextRow = res.nextRow
                self.playlist = current
                failedRequests = 0
                if warnedAboutLoading { errorDescriptor = nil; warnedAboutLoading = false }
                isLoadingMore = false
                loadMissing(core: core)
            }
        } catch {
            guard generation == loadGeneration, playlist?.id == playlistID else { return }
            print("[PlaylistDetailViewModel] Error al cargar continuación: \(error)")
            // Un corte breve se resuelve reintentando; sólo se avisa si insiste.
            if failedRequests >= 2 {
                warnedAboutLoading = true
                errorDescriptor = AppMessage(key: "detail.playlist.loadMoreError", args: [error.localizedDescription])
            }
            isLoadingMore = false
            retryMissing(core: core)
        }
    }

    /// Faltan canciones a la vista. Si siguen a lo cargado, es la página siguiente de siempre; si no, se pide justo la que
    /// se está mirando. El resto de la lista sólo se trae si alguien lo necesita: reproducir, mezclar, buscar u ordenar.
    func loadVisible(_ positions: Range<Int>, core: SideBCore) async {
        visiblePositions = positions
        await requestMissing(core: core)
    }

    private func loadMissing(core: SideBCore) {
        guard visiblePositions != nil else { return }
        Task { await requestMissing(core: core) }
    }

    /// Un pedido falló: se insiste solo, cada vez más espaciado, mientras alguien siga mirando ese lugar.
    private func retryMissing(core: SideBCore) {
        failedRequests += 1
        guard retry == nil, failedRequests <= Self.automaticRetries else { return }
        let delay = retryDelay * (1 << min(failedRequests - 1, 3))
        retry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            self.retry = nil
            await self.requestMissing(core: core)
        }
    }

    private func requestMissing(core: SideBCore) async {
        guard retry == nil, let playlist, let token = playlist.continuation else { return }
        guard let positions = visiblePositions, let extent = knownExtent else {
            if failedRequests > 0 { await loadMore(core: core) }
            return
        }
        // Si ya se trajo entera para la cola, no hay nada que pedir. Si no se puede usar, se pide igual que siempre:
        // salir sin hacer nada dejaba la lista vacía para siempre.
        if let complete = playlistCatalog.cached(id: playlist.id), adopt(complete, replacing: playlist) { return }
        let loaded = displayedTracks.count
        // Primero lo que se ve y después lo que sigue, para que al avanzar ya esté.
        let wanted = [positions, positions.upperBound..<positions.upperBound + Self.rowsAhead]
        let missing = wanted.lazy.joined().filter { $0 >= loaded }.compactMap { position -> (row: Int, gap: Range<Int>)? in
            guard case .missing(let row, let gap) =
                    self.aheadPages.location(at: position - loaded, after: extent.nextRow, total: extent.total, last: playlist.items.last),
                  !self.aheadRequests.contains(where: { $0 <= row && row < $0 + Self.pageRows }) else { return nil }
            return (row, gap)
        }.first
        guard let missing else { return }
        if missing.row - extent.nextRow < Self.pageRows, !isCompletingCatalog {
            await loadMore(core: core)
            return
        }
        // Unas filas antes, para que subir un poco no muestre otra vez un hueco.
        let start = max(missing.gap.lowerBound, missing.row - Self.rowsBefore)
        guard aheadRequests.count < Self.parallelRequests else { return }
        aheadRequests.insert(start)
        let generation = loadGeneration
        let page: PlaylistContinuationRecord?
        do {
            page = try await core.getPlaylistPageAt(token: token, row: UInt32(start))
        } catch {
            page = nil
        }
        guard generation == loadGeneration, self.playlist?.id == playlist.id else { return }
        aheadRequests.remove(start)
        guard knownExtent != nil else { return }
        guard let page, !page.items.isEmpty else { retryMissing(core: core); return }
        failedRequests = 0
        aheadPages.insert(start: start, next: page.nextRow.map(Int.init) ?? max(extent.total, start + page.items.count), items: page.items)
        await requestMissing(core: core)
    }

    /// Pasa a mostrar la lista entera, si sigue siendo la misma que estaba cargada en parte. Devuelve si pudo.
    @discardableResult
    private func adopt(_ complete: PlaylistDetailRecord, replacing snapshot: PlaylistDetailRecord) -> Bool {
        guard var current = playlist, current.id == snapshot.id, !isLoadingMore, current.continuation == snapshot.continuation,
              complete.trackCount == nil || snapshot.trackCount == nil || complete.trackCount == snapshot.trackCount,
              let items = complete.items.continuing(snapshot.items) else { return false }
        current.items = items
        current.continuation = nil
        playlist = current
        catalogTracks = items
        catalogPlaylistID = snapshot.id
        aheadPages.removeAll()
        return true
    }

    private static let pageRows = 100
    private static let rowsBefore = 20
    private static let rowsAhead = 40
    private static let automaticRetries = 8
    /// Los pedidos de lugares que ya quedaron atrás no demoran el de donde se frenó.
    private static let parallelRequests = 6

    func toggleLibrary(core: SideBCore) async {
        guard let pl = playlist else { return }
        let generation = loadGeneration
        let newStatus = !inLibrary
        self.inLibrary = newStatus

        let card = BrowseCardRecord(
            kind: "playlist",
            id: pl.id,
            title: pl.title,
            subtitle: pl.subtitle,
            thumbnail: pl.thumbnail,
            duration: nil
        )
        NotificationCenter.default.post(
            name: .sideBLibraryPlaylistToggled,
            object: nil,
            userInfo: ["playlistId": pl.id, "inLibrary": newStatus, "card": card]
        )

        do {
            try await core.likePlaylist(playlistId: pl.id, like: newStatus)
        } catch {
            guard generation == loadGeneration, playlist?.id == pl.id else { return }
            print("[PlaylistDetailViewModel] Error al actualizar biblioteca: \(error)")
            self.inLibrary = !newStatus
            NotificationCenter.default.post(
                name: .sideBLibraryPlaylistToggled,
                object: nil,
                userInfo: ["playlistId": pl.id, "inLibrary": !newStatus, "card": card]
            )
        }
    }

    func setSort(_ sort: String, core: SideBCore) async throws {
        guard let playlist, playlist.owned, playlist.sortEditable,
              MenuIDNormalizer.canonicalPlaylistId(playlist.id) != "LM",
              !isChangingOrder, !isMovingTrack else { return }
        let playlistID = playlist.id
        let generation = loadGeneration
        let mutationID = UUID()
        orderMutationID = mutationID
        isChangingOrder = true
        defer {
            if orderMutationID == mutationID { isChangingOrder = false; orderMutationID = nil }
        }
        playlistCatalog.invalidate(playlist.id)
        try await core.setPlaylistSort(playlistId: playlistID, sort: sort)
        guard generation == loadGeneration, self.playlist?.id == playlistID else { return }
        await loadPlaylist(core: core, playlistId: playlistID, forceRefresh: true)
    }

    func sortIsAvailable(_ order: DetailTrackOrder) -> Bool {
        guard !isChangingOrder, !isMovingTrack else { return false }
        return switch order {
        case .recentlyAdded, .oldestAdded:
            playlist?.owned == true && playlist?.sortEditable == true &&
                playlist.map { MenuIDNormalizer.canonicalPlaylistId($0.id) != "LM" } == true
        case .custom, .title, .artist, .album, .duration: true
        }
    }

    func selectOrder(_ order: DetailTrackOrder, core: SideBCore) async throws {
        guard sortIsAvailable(order) else { return }
        if order == .recentlyAdded || order == .oldestAdded || order == .custom {
            let oldOrder = selectedOrder
            selectedOrder = order
            let serverSort: String? = switch order {
            case .custom: "default"
            case .recentlyAdded: "newest"
            case .oldestAdded: "oldest"
            default: nil
            }
            if let serverSort {
                do { try await setSort(serverSort, core: core) }
                catch { selectedOrder = oldOrder; throw error }
            }
        } else {
            selectedOrder = order
        }
        await prepareDisplayedTracks(core: core)
    }

    func prepareDisplayedTracks(core: SideBCore) async {
        projectionGeneration &+= 1
        let generation = projectionGeneration
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled, generation == projectionGeneration,
              let snapshot = playlist else { return }
        let completesManualOrder = snapshot.owned && snapshot.sortEditable && selectedOrder == .custom &&
            MenuIDNormalizer.canonicalPlaylistId(snapshot.id) != "LM" && (snapshot.sort == nil || snapshot.sort == "default")
        guard !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedOrder != .custom || completesManualOrder,
              snapshot.continuation?.isEmpty == false else {
            isCompletingCatalog = false
            return
        }

        // The normal incremental pager owns its continuation while it is active.
        while isLoadingMore {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled, generation == projectionGeneration else { return }
        }
        guard generation == projectionGeneration, loadGeneration > 0 else { return }
        let expectedLoad = loadGeneration
        isCompletingCatalog = true
        errorMessage = nil
        defer { if generation == projectionGeneration { isCompletingCatalog = false } }
        do {
            let complete = try await playlistCatalog.load(id: snapshot.id, core: core, initial: snapshot)
            guard !Task.isCancelled, generation == projectionGeneration,
                  expectedLoad == loadGeneration else { return }
            adopt(complete, replacing: snapshot)
        } catch {
            guard !Task.isCancelled, generation == projectionGeneration,
                  expectedLoad == loadGeneration, playlist?.id == snapshot.id else { return }
            errorDescriptor = (error as? PlaylistCatalogError)?.appMessage
                ?? AppMessage(key: "detail.playlist.completeError", args: [error.localizedDescription])
        }
    }

    func playDisplayedTrack(at index: Int, player: PlayerViewModel) {
        guard let pl = playlist else { return }
        guard let entry = displayedEntries[safe: index] else {
            // Más allá de lo cargado: suena desde esa página y la cola se completa sola.
            guard let extent = knownExtent, case .loaded(let page, let song) =
                    aheadPages.location(at: index - displayedTracks.count, after: extent.nextRow, total: extent.total, last: playlist?.items.last) else { return }
            player.playPlaylistPage(page, startingAt: song, near: index, of: pl)
            return
        }
        guard !needsCompletePlaybackOrder, !isChangingOrder else {
            errorDescriptor = AppMessage(key: "detail.playlist.completingForOrder")
            return
        }
        let entries = playbackEntries
        guard let sourceIndex = entries.firstIndex(where: { $0.originalIndex == entry.originalIndex }) else { return }
        player.playPlaylist(browseId: pl.id, title: pl.title, tracks: entries.map(\.track),
                            startingAt: sourceIndex, continuation: pl.continuation, trackCount: pl.trackCount)
    }

    func moveDisplayedTrack(from source: Int, to destination: Int, core: SideBCore) async throws {
        guard canReorderDisplayedTracks,
              let sourceEntry = displayedEntries[safe: source],
              let destinationEntry = displayedEntries[safe: destination],
              let pl = playlist,
              let sourceID = sourceEntry.track.setVideoId,
              let destinationID = destinationEntry.track.setVideoId,
              let canonicalSource = pl.items.firstIndex(where: { $0.setVideoId == sourceID }),
              let canonicalDestination = pl.items.firstIndex(where: { $0.setVideoId == destinationID }) else { return }
        try await moveTrack(from: canonicalSource, to: canonicalDestination, core: core)
    }

    func moveTrack(from source: Int, to destination: Int, core: SideBCore) async throws {
        guard !isMovingTrack, !isChangingOrder, var playlist, playlist.owned, playlist.sortEditable,
              MenuIDNormalizer.canonicalPlaylistId(playlist.id) != "LM",
              playlist.sort == nil || playlist.sort == "default",
              playlist.continuation?.isEmpty != false,
              source >= 0, source < playlist.items.count,
              destination >= 0, destination < playlist.items.count,
              source != destination,
              let setVideoId = playlist.items[source].setVideoId, !setVideoId.isEmpty else { return }

        let original = playlist.items
        let playlistID = playlist.id
        let generation = loadGeneration
        let moved = playlist.items.remove(at: source)
        playlist.items.insert(moved, at: destination)
        let successor = playlist.items.dropFirst(destination + 1).first?.setVideoId
        self.playlist = playlist
        playlistCatalog.invalidate(playlist.id)
        catalogTracks = nil
        catalogPlaylistID = nil
        let mutationID = UUID()
        moveMutationID = mutationID
        isMovingTrack = true
        defer {
            if moveMutationID == mutationID { isMovingTrack = false; moveMutationID = nil }
        }
        do {
            try await core.movePlaylistTrack(
                playlistId: playlistID,
                setVideoId: setVideoId,
                successorSetVideoId: successor
            )
            guard generation == loadGeneration, self.playlist?.id == playlistID else { return }
            await loadPlaylist(core: core, playlistId: playlistID, forceRefresh: true)
        } catch {
            if generation == loadGeneration, self.playlist?.id == playlistID {
                playlist.items = original
                self.playlist = playlist
            }
            throw error
        }
    }

    func removeTrack(track: SongItemRecord, core: SideBCore) async throws {
        guard var pl = playlist, pl.owned,
              MenuIDNormalizer.canonicalPlaylistId(pl.id) != "LM",
              let setVideoId = track.setVideoId, !setVideoId.isEmpty else { return }
        let playlistID = pl.id
        let generation = loadGeneration
        playlistCatalog.invalidate(pl.id)
        catalogTracks = nil
        catalogPlaylistID = nil
        try await core.removeFromPlaylist(
            playlistId: playlistID, videoId: track.videoId, setVideoId: setVideoId
        )
        guard generation == loadGeneration, self.playlist?.id == playlistID else { return }
        playlistCatalog.invalidate(pl.id)
        pl.items.removeAll { $0.setVideoId == setVideoId }
        if pl.continuation?.isEmpty == false {
            pl.trackCount = pl.trackCount.map { $0 == 0 ? 0 : $0 - 1 }
            pl.nextRow = pl.nextRow.map { $0 == 0 ? 0 : $0 - 1 }
        }
        forgetAheadPages()
        self.playlist = pl
        catalogTracks = nil
        catalogPlaylistID = nil
        NotificationCenter.default.post(
            name: .sideBPlaylistTrackRemoved, object: nil,
            userInfo: ["playlistId": pl.id, "videoId": track.videoId]
        )
    }

    func playAll(player: PlayerViewModel) {
        guard let pl = playlist, !needsCompletePlaybackOrder, !isChangingOrder else { return }
        let tracks = playbackEntries.map(\.track)
        guard !tracks.isEmpty else { return }
        player.playPlaylist(browseId: pl.id, title: pl.title, tracks: tracks, startingAt: 0, continuation: pl.continuation, trackCount: pl.trackCount)
    }

    func shuffle(player: PlayerViewModel) {
        guard let pl = playlist, !needsCompletePlaybackOrder, !isChangingOrder else { return }
        let tracks = playbackEntries.map(\.track)
        guard !tracks.isEmpty else { return }
        player.playPlaylist(browseId: pl.id, title: pl.title, tracks: tracks, startingAt: 0, continuation: pl.continuation, trackCount: pl.trackCount, shuffle: true)
    }

    func playTrack(at index: Int, player: PlayerViewModel) {
        guard let items = playlist?.items, index >= 0, index < items.count, let pl = playlist else { return }
        player.playPlaylist(browseId: pl.id, title: pl.title, tracks: items, startingAt: index, continuation: pl.continuation, trackCount: pl.trackCount)
    }

}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
