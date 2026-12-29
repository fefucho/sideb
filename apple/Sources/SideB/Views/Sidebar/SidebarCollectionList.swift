import AppKit
import SwiftUI
import SideBCore

/// Tu colección, en lista o en cuadrícula. Crece con la biblioteca, así que es una cuadrícula nativa: existen sólo los
/// elementos que se ven y cada uno es un dibujo de pocas capas (FIX-446). Con SwiftUI bajaba a 68 cuadros por segundo.
struct SidebarCollectionList: NSViewRepresentable {
    let cards: [BrowseCardRecord]
    let isCover: Bool
    var selectedID: String?
    /// Al cambiar de pestaña empieza desde arriba.
    var tab: LibraryTab = .playlists
    let onOpen: (BrowseCardRecord) -> Void
    let menuProvider: (BrowseCardRecord) -> NSMenu?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeNSView(context: Context) -> HomeFeedScrollView { context.coordinator.makeScrollView() }
    func updateNSView(_ scroll: HomeFeedScrollView, context: Context) { context.coordinator.update(self) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: HomeFeedScrollView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? ShellLayout.sidebarWidth, height: proposal.height ?? 400)
    }
    static func dismantleNSView(_ scroll: HomeFeedScrollView, coordinator: Coordinator) { coordinator.dismantle() }

    @MainActor final class Coordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
        private(set) var parent: SidebarCollectionList
        private weak var scroll: HomeFeedScrollView?
        private weak var collection: HomeNativeCollectionView?
        private let layout = NSCollectionViewFlowLayout()
        private weak var hovered: SidebarCardView?
        private var lastWidth: CGFloat = 0

        init(parent: SidebarCollectionList) { self.parent = parent }

        func makeScrollView() -> HomeFeedScrollView {
            let scroll = HomeFeedScrollView()
            scroll.drawsBackground = false
            scroll.hasVerticalScroller = false
            scroll.horizontalScrollElasticity = .none
            scroll.verticalScrollElasticity = .allowed
            scroll.automaticallyAdjustsContentInsets = false
            scroll.setAccessibilityIdentifier("sidebar-collection-scroll")
            let collection = HomeNativeCollectionView()
            collection.collectionViewLayout = layout
            collection.backgroundColors = [.clear]
            collection.isSelectable = false
            collection.autoresizingMask = [.width]
            collection.register(SidebarCollectionItem.self, forItemWithIdentifier: SidebarCollectionItem.identifier)
            collection.dataSource = self
            collection.delegate = self
            collection.setAccessibilityLabel(L10n.text("sidebar.your_collection"))
            collection.onHoverPosition = { [weak self] in self?.updateHover(at: $0) }
            scroll.documentView = collection
            scroll.onViewportLayout = { [weak self] in self?.updateGeometry() }
            NotificationCenter.default.addObserver(self, selector: #selector(scrollRested), name: ScrollHydration.didRest, object: nil)
            self.scroll = scroll
            self.collection = collection
            return scroll
        }

        func update(_ next: SidebarCollectionList) {
            let old = parent
            parent = next
            guard let collection, let scroll else { return }
            let restarts = old.tab != next.tab
            if old.isCover != next.isCover { lastWidth = 0 }
            if restarts || old.isCover != next.isCover || old.cards.map(\.id) != next.cards.map(\.id) {
                updateHover(at: nil)
                collection.reloadData()
            } else if old.cards != next.cards || old.selectedID != next.selectedID {
                for index in collection.indexPathsForVisibleItems() {
                    if let item = collection.item(at: index) as? SidebarCollectionItem { fill(item, at: index) }
                }
            }
            collection.setAccessibilityLabel(L10n.text("sidebar.your_collection"))
            updateGeometry()
            guard restarts else { return }
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }

        func dismantle() {
            NotificationCenter.default.removeObserver(self)
            updateHover(at: nil)
            scroll?.onViewportLayout = nil
            collection?.onHoverPosition = nil
            collection?.dataSource = nil
            collection?.delegate = nil
        }

        private func updateGeometry() {
            guard let scroll, let collection else { return }
            let width = scroll.contentView.bounds.width
            guard width > 80, abs(width - lastWidth) > 0.5 else { return }
            lastWidth = width
            if parent.isCover {
                let edge = (width - 28) / 2
                layout.sectionInset = NSEdgeInsets(top: SidebarListTopFade.height, left: 8, bottom: 10, right: 8)
                layout.itemSize = NSSize(width: edge.rounded(.down), height: edge.rounded(.down) + SidebarCardView.coverTextHeight)
                layout.minimumInteritemSpacing = 12
                layout.minimumLineSpacing = 18
            } else {
                layout.sectionInset = NSEdgeInsets(top: SidebarListTopFade.height, left: 0, bottom: 10, right: 0)
                layout.itemSize = NSSize(width: width, height: 46)
                layout.minimumInteritemSpacing = 0
                layout.minimumLineSpacing = 2
            }
            collection.frame.size.width = width
            layout.invalidateLayout()
        }

        // MARK: Elementos

        func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { parent.cards.count }

        func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
            let item = collectionView.makeItem(withIdentifier: SidebarCollectionItem.identifier, for: indexPath) as! SidebarCollectionItem
            item.view.setFrameSize(layout.itemSize)
            fill(item, at: indexPath)
            return item
        }

        func collectionView(_ collectionView: NSCollectionView, willDisplay item: NSCollectionViewItem, forRepresentedObjectAt indexPath: IndexPath) {
            item.view.isHidden = false
        }

        func collectionView(_ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem, forRepresentedObjectAt indexPath: IndexPath) {
            guard let item = item as? SidebarCollectionItem else { return }
            if hovered === item.card { updateHover(at: nil) }
            item.prepareForReuse()
            // AppKit deja montada la vista de una celda reciclada (FIX-437).
            item.view.isHidden = true
        }

        private func fill(_ item: SidebarCollectionItem, at index: IndexPath) {
            guard parent.cards.indices.contains(index.item) else { return }
            let card = parent.cards[index.item]
            item.card.onOpen = { [weak self] in self?.parent.onOpen(card) }
            item.card.menuProvider = { [weak self] in self?.parent.menuProvider(card) }
            item.fill(card, isCover: parent.isCover, isSelected: card.id == parent.selectedID)
        }

        // MARK: Puntero

        @objc private func scrollRested() {
            guard let collection, let window = collection.window else { return }
            updateHover(at: collection.convert(window.mouseLocationOutsideOfEventStream, from: nil))
        }

        private func updateHover(at point: NSPoint?) {
            // En movimiento pasarían por debajo del puntero todas las filas, una por una.
            guard point == nil || !ScrollHydration.shared.isMoving else { return }
            var next: SidebarCardView?
            if let collection, let point, collection.visibleRect.contains(point), let index = collection.indexPathForItem(at: point) {
                next = (collection.item(at: index) as? SidebarCollectionItem)?.card
            }
            guard next !== hovered else { return }
            hovered?.isHovered = false
            next?.isHovered = true
            hovered = next
        }
    }
}

@MainActor final class SidebarCollectionItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("SidebarCollectionItem")
    private let ticket = ScrollHydration.Ticket()
    private var shownID: String?
    var card: SidebarCardView { view as! SidebarCardView }

    override func loadView() { view = SidebarCardView(frame: NSRect(x: 0, y: 0, width: 200, height: 46)) }

    func fill(_ record: BrowseCardRecord, isCover: Bool, isSelected: Bool) {
        let isKnown = shownID == record.id
        shownID = record.id
        card.memoryKey = .init(id: record.id, kind: "\(isCover) \(isSelected)", type: ObjectIdentifier(Self.self), size: view.bounds.size)
        card.select(isSelected, isCover: isCover)
        guard !isKnown, ScrollHydration.shared.isMoving else { settle(record, isCover, isSelected); return }
        if !card.recall() {
            card.showPlace(SidebarCardView.artwork(isCover: isCover, width: view.bounds.width), radius: isCover ? 6 : 4)
        }
        ScrollHydration.shared.enqueue(ticket) { [weak self] in self?.settle(record, isCover, isSelected) }
    }

    private func settle(_ record: BrowseCardRecord, _ isCover: Bool, _ isSelected: Bool) {
        ticket.cancel()
        card.summary = SidebarCardView.summary(record)
        card.show(SidebarCardView.sketch(record, isCover: isCover, isSelected: isSelected, size: view.bounds.size))
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        ticket.cancel()
        shownID = nil
        card.release()
    }
}

/// Un elemento de la colección. Entero es un botón: no tiene controles adentro, así que el dibujo alcanza siempre.
@MainActor final class SidebarCardView: CardSketchView {
    static let coverTextHeight: CGFloat = 38
    var onOpen: (() -> Void)?
    var menuProvider: (() -> NSMenu?)?
    var summary = ""
    private let highlight = CALayer()
    private var isSelected = false
    private var isCover = false
    private var isPressed = false { didSet { if oldValue != isPressed { updateHighlight() } } }
    var isHovered = false {
        didSet {
            guard oldValue != isHovered else { return }
            toolTip = isHovered ? summary : nil
            updateHighlight()
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        highlight.cornerRadius = 8
        highlight.cornerCurve = .continuous
        highlight.actions = ["bounds": NSNull(), "position": NSNull(), "backgroundColor": NSNull(), "borderWidth": NSNull()]
        highlight.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        layer?.insertSublayer(highlight, at: 0)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) not used") }

    func select(_ isSelected: Bool, isCover: Bool) {
        self.isSelected = isSelected
        self.isCover = isCover
        updateHighlight()
    }

    private func updateHighlight() {
        let marksRow = isSelected && !isCover
        let opacity = isPressed ? 0.16 : marksRow ? 0.10 : isHovered ? 0.07 : 0
        highlight.backgroundColor = NSColor.white.withAlphaComponent(opacity).cgColor
        highlight.borderWidth = marksRow ? 0.5 : 0
        highlight.frame = bounds
    }

    override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); updateHighlight() }

    func release() {
        clear()
        memoryKey = nil
        onOpen = nil
        menuProvider = nil
        summary = ""
        isHovered = false
        isPressed = false
    }

    // MARK: Dibujo

    static func artwork(isCover: Bool, width: CGFloat) -> CGRect {
        isCover ? CGRect(x: 0, y: 0, width: width, height: width) : CGRect(x: 9, y: 6, width: 34, height: 34)
    }

    static func sketch(_ card: BrowseCardRecord, isCover: Bool, isSelected: Bool, size: CGSize) -> CardSketch {
        let artwork = artwork(isCover: isCover, width: size.width)
        let accent = NSColor(AppTheme.accentHighlight)
        let title = TrackRowTextStyle(font: .systemFont(ofSize: isCover ? 12 : 13, weight: isSelected ? .semibold : .medium),
                                      tone: .custom(isSelected ? accent : .white))
        let detail = TrackRowTextStyle(font: .systemFont(ofSize: isCover ? 10.5 : 11), tone: .custom(.white.withAlphaComponent(0.75)))
        let subtitle = visibleSubtitle(card, isCover: isCover)
        let left = isCover ? 0 : artwork.maxX + 10
        let width = size.width - left - (isCover ? 0 : 9)
        let height = title.lineHeight + (subtitle == nil ? 0 : 3 + detail.lineHeight)
        let top = isCover ? artwork.maxY + 8 : ((size.height - height) / 2).rounded(.down)
        // El texto de una celda empieza dos puntos adentro de su marco.
        var elements: [TrackRowElement] = [
            .text(card.displayTitle, title, CGRect(x: left - 2, y: top, width: width + 4, height: title.lineHeight))
        ]
        if let subtitle {
            elements.append(.text(subtitle, detail, CGRect(x: left - 2, y: top + title.lineHeight + 3, width: width + 4, height: detail.lineHeight)))
        }
        let url = ImageURLHelper.optimizedThumbnailURL(from: card.thumbnail, targetPixelSize: isCover ? 256 : 96)
        if url == nil {
            let symbol = TrackRowSymbol(name: card.kind == "album" ? "opticaldisc" : "music.note.list", pointSize: isCover ? 24 : 14,
                                        weight: .regular, opacity: 1, fraction: 0.8)
            let side = artwork.width * 0.6
            elements.append(.symbol(symbol, CGRect(x: artwork.midX - side / 2, y: artwork.midY - side / 2, width: side, height: side)))
        }
        var sketch = CardSketch(artwork: artwork, radius: isCover ? 6 : 4, url: url, target: artwork.size, elements: elements,
                                label: [card.displayTitle, cleanSubtitle(card)].compactMap { $0 }.joined(separator: ", "))
        sketch.fillsArtwork = true
        sketch.border = isCover && isSelected ? .init(color: accent, width: 2) : .init(color: .white.withAlphaComponent(0.15), width: 0.5)
        return sketch
    }

    private static func cleanSubtitle(_ card: BrowseCardRecord) -> String? {
        guard let subtitle = card.subtitle, !subtitle.isEmpty else { return nil }
        return ProviderText.line(subtitle)
    }

    /// En cuadrícula no entran dueño y cantidad: queda la cantidad y el texto completo, en la ayuda (FIX-394).
    private static func visibleSubtitle(_ card: BrowseCardRecord, isCover: Bool) -> String? {
        guard isCover, let subtitle = card.subtitle else { return cleanSubtitle(card) }
        return songCount(in: subtitle).map { ProviderText.line($0) } ?? cleanSubtitle(card)
    }

    nonisolated static func songCount(in subtitle: String) -> String? {
        subtitle.components(separatedBy: "•").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { $0.range(of: #"^[\d.,]+\+?\s+(songs?|tracks?|canci(ón|ones))$"#, options: [.regularExpression, .caseInsensitive]) != nil }
    }

    static func summary(_ card: BrowseCardRecord) -> String {
        cleanSubtitle(card).map { "\(card.displayTitle) — \($0)" } ?? card.displayTitle
    }

    // MARK: Uso

    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event) } else { isPressed = true }
    }
    override func mouseDragged(with event: NSEvent) { isPressed = bounds.contains(convert(event.locationInWindow, from: nil)) }
    override func mouseUp(with event: NSEvent) {
        guard isPressed else { return }
        isPressed = false
        onOpen?()
    }
    override func rightMouseDown(with event: NSEvent) {
        if let menu = menuProvider?() { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }

    /// Con la navegación completa por teclado cada elemento es una parada, como cualquier botón.
    override var acceptsFirstResponder: Bool { NSApp.isFullKeyboardAccessEnabled }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill() }
    override func becomeFirstResponder() -> Bool { scrollToVisible(bounds); return super.becomeFirstResponder() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 || event.keyCode == 36 { onOpen?() } else { super.keyDown(with: event) }
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { sketch?.label }
    override func isAccessibilitySelected() -> Bool { isSelected }
    override func accessibilityPerformPress() -> Bool { onOpen?(); return onOpen != nil }
    override func accessibilityPerformShowMenu() -> Bool {
        guard let menu = menuProvider?() else { return false }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.height), in: self)
        return true
    }
}
