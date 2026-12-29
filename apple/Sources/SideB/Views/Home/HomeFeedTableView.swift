import AppKit
import SwiftUI
import Observation
import SideBCore

/// Native viewport geometry has its own observation scope. A sidebar animation
/// changes this value without replacing the hosting root or its data snapshot.
@MainActor @Observable
final class HomeFeaturedViewport {
    var width: CGFloat = 260
    var isActive = true
}

/// Inputs captured by Home's hosted builders that are not already represented by
/// the table's playback, localization and row configuration. Geometry is excluded.
struct HomeFeedHostedContentIdentity: Equatable {
    let revision: UInt64
    let selectionRevision: UInt64
    let sessionRevision: Int
    let greeting: String
    let accountThumbnail: String?
    let chips: [HomeChipRecord]
    let loadingCollectionID: String?
    let coreIdentity: ObjectIdentifier?
    let homeIdentity: ObjectIdentifier?
    /// Tramo tapado por el reproductor lateral: cambia los márgenes del contenido hospedado.
    var trailingOverlap: CGFloat = 0
}

/// Controls already mounted in SwiftUI dispatch through the current native
/// configuration, even when only their callback changed and their root did not.
@MainActor
final class HomeFeedNavigationActions {
    var onNavigate: ((PageDestination) -> Void)?
    func navigate(_ destination: PageDestination) { onNavigate?(destination) }
}

private struct HomeFeaturedHostedContent: View {
    let viewport: HomeFeaturedViewport
    let contentGeneration: UInt64
    let builder: (CGFloat) -> AnyView

    var body: some View {
        let _ = contentGeneration
        builder(viewport.width)
            .environment(\.sideBPageIsActive, viewport.isActive)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Maps scrolling intro/featured content, shelves and pagination to native rows.
struct HomeFeedRows {
    let sectionCount: Int
    let hasHeader: Bool
    let hasMore: Bool
    var hasFeatured: Bool = false
    var featuredRow: Int? { hasFeatured ? (hasHeader ? 1 : 0) : nil }
    var sectionOffset: Int { (hasHeader ? 1 : 0) + (hasFeatured ? 1 : 0) }
    var count: Int { sectionOffset + sectionCount + (hasMore ? 1 : 0) }
    var loadMoreRow: Int? { hasMore ? sectionOffset + sectionCount : nil }
    func sectionIndex(forRow row: Int) -> Int? {
        let index = row - sectionOffset
        return (0..<sectionCount).contains(index) ? index : nil
    }
}

/// El scroll vertical recicla estantes completos; cada estante recicla sus tarjetas en horizontal.
/// Así las categorías agregadas por paginación no mantienen scrollers ortogonales fuera de pantalla.
struct HomeFeedTableView: NSViewRepresentable {
    let localizationRevision = L10n.revision
    @Environment(\.sideBGesturePreviewVisible) var gesturePreviewVisible
    @Environment(\.sideBPageRetainsInactiveVisuals) private var retainInactiveVisuals
    let headerContent: AnyView?
    let headerHeight: CGFloat
    let featuredContent: ((CGFloat) -> AnyView)?
    let featuredNavigationContent: ((CGFloat, HomeFeedNavigationActions) -> AnyView)?
    let hostedContentIdentity: HomeFeedHostedContentIdentity?
    let featuredHeight: ((CGFloat) -> CGFloat)?
    var hasFeatured: Bool { (featuredContent != nil || featuredNavigationContent != nil) && featuredHeight != nil }
    let topContentInset: CGFloat
    /// Tramo del feed que queda debajo del reproductor lateral: los estantes lo cruzan, lo fijo termina antes (FIX-433).
    let trailingOverlap: CGFloat
    let sections: [HomeSectionPresentation]
    let isObscured: Bool
    let revision: UInt64
    let selectedChip: String?
    let hasMore: Bool
    let isLoadingMore: Bool
    let loadMoreMessage: String?
    private var hasPaginationFooter: Bool { hasMore || loadMoreMessage != nil }
    let currentTrackID: String?
    let currentAlbumBrowseId: String?
    let currentPlaylistBrowseId: String?
    let isPlaying: Bool
    let queueContext: QueueContext?
    let player: PlayerViewModel
    let router: NavigationRouter?
    let onNavigate: (PageDestination) -> Void
    let onLoadMore: () -> Void

    init(
        headerContent: AnyView? = nil,
        headerHeight: CGFloat = 0,
        featuredContent: ((CGFloat) -> AnyView)? = nil,
        featuredNavigationContent: ((CGFloat, HomeFeedNavigationActions) -> AnyView)? = nil,
        hostedContentIdentity: HomeFeedHostedContentIdentity? = nil,
        featuredHeight: ((CGFloat) -> CGFloat)? = nil,
        topContentInset: CGFloat = 0,
        trailingOverlap: CGFloat = 0,
        sections: [HomeSectionPresentation],
        isObscured: Bool,
        revision: UInt64,
        selectedChip: String?,
        hasMore: Bool,
        isLoadingMore: Bool,
        loadMoreMessage: String? = nil,
        currentTrackID: String?,
        currentAlbumBrowseId: String? = nil,
        currentPlaylistBrowseId: String? = nil,
        isPlaying: Bool,
        queueContext: QueueContext? = nil,
        player: PlayerViewModel,
        router: NavigationRouter?,
        onNavigate: @escaping (PageDestination) -> Void,
        onLoadMore: @escaping () -> Void
    ) {
        self.headerContent = headerContent
        self.headerHeight = headerHeight
        self.featuredContent = featuredContent
        self.featuredNavigationContent = featuredNavigationContent
        self.hostedContentIdentity = hostedContentIdentity
        self.featuredHeight = featuredHeight
        self.topContentInset = topContentInset
        self.trailingOverlap = trailingOverlap
        self.sections = sections
        self.isObscured = isObscured
        self.revision = revision
        self.selectedChip = selectedChip
        self.hasMore = hasMore
        self.isLoadingMore = isLoadingMore
        self.loadMoreMessage = loadMoreMessage
        self.currentTrackID = currentTrackID
        self.currentAlbumBrowseId = currentAlbumBrowseId
        self.currentPlaylistBrowseId = currentPlaylistBrowseId
        self.isPlaying = isPlaying
        self.queueContext = queueContext
        self.player = player
        self.router = router
        self.onNavigate = onNavigate
        self.onLoadMore = onLoadMore
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> NSScrollView {
        makeNativeScrollView(coordinator: context.coordinator)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        // The viewport fills the parent's proposal. Measuring the document's
        // intrinsic size walks every mounted shelf/hosting subtree on scroll.
        // Use the same sizing contract as NativeTrackTableView.
        if isObscured {
            let retained = context.coordinator.suspendedViewportSize ?? nsView.bounds.size
            if retained.width > 0, retained.height > 0 { return retained }
        }
        return CGSize(width: proposal.width ?? 800, height: proposal.height ?? 600)
    }

    func makeNativeScrollView(coordinator: Coordinator) -> NSScrollView {
        let scroll = HomeFeedScrollView()
        scroll.isHidden = isObscured && !gesturePreviewVisible && !retainInactiveVisuals
        scroll.setAccessibilityHidden(isObscured)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.horizontalScroller = nil
        scroll.autohidesScrollers = true
        scroll.horizontalScrollElasticity = .none
        scroll.verticalScrollElasticity = .allowed
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(
            top: topContentInset + (headerContent == nil && !hasFeatured ? 10 : 0), left: 0, bottom: 120, right: 0
        )

        let table = NSTableView()
        table.headerView = nil
        table.style = .plain
        table.usesAutomaticRowHeights = false
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.autoresizingMask = [.width]
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.delegate = coordinator
        table.dataSource = coordinator
        table.setAccessibilityLabel(L10n.text("home.accessibility.recommendations"))
        scroll.scrollerInsets.right = trailingOverlap
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("HomeShelfColumn"))
        column.minWidth = 260
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        scroll.documentView = table
        scroll.onViewportLayout = { [weak coordinator] in coordinator?.updateFeatured() }
        coordinator.table = table
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            coordinator,
            selector: #selector(Coordinator.boundsChanged(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scroll.contentView
        )
        NotificationCenter.default.addObserver(coordinator, selector: #selector(Coordinator.scrollRested),
                                               name: ScrollHydration.didRest, object: nil)
        table.reloadData()
        scroll.contentView.scroll(to: NSPoint(x: 0, y: -scroll.contentInsets.top))
        scroll.reflectScrolledClipView(scroll.contentView)
        return scroll
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
        if let table = scroll.documentView as? NSTableView {
            table.delegate = nil
            table.dataSource = nil
        }
        (scroll as? HomeFeedScrollView)?.onViewportLayout = nil
        coordinator.releaseHostedContent()
        coordinator.table = nil
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if context.coordinator.localizationRevision != localizationRevision, !isObscured {
            context.coordinator.localizationRevision = localizationRevision
            (scroll.documentView as? NSTableView)?.setAccessibilityLabel(L10n.text("home.accessibility.recommendations"))
            context.coordinator.updateLocalization()
        }
        updateNativeScrollView(scroll, coordinator: context.coordinator)
    }

    func updateNativeScrollView(_ scroll: NSScrollView, coordinator: Coordinator) {
        scroll.setAccessibilityHidden(isObscured)
        let wasObscured = coordinator.isObscured
        coordinator.latestParent = self
        if isObscured {
            if !wasObscured {
                coordinator.suspendedViewportSize = scroll.bounds.size
                coordinator.clearHover()
                coordinator.setFeedVisible(false)
            }
            coordinator.isObscured = true
            scroll.isHidden = !gesturePreviewVisible && !retainInactiveVisuals
            return
        }
        let old = coordinator.parent
        // Keep AppKit's data source consistent with its mounted rows while hidden;
        // apply only the latest snapshot before exposing the retained viewport.
        coordinator.parent = coordinator.latestParent
        coordinator.isObscured = false
        coordinator.suspendedViewportSize = nil
        defer {
            if wasObscured {
                scroll.layoutSubtreeIfNeeded()
                coordinator.updateFeatured()
            }
            scroll.isHidden = false
            coordinator.setFeedVisible(true)
        }
        guard let table = scroll.documentView as? NSTableView else { return }
        // An interpolated viewport must not republish its captured SwiftUI data.
        // Callers without an explicit identity retain the conservative update path.
        let hostedContentChanged = wasObscured || hostedContentChanged(from: old)
        if hostedContentChanged { coordinator.updateHeader() }
        coordinator.updateFeatured(force: hostedContentChanged)
        let newTopInset = topContentInset + (headerContent == nil && !hasFeatured ? 10 : 0)
        let oldTopInset = scroll.contentInsets.top
        let wasAtTop = abs(scroll.contentView.bounds.minY + oldTopInset) < 0.5
        if oldTopInset != newTopInset {
            scroll.contentInsets.top = newTopInset
            if wasAtTop {
                scroll.contentView.scroll(to: NSPoint(x: 0, y: -newTopInset))
                scroll.reflectScrolledClipView(scroll.contentView)
            }
        }
        if headerContent != nil, old.headerHeight != headerHeight {
            table.noteHeightOfRows(withIndexesChanged: IndexSet(integer: 0))
        }
        if old.trailingOverlap != trailingOverlap {
            scroll.scrollerInsets.right = trailingOverlap
            coordinator.applyTrailingOverlap()
        }
        let contextChanged = coordinator.lastQueueContext != queueContext
        coordinator.lastQueueContext = queueContext
        let compact = scroll.contentView.bounds.width - trailingOverlap < 760
        if old.hasPaginationFooter != hasPaginationFooter || old.selectedChip != selectedChip ||
            coordinator.wasCompact != compact || (old.headerContent == nil) != (headerContent == nil) || old.hasFeatured != hasFeatured {
            coordinator.wasCompact = compact
            table.reloadData()
            if old.selectedChip != selectedChip {
                scroll.contentView.scroll(to: NSPoint(x: 0, y: -scroll.contentInsets.top))
                scroll.reflectScrolledClipView(scroll.contentView)
            }
            coordinator.scheduleHoverUpdate()
        } else {
            // Featured capacity changes also advance contentRevision. Reload
            // only changed shelves: replacing every row tears down mounted
            // controls even when the change is confined to the featured panel.
            if old.revision != revision, old.sections != sections {
                if old.sections.count == sections.count {
                    let changedRows = IndexSet(sections.indices.compactMap { index in
                        old.sections[index] == sections[index] ? nil : index + coordinator.rows.sectionOffset
                    })
                    table.reloadData(forRowIndexes: changedRows, columnIndexes: IndexSet(integer: 0))
                    table.noteHeightOfRows(withIndexesChanged: changedRows)
                } else {
                    table.reloadData()
                }
                coordinator.scheduleHoverUpdate()
            }
            if old.currentTrackID != currentTrackID ||
               old.currentAlbumBrowseId != currentAlbumBrowseId ||
               old.currentPlaylistBrowseId != currentPlaylistBrowseId ||
               old.isPlaying != isPlaying || contextChanged {
                coordinator.updateVisiblePlayback()
            }
            if old.hasMore != hasMore || old.isLoadingMore != isLoadingMore || old.loadMoreMessage != loadMoreMessage {
                coordinator.updateLoadMore()
            }
        }
    }

    private func hostedContentChanged(from old: HomeFeedTableView) -> Bool {
        guard let hostedContentIdentity, let oldIdentity = old.hostedContentIdentity else { return true }
        return hostedContentIdentity != oldIdentity || localizationRevision != old.localizationRevision ||
            selectedChip != old.selectedChip || headerHeight != old.headerHeight ||
            (headerContent == nil) != (old.headerContent == nil) || hasFeatured != old.hasFeatured ||
            currentTrackID != old.currentTrackID || currentAlbumBrowseId != old.currentAlbumBrowseId ||
            currentPlaylistBrowseId != old.currentPlaylistBrowseId || isPlaying != old.isPlaying ||
            queueContext != old.queueContext || player !== old.player || router !== old.router
    }

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: HomeFeedTableView
        var latestParent: HomeFeedTableView
        var localizationRevision = -1
        var isObscured: Bool
        var suspendedViewportSize: CGSize?
        weak var table: NSTableView?
        var wasCompact = false
        private var headerHost: NSHostingView<AnyView>?
        private var featuredHost: NSHostingView<AnyView>?
        let featuredViewport = HomeFeaturedViewport()
        let featuredActions = HomeFeedNavigationActions()
        // Never read the observed viewport while configuring the representable.
        // That would subscribe its update to the geometry it publishes itself.
        private var publishedFeaturedWidth: CGFloat = 260
        private var publishedFeaturedActivity = true
        private var hostedContentGeneration: UInt64 = 0
        private var measuredFeaturedHeight: CGFloat = -1
        private var measuredWidth: CGFloat = -1
        var rows: HomeFeedRows {
            HomeFeedRows(sectionCount: parent.sections.count, hasHeader: parent.headerContent != nil,
                         hasMore: parent.hasPaginationFooter, hasFeatured: parent.hasFeatured)
        }

        func updateHeader() {
            guard !isObscured else { return }
            if let headerContent = parent.headerContent {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { headerHost?.rootView = headerContent }
            }
        }

        func updateLocalization() {
            shelfStateRevision &+= 1
            guard let table else { return }
            let visibleRows = table.rows(in: table.visibleRect)
            guard visibleRows.location != NSNotFound else { return }
            for row in visibleRows.location..<NSMaxRange(visibleRows) {
                guard rows.sectionIndex(forRow: row) != nil else { continue }
                (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HomeShelfRowView)?.refreshLocalization()
            }
            updateLoadMore()
        }
        private var viewportWidth: CGFloat {
            if isObscured, let retained = suspendedViewportSize { return max(260, retained.width) }
            return max(260, table?.enclosingScrollView?.contentView.bounds.width ?? table?.bounds.width ?? 260)
        }

        /// Geometry belongs to the native viewport, including every intermediate sidebar width.
        func updateFeatured(force: Bool = false) {
            guard !isObscured, let table, let row = rows.featuredRow, let height = parent.featuredHeight else { return }
            let width = viewportWidth
            let nextHeight = height(width)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                publishFeaturedWidth(width)
                if force, let host = featuredHost {
                    host.rootView = featuredRoot()
                }
            }
            let loadedRow = table.numberOfRows == rows.count && row < table.numberOfRows
            // The delegate can build a view before AppKit invalidates its cached row geometry.
            // Compare the table's actual row too, especially on remount after navigation.
            let cachedHeightDiffers = loadedRow && abs(table.rect(ofRow: row).height - nextHeight) > 0.5
            if nextHeight != measuredFeaturedHeight || cachedHeightDiffers {
                measuredFeaturedHeight = nextHeight
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0
                    context.allowsImplicitAnimation = false
                    if loadedRow {
                        table.noteHeightOfRows(withIndexesChanged: IndexSet(integer: row))
                    }
                }
            }
        }
        private var horizontalOffsets: [String: CGFloat] = [:]
        private let shelves = RetainedRows<String, HomeShelfRowView>(limit: 20)
        private var shelfStateRevision: UInt = 0
        private weak var hoveredShelf: HomeShelfRowView?
        private var hoverUpdateScheduled = false
        fileprivate var lastQueueContext: QueueContext?

        init(parent: HomeFeedTableView) {
            self.parent = parent
            self.latestParent = parent
            self.isObscured = parent.isObscured
            self.publishedFeaturedActivity = !parent.isObscured
            self.featuredViewport.isActive = !parent.isObscured
            self.lastQueueContext = parent.queueContext
            super.init()
            featuredActions.onNavigate = { [weak self] destination in
                guard let self, !self.isObscured else { return }
                self.parent.onNavigate(destination)
            }
        }
        /// Un ancho ≤ 0 (Inicio tapado u oculto) nunca se publica: el contenido conserva su última medida real.
        func publishFeaturedWidth(_ width: CGFloat) {
            guard width > 0, publishedFeaturedWidth != width else { return }
            publishedFeaturedWidth = width
            featuredViewport.width = width
        }

        private func featuredRoot() -> AnyView {
            // A weak dispatcher has stable captures. Give SwiftUI an explicit
            // value change for semantic updates without replacing view identity.
            hostedContentGeneration &+= 1
            return AnyView(HomeFeaturedHostedContent(viewport: featuredViewport,
                contentGeneration: hostedContentGeneration, builder: { [weak self] width in
                guard let self else { return AnyView(EmptyView()) }
                if let builder = self.parent.featuredNavigationContent {
                    return builder(width, self.featuredActions)
                }
                return self.parent.featuredContent?(width) ?? AnyView(EmptyView())
            }))
        }

        func releaseHostedContent() {
            featuredActions.onNavigate = nil
            featuredHost?.rootView = AnyView(EmptyView())
            headerHost?.rootView = AnyView(EmptyView())
            featuredHost = nil
            headerHost = nil
            shelves.removeAll()
        }

        deinit { NotificationCenter.default.removeObserver(self) }

        func numberOfRows(in tableView: NSTableView) -> Int {
            rows.count
        }

        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            if rows.hasHeader, row == 0 { return parent.headerHeight }
            if row == rows.featuredRow {
                if isObscured, measuredFeaturedHeight >= 0 { return measuredFeaturedHeight }
                return parent.featuredHeight?(viewportWidth) ?? 0
            }
            guard let index = rows.sectionIndex(forRow: row) else { return 68 }
            let headerHeight: CGFloat = 38
            let bottomSpacing: CGFloat = 16
            if parent.sections[index].style == .compactSong {
                return headerHeight + 230 + bottomSpacing
            }
            let availableWidth = (tableView.enclosingScrollView?.contentView.bounds.width ?? tableView.bounds.width)
                - parent.trailingOverlap
            let artworkWidth: CGFloat = availableWidth < 760 ? 120 : 140
            return headerHeight + artworkWidth + HomeItemView.largeCardTextHeight + bottomSpacing
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            if rows.hasHeader, row == 0, let headerContent = parent.headerContent {
                if headerHost == nil {
                    headerHost = NSHostingView(rootView: headerContent)
                    headerHost?.sizingOptions = []
                }
                headerHost?.rootView = headerContent
                return headerHost
            }
            if row == rows.featuredRow, parent.hasFeatured {
                publishFeaturedWidth(viewportWidth)
                if featuredHost == nil {
                    featuredHost = NSHostingView(rootView: featuredRoot())
                    featuredHost?.sizingOptions = []
                }
                return featuredHost
            }
            if row == rows.loadMoreRow {
                let view = (tableView.makeView(withIdentifier: HomeLoadMoreRowView.identifier, owner: nil) as? HomeLoadMoreRowView)
                    ?? HomeLoadMoreRowView()
                view.trailingOverlap = parent.trailingOverlap
                view.configure(loading: parent.isLoadingMore, hasMore: parent.hasMore,
                               message: parent.loadMoreMessage) { [weak self] in self?.requestLoadMore() }
                return view
            }

            guard let index = rows.sectionIndex(forRow: row) else { return nil }
            let section = parent.sections[index]
            // Un estante ya armado vuelve enseguida, también rápido: son dibujos.
            if !shelves.contains(section.id), let place = ScrollHydration.shared.place(
                in: tableView, kind: HomeShelfRowView.place(section, compactWidth: wasCompact),
                insets: NSEdgeInsets(top: 0, left: 28, bottom: 0, right: 28 + parent.trailingOverlap)) { return place }
            let view = shelves.row(for: section.id) { HomeShelfRowView() }
            view.trailingOverlap = parent.trailingOverlap
            view.configure(
                section: section,
                horizontalOffset: horizontalOffsets[section.id] ?? 0,
                onHorizontalOffset: { [weak self, id = section.id] offset in self?.horizontalOffsets[id] = offset },
                onMore: { [weak self, id = section.id] in self?.navigateMore(sectionID: id) },
                onActivate: { [weak self] item in self?.activate(itemID: item.id, fromCover: true) },
                onConfigure: { [weak self] cell, item in self?.configure(cell, item: item) },
                isCurrent: { [weak self] record in
                    HomeItemView.isCurrent(kind: record.kind, id: record.id, context: self?.parent.queueContext)
                }
            )
            // Un estante guardado pudo perderse un cambio de reproducción o de idioma mientras no estaba a la vista.
            if view.stateRevision != shelfStateRevision {
                view.stateRevision = shelfStateRevision
                view.refreshLocalization()
            }
            return view
        }

        func tableView(_ tableView: NSTableView, didRemove rowView: NSTableRowView, forRow row: Int) {
            for case let shelf as HomeShelfRowView in rowView.subviews { shelf.clearHover(); shelf.setFeedVisible(false) }
        }
        func tableView(_ tableView: NSTableView, didAdd rowView: NSTableRowView, forRow row: Int) {
            guard !isObscured else { return }
            for case let shelf as HomeShelfRowView in rowView.subviews { shelf.setFeedVisible(true) }
        }

        func updateVisiblePlayback() {
            shelfStateRevision &+= 1
            guard !isObscured else { return }
            lastQueueContext = parent.queueContext
            guard let table else { return }
            let visible = table.rows(in: table.visibleRect)
            guard visible.location != NSNotFound else { return }
            for row in visible.location..<NSMaxRange(visible) where rows.sectionIndex(forRow: row) != nil {
                (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HomeShelfRowView)?
                    .updateVisiblePlayback(
                        trackID: parent.currentTrackID,
                        albumBrowseId: parent.currentAlbumBrowseId ?? parent.player.currentAlbumBrowseId,
                        playlistBrowseId: parent.currentPlaylistBrowseId ?? parent.player.currentPlaylistBrowseId,
                        isPlaying: parent.isPlaying,
                        queueContext: parent.queueContext
                    )
            }
        }

        /// Al abrir o cerrar el reproductor lateral sólo cambian los márgenes: los estantes montados conservan sus celdas.
        func applyTrailingOverlap() {
            table?.enumerateAvailableRowViews { rowView, _ in
                for view in rowView.subviews {
                    (view as? HomeShelfRowView)?.trailingOverlap = self.parent.trailingOverlap
                    (view as? HomeLoadMoreRowView)?.trailingOverlap = self.parent.trailingOverlap
                }
            }
        }

        func setFeedVisible(_ visible: Bool) {
            if publishedFeaturedActivity != visible {
                publishedFeaturedActivity = visible
                featuredViewport.isActive = visible
            }
            guard let table else { return }
            let rows = table.rows(in: table.visibleRect)
            guard rows.location != NSNotFound else { return }
            for row in rows.location..<NSMaxRange(rows) {
                (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HomeShelfRowView)?
                    .setFeedVisible(visible)
            }
        }

        func updateLoadMore() {
            guard let table, let row = rows.loadMoreRow else { return }
            (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HomeLoadMoreRowView)?
                .configure(loading: parent.isLoadingMore, hasMore: parent.hasMore,
                           message: parent.loadMoreMessage) { [weak self] in self?.requestLoadMore() }
        }

        private func requestLoadMore() {
            guard !isObscured else { return }
            parent.onLoadMore()
        }

        /// Pasa en cada cuadro de un desplazamiento: sólo un cambio de ancho tiene algo para hacer acá.
        @objc func boundsChanged(_ notification: Notification) {
            guard !isObscured else { return }
            let width = viewportWidth
            if width != measuredWidth {
                measuredWidth = width
                updateFeatured()
                updateRowHeightsIfCompactModeChanged()
            }
            scheduleHoverUpdate()
        }

        @objc func scrollRested() { scheduleHoverUpdate() }

        private func updateRowHeightsIfCompactModeChanged() {
            guard let table,
                  let width = table.enclosingScrollView?.contentView.bounds.width else { return }
            let compact = width - parent.trailingOverlap < 760
            guard compact != wasCompact else { return }
            wasCompact = compact
            let rowCount = numberOfRows(in: table)
            guard rowCount > 0, table.numberOfRows == rowCount else { return }
            table.noteHeightOfRows(withIndexesChanged: IndexSet(integersIn: 0..<rowCount))
        }

        func scheduleHoverUpdate() {
            guard !isObscured, !hoverUpdateScheduled, !ScrollHydration.shared.isMoving else { return }
            hoverUpdateScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.hoverUpdateScheduled = false
                self.updateHoverAtPointer()
            }
        }

        private func updateHoverAtPointer() {
            guard !isObscured else { clearHover(); return }
            setFeedVisible(true)
            guard let table, let window = table.window else { return }
            let point = table.convert(window.mouseLocationOutsideOfEventStream, from: nil)
            let row = table.visibleRect.contains(point) ? table.row(at: point) : -1
            let next = rows.sectionIndex(forRow: row) != nil
                ? table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HomeShelfRowView
                : nil
            if hoveredShelf !== next { hoveredShelf?.clearHover() }
            hoveredShelf = next
            next?.updateHoverAtPointer()
        }

        func clearHover() {
            hoveredShelf?.clearHover()
            hoveredShelf = nil
        }

        private func item(for id: String) -> HomeItemPresentation? {
            for section in parent.sections {
                if let item = section.items.first(where: { $0.id == id }) { return item }
            }
            return nil
        }

        private func configure(_ cell: HomeCollectionItem, item: HomeItemPresentation) {
            let id = item.id
            cell.content.configure(
                record: item.record,
                style: item.style,
                currentTrackID: parent.currentTrackID,
                currentAlbumBrowseId: parent.currentAlbumBrowseId ?? parent.player.currentAlbumBrowseId,
                currentPlaylistBrowseId: parent.currentPlaylistBrowseId ?? parent.player.currentPlaylistBrowseId,
                isPlaying: parent.isPlaying,
                queueContext: parent.queueContext,
                onCard: { [weak self] in self?.activate(itemID: id, fromCover: true) },
                onCover: { [weak self] in self?.activate(itemID: id, fromCover: true) },
                onTitle: { [weak self] in self?.activate(itemID: id, fromCover: true) },
                onArtist: { [weak self] in self?.navigateArtist(itemID: id) },
                onFeatured: { [weak self] id,name in self?.parent.router?.navigate(to:id.map { .artist(browseId:$0) } ?? .search(query:name)) },
                onAlbum: { [weak self] in self?.navigateAlbum(itemID: id) },
                onDirectPlay: { [weak self] in self?.handleDirectPlay(itemID: id) },
                menuProvider: { [weak self, record = item.record] in self?.menu(record: record) }
            )
        }

        private func handleDirectPlay(itemID: String) {
            guard !isObscured, let record = item(for: itemID)?.record else { return }
            switch record.kind {
            case "song":
                parent.player.activateMediaRadio(SongItemRecord(fromHomeItem: record))
            case "album":
                parent.player.activateMediaCollection(id: record.id, kind: "album")
            case "playlist":
                parent.player.activateMediaCollection(id: record.id, kind: "playlist")
            case "artist":
                parent.player.startRadioForCollection(
                    id: record.id,
                    title: record.title,
                    prefix: "RDAMVM",
                    directRadioId: nil
                )
            default:
                break
            }
        }

        private func activate(itemID: String, fromCover: Bool) {
            guard !isObscured, let record = item(for: itemID)?.record else { return }
            if record.kind == "song" {
                parent.player.activateMediaRadio(SongItemRecord(fromHomeItem: record))
                return
            }
            switch record.kind {
            case "album": parent.onNavigate(.album(browseId: record.id))
            case "artist": parent.onNavigate(.artist(browseId: record.id))
            default: parent.onNavigate(.playlist(browseId: record.id))
            }
        }

        private func navigateArtist(itemID: String) {
            guard !isObscured, let record = item(for: itemID)?.record,
                  let id = record.artistId ?? record.artistRuns.first(where: { $0.id?.isEmpty == false })?.id,
                  !id.isEmpty else { return }
            parent.onNavigate(.artist(browseId: id))
        }

        private func navigateAlbum(itemID: String) {
            guard !isObscured, let record = item(for: itemID)?.record, let id = record.albumId, !id.isEmpty else { return }
            parent.onNavigate(.album(browseId: id))
        }

        private func navigateMore(sectionID: String) {
            guard !isObscured, let section = parent.sections.first(where: { $0.id == sectionID }),
                  let id = section.moreBrowseId else { return }
            if id.hasPrefix("MPRE") {
                parent.onNavigate(.album(browseId: id))
            } else if id.hasPrefix("UC") {
                parent.onNavigate(.artist(browseId: id))
            } else if !id.hasPrefix("FE") {
                parent.onNavigate(.playlist(browseId: id))
            }
        }

        private func menu(record: HomeItemRecord) -> NSMenu? {
            guard !isObscured else { return nil }
            let factory = AppContextMenuFactory.shared
            let core = parent.player.rustCore
            switch record.kind {
            case "song":
                return factory.buildSongNSMenu(song: SongItemRecord(fromHomeItem: record), player: parent.player,
                                               router: parent.router, core: core, origin: .home)
            case "album":
                return factory.buildAlbumNSMenu(browseId: record.id, playlistId: nil, title: record.title,
                                                artist: record.subtitle, thumbnail: record.thumbnail, inLibrary: nil,
                                                origin: .home, player: parent.player, router: parent.router, core: core)
            case "artist":
                return factory.buildArtistNSMenu(channelId: record.id, name: record.title,
                                                 thumbnail: record.thumbnail, radioPlaylistId: nil, origin: .home,
                                                 player: parent.player, router: parent.router, core: core)
            default:
                return factory.buildPlaylistNSMenu(id: record.id, title: record.title, subtitle: record.subtitle,
                                                   thumbnail: record.thumbnail, origin: .home, player: parent.player,
                                                   router: parent.router, core: core)
            }
        }
    }
}

@MainActor
final class HomeShelfRowView: NSView, NSCollectionViewDataSource {
    /// Lo que se ve al pasar rápido por un estante que todavía no se armó.
    static func place(_ section: HomeSectionPresentation, compactWidth: Bool) -> ArtworkPlaceholderView.Kind {
        section.style == .compactSong
            ? .grid(columns: 3, rows: 4, rowHeight: 57, spacing: 16, side: 44)
            : .strip(side: compactWidth ? 120 : 140, spacing: 16, top: 38, isRound: section.items.first?.record.kind == "artist")
    }

    var stateRevision: UInt = 0
    private let header = HomeSectionHeaderView()
    private let scroll = RailScrollView()
    private let collection = HomeNativeCollectionView()
    private let flow = NSCollectionViewFlowLayout()
    private var section: HomeSectionPresentation?
    private var pendingHorizontalOffset: CGFloat?
    private var isApplyingSection = false
    private var onHorizontalOffset: ((CGFloat) -> Void)?
    private var onActivate: ((HomeItemPresentation) -> Void)?
    private var onConfigure: ((HomeCollectionItem, HomeItemPresentation) -> Void)?
    private var isCurrent: ((HomeItemRecord) -> Bool)?
    private weak var hoveredItem: HomeCollectionItem?
    private var feedVisible = true
    var trailingOverlap: CGFloat = 0 {
        didSet {
            guard oldValue != trailingOverlap else { return }
            flow.sectionInset.right = 28 + trailingOverlap
            flow.invalidateLayout()
            needsLayout = true
        }
    }
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addSubview(header)
        flow.scrollDirection = .horizontal
        flow.minimumInteritemSpacing = 1
        flow.minimumLineSpacing = 16
        flow.sectionInset = NSEdgeInsets(top: 0, left: 28, bottom: 0, right: 28)
        collection.collectionViewLayout = flow
        collection.backgroundColors = [.clear]
        collection.isSelectable = true
        collection.dataSource = self
        collection.register(HomeCollectionItem.self, forItemWithIdentifier: HomeCollectionItem.identifier)
        collection.onActivateSelection = { [weak self] indexPath in
            guard let self, let section = self.section,
                  section.items.indices.contains(indexPath.item) else { return }
            self.onActivate?(section.items[indexPath.item])
        }
        collection.onHoverPosition = { [weak self] point in self?.updateHover(at: point) }
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.horizontalScroller = nil
        scroll.hasVerticalScroller = false
        scroll.horizontalScrollElasticity = .allowed
        scroll.verticalScrollElasticity = .none
        scroll.documentView = collection
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(horizontalBoundsChanged(_:)),
                                               name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }
    deinit { NotificationCenter.default.removeObserver(self) }

    override func layout() {
        super.layout()
        let visibleWidth = bounds.width - trailingOverlap
        header.frame = NSRect(x: 28, y: 0, width: max(0, visibleWidth - 56), height: 38)
        let shelfHeight: CGFloat = section?.style == .compactSong ? 230 :
            (visibleWidth < 760 ? 120 : 140) + HomeItemView.largeCardTextHeight
        scroll.frame = NSRect(x: 0, y: 38, width: bounds.width, height: shelfHeight)
        let itemSize = section?.style == .compactSong
            ? NSSize(width: visibleWidth < 760 ? 286 : 330, height: 56)
            : NSSize(width: visibleWidth < 760 ? 120 : 140, height: shelfHeight)
        if flow.itemSize != itemSize {
            flow.itemSize = itemSize
            flow.invalidateLayout()
        }
        if let pendingHorizontalOffset {
            self.pendingHorizontalOffset = nil
            collection.layoutSubtreeIfNeeded()
            let maxOffset = max(0, flow.collectionViewContentSize.width - scroll.contentView.bounds.width)
            scroll.contentView.scroll(to: NSPoint(x: min(maxOffset, max(0, pendingHorizontalOffset)), y: 0))
            scroll.reflectScrolledClipView(scroll.contentView)
            isApplyingSection = false
            onHorizontalOffset?(scroll.contentView.bounds.minX)
        }
    }

    func configure(
        section: HomeSectionPresentation,
        horizontalOffset: CGFloat,
        onHorizontalOffset: @escaping (CGFloat) -> Void,
        onMore: @escaping () -> Void,
        onActivate: @escaping (HomeItemPresentation) -> Void,
        onConfigure: @escaping (HomeCollectionItem, HomeItemPresentation) -> Void,
        isCurrent: @escaping (HomeItemRecord) -> Bool = { _ in false }
    ) {
        let changed = self.section != section
        let changedIdentity = self.section?.id != section.id
        self.section = section
        self.onHorizontalOffset = onHorizontalOffset
        self.onActivate = onActivate
        self.onConfigure = onConfigure
        self.isCurrent = isCurrent
        header.configure(title: L10n.providerHeading(section.title), showsMore: section.isNavigableMore,
                         showsArrows: false,
                         previous: { [weak self] in self?.scrollShelf(direction: -1) },
                         next: { [weak self] in self?.scrollShelf(direction: 1) },
                         action: onMore)
        if changed {
            clearHover()
            isApplyingSection = true
            if changedIdentity {
                scroll.contentView.scroll(to: NSPoint(x: 0, y: -scroll.contentInsets.top))
                scroll.reflectScrolledClipView(scroll.contentView)
            }
            pendingHorizontalOffset = horizontalOffset
            collection.reloadData()
            needsLayout = true
        }
    }

    func refreshLocalization() {
        guard let section else { return }
        header.setLocalizedTitle(L10n.providerHeading(section.title))
        header.refreshLocalization()
        for path in collection.indexPathsForVisibleItems() {
            guard section.items.indices.contains(path.item), let cell = collection.item(at: path) as? HomeCollectionItem else { continue }
            let item = section.items[path.item]
            cell.redraw()
            cell.update(keepsControls: isCurrent?(item.record) == true) { _ in onConfigure?(cell, item) }
        }
    }

    func numberOfSections(in collectionView: NSCollectionView) -> Int { 1 }
    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection sectionIndex: Int) -> Int {
        section?.items.count ?? 0
    }
    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let cell = collectionView.makeItem(withIdentifier: HomeCollectionItem.identifier, for: indexPath) as! HomeCollectionItem
        if let section, section.items.indices.contains(indexPath.item) {
            let item = section.items[indexPath.item]
            let width = flow.itemSize.width
            cell.hydrateCard(id: item.id, kind: item.record.kind, compact: item.style == .compactSong, width: width,
                             keepsControls: isCurrent?(item.record) == true,
                             sketch: { HomeItemView.sketch(record: item.record, style: item.style, width: $0.width, linksArtists: true) }) { [weak self, weak cell] content in
                guard let self, let cell else { return }
                self.onConfigure?(cell, item)
                content.setFeedVisible(self.feedVisible && !content.visibleRect.isEmpty)
            }
        }
        return cell
    }

    func updateVisiblePlayback(
        trackID: String?,
        albumBrowseId: String? = nil,
        playlistBrowseId: String? = nil,
        isPlaying: Bool,
        queueContext: QueueContext?
    ) {
        guard let section else { return }
        for path in collection.indexPathsForVisibleItems() where section.items.indices.contains(path.item) {
            let record = section.items[path.item].record
            (collection.item(at: path) as? HomeCollectionItem)?.update(
                keepsControls: HomeItemView.isCurrent(kind: record.kind, id: record.id, context: queueContext)
            ) {
                $0.updatePlayback(
                    currentTrackID: trackID,
                    currentAlbumBrowseId: albumBrowseId,
                    currentPlaylistBrowseId: playlistBrowseId,
                    isPlaying: isPlaying,
                    queueContext: queueContext
                )
            }
        }
    }

    func setFeedVisible(_ visible: Bool) {
        feedVisible = visible
        for path in collection.indexPathsForVisibleItems() {
            guard let content = (collection.item(at: path) as? HomeCollectionItem)?.loaded else { continue }
            content.setFeedVisible(visible && !content.visibleRect.isEmpty)
        }
    }

    func clearHover() {
        hoveredItem?.loaded?.setHovered(false, localPoint: nil)
        hoveredItem = nil
    }

    func updateHoverAtPointer() {
        guard let window else { clearHover(); return }
        let point = collection.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        updateHover(at: point)
    }

    private func updateHover(at point: NSPoint?) {
        // En movimiento pasarían por debajo del puntero todas las tarjetas, una por una.
        guard point == nil || !ScrollHydration.shared.isMoving else { return }
        for path in collection.indexPathsForVisibleItems() {
            guard let content = (collection.item(at: path) as? HomeCollectionItem)?.loaded else { continue }
            content.setFeedVisible(feedVisible && !content.visibleRect.isEmpty)
        }
        var next: HomeCollectionItem?
        var localPoint: NSPoint?
        if let point, collection.visibleRect.contains(point),
           let path = collection.indexPathForItem(at: point),
           let cell = collection.item(at: path) as? HomeCollectionItem {
            next = cell
            localPoint = cell.view.convert(point, from: collection)
        }
        if hoveredItem !== next {
            clearHover()
            next?.content.setHovered(true, localPoint: localPoint)
            hoveredItem = next
        } else if let next, let localPoint {
            next.content.updateHoverLocation(localPoint)
        }
    }

    @objc private func horizontalBoundsChanged(_ notification: Notification) {
        guard section != nil, !isApplyingSection else { return }
        onHorizontalOffset?(scroll.contentView.bounds.minX)
        if !ScrollHydration.shared.isMoving { updateHoverAtPointer() }
    }

    private func scrollShelf(direction: Int) {
        guard let section, !section.items.isEmpty else { return }
        let items = collection.indexPathsForVisibleItems().map(\.item)
        let step = section.style == .compactSong ? 4 : 1
        let anchor = direction > 0 ? (items.max() ?? 0) + step : max(0, (items.min() ?? 0) - step)
        let target = min(section.items.count - 1, anchor)
        collection.scrollToItems(at: [IndexPath(item: target, section: 0)],
                                 scrollPosition: direction > 0 ? .right : .left)
    }
}

@MainActor
private final class HomeLoadMoreRowView: NSView {
    static let identifier = NSUserInterfaceItemIdentifier("HomeLoadMoreRow")
    private let button = NSButton(title: L10n.text("home.load_more"), target: nil, action: nil)
    private let messageLabel = NSTextField(labelWithString: "")
    private var action: (() -> Void)?
    var trailingOverlap: CGFloat = 0 { didSet { if oldValue != trailingOverlap { needsLayout = true } } }
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        identifier = Self.identifier
        button.bezelStyle = .rounded
        button.target = self
        button.action = #selector(loadMore)
        addSubview(button)
        messageLabel.font = .systemFont(ofSize: 12)
        messageLabel.textColor = .secondaryLabelColor
        messageLabel.alignment = .center
        messageLabel.lineBreakMode = .byTruncatingTail
        messageLabel.isHidden = true
        addSubview(messageLabel)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }
    override func layout() {
        super.layout()
        let visibleWidth = bounds.width - trailingOverlap
        button.frame = NSRect(x: max(0, (visibleWidth - 220) / 2), y: messageLabel.isHidden ? 14 : 30, width: 220, height: 32)
        messageLabel.frame = NSRect(x: 16, y: button.isHidden ? 24 : 6,
                                    width: max(0, visibleWidth - 32), height: 20)
    }
    func configure(loading: Bool, hasMore: Bool, message: String?, action: @escaping () -> Void) {
        self.action = action
        button.title = loading ? L10n.text("home.loading_recommendations") : L10n.text("home.load_more")
        button.isEnabled = hasMore && !loading
        button.isHidden = !hasMore
        messageLabel.stringValue = message ?? ""
        messageLabel.isHidden = message == nil
        needsLayout = true
    }
    @objc private func loadMore() { action?() }
}
