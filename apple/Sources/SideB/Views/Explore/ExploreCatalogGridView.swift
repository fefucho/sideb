import AppKit
import SwiftUI
import SideBCore

struct ExploreCatalogHeaderIdentity: Equatable {
    let route: AnyHashable
    let session: Int
    let loading: Bool
    let error: String?
    let empty: Bool
    /// El margen de la barra flotante forma parte de la cabecera: si cambia, la cabecera se vuelve a medir.
    var topInset: CGFloat = 0
}

/// One native viewport, with flat item identities and the same recycled controls
/// and image lifecycle as Home. SwiftUI hosts only the page header, never albums.
struct ExploreCatalogGridView: NSViewRepresentable {
    let localizationRevision = L10n.revision
    @Environment(\.sideBGesturePreviewVisible) var gesturePreviewVisible
    @Environment(\.sideBPageRetainsInactiveVisuals) private var retainInactiveVisuals
    enum Axis { case vertical, horizontal }
    let cards: [BrowseCardRecord]
    /// Qué página es: al cambiar se vuelve a empezar desde arriba.
    let route: AnyHashable
    let sessionRevision: Int
    var axis: Axis = .vertical
    /// Fila horizontal: margen de la página que el viewport anula para llegar a los bordes (FIX-362); se repone
    /// dentro del contenido, así la primera tarjeta queda alineada con la página en reposo.
    var edgeInset: CGFloat = 0
    /// Tramo del carril que queda debajo del reproductor lateral: se suma al final del recorrido (FIX-433).
    var trailingOverlap: CGFloat = 0
    /// Cómo la nombra VoiceOver. Sin nombre, es un catálogo de Explorar.
    var label: String? = nil
    var header: AnyView? = nil
    var headerIdentity: ExploreCatalogHeaderIdentity? = nil
    var isObscured = false
    var queueContext: QueueContext? = nil
    var isPlaying = false
    var loadingAlbumID: String? = nil
    var loadingPlaylistID: String? = nil
    let onOpen: (BrowseCardRecord) -> Void
    let onPlay: (BrowseCardRecord) -> Void
    let menuProvider: (BrowseCardRecord) -> NSMenu?

    private var spokenLabel: String { label ?? L10n.text(axis == .vertical ? "explore.catalog.accessibility" : "explore.releases.accessibility") }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeNSView(context: Context) -> NSScrollView { makeScrollView(coordinator: context.coordinator) }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        // FIX-102: measure the viewport, without traversing the album document.
        CGSize(width: proposal.width ?? 800, height: proposal.height ?? (axis == .horizontal ? 258 : 600))
    }

    func makeScrollView(coordinator: Coordinator) -> NSScrollView {
        let scroll = axis == .vertical ? HomeFeedScrollView() : IndicatedRailScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = axis == .vertical
        scroll.hasHorizontalScroller = axis == .horizontal
        if axis == .horizontal { scroll.scrollerStyle = .overlay }
        scroll.autohidesScrollers = true
        scroll.horizontalScrollElasticity = axis == .horizontal ? .allowed : .none
        scroll.verticalScrollElasticity = axis == .vertical ? .allowed : .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: axis == .vertical ? 140 : 0, right: 0)
        scroll.isHidden = isObscured && !gesturePreviewVisible && !retainInactiveVisuals
        scroll.setAccessibilityHidden(isObscured)

        let layout = NSCollectionViewFlowLayout()
        layout.scrollDirection = axis == .vertical ? .vertical : .horizontal
        layout.minimumInteritemSpacing = 20
        layout.minimumLineSpacing = axis == .vertical ? 26 : 18
        let collection = HomeNativeCollectionView()
        collection.collectionViewLayout = layout
        collection.backgroundColors = [.clear]
        collection.isSelectable = true
        collection.allowsMultipleSelection = false
        collection.autoresizingMask = axis == .vertical ? [.width] : [.height]
        collection.register(HomeCollectionItem.self, forItemWithIdentifier: HomeCollectionItem.identifier)
        collection.register(ExploreCatalogHeaderView.self, forSupplementaryViewOfKind: NSCollectionView.elementKindSectionHeader,
                            withIdentifier: ExploreCatalogHeaderView.identifier)
        collection.dataSource = coordinator
        collection.delegate = coordinator
        collection.setAccessibilityLabel(spokenLabel)
        collection.onActivateSelection = { [weak coordinator] in coordinator?.open(at: $0) }
        collection.onHoverPosition = { [weak coordinator] in coordinator?.updateHover(at: $0) }
        collection.onViewportMoved = { [weak coordinator] in coordinator?.scheduleHoverUpdate() }
        scroll.documentView = collection
        coordinator.collection = collection
        coordinator.scroll = scroll
        coordinator.layout = layout
        if let viewport = scroll as? HomeFeedScrollView {
            viewport.onViewportLayout = { [weak coordinator] in coordinator?.updateGeometry() }
        }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(coordinator, selector: #selector(Coordinator.boundsChanged(_:)),
                                               name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        NotificationCenter.default.addObserver(coordinator, selector: #selector(Coordinator.scheduleHoverUpdate),
                                               name: ScrollHydration.didRest, object: nil)
        coordinator.updateGeometry()
        collection.reloadData()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if context.coordinator.localizationRevision != localizationRevision, !isObscured {
            context.coordinator.localizationRevision = localizationRevision
            (scroll.documentView as? NSCollectionView)?.setAccessibilityLabel(spokenLabel)
            context.coordinator.refreshVisibleLocalization()
        }
        updateScrollView(scroll, coordinator: context.coordinator)
    }

    func updateScrollView(_ scroll: NSScrollView, coordinator: Coordinator) {
        scroll.setAccessibilityHidden(isObscured)
        if isObscured {
            if !coordinator.isSuspended {
                coordinator.updateHover(at: nil)
                for case let item as HomeCollectionItem in coordinator.collection?.visibleItems() ?? [] {
                    item.loaded?.setFeedVisible(false)
                }
            }
            coordinator.isSuspended = true
            scroll.isHidden = !gesturePreviewVisible && !retainInactiveVisuals
            return
        }
        let resumed = coordinator.isSuspended
        coordinator.isSuspended = false
        let old = coordinator.parent
        coordinator.parent = self
        guard let collection = coordinator.collection else { return }
        let reset = old.route != route || old.sessionRevision != sessionRevision
        scroll.isHidden = isObscured && !gesturePreviewVisible && !retainInactiveVisuals
        if resumed || old.isObscured != isObscured {
            coordinator.updateHover(at: nil)
            for case let item as HomeCollectionItem in collection.visibleItems() { item.loaded?.setFeedVisible(!isObscured) }
        }
        if reset || old.cards.map(\.exploreIdentity) != cards.map(\.exploreIdentity) {
            coordinator.updateHover(at: nil)
            collection.selectionIndexPaths = []
            collection.reloadData()
        } else if old.cards != cards {
            coordinator.configureVisibleItems() // Metadata refresh keeps item/control/image identities.
        }
        if reset || old.headerIdentity != headerIdentity {
            coordinator.updateHeader()
        }
        if old.queueContext != queueContext || old.isPlaying != isPlaying ||
            old.loadingAlbumID != loadingAlbumID || old.loadingPlaylistID != loadingPlaylistID {
            coordinator.updateVisiblePlayback()
        }
        coordinator.updateGeometry()
        if reset {
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
        (scroll as? HomeFeedScrollView)?.onViewportLayout = nil
        coordinator.updateHover(at: nil)
        if let collection = coordinator.collection {
            for case let item as HomeCollectionItem in collection.visibleItems() { item.prepareForReuse() }
            collection.dataSource = nil
            collection.delegate = nil
            collection.onActivateSelection = nil
            collection.onHoverPosition = nil
            collection.onViewportMoved = nil
        }
        coordinator.collection = nil
        coordinator.scroll = nil
        coordinator.headerView = nil
    }

    @MainActor final class Coordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
        var isSuspended = false
        var parent: ExploreCatalogGridView
        var localizationRevision = -1
        weak var collection: HomeNativeCollectionView?
        weak var scroll: NSScrollView?
        weak var layout: NSCollectionViewFlowLayout?
        weak var headerView: ExploreCatalogHeaderView?
        private weak var hoveredItem: HomeCollectionItem?
        private var lastWidth: CGFloat = -1
        private var lastTrailingOverlap: CGFloat = 0
        private var headerHeight: CGFloat = 280
        private var hoverUpdateScheduled = false
        private(set) var configuredItems = 0

        init(parent: ExploreCatalogGridView) { self.parent = parent }
        deinit { NotificationCenter.default.removeObserver(self) }

        func numberOfSections(in collectionView: NSCollectionView) -> Int { 1 }
        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { parent.cards.count }

        func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
            let item = collectionView.makeItem(withIdentifier: HomeCollectionItem.identifier, for: indexPath) as! HomeCollectionItem
            hydrate(item, at: indexPath)
            return item
        }

        func collectionView(_ collectionView: NSCollectionView, viewForSupplementaryElementOfKind kind: String,
                            at indexPath: IndexPath) -> NSView {
            let view = collectionView.makeSupplementaryView(ofKind: kind, withIdentifier: ExploreCatalogHeaderView.identifier,
                                                           for: indexPath) as! ExploreCatalogHeaderView
            headerView = view
            updateHeader()
            return view
        }

        func collectionView(_ collectionView: NSCollectionView, willDisplay item: NSCollectionViewItem,
                            forRepresentedObjectAt indexPath: IndexPath) {
            guard let item = item as? HomeCollectionItem else { return }
            item.view.isHidden = false
            hydrate(item, at: indexPath)
            item.loaded?.setFeedVisible(!isSuspended && !parent.isObscured)
        }

        func collectionView(_ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem,
                            forRepresentedObjectAt indexPath: IndexPath) {
            guard let item = item as? HomeCollectionItem else { return }
            if hoveredItem === item { updateHover(at: nil) }
            // Cancel this consumer and animations immediately, including prepared offscreen cells.
            item.loaded?.setFeedVisible(false)
            item.prepareForReuse()
            // AppKit deja montada la vista de una celda reciclada: al achicarse la cuadrícula quedaba encimada (FIX-437).
            item.view.isHidden = true
        }

        private func card(at indexPath: IndexPath) -> BrowseCardRecord? {
            guard indexPath.section == 0, parent.cards.indices.contains(indexPath.item) else { return nil }
            return parent.cards[indexPath.item]
        }

        private func hydrate(_ item: HomeCollectionItem, at indexPath: IndexPath) {
            guard let card = card(at: indexPath) else { return }
            let width = layout?.itemSize.width ?? 160
            item.hydrateCard(id: "\(card.kind):\(card.id)", kind: card.kind, width: width, keepsControls: keepsControls(card),
                             sketch: { HomeItemView.sketch(record: Self.record(card), style: .largeCard, width: $0.width, linksArtists: false) }) { [weak self, weak item] _ in
                guard let self, let item else { return }
                self.configure(item, at: indexPath)
            }
        }

        private static func record(_ card: BrowseCardRecord) -> HomeItemRecord {
            HomeItemRecord(kind: card.kind == "video" ? "song" : card.kind, id: card.id, title: card.title,
                subtitle: card.subtitle, thumbnail: card.thumbnail, duration: card.duration,
                artists: nil, artistId: nil, album: nil, albumId: nil, artistRuns: [], explicit: false, contentRating: card.contentRating)
        }

        func configure(_ item: HomeCollectionItem, at indexPath: IndexPath) {
            guard let card = card(at: indexPath) else { return }
            configuredItems += 1
            item.content.configure(record: Self.record(card), style: .largeCard, currentTrackID: nil, isPlaying: parent.isPlaying,
                queueContext: parent.queueContext,
                onCard: { [weak self] in self?.open(card) },
                onCover: { [weak self] in self?.open(card) },
                onTitle: { [weak self] in self?.open(card) },
                onArtist: {}, onAlbum: {},
                onDirectPlay: { [weak self] in
                    guard let self, !self.isSuspended && !self.parent.isObscured, !self.isLoading(card) else { return }
                    self.parent.onPlay(card)
                }, menuProvider: { [weak self] in
                    guard let self, !self.isSuspended && !self.parent.isObscured else { return nil }
                    return self.parent.menuProvider(card)
                })
            item.content.setLoading(isLoading(card))
            item.content.setFeedVisible(!isSuspended && !parent.isObscured)
        }

        private func open(_ card: BrowseCardRecord) { if !isSuspended && !parent.isObscured { parent.onOpen(card) } }
        func open(at indexPath: IndexPath) { if let card = card(at: indexPath) { open(card) } }

        func configureVisibleItems() {
            guard let collection else { return }
            for index in collection.indexPathsForVisibleItems() {
                if let item = collection.item(at: index) as? HomeCollectionItem { hydrate(item, at: index) }
            }
        }

        func refreshVisibleLocalization() {
            guard let collection else { return }
            for case let item as HomeCollectionItem in collection.visibleItems() {
                item.redraw()
                item.loaded?.refreshLocalization(
                    currentTrackID: nil,
                    currentAlbumBrowseId: nil,
                    currentPlaylistBrowseId: nil,
                    isPlaying: parent.isPlaying,
                    queueContext: parent.queueContext
                )
            }
        }

        private func keepsControls(_ card: BrowseCardRecord) -> Bool {
            isLoading(card) || HomeItemView.isCurrent(kind: Self.record(card).kind, id: card.id, context: parent.queueContext)
        }

        private func isLoading(_ card: BrowseCardRecord) -> Bool {
            if card.kind == "album" {
                return parent.loadingAlbumID.map(MenuIDNormalizer.normalize) == MenuIDNormalizer.normalize(card.id)
            }
            if card.kind == "playlist" {
                return parent.loadingPlaylistID.map(MenuIDNormalizer.canonicalPlaylistId) == MenuIDNormalizer.canonicalPlaylistId(card.id)
            }
            return false
        }

        func updateVisiblePlayback() {
            guard let collection else { return }
            for index in collection.indexPathsForVisibleItems() {
                guard let item = collection.item(at: index) as? HomeCollectionItem, let card = card(at: index) else { continue }
                item.update(keepsControls: keepsControls(card)) {
                    $0.updatePlayback(currentTrackID: nil, isPlaying: parent.isPlaying, queueContext: parent.queueContext)
                    $0.setLoading(isLoading(card))
                }
            }
        }

        func updateHeader() {
            guard let content = parent.header else { return }
            let identity = parent.headerIdentity
            headerView?.configure(content: content) { [weak self] height in
                guard let self, self.parent.headerIdentity == identity,
                      height > 0, abs(self.headerHeight - height) > 0.5 else { return }
                self.headerHeight = ceil(height)
                self.lastWidth = -1
                self.updateGeometry()
            }
        }

        func updateGeometry() {
            guard !isSuspended else { return }
            guard let scroll, let collection, let layout else { return }
            let width = max(1, scroll.contentView.bounds.width)
            guard abs(lastWidth - width) > 0.5 || lastTrailingOverlap != parent.trailingOverlap else { return }
            lastWidth = width
            lastTrailingOverlap = parent.trailingOverlap
            if parent.axis == .vertical {
                let available = max(1, width - 56)
                let columns = max(1, Int((available + 20) / 180))
                let itemWidth = min(230, floor((available - CGFloat(columns - 1) * 20) / CGFloat(columns)))
                let sideInset: CGFloat = 28
                layout.sectionInset = NSEdgeInsets(top: 0, left: sideInset, bottom: 0, right: sideInset)
                layout.itemSize = NSSize(width: max(1, itemWidth), height: max(1, itemWidth) + HomeItemView.largeCardTextHeight)
                layout.headerReferenceSize = parent.header == nil ? .zero : NSSize(width: width, height: headerHeight)
                collection.frame.size.width = width
            } else {
                let side = 3 + parent.edgeInset
                layout.sectionInset = NSEdgeInsets(top: 3, left: side, bottom: 3, right: side + parent.trailingOverlap)
                layout.itemSize = NSSize(width: 164, height: 164 + HomeItemView.largeCardTextHeight)
                collection.frame.size.height = 164 + HomeItemView.largeCardTextHeight + 6
            }
            layout.invalidateLayout()
        }

        @objc func boundsChanged(_ notification: Notification) {
            guard !isSuspended else { return }
            updateGeometry()
            scheduleHoverUpdate()
        }

        @objc func scheduleHoverUpdate() {
            guard !hoverUpdateScheduled, !isSuspended, !ScrollHydration.shared.isMoving else { return }
            hoverUpdateScheduled = true
            Task { @MainActor [weak self] in
                await Task.yield()
                guard let self else { return }
                self.hoverUpdateScheduled = false
                guard let collection = self.collection, let window = collection.window, !self.isSuspended && !self.parent.isObscured else {
                    self.updateHover(at: nil); return
                }
                self.updateHover(at: collection.convert(window.mouseLocationOutsideOfEventStream, from: nil))
            }
        }

        func updateHover(at point: NSPoint?) {
            // En movimiento pasarían por debajo del puntero todas las tarjetas, una por una.
            guard point == nil || !ScrollHydration.shared.isMoving else { return }
            guard let collection, let point, !isSuspended && !parent.isObscured,
                  collection.visibleRect.contains(point), let index = collection.indexPathForItem(at: point),
                  let item = collection.item(at: index) as? HomeCollectionItem else {
                hoveredItem?.loaded?.setHovered(false)
                hoveredItem = nil
                return
            }
            if hoveredItem !== item { hoveredItem?.loaded?.setHovered(false); hoveredItem = item }
            item.content.setHovered(true, localPoint: item.content.convert(point, from: collection))
        }
    }
}

private struct ExploreHeaderHeightKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

@MainActor final class ExploreCatalogHeaderView: NSView, NSCollectionViewElement {
    static let identifier = NSUserInterfaceItemIdentifier("ExploreCatalogHeader")
    private let host = NSHostingView<AnyView>(rootView: AnyView(EmptyView()))
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }
    override func layout() { super.layout(); host.frame = bounds }

    func configure(content: AnyView, onHeightChanged: @escaping @MainActor (CGFloat) -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            host.rootView = AnyView(content.fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(GeometryReader { geometry in
                    Color.clear.preference(key: ExploreHeaderHeightKey.self, value: geometry.size.height)
                })
                .onPreferenceChange(ExploreHeaderHeightKey.self) { height in
                    Task { @MainActor in onHeightChanged(height) }
                })
        }
    }
}
