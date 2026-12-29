import AppKit
import SideBCore

/// Recyclable native artist shelf used by the playback sidebar renderer.
@MainActor
final class NativeSidebarArtistShelfCell: NSTableCellView, NSCollectionViewDataSource, NSCollectionViewDelegate {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("NativeSidebarArtistShelfCell")
    static let height: CGFloat = 140

    private let scrollView = SidebarArtistShelfScrollView()
    private let collectionView = ArtistShelfCollectionView()
    private let flowLayout = NSCollectionViewFlowLayout()
    private var cards: [BrowseCardRecord] = []
    private var onActivate: ((BrowseCardRecord) -> Void)?
    private var onMenu: ((BrowseCardRecord) -> NSMenu?)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)

        flowLayout.scrollDirection = .horizontal
        flowLayout.itemSize = NSSize(width: 92, height: Self.height)
        flowLayout.minimumLineSpacing = 12
        flowLayout.minimumInteritemSpacing = 0
        flowLayout.sectionInset = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)

        collectionView.collectionViewLayout = flowLayout
        collectionView.backgroundColors = [.clear]
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(NativeSidebarArtistShelfItem.self, forItemWithIdentifier: NativeSidebarArtistShelfItem.reuseIdentifier)
        collectionView.onActivateSelection = { [weak self] indexPath in self?.activate(indexPath) }

        scrollView.documentView = collectionView
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.horizontalScroller = nil
        scrollView.autohidesScrollers = true
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .none
        addSubview(scrollView)

        collectionView.setAccessibilityLabel(L10n.text("fullscreen.fansAlsoLike"))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }

    override func layout() {
        super.layout()
        scrollView.frame = bounds
        let contentWidth = CGFloat(cards.count) * 104 + 20
        collectionView.frame = NSRect(x: 0, y: 0, width: max(scrollView.contentView.bounds.width, contentWidth), height: Self.height)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onActivate = nil
        onMenu = nil
        for indexPath in collectionView.indexPathsForVisibleItems() {
            (collectionView.item(at: indexPath) as? NativeSidebarArtistShelfItem)?.prepareForReuse()
        }
        cards = []
        collectionView.reloadData()
    }

    func configure(
        cards: [BrowseCardRecord],
        onActivate: @escaping (BrowseCardRecord) -> Void,
        onMenu: @escaping (BrowseCardRecord) -> NSMenu?
    ) {
        self.onActivate = onActivate
        self.onMenu = onMenu
        guard self.cards != cards else {
            refreshVisibleItems()
            return
        }
        self.cards = cards
        collectionView.reloadData()
        needsLayout = true
    }

    func numberOfSections(in collectionView: NSCollectionView) -> Int { 1 }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        cards.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: NativeSidebarArtistShelfItem.reuseIdentifier, for: indexPath) as! NativeSidebarArtistShelfItem
        hydrate(item, at: indexPath)
        return item
    }

    private func hydrate(_ item: NativeSidebarArtistShelfItem, at indexPath: IndexPath) {
        guard cards.indices.contains(indexPath.item) else { item.prepareForReuse(); return }
        item.hydrate(id: cards[indexPath.item].id, artwork: CGRect(x: 10, y: 4, width: 72, height: 72), radius: 36) { [weak self, weak item] _ in
            guard let self, let item else { return }
            self.configure(item, at: indexPath)
        }
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        guard let indexPath = indexPaths.first,
              NSApp.currentEvent?.type == .leftMouseDown || NSApp.currentEvent?.type == .leftMouseUp else { return }
        activate(indexPath)
    }

    func collectionView(_ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem, forRepresentedObjectAt indexPath: IndexPath) {
        item.prepareForReuse()
    }

    private func activate(_ indexPath: IndexPath) {
        guard cards.indices.contains(indexPath.item) else { return }
        onActivate?(cards[indexPath.item])
    }

    private func configure(_ item: NativeSidebarArtistShelfItem, at indexPath: IndexPath) {
        guard cards.indices.contains(indexPath.item) else { item.prepareForReuse(); return }
        let card = cards[indexPath.item]
        item.content.configure(card: card, menu: { [weak self] in self?.onMenu?(card) },
                       activate: { [weak self] in self?.onActivate?(card) })
    }

    private func refreshVisibleItems() {
        for indexPath in collectionView.indexPathsForVisibleItems() {
            guard let item = collectionView.item(at: indexPath) as? NativeSidebarArtistShelfItem, !item.isWaiting else { continue }
            configure(item, at: indexPath)
        }
    }
}

@MainActor
private final class NativeSidebarArtistShelfItem: HydratedCollectionItem<SidebarArtistCardView> {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("NativeSidebarArtistShelfItem")
    override func prepareForReuse() { super.prepareForReuse(); loaded?.clear() }
}

@MainActor
private final class SidebarArtistCardView: NSView {
    var makeMenu: (() -> NSMenu?)?
    var activate: (() -> Void)?
    private let artwork = NSImageView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private var imageTask: Task<Void, Never>?
    private var requestIdentity: UUID?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        addSubview(artwork)
        addSubview(titleLabel)

        artwork.translatesAutoresizingMaskIntoConstraints = false
        artwork.imageScaling = .scaleProportionallyUpOrDown
        artwork.wantsLayer = true
        artwork.layer?.cornerRadius = 36
        artwork.layer?.masksToBounds = true
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail

        NSLayoutConstraint.activate([
            artwork.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            artwork.centerXAnchor.constraint(equalTo: centerXAnchor),
            artwork.widthAnchor.constraint(equalToConstant: 72),
            artwork.heightAnchor.constraint(equalToConstant: 72),
            titleLabel.topAnchor.constraint(equalTo: artwork.bottomAnchor, constant: 6),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            titleLabel.heightAnchor.constraint(lessThanOrEqualToConstant: 36)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) no se usa") }

    func clear() {
        imageTask?.cancel()
        imageTask = nil
        requestIdentity = nil
        artwork.image = nil
        titleLabel.stringValue = ""
        makeMenu = nil
        activate = nil
        setAccessibilityLabel(nil)
    }

    func configure(card: BrowseCardRecord, menu: @escaping () -> NSMenu?, activate: @escaping () -> Void) {
        clear()
        titleLabel.stringValue = card.title
        setAccessibilityLabel(card.title)
        makeMenu = menu
        self.activate = activate

        guard let thumbnail = card.thumbnail,
              let url = ImageURLHelper.optimizedThumbnailURL(from: thumbnail, targetPixelSize: 144) else { return }
        let targetSize = CGSize(width: 72, height: 72)
        if let cached = ImageCache.shared.imageFromMemoryCache(for: url, targetSize: targetSize) {
            artwork.image = cached
            return
        }

        let identity = UUID()
        requestIdentity = identity
        imageTask = Task { @MainActor [weak self] in
            let image = await ImageCache.shared.image(for: url, targetSize: targetSize)
            guard !Task.isCancelled, let self, self.requestIdentity == identity else { return }
            self.artwork.image = image
            self.imageTask = nil
        }
    }
    override func menu(for event: NSEvent) -> NSMenu? { makeMenu?() }
    override func accessibilityPerformPress() -> Bool { activate?(); return activate != nil }
}

final class SidebarArtistShelfScrollView: RailScrollView {}

@MainActor
private final class ArtistShelfCollectionView: NSCollectionView {
    var onActivateSelection: ((IndexPath) -> Void)?
    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 49 {
            if let selected = selectionIndexPaths.first { onActivateSelection?(selected) }
            return
        }
        super.keyDown(with: event)
    }
}
