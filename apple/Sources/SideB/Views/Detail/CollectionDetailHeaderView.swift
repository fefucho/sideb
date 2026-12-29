import SwiftUI
import SideBCore

/// Cabecera única de álbumes y playlists, alojada en el mismo scroll de sus canciones.
struct CollectionDetailHeaderView: View {
    let kind: String
    let title: String
    let thumbnail: String?
    let artworkSymbol: String
    var contentRating: ContentRating? = nil
    var credit: String? = nil
    var creditFontSize: CGFloat = 19.2
    var onCredit: (() -> Void)? = nil
    var metadata: [String] = []
    var description: String? = nil
    let onExpandDescription: () -> Void
    let onPlay: () -> Void
    let onShuffle: () -> Void
    var showsSave = false
    var isSaved = false
    var onSave: (() -> Void)? = nil
    var additionalActions: AnyView? = nil
    @Binding var query: String
    var selectedOrder: DetailTrackOrder? = nil
    var canSort: ((DetailTrackOrder) -> Bool)? = nil
    var onSelectOrder: ((DetailTrackOrder) -> Void)? = nil
    var isCompletingCatalog = false
    var isPlaybackUnavailable = false
    var catalogError: String? = nil
    var onRetryCatalog: (() -> Void)? = nil

    @State private var isHoveringDescription = false
    @State private var isHoveringCredit = false
    /// Ancho real de la cabecera. Lo fija la tabla que la aloja, nunca su contenido: medirlo no puede realimentarse.
    @State private var width: CGFloat = 1000
    @State private var isSearchRevealed = false
    @State private var searchFocusRequest = 0

    private var metrics: CollectionHeaderMetrics {
        CollectionHeaderMetrics(width: width, playTitle: L10n.text("player.play"), shuffleTitle: L10n.text("player.shuffle"),
                                secondaryButtons: (showsSave && onSave != nil ? 1 : 0) + (additionalActions == nil ? 0 : 1),
                                hasOrder: selectedOrder != nil && onSelectOrder != nil)
    }

    /// Sin lugar para el campo queda una lupa que se abre sobre los botones secundarios.
    private var isSearchOpen: Bool { isSearchRevealed || !query.isEmpty }

    var body: some View {
        let metrics = metrics
        VStack(alignment: .leading, spacing: 24) {
            // Las acciones viven al lado de la carátula y cierran sobre su borde inferior a cualquier ancho (FIX-386).
            HStack(alignment: .bottom, spacing: metrics.gap) {
                artwork(side: metrics.cover)
                CollectionHeaderColumnLayout(minimumHeight: metrics.cover) {
                    metadataView(metrics)
                    toolbar(metrics)
                }
            }
            if isCompletingCatalog {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L10n.text("detail.collection.preparingSongs"))
                        .font(.system(size: 14.4))
                        .foregroundStyle(.secondary)
                }
            }
            if let catalogError, !catalogError.isEmpty {
                HStack(spacing: 12) {
                    Text(catalogError).font(.system(size: 14.4)).foregroundStyle(.secondary)
                    if let onRetryCatalog {
                        Button(L10n.text("common.retry"), action: onRetryCatalog).buttonStyle(SideBControlStyle())
                    }
                }
            }
            Divider().opacity(0.2)
        }
        .padding(.horizontal, CollectionHeaderMetrics.margin)
        .padding(.top, 33.6)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measured in
            if measured > 0, abs(measured - width) > 0.5 { width = measured }
        }
    }

    private func artwork(side: CGFloat) -> some View {
        Group {
            if let thumbnail, let url = URL(string: thumbnail) {
                CachedAsyncImage(url: url, targetSize: CGSize(width: 216, height: 216)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    placeholderArtwork
                }
            } else {
                placeholderArtwork
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.artworkHeroRadius, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 19.2, y: 9.6)
    }

    private var placeholderArtwork: some View {
        RoundedRectangle(cornerRadius: AppTheme.artworkHeroRadius, style: .continuous)
            .fill(LinearGradient(
                colors: [Color.sidebAccent.opacity(0.30), Color.white.opacity(0.06)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            .overlay {
                Image(systemName: artworkSymbol)
                    .font(.system(size: metrics.cover * 0.31))
                    .foregroundStyle(.white.opacity(0.85))
            }
    }

    private func metadataView(_ metrics: CollectionHeaderMetrics) -> some View {
        let creditSize = min(creditFontSize, metrics.creditFontSize)
        return VStack(alignment: .leading, spacing: 6) {
            Text(kind)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(.secondary)
                .tracking(1.44)
            Text(title)
                .font(.system(size: metrics.titleFontSize, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .help(title)
            if let credit, !credit.isEmpty {
                ContentRatedMetadata(rating: contentRating ?? .unknown, fontSize: creditSize) {
                    if let onCredit {
                        Button(action: onCredit) {
                            Text(credit).font(.system(size: creditSize, weight: .semibold)).lineLimit(1)
                                .foregroundStyle(isHoveringCredit ? .primary : .secondary)
                        }
                        .buttonStyle(.plain)
                        .mediaCardFocusControl()
                        .onHover { isHoveringCredit = $0 }
                    } else {
                        Text(credit)
                            .font(.system(size: creditSize, weight: .medium)).lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if !metadata.isEmpty {
                ContentRatedMetadata(rating: credit?.isEmpty != false ? contentRating ?? .unknown : .unknown, fontSize: 14.4) {
                    Text(metadata.filter { !$0.isEmpty }.joined(separator: " • "))
                }
                    .font(.system(size: 14.4))
                    .foregroundStyle(.secondary)
            }
            if credit?.isEmpty != false && metadata.isEmpty {
                ContentRatingBadge(rating: contentRating ?? .unknown, fontSize: creditFontSize)
            }
            if let description, !description.isEmpty {
                Button(action: onExpandDescription) {
                    HStack(alignment: .bottom, spacing: 4.8) {
                        Text(description)
                            .font(.system(size: 14.4))
                            .foregroundStyle(isHoveringDescription ? .secondary : .tertiary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: 744, alignment: .leading)
                        Text(L10n.text("detail.more"))
                            .font(.system(size: 13.2, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHoveringDescription = $0 }
                .help(L10n.text("detail.description.readFullHint"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Una sola fila. Al angostarse ceden, en este orden: el campo de búsqueda, la palabra de Aleatorio y la de Reproducir.
    private func toolbar(_ metrics: CollectionHeaderMetrics) -> some View {
        let coversSecondary = !metrics.showsSearchField && isSearchOpen
        return HStack(spacing: metrics.spacing) {
            actionButton(L10n.text("player.play"), symbol: "play.fill", compact: !metrics.showsPlayTitle, action: onPlay)
                .disabled(isPlaybackUnavailable)
                .fixedSize()
            if !coversSecondary {
                actionButton(L10n.text("player.shuffle"), symbol: "shuffle", compact: !metrics.showsShuffleTitle, action: onShuffle)
                    .disabled(isPlaybackUnavailable)
                    .fixedSize()
                if showsSave, let onSave {
                    actionButton(L10n.text(isSaved ? "detail.collection.inLibrary" : "detail.collection.save"),
                                 symbol: isSaved ? "bookmark.fill" : "bookmark",
                                 compact: true, selected: isSaved, action: onSave)
                }
                additionalActions.fixedSize()
                Spacer(minLength: 0)
            }
            searchField(collapsed: !metrics.showsSearchField && !isSearchOpen, fills: coversSecondary)
            orderMenu
        }
    }

    private func actionButton(_ title: String, symbol: String, compact: Bool, selected: Bool = false,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            SideBControlLabel(title: title, symbol: symbol, iconOnly: compact)
        }
        .buttonStyle(SideBControlStyle(selected: selected, iconOnly: compact))
        .accessibilityLabel(title)
        .help(title)
    }

    /// El mismo editor nativo queda montado en los tres estados: redimensionar o abrir la lupa no pierde el foco ni el texto.
    private func searchField(collapsed: Bool, fills: Bool) -> some View {
        HStack(spacing: collapsed ? 0 : 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(collapsed ? .primary : .secondary)
                .fontWeight(collapsed ? .semibold : .regular)
                .accessibilityHidden(true)
            CollectionSearchField(query: $query, isCollapsed: collapsed, focusRequest: searchFocusRequest) { focused in
                if isSearchRevealed != focused { isSearchRevealed = focused }
            }
            .frame(width: collapsed ? 0 : nil)
        }
        .font(.system(size: collapsed ? 16 : 14.4))
        .padding(.horizontal, collapsed ? 0 : 12)
        .frame(height: SideBControlMetrics.actionHeight)
        .frame(minWidth: collapsed ? SideBControlMetrics.actionHeight : 60,
               maxWidth: collapsed ? SideBControlMetrics.actionHeight : (fills ? .infinity : CollectionHeaderMetrics.searchFieldMaximum))
        .compatGlass(interactive: true, in: Capsule())
        .overlay {
            if collapsed {
                Button {
                    isSearchRevealed = true
                    searchFocusRequest &+= 1
                } label: {
                    Color.clear.contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text("detail.search.songsInCollection"))
                .help(L10n.text("detail.search.songs"))
            }
        }
        .layoutPriority(1)
    }

    @ViewBuilder private var orderMenu: some View {
        if let selectedOrder, let onSelectOrder {
            Menu {
                ForEach(DetailTrackOrder.allCases, id: \.self) { order in
                    Button { onSelectOrder(order) } label: {
                        if order == selectedOrder {
                            Label(order.title, systemImage: "checkmark")
                        } else {
                            Text(order.title)
                        }
                    }
                    .disabled(!(canSort?(order) ?? true))
                    .help(order.title)
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .sidebControlLabel(iconOnly: true)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(L10n.text("detail.sort.accessibility", args: [selectedOrder.title]))
            .help(L10n.text("detail.sort.accessibility", args: [selectedOrder.title]))
        }
    }
}

/// Medidas de la cabecera según su ancho: carátula, aire y título bajan de forma continua y los botones ceden de a uno.
struct CollectionHeaderMetrics: Equatable {
    static let margin: CGFloat = 38.4
    static let searchFieldMinimum: CGFloat = 150
    static let searchFieldMaximum: CGFloat = 240
    /// Aire mínimo entre el grupo de acciones y la búsqueda.
    static let groupGap: CGFloat = 16

    let cover: CGFloat
    let gap: CGFloat
    let column: CGFloat
    let titleFontSize: CGFloat
    let creditFontSize: CGFloat
    let spacing: CGFloat
    let showsSearchField: Bool
    let showsShuffleTitle: Bool
    let showsPlayTitle: Bool

    init(width: CGFloat, playTitle: String, shuffleTitle: String, secondaryButtons: Int, hasOrder: Bool) {
        let content = max(0, width - Self.margin * 2)
        cover = min(216, max(124, content * 0.24)).rounded()
        gap = min(28, max(18, content * 0.032)).rounded()
        column = max(0, content - cover - gap)
        titleFontSize = min(40, max(24, column * 0.07))
        creditFontSize = min(19.2, max(15, column * 0.032))

        // Se miden los rótulos reales: el orden en que ceden no depende del idioma.
        let icon = SideBControlMetrics.actionHeight
        let standard = SideBControlMetrics.actionSpacing
        let play = Self.buttonWidth(playTitle), shuffle = Self.buttonWidth(shuffleTitle)
        let available = column
        func fits(_ play: CGFloat, _ shuffle: CGFloat, search: CGFloat, spacing: CGFloat, groupGap: CGFloat) -> Bool {
            let actions = play + spacing + shuffle + CGFloat(secondaryButtons) * (spacing + icon)
            return actions + groupGap + search + (hasOrder ? spacing + icon : 0) <= available
        }
        showsSearchField = fits(play, shuffle, search: Self.searchFieldMinimum, spacing: standard, groupGap: Self.groupGap)
        showsShuffleTitle = showsSearchField || fits(play, shuffle, search: icon, spacing: standard, groupGap: Self.groupGap)
        showsPlayTitle = showsShuffleTitle || fits(play, icon, search: icon, spacing: standard, groupGap: standard)
        spacing = showsPlayTitle || fits(icon, icon, search: icon, spacing: standard, groupGap: standard) ? standard : 4
    }

    static func buttonWidth(_ title: String) -> CGFloat {
        let size = SideBControlMetrics.Size.action
        let font = NSFont.systemFont(ofSize: size.fontSize, weight: .semibold)
        let text = (title as NSString).size(withAttributes: [.font: font]).width
        // Símbolo más ancho (Aleatorio) y la separación con el rótulo.
        return ceil(text) + 20 + 8 + size.horizontalPadding * 2
    }
}

/// Textos arriba y acciones al pie de la columna, que nunca es más baja que la carátula.
private struct CollectionHeaderColumnLayout: Layout {
    let minimumHeight: CGFloat
    private static let toolbarGap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        let content = heights.reduce(0, +) + Self.toolbarGap * CGFloat(max(0, subviews.count - 1))
        return CGSize(width: width, height: max(minimumHeight, content))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let proposal = ProposedViewSize(width: bounds.width, height: nil)
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: proposal)
        guard subviews.count > 1 else { return }
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.maxY), anchor: .bottomLeading, proposal: proposal)
    }
}

/// Empty results belong to the songs area. Changing the filter must not resize
/// the artwork/actions row or the native search editor mounted in that header.
struct CollectionDetailEmptyResultsView: View {
    let query: String

    var body: some View {
        Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
             ? L10n.text("detail.collection.empty")
             : L10n.text("detail.collection.noResults", args: [query]))
            .font(.system(size: 14.4))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .padding(.horizontal, 38.4)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
