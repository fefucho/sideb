import SwiftUI
import SideBCore

extension SidebarView {
    /// The same fixed navigation serves the list and grid presentations.
    var collectionContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            styledNavigation
                .padding(.top, 8)
                .padding(.bottom, 10)
            styledQuickLinks
            styledLibraryHeader

            // La lista se desvanece al llegar a las pestañas en vez de cortarse contra ellas; en reposo el margen
            // superior deja la primera fila fuera del desvanecimiento.
            styledLibrary
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .mask(SidebarListTopFade())
                .padding(.top, 6)
        }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sidebar-content")
    }

    private var styledNavigation: some View {
        VStack(spacing: 2) {
            styledNavigationButton("sidebar.home", icon: "house.fill", selected: !isSearchPresented && router.currentPage == .home) {
                navigate(to: .home)
            }
            styledNavigationButton("sidebar.library", icon: "books.vertical.fill", selected: !isSearchPresented && router.currentPage == .library) {
                navigate(to: .library)
            }
            styledNavigationButton("sidebar.explore", icon: "sparkles", selected: !isSearchPresented && isExploreSelected) {
                navigate(to: .explore(.discover))
            }
            styledNavigationButton("sidebar.search", icon: "magnifyingglass", selected: isSearchSelected) {
                playerViewModel?.dismissFullscreen()
                if let onOpenSearch { onOpenSearch() }
                else { navigate(to: .search(query: nil)) }
            }
        }
    }

    private func styledNavigationButton(_ titleKey: String, icon: String, selected: Bool,
                                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: SidebarMetrics.size(11)) {
                Image(systemName: icon)
                    .font(.system(size: SidebarMetrics.size(14), weight: .semibold))
                    .frame(width: SidebarMetrics.size(20))
                Text(L10n.text(titleKey))
                    .font(.system(size: SidebarMetrics.size(13), weight: selected ? .semibold : .medium))
                Spacer(minLength: 0)
                if titleKey == "sidebar.search" {
                    Text("⌘K")
                        .font(.system(size: SidebarMetrics.size(9.5), weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.8))
                        .padding(.horizontal, 4.5).padding(.vertical, 2)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 3.5))
                }
            }
            .foregroundStyle(selected ? Color.sidebAccentHighlight : Color.white)
            .padding(.horizontal, 10).padding(.vertical, SidebarMetrics.size(7))
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarHoverStyle(selected: selected))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("styled-\(titleKey)")
    }

    private var styledQuickLinks: some View {
        HStack(spacing: 4) {
            let liked = styledQuickLink("sidebar.liked", icon: "heart.fill", selected: isLikedMusicSelected) {
                navigate(to: .playlist(browseId: "LM"))
            }
            if let player = playerViewModel {
                liked.playlistCardContextMenu(id: "LM", title: L10n.text("sidebar.liked"),
                    subtitle: L10n.text("sidebar.collection"), thumbnail: nil, inLibrary: true,
                    origin: .sidebar, player: player, router: router, core: rustCore)
            } else { liked }
            styledQuickLink("sidebar.history", icon: "clock.arrow.circlepath",
                            selected: !isSearchPresented && router.currentPage == .history) {
                navigate(to: .history)
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Color.white.opacity(0.10).frame(height: 0.5) }
        .overlay(alignment: .bottom) { Color.white.opacity(0.10).frame(height: 0.5) }
    }

    private func styledQuickLink(_ titleKey: String, icon: String, selected: Bool,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 13, weight: .medium))
                Text(L10n.text(titleKey)).font(.system(size: 12, weight: selected ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(selected ? Color.sidebAccentHighlight : Color.white)
            .frame(maxWidth: .infinity).frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarHoverStyle(selected: selected))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("styled-\(titleKey)")
    }

    private var styledLibraryHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L10n.text("sidebar.your_collection"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { sidebarStyleRawValue = sidebarStyle.alternate.rawValue } label: {
                    Image(systemName: sidebarStyle == .collection ? "square.grid.2x2" : "list.bullet")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white).frame(width: 28, height: 28)
                }
                .buttonStyle(SidebarHoverStyle())
                .help(sidebarStyle.switchLabel)
                .accessibilityLabel(sidebarStyle.switchLabel)
                .accessibilityValue(sidebarStyle.title)
                .accessibilityIdentifier("sidebar-layout-toggle")
                if accountViewModel.isLoggedIn {
                    Button { NotificationCenter.default.post(name: .sideBRequestCreatePlaylist, object: nil) } label: {
                        Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white).frame(width: 28, height: 28)
                    }
                    .buttonStyle(SidebarHoverStyle())
                    .help(L10n.text("sidebar.new_playlist"))
                    .accessibilityLabel(L10n.text("sidebar.new_playlist"))
                }
            }
            HStack(spacing: 2) {
                ForEach(LibraryTab.allCases) { tab in
                    let selected = libraryViewModel.selectedTab == tab
                    Button { libraryViewModel.selectedTab = tab } label: {
                        Text(tab.displayTitle)
                            .font(.system(size: SidebarMetrics.size(11), weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Color.sidebAccentHighlight : Color.white)
                            .padding(.horizontal, SidebarMetrics.size(9))
                            .padding(.vertical, SidebarMetrics.size(3.5))
                            .background(selected ? Color.white.opacity(0.12) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                    .accessibilityIdentifier("sidebar-tab-\(tab == .playlists ? "playlists" : "albums")")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 9).padding(.top, 12)
    }

    @ViewBuilder private var styledLibrary: some View {
        if accountViewModel.isLoggedIn, !currentListEmpty { styledCollection } else {
            styledLibraryStatus.padding(.top, SidebarListTopFade.height)
        }
    }

    @ViewBuilder private var styledLibraryStatus: some View {
        if !accountViewModel.isLoggedIn {
            styledLibraryMessage(L10n.text("sidebar.sign_in_to_view"))
        } else if libraryViewModel.isLoading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, 14)
        } else if let error = libraryViewModel.errorMessage {
            VStack(spacing: 8) {
                styledLibraryMessage(L10n.text("sidebar.load_failed"))
                Button(L10n.text("sidebar.retry")) {
                    Task { await libraryViewModel.loadLibrary(core: rustCore) }
                }
                .font(.system(size: 12)).foregroundStyle(Color.white).buttonStyle(.plain)
            }
            .help(error).frame(maxWidth: .infinity)
        } else {
            styledLibraryMessage(L10n.text(libraryViewModel.selectedTab == .playlists ? "sidebar.no_playlists" : "sidebar.no_saved_albums"))
        }
    }

    private func styledLibraryMessage(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading).padding(9)
    }

    private var selectedPlaylistBrowseId: String? {
        guard !isSearchPresented, case .playlist(let id) = router.currentPage else { return nil }
        return id
    }

    private var selectedAlbumBrowseId: String? {
        guard !isSearchPresented, case .album(let id) = router.currentPage else { return nil }
        return id
    }

    private var styledCollection: some View {
        let tab = libraryViewModel.selectedTab
        return SidebarCollectionList(
            cards: tab == .playlists ? libraryViewModel.playlists : libraryViewModel.albums,
            isCover: sidebarStyle == .covers,
            selectedID: tab == .playlists ? selectedPlaylistBrowseId : selectedAlbumBrowseId,
            tab: tab,
            onOpen: { card in navigate(to: tab == .playlists ? .playlist(browseId: card.id) : .album(browseId: card.id)) },
            menuProvider: { card in
                guard let player = playerViewModel else { return nil }
                let factory = AppContextMenuFactory.shared
                return tab == .playlists
                    ? factory.buildPlaylistNSMenu(id: card.id, title: card.title, subtitle: card.subtitle, thumbnail: card.thumbnail,
                                                  inLibrary: true, origin: .sidebar, player: player, router: router, core: rustCore)
                    : factory.buildAlbumNSMenu(browseId: card.id, playlistId: nil, title: card.title, artist: card.subtitle,
                                               thumbnail: card.thumbnail, inLibrary: true, origin: .sidebar,
                                               player: player, router: router, core: rustCore)
            })
    }
}

private struct SidebarHoverStyle: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        SidebarHoverSurface(selected: selected, pressed: configuration.isPressed) { configuration.label }
    }
}

private struct SidebarHoverSurface<Content: View>: View {
    let selected: Bool
    let pressed: Bool
    @ViewBuilder var content: () -> Content
    @State private var hovering = false

    var body: some View {
        content()
            .background(Color.white.opacity(pressed ? 0.16 : selected ? 0.10 : hovering ? 0.07 : 0),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(selected ? Color.white.opacity(0.10) : Color.clear, lineWidth: 0.5))
            .onHover { hovering = $0 }
    }
}

/// Máscara del borde superior de la lista: opaca salvo los primeros puntos.
struct SidebarListTopFade: View {
    static let height: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Self.height)
            Rectangle().fill(.black)
        }
    }
}
