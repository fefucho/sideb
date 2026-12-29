import SwiftUI
import AppKit
import SideBCore

/// The filtered browse page behind an artist carousel's "Ver todo" action.
struct ArtistCatalogView: View {
    let browseId: String
    let params: String?
    let title: String
    let rustCore: SideBCore
    @Bindable var playerViewModel: PlayerViewModel
    var router: NavigationRouter?
    /// Alto de la barra de navegación flotante: va dentro del scroll para que el contenido pase por detrás (FIX-361).
    var topContentInset: CGFloat = 0

    @State private var cards: [BrowseCardRecord] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var order = ArtistCatalogView.rememberedOrder
    /// Se conserva mientras la app está abierta: volver de un álbum encuentra la página como estaba.
    @MainActor private static var rememberedOrder = ArtistReleases.Order.newest
    @Environment(\.sideBPageIsActive) private var pageIsActive

    private var artistId: String? { ArtistReleases.artistId(catalog: browseId) }
    private var canOrder: Bool { artistId != nil && ArtistReleases.canOrder(cards) }

    var body: some View {
        // El orden queda en el estado de la página: cambiarlo no vuelve a pedir nada, sólo reacomoda la cuadrícula.
        let displayed = canOrder ? ArtistReleases.ordered(cards, by: order) : cards
        let name = artistId.flatMap { ArtistNameDirectory.name(for: $0) }
        ExploreCatalogGridView(
            cards: displayed, route: "\(browseId)|\(params ?? "")|\(order.rawValue)", sessionRevision: 0,
            label: L10n.providerHeading(title),
            header: AnyView(VStack(alignment: .leading, spacing: 20) { heading; status }
                .padding(.horizontal, 28).padding(.top, 28 + topContentInset).padding(.bottom, 20)),
            headerIdentity: .init(route: [browseId, title, name, order.rawValue, "\(canOrder)", "\(L10n.revision)"], session: 0,
                                  loading: isLoading, error: errorMessage, empty: cards.isEmpty, topInset: topContentInset),
            isObscured: !pageIsActive || playerViewModel.isFullscreenPresented,
            queueContext: playerViewModel.queueManager.context, isPlaying: playerViewModel.isPlaying,
            loadingAlbumID: playerViewModel.loadingRecommendedAlbumID,
            loadingPlaylistID: playerViewModel.loadingRecommendedPlaylistID,
            onOpen: { cardView($0).open() }, onPlay: { cardView($0).play() }, menuProvider: { cardView($0).menu() }
        )
        .task(id: "\(browseId)|\(params ?? "")") { await load() }
    }

    private func cardView(_ card: BrowseCardRecord) -> CatalogCardView {
        CatalogCardView(card: card, rustCore: rustCore, playerViewModel: playerViewModel, router: router, artistBrowseId: artistId ?? browseId)
    }

    @ViewBuilder private var status: some View {
        if isLoading {
            ProgressView(L10n.text("common.loading"))
                .frame(maxWidth: .infinity, minHeight: 200)
        } else if let errorMessage {
            VStack(spacing: 12) {
                Text(L10n.text("detail.artistCatalog.loadFailed"))
                    .font(.headline)
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(L10n.text("common.retry")) { Task { await load() } }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        } else if cards.isEmpty {
            ContentUnavailableView(L10n.text("detail.artistCatalog.empty"), systemImage: "square.stack")
                .frame(maxWidth: .infinity, minHeight: 200)
        }
    }

    private var heading: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                if let artistId, let router {
                    let name = ArtistNameDirectory.name(for: artistId)
                    Button(name ?? L10n.text("detail.releases.viewArtist")) { router.navigate(to: .artist(browseId: artistId)) }
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(name.map { L10n.text("detail.artist.viewNamed", args: [$0]) } ?? L10n.text("detail.releases.viewArtist"))
                }
                Text(L10n.providerHeading(title))
                    .font(.system(size: 28, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            if canOrder {
                Menu {
                    ForEach(ArtistReleases.Order.allCases) { option in
                        Button {
                            order = option
                            Self.rememberedOrder = option
                        } label: {
                            if option == order { Label(option.title, systemImage: "checkmark") } else { Text(option.title) }
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.arrow.down")
                        Text(order.title)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    .sidebControlLabel()
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(L10n.text("detail.releases.order"))
            }
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            cards = try await rustCore.getBrowseGrid(browseId: browseId, params: params)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct CatalogCardView: View {
    let card: BrowseCardRecord
    let rustCore: SideBCore
    @Bindable var playerViewModel: PlayerViewModel
    var router: NavigationRouter?
    var artistBrowseId: String? = nil
    var origin: MenuOrigin? = nil

    var body: some View {
        HydratedContent(card: nil, textHeight: 53, isRound: card.kind.lowercased() == "artist") { cardContent }
    }

    @ViewBuilder private var cardContent: some View {
        let isArtist = card.kind.lowercased() == "artist"
        let isCollection = ["album", "playlist"].contains(card.kind.lowercased())
        let isActive = MediaPlaybackIdentity.isCollectionActive(
            kind: card.kind, id: card.id, context: playerViewModel.queueManager.context
        )
        let artwork = Group {
            if let thumbnail = card.thumbnail,
               let url = ImageURLHelper.optimizedThumbnailURL(from: thumbnail, targetPixelSize: 360) {
                CachedAsyncImage(url: url, targetSize: CGSize(width: 180, height: 180)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: { placeholder }
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(isArtist ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: AppTheme.artworkCardRadius)))
            } else {
                placeholder
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(isArtist ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: AppTheme.artworkCardRadius)))
            }
        }

        let content = VStack(alignment: .leading, spacing: 7) {
            if isCollection {
                MediaArtworkControls(
                    isCollection: true,
                    isActive: isActive,
                    isPlaying: isActive && playerViewModel.isPlaying,
                    isLoading: isCollectionLoading,
                    showsIndicator: isActive,
                    accessibilityTitle: card.title,
                    onOpen: open,
                    onPlay: { playerViewModel.activateMediaCollection(id: card.id, kind: card.kind) },
                    menuProvider: collectionMenu
                ) { artwork }
                    .aspectRatio(1, contentMode: .fit)
            } else if isArtist {
                Button(action: open) { artwork }
                    .buttonStyle(.plain)
                    .mediaCardFocusControl()
            } else {
                MediaArtworkControls(
                    isCollection: false,
                    accessibilityTitle: card.title,
                    onOpen: open,
                    onPlay: open,
                    menuProvider: songMenu
                ) { artwork }
                    .aspectRatio(1, contentMode: .fit)
            }

            Button(action: open) {
                Text(card.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let subtitle = card.subtitle {
                    ContentRatedMetadata(rating: card.contentRating, fontSize: 11) { Text(ProviderText.line(subtitle)) }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if card.contentRating != .unknown {
                    ContentRatingBadge(rating: card.contentRating, fontSize: 11)
                }
            }
            .buttonStyle(.plain)
            .mediaCardFocusControl()
        }

        content
        .mediaCardActivation(label: L10n.text("detail.openCard", args: [card.title]), action: open)
        .mediaCardSurface()
        .browseCardContextMenu(
            card: card,
            player: playerViewModel,
            router: router,
            core: rustCore,
            origin: origin ?? (artistBrowseId.map { .artist(channelId: $0) } ?? .album(browseId: card.id)),
            knownArtistId: artistBrowseId
        )
    }

    func menu() -> NSMenu? {
        switch card.kind.lowercased() {
        case "album", "playlist": collectionMenu()
        case "artist":
            AppContextMenuFactory.shared.buildArtistNSMenu(channelId: card.id, name: card.title, thumbnail: card.thumbnail,
                radioPlaylistId: nil, origin: cardMenuOrigin, player: playerViewModel, router: router, core: rustCore)
        default: songMenu()
        }
    }

    func play() {
        if ["album", "playlist"].contains(card.kind.lowercased()) {
            playerViewModel.activateMediaCollection(id: card.id, kind: card.kind)
        } else { open() }
    }

    private func collectionMenu() -> NSMenu? {
        let factory = AppContextMenuFactory.shared
        if card.kind.lowercased() == "album" {
            return factory.buildAlbumNSMenu(browseId: card.id, playlistId: nil, title: card.title,
                artist: card.subtitle, thumbnail: card.thumbnail,
                origin: cardMenuOrigin,
                player: playerViewModel, router: router, core: rustCore)
        }
        return factory.buildPlaylistNSMenu(id: card.id, title: card.title, subtitle: card.subtitle,
            thumbnail: card.thumbnail, origin: cardMenuOrigin,
            player: playerViewModel, router: router, core: rustCore)
    }

    private var isCollectionLoading: Bool {
        if card.kind.lowercased() == "album" {
            return playerViewModel.loadingRecommendedAlbumID.map(MenuIDNormalizer.normalize) == MenuIDNormalizer.normalize(card.id)
        }
        return playerViewModel.loadingRecommendedPlaylistID.map(MenuIDNormalizer.canonicalPlaylistId) == MenuIDNormalizer.canonicalPlaylistId(card.id)
    }

    private var cardMenuOrigin: MenuOrigin {
        if let origin { return origin }
        if let artistBrowseId { return .artist(channelId: artistBrowseId) }
        if card.kind.lowercased() == "album" { return .album(browseId: card.id) }
        return .playlist(id: card.id)
    }

    private func songMenu() -> NSMenu? {
        guard card.kind == "song" || card.kind == "video" else { return nil }
        return AppContextMenuFactory.shared.buildSongNSMenu(
            song: SongItemRecord(fromCard: card, knownArtistId: artistBrowseId),
            player: playerViewModel, router: router, core: rustCore,
            origin: cardMenuOrigin
        )
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: AppTheme.artworkCardRadius)
            .fill(Color.secondary.opacity(0.12))
            .overlay(Image(systemName: "opticaldisc").foregroundStyle(.secondary))
    }

    func open() {
        switch card.kind {
        case "album": router?.navigate(to: .album(browseId: card.id))
        case "artist": router?.navigate(to: .artist(browseId: card.id))
        case "playlist": router?.navigate(to: .playlist(browseId: card.id))
        case "song", "video":
            playerViewModel.activateMediaRadio(SongItemRecord(fromCard: card, knownArtistId: artistBrowseId))
        default: break
        }
    }
}
