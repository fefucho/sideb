import AppKit
import SideBCore

enum CollectionTrackMetrics {
    static let rowHeight: CGFloat = 58
    static let artworkSize: CGFloat = 44
    static let playButtonSize: CGFloat = 32
    static let actionButtonSize: CGFloat = 28
    /// Ancho que necesita la etiqueta del número de fila para cuatro cifras. `NSTextField` recorta con «…» en cuanto el
    /// texto más su margen interno no entra, así que la columna se mide con cifras de ancho fijo y no por la primera fila.
    static let indexWidth: CGFloat = 40
    static let indexFont = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .regular)
}

/// Columna del número en las filas compactas (me gusta, listas, cola y Jam). Termina en x = 40, donde siempre empezó el
/// hueco de la carátula, y deja lugar para cuatro cifras.
enum NativeTrackIndexMetrics {
    static let leading: CGFloat = 2
    static let width: CGFloat = 38
}

/// A single geometry contract for detail rows and playlist column labels.
struct CollectionTrackColumnLayout: Equatable {
    let index: CGRect
    let artwork: CGRect
    let song: CGRect
    let artist: CGRect
    let album: CGRect
    let plays: CGRect
    let duration: CGRect
    let like: CGRect
    let menu: CGRect

    static func make(width: CGFloat, height: CGFloat, showsAlbum: Bool) -> Self {
        let inset: CGFloat = 24
        let actionSize = CollectionTrackMetrics.actionButtonSize
        let menu = CGRect(x: width - inset - actionSize, y: (height - actionSize) / 2,
                          width: actionSize, height: actionSize)
        let like = CGRect(x: menu.minX - 8 - actionSize, y: menu.minY, width: actionSize, height: actionSize)
        let duration = CGRect(x: like.minX - 16 - 72, y: (height - 20) / 2, width: 72, height: 20)
        // El número se alinea a la derecha contra la carátula y crece hacia la izquierda dentro del margen de la fila.
        let indexTrailing = inset + 20
        let index = CGRect(x: indexTrailing - CollectionTrackMetrics.indexWidth, y: (height - 20) / 2,
                           width: CollectionTrackMetrics.indexWidth, height: 20)
        let artworkSize = CollectionTrackMetrics.artworkSize
        let artwork = CGRect(x: index.maxX + 12, y: (height - artworkSize) / 2,
                             width: artworkSize, height: artworkSize)
        // Album rows reserve a play-count column left of the duration; playlists have none.
        let playsWidth: CGFloat = showsAlbum ? 0 : 68
        let plays = CGRect(x: duration.minX - (showsAlbum ? 0 : 8) - playsWidth, y: duration.minY,
                           width: playsWidth, height: duration.height)
        let start = artwork.maxX + 14
        let space = max(0, plays.minX - 14 - start)
        let gap: CGFloat = showsAlbum ? 12 : 14
        let available = max(0, space - gap * (showsAlbum ? 2 : 1))
        // Columnas en medios puntos: así el texto cae en píxeles enteros y no sale borroso.
        let songWidth = (available * (showsAlbum ? 0.47 : 0.64) * 2).rounded(.down) / 2
        let artistWidth = (available * (showsAlbum ? 0.26 : 0.36) * 2).rounded(.down) / 2
        let song = CGRect(x: start, y: (height - 26) / 2, width: songWidth, height: 26)
        let artist = CGRect(x: song.maxX + gap, y: (height - 24) / 2, width: artistWidth, height: 24)
        let album = CGRect(x: artist.maxX + gap, y: artist.minY,
                           width: showsAlbum ? available - songWidth - artistWidth : 0, height: 24)
        return Self(index: index, artwork: artwork, song: song, artist: artist, album: album,
                    plays: plays, duration: duration, like: like, menu: menu)
    }
}

final class NativeCollectionColumnsCellView: NSTableCellView {
    private let labels = (0..<4).map { _ in NSTextField(labelWithString: "") }
    override init(frame: NSRect) {
        super.init(frame: frame)
        for label in labels {
            label.font = .systemFont(ofSize: 13.5, weight: .semibold)
            label.textColor = .secondaryLabelColor
            label.lineBreakMode = .byTruncatingTail
            addSubview(label)
        }
        updateLocalization()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func updateLocalization() {
        labels[0].stringValue = L10n.text("detail.track.song")
        labels[1].stringValue = L10n.text("detail.track.artist")
        labels[2].stringValue = L10n.text("detail.track.album")
        labels[3].stringValue = L10n.text("detail.track.duration")
        setAccessibilityLabel(L10n.text("detail.track.columnsAX"))
    }
    override func layout() {
        super.layout()
        let geometry = CollectionTrackColumnLayout.make(width: bounds.width, height: bounds.height, showsAlbum: true)
        let songStart = geometry.artwork.minX
        labels[0].frame = CGRect(x: songStart, y: geometry.artist.minY, width: geometry.song.maxX - songStart, height: 24)
        labels[1].frame = geometry.artist
        labels[2].frame = geometry.album
        labels[3].frame = geometry.duration
        labels[3].alignment = .right
    }
}

/// Shared album/playlist row; capabilities decide whether the album column is present.
final class NativeCollectionTrackCellView: NSTableCellView, NativeTrackCellPresenting {
    private let showsAlbum: Bool
    private let indexLabel = NSTextField(labelWithString: "")
    private let playingIcon = NSImageView()
    let artwork = NativeTrackActionImageView(frame: .zero)
    let title = NativeTrackActionField(frame: .zero)
    private lazy var ratedMetadata = NativeRatedMetadata(field: artist, fontSize: 13.5)
    let artist = NativeTrackCreditField(frame: .zero)
    let album = NativeTrackCreditField(frame: .zero)
    private let duration = NSTextField(labelWithString: "")
    private let plays = NSTextField(labelWithString: "")
    private let playButton = HomeFocusTrackingButton()
    private let likeButton = HomeFocusTrackingButton()
    private let menuButton = HomeFocusTrackingButton()
    private let grip = NSImageView()
    private var track: SongItemRecord?
    private var hovered = false
    private var focused = false
    private var reorderable = false
    private var currentIsLiked = false
    private var requestID = UUID()
    private var imageTask: Task<Void, Never>?
    var onPlay: (() -> Void)?
    var onLike: ((SongItemRecord) -> Void)?
    var onMenu: ((NSButton) -> Void)?
    var onArtist: ((SongItemRecord) -> Void)?
    var onArtistDestination: ((String?,String)->Void)?
    var onAlbum: ((SongItemRecord) -> Void)?
    var onSelectionMouseDown: ((NSEvent) -> Void)?
    var onCreditFocusChanged: ((Bool) -> Void)?

    init(showsAlbum: Bool) {
        self.showsAlbum = showsAlbum
        super.init(frame: .zero)
        wantsLayer = true
        for (view, identifier) in [(indexLabel, "Index"), (playingIcon, "Playing"), (artwork, "Artwork"),
                                   (title, "Song"), (ratedMetadata, "Artist"), (album, "Album"),
                                   (duration, "Duration"), (plays, "Plays"), (playButton, "Play"), (likeButton, "Like"),
                                   (menuButton, "Menu"), (grip, "Grip")] as [(NSView, String)] {
            view.setAccessibilityIdentifier("CollectionTrack\(identifier)")
            addSubview(view)
        }
        for field in [indexLabel, title, artist, album, duration, plays] {
            field.isEditable = false; field.isSelectable = false
            field.isBezeled = false; field.drawsBackground = false
            field.maximumNumberOfLines = 1; field.lineBreakMode = .byTruncatingTail
            field.font = .systemFont(ofSize: 13.5)
            field.textColor = .secondaryLabelColor
        }
        title.textColor = .labelColor
        title.font = .systemFont(ofSize: 15.5, weight: .medium)
        duration.alignment = .right
        plays.alignment = .right
        plays.font = .monospacedDigitSystemFont(ofSize: 13.5, weight: .regular)
        plays.textColor = .secondaryLabelColor
        indexLabel.alignment = .right
        indexLabel.font = CollectionTrackMetrics.indexFont
        artwork.wantsLayer = true
        artwork.layer?.cornerRadius = AppTheme.artworkThumbnailRadius
        artwork.layer?.masksToBounds = true
        artwork.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        artwork.imageScaling = .scaleProportionallyUpOrDown
        artwork.onActivate = { [weak self] in self?.onPlay?() }
        title.onActivate = { [weak self] in self?.onPlay?() }
        for view in [title, artist, album] {
            view.onSelectionMouseDown = { [weak self] in self?.onSelectionMouseDown?($0) }
        }
        artwork.onSelectionMouseDown = { [weak self] in self?.onSelectionMouseDown?($0) }
        for field in [artist, album] {
            field.showsHoverHighlight = true
            field.onFocusChanged = { [weak self] value in
                self?.updateCreditFocus(value)
                self?.onCreditFocusChanged?(value)
            }
        }
        for button in [playButton, likeButton, menuButton] {
            button.bezelStyle = .regularSquare; button.isBordered = false
            button.imagePosition = .imageOnly; button.imageScaling = .scaleProportionallyDown
            button.contentTintColor = .white
            button.target = self
            button.onFocusChanged = { [weak self] in
                Task { @MainActor [weak self] in
                    await Task.yield()
                    guard let self else { return }
                    self.updateCreditFocus(self.containsKeyboardFocus)
                }
            }
        }
        playButton.image = NSImage(systemSymbolName: "play.fill", accessibilityDescription: L10n.text("detail.track.play"))?
            .withSymbolConfiguration(.init(pointSize: 15.5, weight: .semibold))
        playButton.wantsLayer = true
        playButton.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.58).cgColor
        playButton.layer?.cornerRadius = 8
        playButton.action = #selector(playClicked)
        menuButton.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: L10n.text("common.moreOptions"))?
            .withSymbolConfiguration(.init(pointSize: 15.5, weight: .semibold))
        menuButton.action = #selector(menuClicked)
        menuButton.setAccessibilityLabel(L10n.text("detail.track.moreOptionsForSong"))
        likeButton.action = #selector(likeClicked)
        grip.image = NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: L10n.text("detail.track.reorder"))?
            .withSymbolConfiguration(.init(pointSize: 15.5, weight: .regular))
        grip.contentTintColor = NSColor.white.withAlphaComponent(0.45)
        playingIcon.contentTintColor = .white
        album.isHidden = !showsAlbum
        updateControls()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let g = CollectionTrackColumnLayout.make(width: bounds.width, height: bounds.height, showsAlbum: showsAlbum)
        indexLabel.frame = g.index
        playingIcon.frame = CGRect(x: g.index.maxX - 18, y: g.index.midY - 8, width: 16, height: 16)
        artwork.frame = g.artwork; title.frame = g.song; ratedMetadata.frame = g.artist; album.frame = g.album
        duration.frame = g.duration; plays.frame = g.plays; likeButton.frame = g.like; menuButton.frame = g.menu
        let playSize = CollectionTrackMetrics.playButtonSize
        playButton.frame = CGRect(x: g.artwork.midX - playSize / 2, y: g.artwork.midY - playSize / 2,
                                  width: playSize, height: playSize)
        grip.frame = CGRect(x: g.duration.midX - 8, y: g.duration.midY - 8, width: 16, height: 16)
    }
    func configure(track: SongItemRecord, index: Int, isCurrentTrack: Bool, isPlaying: Bool,
                   isLiked: Bool, hideAlbum: Bool, showAlbumInSubtitle: Bool, isReorderable: Bool, rowHeight: CGFloat) {
        self.track = track
        currentIsLiked = isLiked
        reorderable = isReorderable
        indexLabel.stringValue = "\(index + 1)"
        indexLabel.isHidden = isCurrentTrack; playingIcon.isHidden = !isCurrentTrack
        playingIcon.image = NSImage(systemSymbolName: isPlaying ? "speaker.wave.3.fill" : "speaker.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 15.5, weight: .semibold))
        ratedMetadata.badge.rating = track.contentRating
        title.stringValue = track.title
        title.font = .systemFont(ofSize: 15.5, weight: isCurrentTrack ? .semibold : .medium)
        artist.configureLink(label: track.displayArtist, destinationExists: track.artistId != nil || track.artistRuns.contains { $0.id != nil }) { [weak self] in
            guard let self, let track = self.track else { return }; self.onArtist?(track)
        } fallback: { [weak self] in self?.onPlay?() }
        album.configureLink(label: track.displayAlbum ?? "", destinationExists: track.albumId != nil) { [weak self] in
            guard let self, let track = self.track else { return }; self.onAlbum?(track)
        } fallback: { [weak self] in self?.onPlay?() }
        title.configureFeatured(track:track,isTitle:true) { [weak self] id,name in self?.onArtistDestination?(id,name) }
        artist.configureFeatured(track:track,isTitle:false) { [weak self] id,name in self?.onArtistDestination?(id,name) }
        album.isHidden = !showsAlbum
        duration.stringValue = track.duration ?? "—"
        let playsText = showsAlbum ? nil : PlayCountFormatter.display(track.playCount)
        plays.stringValue = playsText ?? ""
        plays.isHidden = playsText == nil
        plays.setAccessibilityLabel(playsText.map { L10n.text("detail.track.playsAX", args: [$0]) })
        likeButton.image = NSImage(systemSymbolName: isLiked ? "heart.fill" : "heart", accessibilityDescription: L10n.text(isLiked ? "detail.track.unlike" : "detail.track.like"))?
            .withSymbolConfiguration(.init(pointSize: 15.5, weight: .regular))
        likeButton.contentTintColor = isLiked ? .white : NSColor.white.withAlphaComponent(0.65)
        likeButton.setAccessibilityLabel(L10n.text(isLiked ? "detail.track.unlike" : "detail.track.like"))
        updateControls(); needsLayout = true
        loadArtwork(track)
    }
    func refreshLocalization() {
        if let track {
            ratedMetadata.badge.rating = track.contentRating
            title.toolTip = track.title + "\n" + ContentRatingMetadata.label(track.contentRating)
            title.setAccessibilityHelp(track.contentRating == .unknown ? ContentRatingMetadata.label(.unknown) : nil)
        }
        if let track, track.artists.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            artist.stringValue = track.displayArtist
            artist.setAccessibilityLabel(track.displayArtist)
        }
        let play = L10n.text("detail.track.play")
        let reorder = L10n.text("detail.track.reorder")
        let like = L10n.text(currentIsLiked ? "detail.track.unlike" : "detail.track.like")
        artwork.setAccessibilityLabel(L10n.text("detail.track.artwork"))
        playButton.setAccessibilityLabel(play)
        playButton.toolTip = play
        menuButton.setAccessibilityLabel(L10n.text("detail.track.moreOptionsForSong"))
        menuButton.toolTip = L10n.text("detail.track.moreOptionsForSong")
        likeButton.setAccessibilityLabel(like)
        likeButton.toolTip = like
        grip.setAccessibilityLabel(reorder)
        grip.toolTip = reorder
    }
    func updateHover(isHovered: Bool) { hovered = isHovered; updateControls() }
    func updateSelection(isSelected: Bool) { }
    func updateCreditFocus(_ isFocused: Bool) { focused = isFocused; updateControls() }
    var containsKeyboardFocus: Bool {
        var view = window?.firstResponder as? NSView
        while let current = view {
            if current === self { return true }
            view = current.superview
        }
        return false
    }
    private func updateControls() {
        playButton.isHidden = !(hovered || focused)
        grip.isHidden = !(reorderable && (hovered || focused))
        duration.isHidden = !grip.isHidden
    }
    @objc private func playClicked() { onPlay?() }
    @objc private func menuClicked() { onMenu?(menuButton) }
    @objc private func likeClicked() {
        guard let track, let action = onLike else { return }
        DispatchQueue.main.async { action(track) }
    }
    override func prepareForReuse() {
        super.prepareForReuse()
        imageTask?.cancel(); imageTask = nil; requestID = UUID(); track = nil
        artwork.image = nil; hovered = false; focused = false; reorderable = false
        ratedMetadata.badge.rating = .unknown
        title.clearFeatured(); artist.clearFeatured()
        onPlay = nil; onLike = nil; onMenu = nil; onArtist = nil; onArtistDestination = nil; onAlbum = nil
        onSelectionMouseDown = nil; onCreditFocusChanged = nil
        updateControls()
    }
    private func loadArtwork(_ track: SongItemRecord) {
        imageTask?.cancel(); imageTask = nil; requestID = UUID()
        guard let source = track.thumbnail,
              let url = ImageURLHelper.optimizedThumbnailURL(from: source, targetPixelSize: 88) else { artwork.image = nil; return }
        let size = CGSize(width: CollectionTrackMetrics.artworkSize, height: CollectionTrackMetrics.artworkSize)
        if let cached = ImageCache.shared.imageFromMemoryCache(for: url, targetSize: size) { artwork.image = cached; return }
        artwork.image = nil
        let request = requestID
        imageTask = Task { @MainActor [weak self] in
            let image = await ImageCache.shared.image(for: url, targetSize: size)
            guard !Task.isCancelled, let self, self.requestID == request else { return }
            self.artwork.image = image; self.imageTask = nil
        }
    }
}
