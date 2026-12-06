import SwiftUI
import SideBCore

struct ExploreView: View {
    let route: ExploreRoute
    let rustCore: SideBCore
    @Bindable var model: ExploreViewModel
    @Bindable var playerViewModel: PlayerViewModel
    let router: NavigationRouter
    let sessionRevision: Int
    var isObscured = false
    /// Alto de la barra de navegación flotante: va dentro del scroll para que el contenido pase por detrás (FIX-361).
    var topContentInset: CGFloat = 0
    @Environment(\.sideBPageIsActive) private var pageIsActive
    @State private var refreshRevision = 0
    @State private var previousRequest: RequestIdentity?

    private struct RequestIdentity: Hashable {
        let route: ExploreRoute
        let session: Int
        let refresh: Int
        let active: Bool
    }
    private var requestIdentity: RequestIdentity { .init(route: route, session: sessionRevision, refresh: refreshRevision, active: pageIsActive) }

    var body: some View {
        let _ = L10n.revision
        Group {
            if route == .releases || isCategoryRoute {
                nativeCatalog(cards: model.cards, header: AnyView(catalogHeader),
                    headerIdentity: .init(route: route, session: sessionRevision, loading: model.isLoading,
                                          error: model.errorMessage, empty: model.cards.isEmpty,
                                          topInset: topContentInset))
            } else {
                scrollContent
            }
        }
        .task(id: requestIdentity) {
            guard pageIsActive else { return }
            let identity = requestIdentity
            let force = previousRequest.map {
                $0.route == identity.route && $0.session == identity.session && $0.refresh != identity.refresh
            } ?? false
            previousRequest = identity
            model.prepareSession(sessionRevision)
            await model.load(route: route, core: rustCore, force: force)
        }
    }

    private var isCategoryRoute: Bool { if case .category = route { return true }; return false }

    private var scrollContent: some View {
        ScrollViewReader { scroll in
            ScrollView {
                ExplorePageContent(bottomPadding: 140, topInset: topContentInset) {
                    VStack(alignment: .leading, spacing: 30) {
                        header
                        tabs
                        switch route {
                        case .discover:
                            HStack(spacing: 16) {
                                shortcut(.releases, subtitle: L10n.text("explore.shortcut.new_arrivals"), hue: 0.02)
                                shortcut(.charts, subtitle: L10n.text("explore.shortcut.global_region"), hue: 0.64)
                            }
                            music(title: L10n.text("explore.section.new_albums_singles"), preview: true)
                            categories(ExploreCategory.moods, title: L10n.text("explore.section.for_every_moment"), destination: .moods)
                            categories(Array(ExploreCategory.genres.prefix(8)), title: L10n.text("explore.section.explore_genres"), destination: .genres)
                        case .releases: music(title: L10n.text("explore.section.new_albums_singles"))
                        case .charts, .chartCountry: chartContents
                        case .genres: categories(ExploreCategory.genres, title: L10n.text("explore.section.all_genres"))
                        case .moods: categories(ExploreCategory.moods, title: L10n.text("explore.section.choose_moment"))
                        case .category: music(title: L10n.text("explore.section.playlists_to_explore"))
                        }
                    }
                }
                // El ancla cubre el margen superior: volver arriba deja la cabecera debajo de la barra, no detrás.
                .id("explore-top")
            }
            .onChange(of: route) { _, _ in scroll.scrollTo("explore-top", anchor: .top) }
        }
    }

    private var catalogHeader: some View {
        ExplorePageContent(bottomPadding: 16, topInset: topContentInset) {
            VStack(alignment: .leading, spacing: 30) {
                header
                tabs
                VStack(alignment: .leading, spacing: 16) {
                    musicHeader(title: route == .releases ? L10n.text("explore.section.new_albums_singles") : L10n.text("explore.section.playlists_to_explore"))
                    musicStatus
                }
            }
        }
    }

    private var header: some View {
        ExplorePageHeading(route: route)
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SideBControlMetrics.categorySpacing) {
                ForEach(ExploreRoute.tabs, id: \.self) { tab in
                    Button { navigate(tab) } label: {
                        SideBControlLabel(title: tab.title, symbol: tab.symbol)
                    }
                    .buttonStyle(SideBControlStyle(size: .category, selected: route.selectedTab == tab))
                    .accessibilityAddTraits(route.selectedTab == tab ? .isSelected : [])
                }
            }.padding(.vertical, 4)
            .padding(.horizontal, 28)
        }
        // La página aporta 28 pt de margen a cada lado: pasa al contenido del scroll para que las pestañas lleguen a
        // ambos bordes y se corten ahí (FIX-362).
        .horizontalBleed(28)
        .windowGestureRegion(.horizontalContent, active: !playerViewModel.isFullscreenPresented)
    }

    private func shortcut(_ target: ExploreRoute, subtitle: String, hue: Double) -> some View {
        Button { navigate(target) } label: {
            HStack(spacing: 16) {
                Image(systemName: target.symbol).font(.system(size: 29, weight: .light))
                    .foregroundStyle(Color(hue: hue, saturation: 0.45, brightness: 1)).frame(width: 46)
                VStack(alignment: .leading, spacing: 5) {
                    Text(target.title).font(.system(size: 18, weight: .bold))
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
            .padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .background(tileGradient(hue), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain)
    }

    private func categories(_ items: [ExploreCategory], title: String, destination: ExploreRoute? = nil) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(title, destination: destination)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 14)], spacing: 14) {
                ForEach(items) { category in
                    Button { navigate(.category(category.id)) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Image(systemName: category.symbol).font(.system(size: 26, weight: .light))
                                    .foregroundStyle(Color(hue: category.hue, saturation: 0.35, brightness: 1))
                                Spacer()
                                Image(systemName: "arrow.up.right").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                            }
                            Spacer(minLength: 18)
                            Text(category.displayTitle).font(.system(size: 16, weight: .bold)).lineLimit(1)
                            Text(category.displaySubtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1).padding(.top, 5)
                        }
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading).frame(height: 135)
                        .background(tileGradient(category.hue), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.07)))
                        .contentShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.text("explore.category.accessibility", args: [category.displayTitle, category.displaySubtitle]))
                    .accessibilityHint(L10n.text("explore.category.open_hint", args: [category.displayTitle]))
                }
            }
        }
    }

    private func tileGradient(_ hue: Double) -> LinearGradient {
        LinearGradient(colors: [Color(hue: hue, saturation: 0.48, brightness: 0.32), Color(hue: hue, saturation: 0.25, brightness: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var chartRegionTitle: String {
        if case .chartCountry(let code) = route {
            return code == "ZZ" ? L10n.text("explore.region.global") : ExploreChartRegion.name(code)
        }
        return L10n.text("explore.region.global_and_yours")
    }

    private var chartContents: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 16) {
                Menu {
                    Picker(L10n.text("explore.region.label"), selection: Binding(get: { route }, set: { navigate($0) })) {
                        Text(L10n.text("explore.region.global_and_yours")).tag(ExploreRoute.charts)
                        Text(L10n.text("explore.region.global")).tag(ExploreRoute.chartCountry("ZZ"))
                        ForEach(model.chartCountries.filter { $0.code != "ZZ" }.sorted {
                            ExploreChartRegion.name($0.code).localizedStandardCompare(ExploreChartRegion.name($1.code)) == .orderedAscending
                        }, id: \.code) { country in
                            Text(ExploreChartRegion.name(country.code)).tag(ExploreRoute.chartCountry(country.code))
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack(spacing: 8) {
                        Text(chartRegionTitle)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    }
                    .sidebControlLabel()
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(L10n.text("explore.region.selector"))
                Spacer()
                Button { refreshRevision &+= 1 } label: { SideBControlLabel(title: L10n.text("explore.refresh"), symbol: "arrow.clockwise") }
                    .buttonStyle(SideBControlStyle(loading: model.isLoading)).disabled(model.isLoading)
                .help(L10n.text(route == .charts ? "explore.charts.refresh_detect" : "explore.charts.refresh"))
            }
            if route == .charts, let code = model.detectedCountry {
                Label(L10n.text("explore.region.detected", args: [ExploreChartRegion.name(code)]), systemImage: "location.circle")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            if let message = model.regionMessage { Text(message).font(.system(size: 12)).foregroundStyle(.secondary) }
            if let error = model.errorMessage {
                HStack {
                    Text(error).font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.text("explore.retry")) { refreshRevision &+= 1 }.buttonStyle(SideBControlStyle())
                }
            }
            if model.chartSections.isEmpty, model.isLoading {
                ProgressView(L10n.text("explore.charts.loading")).frame(maxWidth: .infinity, minHeight: 190)
            }
            ForEach(model.chartSections) { section in
                VStack(alignment: .leading, spacing: 16) {
                    sectionHeader(L10n.text("app.explore.chartRegion", args: [ExploreChartRegion.name(section.code)]))
                    if section.cards.isEmpty {
                        ContentUnavailableView(L10n.text("explore.charts.empty_title"), systemImage: "chart.line.uptrend.xyaxis", description: Text(L10n.text("explore.charts.empty_description")))
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 230), spacing: 20)], alignment: .leading, spacing: 26) {
                            ForEach(section.cards, id: \.exploreIdentity) { mediaCard($0) }
                        }
                    }
                }
            }
        }
    }

    private func music(title: String, preview: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            musicHeader(title: title, preview: preview)
            musicStatus
            if !model.cards.isEmpty {
                nativeCatalog(cards: Array(model.cards.prefix(12)), axis: .horizontal, edgeInset: 28)
                    .frame(height: 164 + HomeItemView.largeCardTextHeight + 6)
                    .horizontalBleed(28)
            }
        }
    }

    private func musicHeader(title: String, preview: Bool = false) -> some View {
        HStack {
            sectionHeader(title, destination: preview ? .releases : nil)
            Button { refreshRevision &+= 1 } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(SideBControlStyle(iconOnly: true, loading: model.isLoading)).disabled(model.isLoading).help(L10n.text("explore.refresh_music")).accessibilityLabel(L10n.text("explore.refresh_music"))
        }
    }

    @ViewBuilder private var musicStatus: some View {
        if let error = model.errorMessage {
            HStack(spacing: 12) {
                Image(systemName: "wifi.exclamationmark").foregroundStyle(.secondary)
                Text(error).font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("explore.retry")) { refreshRevision &+= 1 }.buttonStyle(SideBControlStyle())
            }
            .padding(16).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        }
        if model.isLoading, model.cards.isEmpty {
            ProgressView(L10n.text("explore.music.loading")).frame(maxWidth: .infinity, minHeight: 190)
        } else if model.cards.isEmpty, model.errorMessage == nil {
            ContentUnavailableView(L10n.text("explore.music.empty_title"), systemImage: route.symbol,
                description: Text(L10n.text("explore.empty.description")))
        }
    }

    private func nativeCatalog(cards: [BrowseCardRecord], axis: ExploreCatalogGridView.Axis = .vertical,
                               edgeInset: CGFloat = 0,
                               header: AnyView? = nil, headerIdentity: ExploreCatalogHeaderIdentity? = nil) -> some View {
        ExploreCatalogGridView(cards: cards, route: route, sessionRevision: sessionRevision, axis: axis,
            edgeInset: edgeInset, header: header, headerIdentity: headerIdentity, isObscured: isObscured || !pageIsActive,
            queueContext: playerViewModel.queueManager.context, isPlaying: playerViewModel.isPlaying,
            loadingAlbumID: playerViewModel.loadingRecommendedAlbumID,
            loadingPlaylistID: playerViewModel.loadingRecommendedPlaylistID,
            onOpen: openCard, onPlay: playCard, menuProvider: cardMenu)
    }

    private func openCard(_ card: BrowseCardRecord) {
        switch card.kind {
        case "album": router.navigate(to: .album(browseId: card.id))
        case "playlist": router.navigate(to: .playlist(browseId: card.id))
        case "artist": router.navigate(to: .artist(browseId: card.id))
        case "song", "video": playerViewModel.activateMediaRadio(SongItemRecord(fromCard: card))
        default: break
        }
    }

    private func playCard(_ card: BrowseCardRecord) {
        if card.kind == "album" || card.kind == "playlist" {
            playerViewModel.activateMediaCollection(id: card.id, kind: card.kind)
        } else { openCard(card) }
    }

    private func cardMenu(_ card: BrowseCardRecord) -> NSMenu? {
        let factory = AppContextMenuFactory.shared
        switch card.kind {
        case "album":
            return factory.buildAlbumNSMenu(browseId: card.id, playlistId: nil, title: card.title,
                artist: card.subtitle, thumbnail: card.thumbnail, origin: .recommendations,
                player: playerViewModel, router: router, core: rustCore)
        case "playlist":
            return factory.buildPlaylistNSMenu(id: card.id, title: card.title, subtitle: card.subtitle,
                thumbnail: card.thumbnail, origin: .recommendations, player: playerViewModel, router: router, core: rustCore)
        case "artist":
            return factory.buildArtistNSMenu(channelId: card.id, name: card.title, thumbnail: card.thumbnail,
                radioPlaylistId: nil, origin: .recommendations, player: playerViewModel, router: router, core: rustCore)
        case "song", "video":
            return factory.buildSongNSMenu(song: SongItemRecord(fromCard: card), player: playerViewModel,
                router: router, core: rustCore, origin: .recommendations)
        default: return nil
        }
    }

    private func mediaCard(_ card: BrowseCardRecord) -> some View {
        CatalogCardView(card: card, rustCore: rustCore, playerViewModel: playerViewModel, router: router, origin: .recommendations)
    }

    private func sectionHeader(_ title: String, destination: ExploreRoute? = nil) -> some View {
        HStack {
            Text(title).font(.system(size: 21, weight: .bold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let destination {
                Button { navigate(destination) } label: {
                    HStack(spacing: 5) { Text(L10n.text("explore.see_all")); Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)) }
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                }.buttonStyle(.plain).accessibilityLabel(L10n.text("explore.see_all_named", args: [title]))
            }
        }
    }

    private func navigate(_ route: ExploreRoute) { router.navigate(to: .explore(route)) }
}

/// Keep both the SwiftUI feed and the native catalogue header on Home's margins.
/// A centered maximum width here would narrow Explore on wide windows.
struct ExplorePageContent<Content: View>: View {
    let bottomPadding: CGFloat
    /// Espacio de la barra de navegación flotante, dentro del documento desplazable (FIX-361).
    var topInset: CGFloat = 0
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.horizontal, 28)
            .padding(.top, 24 + topInset)
            .padding(.bottom, bottomPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct ExplorePageHeading: View {
    let route: ExploreRoute

    var body: some View {
        let _ = L10n.revision
        Text(route == .discover ? L10n.text("navigation.explore") : route.title)
            .font(.system(size: 40, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 52)
    }
}

extension BrowseCardRecord {
    var exploreIdentity: String { "\(kind):\(id)" }
}
