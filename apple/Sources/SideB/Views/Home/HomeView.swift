import SwiftUI
import AppKit
import SideBCore

private struct HomePageRequest: Equatable {
    let session: Int
    let active: Bool
}

/// Inicio nuevo: estado y controles ligeros en SwiftUI, feed reciclable en AppKit.
struct HomeView: View {
    @Bindable var playerViewModel: PlayerViewModel
    @Bindable var homeViewModel: HomeViewModel
    let sessionRevision: Int
    var accountName: String?
    var accountThumbnail: String?
    var topContentInset: CGFloat = 0
    var router: NavigationRouter?
    var onNavigate: ((PageDestination) -> Void)?
    @State private var greetingHour = HomeGreeting.localHour()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.sideBPageIsActive) private var pageIsActive
    @Environment(\.sideBTrailingOverlap) private var trailingOverlap

    private var isObscured: Bool { !pageIsActive || playerViewModel.isFullscreenPresented }
    private var greetingClockIsActive: Bool { !isObscured && scenePhase == .active }

    var body: some View {
        let _ = L10n.revision
        // The hidden native feed retains its old size. Keep that size inside
        // the page's proposed viewport so it cannot enlarge the window shell.
        return GeometryReader { viewport in
            feed.frame(width: viewport.size.width, height: viewport.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: greetingClockIsActive) {
            guard greetingClockIsActive else { return }
            while !Task.isCancelled {
                let hour = HomeGreeting.localHour()
                if greetingHour != hour { greetingHour = hour }
                do { try await Task.sleep(for: .seconds(60)) }
                catch { return }
            }
        }
        .task(id: HomePageRequest(session: sessionRevision, active: !isObscured)) {
            guard !isObscured, sessionRevision > 0, homeViewModel.sections.isEmpty,
                  let core = playerViewModel.rustCore else { return }
            await homeViewModel.loadHomeFeed(core: core)
        }
        .onAppear {
            // Keep the bounded feed projection stable across resizes. Detail requests
            // are independently limited to the featured rail viewport.
            if !isObscured { homeViewModel.setFeaturedCapacity(6) }
        }
        .onChange(of: isObscured) { _, obscured in
            if !obscured { homeViewModel.setFeaturedCapacity(6) }
        }
        .onChange(of: router?.refreshTrigger) { _, _ in refresh() }
    }

    private var feed: some View {
        Group {
            if homeViewModel.sections.isEmpty {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        scrollHeader
                            .padding(.top, topContentInset)
                        if let error = homeViewModel.errorMessage {
                            errorView(error)
                                .frame(minHeight: 240)
                                .padding(.trailing, trailingOverlap)
                        } else {
                            ProgressView(L10n.text("home.loading_recommendations"))
                                .frame(maxWidth: .infinity, minHeight: 240)
                                .accessibilityLabel(L10n.text("home.loading"))
                                .padding(.trailing, trailingOverlap)
                        }
                    }
                }
            } else {
                HomeFeedTableView(
                    headerContent: hasFeatured ? nil : AnyView(scrollHeader),
                    headerHeight: hasFeatured ? 0 : scrollHeaderHeight,
                    featuredNavigationContent: hasFeatured ? featuredContent : nil,
                    hostedContentIdentity: hostedContentIdentity,
                    featuredHeight: hasFeatured ? featuredHeight : nil,
                    topContentInset: topContentInset,
                    trailingOverlap: trailingOverlap,
                    sections: homeViewModel.featured.remainingSections,
                    isObscured: isObscured,
                    revision: homeViewModel.contentRevision,
                    selectedChip: homeViewModel.selectedChipParams,
                    hasMore: homeViewModel.continuationToken != nil,
                    isLoadingMore: homeViewModel.isLoadingMore,
                    loadMoreMessage: homeViewModel.loadMoreMessage,
                    currentTrackID: playerViewModel.currentTrack?.videoId,
                    currentAlbumBrowseId: playerViewModel.currentAlbumBrowseId,
                    currentPlaylistBrowseId: playerViewModel.currentPlaylistBrowseId,
                    isPlaying: playerViewModel.isPlaying,
                    queueContext: playerViewModel.queueManager.context,
                    player: playerViewModel,
                    router: router,
                    onNavigate: navigate,
                    onLoadMore: loadMore
                )
                // Apply the resumed viewport before the enclosing page fades back in.
                .animation(nil, value: isObscured)
                .overlay(alignment: .top) { statusBanner.padding(.trailing, trailingOverlap) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var hasFeatured: Bool {
        !homeViewModel.featured.songs.isEmpty || !homeViewModel.featured.collections.isEmpty
    }

    private var scrollHeaderHeight: CGFloat {
        88 + 24 + (homeViewModel.chips.isEmpty ? 0 : SideBControlMetrics.categoryHeight + 8)
    }

    private var scrollHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.frame(height: 88, alignment: .top)
            if !homeViewModel.chips.isEmpty { chips }
        }
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: scrollHeaderHeight, alignment: .top)
    }

    private var hostedContentIdentity: HomeFeedHostedContentIdentity {
        HomeFeedHostedContentIdentity(revision: homeViewModel.contentRevision,
            selectionRevision: homeViewModel.selectionRevision, sessionRevision: sessionRevision,
            greeting: greeting, accountThumbnail: accountThumbnail, chips: homeViewModel.chips,
            loadingCollectionID: homeViewModel.featured.collectionKind == .albums
                ? playerViewModel.loadingRecommendedAlbumID : playerViewModel.loadingRecommendedPlaylistID,
            coreIdentity: playerViewModel.rustCore.map(ObjectIdentifier.init),
            homeIdentity: ObjectIdentifier(homeViewModel),
            trailingOverlap: trailingOverlap)
    }

    private var featuredHeight: (CGFloat) -> CGFloat {
        let introHeight = scrollHeaderHeight
        let songCount = homeViewModel.featured.songs.count
        let collectionCount = homeViewModel.featured.collections.count
        let trailingInset = HomeFeaturedLayout.trailingInset(overlap: trailingOverlap)
        return { width in
            introHeight + HomeFeaturedLayout.height(width: width, hasSongs: songCount > 0,
                hasAlbums: collectionCount > 0, songCount: songCount, albumCount: collectionCount,
                trailingInset: trailingInset)
        }
    }

    private var featuredContent: (CGFloat, HomeFeedNavigationActions) -> AnyView {
        // Snapshot the observable inputs here so native row builders never hide dependencies.
        let featured = homeViewModel.featured
        let loading = featured.collectionKind == .albums
            ? playerViewModel.loadingRecommendedAlbumID : playerViewModel.loadingRecommendedPlaylistID
        let key = "\(sessionRevision)|\(homeViewModel.selectedChipParams ?? "all")|\(featured.collectionKind.rawValue)|\(homeViewModel.selectionRevision)"
        let core = playerViewModel.rustCore
        let playbackContext = playerViewModel.queueManager.context
        let isPlaying = playerViewModel.isPlaying
        let trailingInset = HomeFeaturedLayout.trailingInset(overlap: trailingOverlap)
        let overlap = trailingOverlap
        let intro = AnyView(scrollHeader)
        let introHeight = scrollHeaderHeight
        return { width, actions in
            AnyView(VStack(alignment: .leading, spacing: 0) {
                intro
                HomeFeaturedView(
                    songs: featured.songs, collections: featured.collections, collectionKind: featured.collectionKind, width: width,
                    trailingInset: trailingInset, trailingOverlap: overlap,
                    resetKey: key, metadataSessionKey: String(sessionRevision), loadingCollectionID: loading, core: core,
                    onSong: { playerViewModel.activateMediaRadio(SongItemRecord(fromHomeItem: $0)) },
                    onCollection: { item in
                        if item.kind == "playlist" { actions.navigate(.playlist(browseId: item.id)) }
                        else { actions.navigate(.album(browseId: item.id)) }
                    },
                    onArtist: { item in
                        let id = item.artistId ?? item.artistRuns.first(where: { $0.id?.isEmpty == false })?.id
                        if let id, !id.isEmpty { actions.navigate(.artist(browseId: id)) }
                    },
                    onPlayCollection: { item, shuffle in
                        playerViewModel.activateMediaCollection(id: item.id, kind: item.kind)
                    }, menuProvider: featuredMenu, playbackContext: playbackContext, isPlaying: isPlaying
                )
            }.frame(width: width, height: introHeight + HomeFeaturedLayout.height(
                width: width, hasSongs: !featured.songs.isEmpty, hasAlbums: !featured.collections.isEmpty,
                songCount: featured.songs.count, albumCount: featured.collections.count,
                trailingInset: trailingInset), alignment: .topLeading))
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            if let url = ImageURLHelper.optimizedThumbnailURL(from: accountThumbnail, targetPixelSize: 88) {
                CachedAsyncImage(url: url, targetSize: CGSize(width: 44, height: 44)) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Circle().fill(.white.opacity(0.06))
                }
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                .accessibilityHidden(true)
            }
            Text(greeting)
                .font(.system(size: 40, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .frame(height: 52)
        .padding(.horizontal, 28)
        .padding(.trailing, trailingOverlap)
        .padding(.top, 24)
        .padding(.bottom, 12)
    }

    private var greeting: String {
        let salutation = L10n.text(HomeGreeting.messageKey(hour: greetingHour))
        let name = accountName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? salutation : L10n.text("app.home.greetingName", args: [salutation, name])
    }

    private func featuredMenu(_ item: HomeItemRecord) -> NSMenu? {
        let factory = AppContextMenuFactory.shared
        if item.kind == "song" {
            return factory.buildSongNSMenu(song: SongItemRecord(fromHomeItem: item), player: playerViewModel,
                router: router, core: playerViewModel.rustCore, origin: .home)
        }
        if item.kind == "playlist" {
            return factory.buildPlaylistNSMenu(id: item.id, title: item.title, subtitle: item.subtitle,
                thumbnail: item.thumbnail, inLibrary: nil, origin: .home,
                player: playerViewModel, router: router, core: playerViewModel.rustCore)
        }
        return factory.buildAlbumNSMenu(browseId: item.id, playlistId: nil, title: item.title,
            artist: item.artists ?? item.subtitle, thumbnail: item.thumbnail, inLibrary: nil,
            origin: .home, player: playerViewModel, router: router, core: playerViewModel.rustCore)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SideBControlMetrics.categorySpacing) {
                chip(title: L10n.text("app.home.allChip"), params: nil)
                ForEach(homeViewModel.chips, id: \.params) { value in
                    chip(title: Self.localizedChipTitle(value.title), params: value.params)
                }
            }
            .padding(.horizontal, 28)
            .padding(.trailing, trailingOverlap)
        }
        .frame(height: SideBControlMetrics.categoryHeight + 8)
        .windowGestureRegion(.horizontalContent, active: !isObscured)
    }

    private func chip(title: String, params: String?) -> some View {
        let selected = homeViewModel.selectedChipParams == params
        return Button(title) {
            guard !selected, let core = playerViewModel.rustCore else { return }
            Task { await homeViewModel.loadHomeFeed(core: core, chipParams: params) }
        }
        .buttonStyle(SideBControlStyle(size: .category, selected: selected))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private static let knownProviderChipTitles: Set<String> = [
        "quick picks", "Quick picks", "Quick Picks", "selecciones rapidas", "selecciones rápidas", "Selecciones rápidas",
        "speed dial", "Speed Dial", "marcacion rapida", "marcación rápida", "Marcación rápida",
        "albums for you", "Albums for you", "Álbumes para ti", "albumes para ti", "recommended albums", "Recommended albums", "albumes recomendados", "álbumes recomendados",
        "mixed for you", "Mixed for you", "mixes for you", "Mixes for you", "your mixes", "Your mixes", "personalized mixes", "Personalized mixes", "mixes para ti", "tus mixes", "mixes personalizados", "hecho para ti",
        "listen again", "Listen again", "vuelve a escucharlo", "volver a escuchar", "escuchar de nuevo",
        "new releases", "New releases", "nuevos lanzamientos", "lanzamientos nuevos",
        "forgotten favorites", "Forgotten favorites", "forgotten favourites", "favoritos olvidados",
        "from your library", "From your library", "de tu biblioteca", "de la biblioteca",
        "from the community", "From the community", "de la comunidad", "de la comunidad de youtube music"
    ]

    private static let providerChipKeys: [String: String] = [
        "Relax": "provider.chip.relax", "Relajación": "provider.chip.relax",
        "Workout": "provider.chip.workout", "Entrenar": "provider.chip.workout", "Entrenamiento": "provider.chip.workout",
        "Focus": "provider.chip.focus", "Concentración": "provider.chip.focus",
        "Podcasts": "provider.chip.podcasts",
        "Energize": "provider.chip.energize", "Activar": "provider.chip.energize", "Activá": "provider.chip.energize", "Energía": "provider.chip.energize",
        "Commute": "provider.chip.commute", "Traslados": "provider.chip.commute", "En camino": "provider.chip.commute",
        "Sleep": "provider.chip.sleep", "Dormir": "provider.chip.sleep",
        "Party": "provider.chip.party", "Fiesta": "provider.chip.party",
        "Romance": "provider.chip.romance"
    ]

    static func localizedChipTitle(_ rawTitle: String) -> String {
        if let key = providerChipKeys[rawTitle] { return L10n.text(key) }
        guard knownProviderChipTitles.contains(rawTitle) else { return ProviderText.label(rawTitle) }
        return L10n.providerHeading(rawTitle)
    }

    @ViewBuilder private var statusBanner: some View {
        if homeViewModel.isLoadingChip || homeViewModel.isRefreshing || homeViewModel.isShowingSavedFeed ||
            homeViewModel.errorMessage != nil || playerViewModel.errorMessage != nil {
            HStack(spacing: 8) {
                if homeViewModel.isLoadingChip || homeViewModel.isRefreshing {
                    ProgressView().controlSize(.small)
                }
                if homeViewModel.isLoadingChip {
                    Text(L10n.text("home.refresh.changing"))
                } else if let error = homeViewModel.errorMessage {
                    Text(homeViewModel.isShowingSavedFeed ? L10n.text("app.home.savedFeed") : L10n.text("app.home.offlineFeed"))
                        .help(error)
                    Button {
                        refresh()
                    } label: {
                        Text(L10n.text("home.retry"))
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(SideBControlStyle(size: .utility))
                } else if let playbackError = playerViewModel.errorMessage {
                    Text(playbackError).lineLimit(2)
                    Button(L10n.text("home.close")) { playerViewModel.errorMessage = nil }
                        .buttonStyle(SideBControlStyle(size: .utility))
                } else if homeViewModel.isShowingSavedFeed {
                    if homeViewModel.isRefreshing {
                        Text(L10n.text("home.refresh.saved_updating"))
                    } else {
                        Text(L10n.text("home.refresh.saved"))
                    }
                } else {
                    Text(L10n.text("home.refresh.updating"))
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(.regularMaterial, in: Capsule())
            .padding(.top, 8)
            .accessibilityElement(children: .combine)
        }
    }

    private func errorView(_ error: String) -> some View {
        ContentUnavailableView {
            Label(L10n.text("home.error.load"), systemImage: "wifi.exclamationmark")
        } description: {
            Text(error)
        } actions: {
            Button(L10n.text("home.retry")) { refresh() }
                .buttonStyle(SideBControlStyle(prominent: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func refresh() {
        guard let core = playerViewModel.rustCore else { return }
        Task {
            await homeViewModel.loadHomeFeed(core: core, chipParams: homeViewModel.selectedChipParams)
        }
    }

    private func loadMore() {
        guard let core = playerViewModel.rustCore else { return }
        Task { await homeViewModel.loadMoreContent(core: core) }
    }

    private func navigate(_ destination: PageDestination) {
        if let onNavigate { onNavigate(destination) }
        else { router?.navigate(to: destination) }
    }
}
