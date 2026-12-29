import SwiftUI
import AppKit
import SideBCore

/// A prepared section keeps occurrence payload lookup out of cell construction.
@MainActor final class ProviderSearchPreparedSection {
    let id: String
    let record: SearchSectionRecord
    let roles: ProviderSearchSectionRoles?
    let songs: [Int: SongItemRecord]
    let remaining: [Int]
    let measurementRevision: UInt
    init(record: SearchSectionRecord, position: Int, measurementRevision: UInt = 0) {
        self.measurementRevision = measurementRevision
        id = "\(position):\(record.id)"
        self.record = record
        roles = ProviderSearchProjection.roles(for: record)
        songs = ProviderSearchProjection.songsByItemIndex(in: record)
        let consumed = Set(([roles?.primaryIndex].compactMap { $0 }) + (roles?.relatedIndices ?? []))
        remaining = record.items.indices.filter { !consumed.contains($0) }
    }
}

enum ProviderSearchPageEntry {
    case heading(ProviderSearchPreparedSection)
    case principal(ProviderSearchPreparedSection)
    case actions(ProviderSearchPreparedSection)
    case carousel(ProviderSearchPreparedSection)
    case categoryGrid(ProviderSearchPreparedSection)
    case categoryLoading(ProviderSearchPreparedSection)
    case row(ProviderSearchPreparedSection, Int)
    case correction, noMatches(String), loading, error, empty, more
}

/// Rebuild projections only on a received page, never on scroll, hover or playback.
@MainActor final class ProviderSearchPageSnapshot {
    private var sourceRevision: UInt?
    private var expansion: Set<String> = []
    private var showsVideos = true
    private var usesCategories = false
    private var footerIdentity: [String] = []
    private(set) var sections: [ProviderSearchPreparedSection] = []
    private(set) var entries: [ProviderSearchViewportEntry] = []
    private(set) var content: [AnyHashable: ProviderSearchPageEntry] = [:]
    private(set) var revision: UInt = 0
    private(set) var projectionCount = 0
    /// Búsqueda para la que nada de la página se parece a lo escrito; sin «mejor resultado» y con un aviso.
    private(set) var unrelatedQuery: String?

    func prepare(page: SearchPageRecord?, revision: UInt, expanded: Set<String>, loading: Bool,
                 error: String?, loadingMore: Bool, localization: String, showVideos: Bool = true,
                 categories: ProviderSearchCategoryInput? = nil, query: String = "") {
        let footer = [String(loading), error ?? "", String(loadingMore), localization]
        let changedPage = sourceRevision != revision || showsVideos != showVideos || usesCategories != (categories != nil)
        guard changedPage || expansion != expanded || footerIdentity != footer else { return }
        if changedPage {
            sourceRevision = revision
            showsVideos = showVideos
            usesCategories = categories != nil
            unrelatedQuery = SearchRelevance.isUnrelated(page, query: query) ? query : nil
            let displayed = page.map { received -> SearchPageRecord in
                let source = unrelatedQuery == nil ? received : SearchRelevance.withoutTopResult(received)
                return categories.map { ProviderSearchCategoryProjection.page(from: source, input: $0) } ?? source
            }
            let previous = Dictionary(uniqueKeysWithValues: sections.map { ($0.id, $0) })
            sections = (displayed?.sections ?? []).enumerated().compactMap { position, source in
                guard let record = SearchPreferences.section(source, showVideos: showVideos) else { return nil }
                let old = previous["\(position):\(record.id)"]
                return ProviderSearchPreparedSection(record: record, position: position,
                    measurementRevision: old?.record == record ? old!.measurementRevision : self.revision &+ 1)
            }
            projectionCount += 1
        }
        expansion = expanded; footerIdentity = footer
        entries = []; content = [:]
        func append(_ key: String, kind: ProviderSearchViewportEntry.Kind, height: CGFloat? = nil,
                    measurementRevision: AnyHashable? = nil, hasRoundArtwork: Bool = false, _ value: ProviderSearchPageEntry) {
            entries.append(ProviderSearchViewportEntry(id: key, kind: kind, height: height,
                measurementRevision: measurementRevision ?? AnyHashable(self.revision &+ 1), hasRoundArtwork: hasRoundArtwork))
            content[AnyHashable(key)] = value
        }
        if page?.correction != nil { append("correction", kind: .footer, .correction) }
        if let unrelatedQuery, page != nil { append("no-matches", kind: .footer, .noMatches(unrelatedQuery)) }
        if loading && page == nil { append("loading", kind: .footer, height: 80, .loading) }
        for section in sections {
            let record = section.record
            let repeatsPrincipal = section.roles.map { record.title == record.items[$0.primaryIndex].title } ?? false
            if (!record.title.isEmpty && !repeatsPrincipal) || record.moreParams != nil || record.moreBrowseId != nil || record.moreQuery != nil {
                append("\(section.id):heading", kind: .heading, height: 44, .heading(section))
            }
            if section.roles != nil {
                append("\(section.id):principal", kind: .principal,
                    measurementRevision: AnyHashable([AnyHashable(section.measurementRevision),
                        AnyHashable(expanded.contains(section.id)), AnyHashable(localization)]), .principal(section))
            } else if !record.actions.isEmpty {
                append("\(section.id):actions", kind: .action, height: 48, .actions(section))
            }
            if record.layout == "category-loading" {
                append("\(section.id):loading", kind: .footer, height: ProviderSearchCategoryLayout.loadingHeight, .categoryLoading(section))
            } else if record.layout == "category-carousel" {
                append("\(section.id):carousel", kind: .carousel, height: ProviderSearchCategoryLayout.carouselHeight,
                       hasRoundArtwork: record.items.first?.kind == "artist", .carousel(section))
            } else if record.layout == "category-grid" {
                append("\(section.id):grid", kind: .grid, height: ProviderSearchCategoryLayout.gridHeight, .categoryGrid(section))
            } else if record.layout == "carousel" {
                append("\(section.id):carousel", kind: .carousel, height: 232,
                       hasRoundArtwork: record.items.first?.kind == "artist", .carousel(section))
            } else {
                for index in section.remaining {
                    append("\(section.id):row:\(index)", kind: .row, height: 58, .row(section, index))
                }
            }
        }
        if error != nil { append("error", kind: .footer, .error) }
        if page?.continuation != nil, !usesCategories { append("more", kind: .footer, height: 64, .more) }
        if !loading && sections.isEmpty && error == nil { append("empty", kind: .footer, height: 80, .empty) }
        self.revision &+= 1
    }
}

/// One native viewport owns the header and recycled provider results.
struct ProviderSearchPageView: View {
    let page: SearchPageRecord?
    @Bindable var model: SearchViewModel
    var player: PlayerViewModel
    var router: NavigationRouter
    let core: SideBCore
    var scrollingHeader: AnyView? = nil
    @Environment(\.sideBTrailingOverlap) private var trailingOverlap
    @State private var expandedRelatedSections: Set<String> = []
    @State private var snapshot = ProviderSearchPageSnapshot()

    private var pageError: String? {
        model.partialErrors[.categories] ?? model.partialErrors[.global] ?? model.errorMessage
    }

    var body: some View {
        let categoryMode = SearchPreferences.shared.categoryView && model.providerParams == nil
        let _ = snapshot.prepare(page: page, revision: (model.providerPageRevision &<< 16) ^ model.categoryRevision,
            expanded: expandedRelatedSections,
            loading: model.isCommittedLoading || model.isMixedLoading,
            error: pageError, loadingMore: model.isLoadingMore, localization: String(L10n.revision),
            showVideos: SearchPreferences.shared.showVideos,
            categories: categoryMode ? model.categoryInput : nil, query: model.committedQuery)
        ProviderSearchViewport(entries: snapshot.entries, resetIdentity: AnyHashable(model.providerRequestIdentity),
            snapshotRevision: AnyHashable(snapshot.revision),
            renderRevision: AnyHashable([player.currentTrack?.videoId ?? "", String(player.isPlaying), String(describing: player.queueManager.context)]),
            scrollingHeader: scrollingHeader,
            trailingOverlap: trailingOverlap,
            rowContent: { entry, width in AnyView(content(entry, width: width)) },
            onActivate: { entry in
                switch snapshot.content[entry.id] {
                case .row(let section, let index):
                    let card = section.record.items[index]
                    if section.songs[index] != nil { play(card, index: index, section: section) }
                    else { open(card) }
                case .principal(let section):
                    if let index = section.roles?.primaryIndex {
                        let card = section.record.items[index]
                        if section.songs[index] != nil { play(card, index: index, section: section) }
                        else { open(card) }
                    }
                default: break
                }
            })
            .onChange(of: model.providerRequestIdentity) { _, _ in expandedRelatedSections = [] }
            .task(id: model.providerPageRevision) { model.loadCategories(core: core) }
    }

    @ViewBuilder private func content(_ entry: ProviderSearchViewportEntry, width: CGFloat) -> some View {
        if let value = snapshot.content[entry.id] {
            switch value {
            case .heading(let section): sectionHeading(section.record)
            case .principal(let section): principal(section, width: width).padding(.vertical, 8)
            case .actions(let section): sectionActions(section.record)
            case .carousel(let section): carousel(section)
            case .categoryGrid(let section): categoryGrid(section, width: width)
            case .categoryLoading: ProgressView().frame(maxWidth: .infinity, minHeight: ProviderSearchCategoryLayout.loadingHeight)
            case .row(let section, let index): row(section.record.items[index], index: index, section: section)
            case .correction:
                if let correction = page?.correction {
                    HStack(spacing: 12) {
                        Text(L10n.text(correction.applied ? "search.correction.showing" : "search.correction.suggested", args: [correction.query]))
                        Button(L10n.text(correction.applied ? "search.correction.original" : "search.correction.search")) {
                            model.searchProviderCorrection(original: correction.applied, core: core)
                        }.buttonStyle(.plain).foregroundStyle(AppTheme.accent)
                    }.font(.system(size: 13)).padding(.vertical, 12)
                }
            case .noMatches(let query):
                Text(L10n.text("search.no_clear_matches", args: [query]))
                    .font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
            case .loading: ProgressView().frame(maxWidth: .infinity, minHeight: 80)
            case .error:
                VStack(alignment: .leading, spacing: 8) {
                    Text(pageError ?? "").font(.system(size: 13)).foregroundStyle(.secondary)
                    Button(L10n.text("common.retry")) {
                        if page?.continuation != nil, model.partialErrors[.categories] != nil { model.loadMore(core: core) }
                        else { model.retryBlock(model.partialErrors[.categories] != nil ? .categories : .global, core: core) }
                    }.buttonStyle(SideBControlStyle(size: .utility))
                }.padding(.vertical, 12)
            case .empty: Text(L10n.text("search.empty.query", args: [model.committedQuery])).foregroundStyle(.secondary).padding(.vertical, 20)
            case .more:
                Button { model.loadMore(core: core) } label: {
                    HStack { if model.isLoadingMore { ProgressView().controlSize(.small) }; Text(L10n.text("search.provider.load_more")) }
                }.buttonStyle(SideBControlStyle()).disabled(model.isLoadingMore).padding(.vertical, 8)
            }
        }
    }

    private func principal(_ section: ProviderSearchPreparedSection, width: CGFloat) -> some View {
        let roles = section.roles!
        let record = section.record
        return ProviderSearchPrincipalView(section: record, roles: roles, width: width,
            isExpanded: expandedRelatedSections.contains(section.id), actions: record.actions,
            onAction: { activate($0, section: section) },
            row: { index in AnyView(row(record.items[index], index: index, section: section)) },
            onToggleRelated: {
                if expandedRelatedSections.contains(section.id) { expandedRelatedSections.remove(section.id) }
                else { expandedRelatedSections.insert(section.id) }
            }, onPlay: { index in play(record.items[index], index: index, section: section) },
            onOpen: { open(record.items[roles.primaryIndex]) },
            menuProvider: { moreMenu(index: roles.primaryIndex, section: section) },
            onOpenArtist: { id, name in
                if let id { router.navigate(to: .artist(browseId: id)) }
                else { router.navigate(to: .search(query: name)) }
            },
            onOpenAlbum: section.songs[roles.primaryIndex]?.albumId.map { id in { router.navigate(to: .album(browseId: id)) } },
            primarySongPayload: section.songs[roles.primaryIndex])
    }

    private func sectionHeading(_ section: SearchSectionRecord) -> some View {
        HStack {
            if !section.title.isEmpty { Text(L10n.providerHeading(section.title)).font(.system(size: 18, weight: .semibold)) }
            Spacer(minLength: 8)
            if section.moreParams != nil || section.moreBrowseId != nil || section.moreQuery != nil {
                Button(L10n.text("search.provider.show_all")) { openMore(section) }.buttonStyle(SideBControlStyle(size: .utility))
            }
        }.padding(.top, 4)
    }

    private func sectionActions(_ section: SearchSectionRecord) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { ForEach(Array(section.actions.enumerated()), id: \.offset) { _, action in
                Button(ProviderText.label(action.title)) { activate(action, section: section) }.buttonStyle(SideBControlStyle())
            } }
            .padding(.horizontal, ProviderSearchViewport.sideMargin)
        }
        // Anula el margen de la fila: la tira llega a ambos bordes y se corta ahí (FIX-362).
        .horizontalBleed(ProviderSearchViewport.sideMargin)
        .frame(height: 40)
    }

    /// Apple-Music-style song grid: always `gridRows` rows, filled column by column; only the number
    /// of columns follows the width, so the entry height is a constant.
    private func categoryGrid(_ section: ProviderSearchPreparedSection, width: CGFloat) -> some View {
        let rows = ProviderSearchCategoryLayout.gridRows
        let columns = ProviderSearchCategoryLayout.columns(for: width)
        let indices = Array(section.record.items.indices.prefix(columns * rows))
        return HStack(alignment: .top, spacing: 24) {
            ForEach(0..<columns, id: \.self) { column in
                VStack(spacing: 0) {
                    ForEach(Array(indices.dropFirst(column * rows).prefix(rows)), id: \.self) { index in
                        HydratedContent(row: 42, height: ProviderSearchCategoryLayout.gridRowHeight) {
                            row(section.record.items[index], index: index, section: section)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .top)
            }
        }.frame(maxHeight: .infinity, alignment: .top)
    }

    private func carousel(_ section: ProviderSearchPreparedSection) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 16) {
                ForEach(Array(section.record.items.enumerated()), id: \.offset) { index, card in
                    HydratedContent(card: 160, isRound: card.kind == "artist") {
                        ProviderSearchCarouselCard(card: ProviderSearchProjection.displayCard(card, song: section.songs[index]),
                            isActive: MediaPlaybackIdentity.isCollectionActive(kind: card.kind, id: card.id, context: player.queueManager.context),
                            isPlaying: player.isPlaying,
                            onOpen: {
                                if section.songs[index] != nil { play(card, index: index, section: section) }
                                else { open(card) }
                            }, onPlay: { play(card, index: index, section: section) },
                            menuProvider: { moreMenu(index: index, section: section) })
                    }
                        .frame(width: 160)
                }
            }.padding(.vertical, 6)
            .padding(.horizontal, ProviderSearchViewport.sideMargin)
        }
        // Anula el margen de la fila: el carrusel llega a ambos bordes y se corta ahí (FIX-362).
        .horizontalBleed(ProviderSearchViewport.sideMargin)
    }

    @ViewBuilder private func row(_ card: BrowseCardRecord, index: Int, section: ProviderSearchPreparedSection) -> some View {
        if let song = section.songs[index] {
            QuickResultSongRow(song: song,
                onFeatured: { id, name in
                    if let id { router.navigate(to: .artist(browseId: id)) }
                    else { router.navigate(to: .search(query: name)) }
                }, onArtist: song.artistId.map { id in { router.navigate(to: .artist(browseId: id)) } },
                onAlbum: song.albumId.map { id in { router.navigate(to: .album(browseId: id)) } },
                menuProvider: { AppContextMenuFactory.shared.buildSongNSMenu(song: song, player: player,
                    router: router, core: core, origin: .search) }, onSelect: { player.activateMediaRadio(song) })
                .songContextMenu(song: song, player: player, router: router, core: core, origin: .search)
        } else {
            QuickResultCardRow(card: card,
                isActive: MediaPlaybackIdentity.isCollectionActive(kind: card.kind, id: card.id, context: player.queueManager.context),
                isPlaying: player.isPlaying,
                onPlay: ["album", "playlist"].contains(card.kind) ? { player.activateMediaCollection(id: card.id, kind: card.kind) } : nil,
                menuProvider: { moreMenu(index: index, section: section) }, onSelect: { open(card) })
                .browseCardContextMenu(card: card, player: player, router: router, core: core, origin: .search)
        }
    }

    private func play(_ card: BrowseCardRecord, index: Int, section: ProviderSearchPreparedSection) {
        if let song = section.songs[index] { player.activateMediaRadio(song) }
        else if ["album", "playlist"].contains(card.kind) { player.activateMediaCollection(id: card.id, kind: card.kind) }
    }

    private func moreMenu(index: Int, section: ProviderSearchPreparedSection) -> NSMenu? {
        let card = section.record.items[index], factory = AppContextMenuFactory.shared
        if let song = section.songs[index] { return factory.buildSongNSMenu(song: song, player: player, router: router, core: core, origin: .search) }
        switch card.kind {
        case "artist": return factory.buildArtistNSMenu(channelId: card.id, name: card.title, thumbnail: card.thumbnail,
            radioPlaylistId: nil, origin: .search, player: player, router: router, core: core)
        case "album": return factory.buildAlbumNSMenu(browseId: card.id, playlistId: nil, title: card.title,
            artist: card.subtitle, thumbnail: card.thumbnail, origin: .search, player: player, router: router, core: core)
        case "playlist": return factory.buildPlaylistNSMenu(id: card.id, title: card.title, subtitle: card.subtitle,
            thumbnail: card.thumbnail, origin: .search, player: player, router: router, core: core)
        default: return nil
        }
    }

    private func open(_ card: BrowseCardRecord) {
        model.recordOpened(card)
        switch card.kind {
        case "artist": router.navigate(to: .artist(browseId: card.id))
        case "album": router.navigate(to: .album(browseId: card.id))
        case "playlist": router.navigate(to: .playlist(browseId: card.id))
        default: break
        }
    }

    private func openMore(_ section: SearchSectionRecord) {
        if let id = section.moreBrowseId { router.navigate(to: .catalog(browseId: id, params: section.moreParams, title: section.title)) }
        else { model.openProviderSection(section, core: core) }
    }

    private func activate(_ action: SearchActionRecord, section: ProviderSearchPreparedSection) { activate(action, section: section.record) }
    private func activate(_ action: SearchActionRecord, section: SearchSectionRecord) {
        if action.videoId != nil || action.playlistId != nil {
            let primaryIndex = ProviderSearchProjection.roles(for: section)?.primaryIndex ?? 0
            player.activateProviderSearchAction(action, title: section.title,
                source: section.items.indices.contains(primaryIndex) ? section.items[primaryIndex] : nil)
        } else if let id = action.browseId {
            if action.params != nil { router.navigate(to: .catalog(browseId: id, params: action.params, title: section.title)) }
            else if id.hasPrefix("MPRE") { router.navigate(to: .album(browseId: id)) }
            else if id.hasPrefix("UC") { router.navigate(to: .artist(browseId: id)) }
            else { router.navigate(to: .catalog(browseId: id, params: nil, title: section.title)) }
        }
    }
}

/// A provider carousel retains its card geometry and occurrence-specific actions.
struct ProviderSearchCarouselCard: View {
    let card: BrowseCardRecord
    let isActive: Bool
    let isPlaying: Bool
    let onOpen: () -> Void
    let onPlay: () -> Void
    let menuProvider: () -> NSMenu?

    private var artist: Bool { card.kind == "artist" }
    private var collection: Bool { ["album", "playlist"].contains(card.kind) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if artist {
                Button(action: onOpen) { artwork }.buttonStyle(.plain).mediaCardFocusControl()
            } else {
                MediaArtworkControls(isCollection: collection, isActive: collection && isActive,
                    isPlaying: collection && isActive && isPlaying, showsIndicator: collection && isActive,
                    accessibilityTitle: card.title, onOpen: onOpen, onPlay: onPlay,
                    menuProvider: menuProvider) { artwork }
                    .frame(width: 160, height: 160)
            }
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(card.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                    if let subtitle = card.subtitle, !subtitle.isEmpty {
                        ContentRatedMetadata(rating: card.contentRating, fontSize: 12) {
                            Text(ProviderText.line(subtitle)).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                        }
                    } else if card.contentRating != .unknown {
                        ContentRatingBadge(rating: card.contentRating, fontSize: 12)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            }.buttonStyle(.plain).mediaCardFocusControl()
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .mediaCardSurface()
        .cardMenu(menuProvider)
    }

    private var artwork: some View {
        Group {
            if let thumbnail = card.thumbnail,
               let url = ImageURLHelper.optimizedThumbnailURL(from: thumbnail, targetPixelSize: 360) {
                CachedAsyncImage(url: url, targetSize: CGSize(width: 160, height: 160)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: { placeholder }
            } else { placeholder }
        }
        .frame(width: 160, height: 160)
        .clipShape(artist ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: AppTheme.artworkCardRadius)))
    }

    private var placeholder: some View {
        ZStack {
            Color.white.opacity(0.06)
            Image(systemName: artist ? "person.fill" : collection ? "opticaldisc" : "music.note")
                .font(.system(size: 38)).foregroundStyle(.secondary)
        }
    }
}
