import AppKit
import SideBCore

final class NativeQueueTrackCellView: NSTableCellView, NativeTrackCellPresenting {
    private let indexLabel = NSTextField(labelWithString: "")
    private let playingIconView = NSImageView()
    private let artworkImageView = NSImageView()
    private let titleLabel = NativeTrackActionField(frame:.zero)
    private lazy var ratedMetadata = NativeRatedMetadata(field: subtitleLabel)
    private let subtitleLabel = NativeTrackActionField(frame:.zero)
    private let albumLabel = NSTextField(labelWithString: "")
    private let durationLabel = NSTextField(labelWithString: "")
    private let reorderHandleImageView = NSImageView()
    private let addToQueueButton = HomeFocusTrackingButton()
    private let jamMarker = JamRowMarkerView()

    private let likeButton = HomeFocusTrackingButton()
    private let dislikeButton = HomeFocusTrackingButton()

    private var currentVideoId: String?
    private var imageFetchTask: Task<Void, Never>?
    private var imageRequestID: UUID?
    private var boundTrack: SongItemRecord?
    private var includesAlbumInSubtitle = false
    private var isReorderable: Bool = false
    private var isLiked: Bool = false
    private var isCurrentTrack = false
    private var isPointerHovered = false
    private var isCreditFocused = false

    var onArtistDestination: ((String?,String)->Void)?
    var onLike: ((SongItemRecord) -> Void)?
    var onDislike: ((SongItemRecord) -> Void)?
    private var onAddToQueue: (() -> Void)?

    private var artworkWidthConstraint: NSLayoutConstraint?
    private var artworkHeightConstraint: NSLayoutConstraint?
    private var likeButtonWidthConstraint: NSLayoutConstraint?
    private var likeButtonHeightConstraint: NSLayoutConstraint?
    private var dislikeButtonWidthConstraint: NSLayoutConstraint?
    private var dislikeButtonHeightConstraint: NSLayoutConstraint?
    private var addToQueueWidthConstraint: NSLayoutConstraint?
    private var addToQueueHeightConstraint: NSLayoutConstraint?
    private var addToQueueCenterDurationConstraint: NSLayoutConstraint?
    private var addToQueueWidthDurationConstraint: NSLayoutConstraint?
    private var addToQueueHeightDurationConstraint: NSLayoutConstraint?
    private var dislikeToLikeConstraint: NSLayoutConstraint?
    private var addToQueueToLikeConstraint: NSLayoutConstraint?
    private var dislikeToAddToQueueConstraint: NSLayoutConstraint?
    private var showsAddToQueueBesideLike: Bool = false
    private var reorderHandleWidthConstraint: NSLayoutConstraint?
    private var reorderHandleHeightConstraint: NSLayoutConstraint?
    private var playingIconWidthConstraint: NSLayoutConstraint?
    private var playingIconHeightConstraint: NSLayoutConstraint?
    private var titleTrailingWithAlbum: NSLayoutConstraint?
    private var titleTrailingNoAlbum: NSLayoutConstraint?
    private var subtitleTrailingWithAlbum: NSLayoutConstraint?
    private var subtitleTrailingNoAlbum: NSLayoutConstraint?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        if showsAddToQueueBesideLike {
            showsAddToQueueBesideLike = false
            updateRecommendationConstraints()
        }
        imageFetchTask?.cancel()
        imageFetchTask = nil
        imageRequestID = nil
        currentVideoId = nil
        boundTrack = nil
        ratedMetadata.badge.rating = .unknown
        titleLabel.clearFeatured(); subtitleLabel.clearFeatured(); onArtistDestination = nil
        artworkImageView.image = nil
        jamMarker.apply(nil)
        isLiked = false
        isCurrentTrack = false
        isReorderable = false
        isPointerHovered = false
        isCreditFocused = false
        onLike = nil
        onDislike = nil
        onAddToQueue = nil
        addToQueueButton.isHidden = true
        likeButton.isHidden = true
        dislikeButton.isHidden = true
        likeButton.alphaValue = 0
        dislikeButton.alphaValue = 0
        reorderHandleImageView.isHidden = true
        durationLabel.isHidden = false
    }

    private func setupViews() {
        wantsLayer = true

        // 1. Índice / Icono
        indexLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        indexLabel.textColor = .secondaryLabelColor
        indexLabel.alignment = .right
        indexLabel.translatesAutoresizingMaskIntoConstraints = false
        indexLabel.setAccessibilityIdentifier("NativeQueueTrackIndex")
        addSubview(indexLabel)

        playingIconView.imageScaling = .scaleProportionallyDown
        playingIconView.contentTintColor = .white
        playingIconView.translatesAutoresizingMaskIntoConstraints = false
        playingIconView.isHidden = true
        addSubview(playingIconView)

        let playW = playingIconView.widthAnchor.constraint(equalToConstant: 14)
        let playH = playingIconView.heightAnchor.constraint(equalToConstant: 14)
        self.playingIconWidthConstraint = playW
        self.playingIconHeightConstraint = playH

        // 2. Artwork (Dinámico: 36x36, 40x40 o 48x48)
        artworkImageView.wantsLayer = true
        artworkImageView.layer?.cornerRadius = AppTheme.artworkThumbnailRadius
        artworkImageView.layer?.masksToBounds = true
        artworkImageView.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        artworkImageView.imageScaling = .scaleProportionallyUpOrDown
        artworkImageView.translatesAutoresizingMaskIntoConstraints = false
        artworkImageView.setAccessibilityIdentifier("NativeQueueTrackArtwork")
        artworkImageView.setAccessibilityLabel(L10n.text("detail.track.artwork"))
        addSubview(artworkImageView)
        // Jam rows only: who added the track. Rides the artwork corner, so rows never widen.
        jamMarker.translatesAutoresizingMaskIntoConstraints = false
        addSubview(jamMarker)

        // 3. Título y Subtítulo
        titleLabel.font = .systemFont(ofSize: 14, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.setAccessibilityIdentifier("NativeQueueTrackTitle")
        addSubview(titleLabel)

        subtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.maximumNumberOfLines = 1
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.setAccessibilityIdentifier("NativeQueueTrackCredits")
        ratedMetadata.translatesAutoresizingMaskIntoConstraints = false
        addSubview(ratedMetadata)

        // 4. Álbum (Columna separada opcional para vistas de Playlist/Álbum)
        albumLabel.font = .systemFont(ofSize: 12, weight: .regular)
        albumLabel.textColor = .secondaryLabelColor
        albumLabel.lineBreakMode = .byTruncatingTail
        albumLabel.maximumNumberOfLines = 1
        albumLabel.translatesAutoresizingMaskIntoConstraints = false
        albumLabel.setAccessibilityIdentifier("NativeQueueTrackAlbum")
        addSubview(albumLabel)

        // 5. Botones Interactivos Like & Dislike
        dislikeButton.bezelStyle = .regularSquare
        dislikeButton.isBordered = false
        dislikeButton.imagePosition = .imageOnly
        dislikeButton.imageScaling = .scaleProportionallyDown
        dislikeButton.image = NSImage(systemSymbolName: "hand.thumbsdown", accessibilityDescription: L10n.text("queue.track.dislikeRemove"))
        dislikeButton.contentTintColor = NSColor.white.withAlphaComponent(0.65)
        dislikeButton.alphaValue = 0.0
        dislikeButton.target = self
        dislikeButton.action = #selector(onDislikeClicked)
        dislikeButton.toolTip = L10n.text("queue.track.dislikeRemove")
        dislikeButton.setAccessibilityIdentifier("NativeQueueTrackDislike")
        dislikeButton.setAccessibilityLabel(L10n.text("queue.track.dislikeRemoveAX"))
        dislikeButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dislikeButton)

        let dislikeW = dislikeButton.widthAnchor.constraint(equalToConstant: 22)
        let dislikeH = dislikeButton.heightAnchor.constraint(equalToConstant: 22)
        self.dislikeButtonWidthConstraint = dislikeW
        self.dislikeButtonHeightConstraint = dislikeH

        likeButton.bezelStyle = .regularSquare
        likeButton.isBordered = false
        likeButton.imagePosition = .imageOnly
        likeButton.imageScaling = .scaleProportionallyDown
        likeButton.image = NSImage(systemSymbolName: "heart", accessibilityDescription: L10n.text("detail.track.like"))
        likeButton.contentTintColor = NSColor.white.withAlphaComponent(0.65)
        likeButton.alphaValue = 0.0
        likeButton.target = self
        likeButton.action = #selector(onLikeClicked)
        likeButton.toolTip = L10n.text("detail.track.like")
        likeButton.setAccessibilityIdentifier("NativeQueueTrackLike")
        likeButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(likeButton)
        for button in [likeButton, dislikeButton] {
            button.onFocusChanged = { [weak self] in
                Task { @MainActor [weak self] in
                    await Task.yield()
                    guard let self else { return }
                    self.updateCreditFocus(self.containsKeyboardFocus)
                }
            }
        }

        let likeW = likeButton.widthAnchor.constraint(equalToConstant: 22)
        let likeH = likeButton.heightAnchor.constraint(equalToConstant: 22)
        self.likeButtonWidthConstraint = likeW
        self.likeButtonHeightConstraint = likeH

        // 6. Duración y Grip Handle de Reordenamiento
        durationLabel.font = .systemFont(ofSize: 12, weight: .regular)
        durationLabel.textColor = .tertiaryLabelColor
        durationLabel.alignment = .center
        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        durationLabel.setAccessibilityIdentifier("NativeQueueTrackDuration")
        addSubview(durationLabel)

        reorderHandleImageView.imageScaling = .scaleProportionallyDown
        reorderHandleImageView.image = NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: L10n.text("detail.track.reorder"))
        reorderHandleImageView.contentTintColor = NSColor.white.withAlphaComponent(0.45)
        reorderHandleImageView.translatesAutoresizingMaskIntoConstraints = false
        reorderHandleImageView.isHidden = true
        reorderHandleImageView.setAccessibilityIdentifier("NativeQueueTrackReorderGrip")
        reorderHandleImageView.setAccessibilityLabel(L10n.text("queue.track.reorderSong"))
        addSubview(reorderHandleImageView)

        addToQueueButton.bezelStyle = .regularSquare
        addToQueueButton.isBordered = false
        addToQueueButton.imagePosition = .imageOnly
        addToQueueButton.imageScaling = .scaleProportionallyDown
        addToQueueButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        addToQueueButton.contentTintColor = NSColor.white.withAlphaComponent(0.65)
        addToQueueButton.target = self
        addToQueueButton.action = #selector(onAddToQueueClicked)
        addToQueueButton.translatesAutoresizingMaskIntoConstraints = false
        addToQueueButton.isHidden = true
        addToQueueButton.setAccessibilityIdentifier("NativeQueueTrackAddToQueue")
        addToQueueButton.onFocusChanged = { [weak self] in
            Task { @MainActor [weak self] in
                await Task.yield()
                guard let self else { return }
                self.updateCreditFocus(self.containsKeyboardFocus)
            }
        }
        addSubview(addToQueueButton)

        let addW = addToQueueButton.widthAnchor.constraint(equalToConstant: 22)
        let addH = addToQueueButton.heightAnchor.constraint(equalToConstant: 22)
        self.addToQueueWidthConstraint = addW
        self.addToQueueHeightConstraint = addH

        let addCenter = addToQueueButton.centerXAnchor.constraint(equalTo: durationLabel.centerXAnchor)
        let addWSlot = addToQueueButton.widthAnchor.constraint(equalTo: durationLabel.widthAnchor)
        let addHSlot = addToQueueButton.heightAnchor.constraint(equalToConstant: 28)
        let disToLike = dislikeButton.trailingAnchor.constraint(equalTo: likeButton.leadingAnchor, constant: -6)

        self.addToQueueCenterDurationConstraint = addCenter
        self.addToQueueWidthDurationConstraint = addWSlot
        self.addToQueueHeightDurationConstraint = addHSlot
        self.dislikeToLikeConstraint = disToLike

        // Sidebar recommendations read dislike, like, add: add sits in the duration slot, right of like.
        let addToLike = addToQueueButton.leadingAnchor.constraint(equalTo: likeButton.trailingAnchor, constant: 6)
        let disToAdd = dislikeButton.trailingAnchor.constraint(equalTo: addToQueueButton.leadingAnchor, constant: -6)

        self.addToQueueToLikeConstraint = addToLike
        self.dislikeToAddToQueueConstraint = disToAdd

        let reorderW = reorderHandleImageView.widthAnchor.constraint(equalToConstant: 18)
        let reorderH = reorderHandleImageView.heightAnchor.constraint(equalToConstant: 16)
        self.reorderHandleWidthConstraint = reorderW
        self.reorderHandleHeightConstraint = reorderH

        // Constraints de tamaño de artwork
        let artW = artworkImageView.widthAnchor.constraint(equalToConstant: 48)
        let artH = artworkImageView.heightAnchor.constraint(equalToConstant: 48)
        self.artworkWidthConstraint = artW
        self.artworkHeightConstraint = artH

        // Constraints condicionales para cuando hay columna de álbum separada vs compacta
        let tWithAlbum = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: albumLabel.leadingAnchor, constant: -14)
        let tNoAlbum = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: dislikeButton.leadingAnchor, constant: -12)
        let sWithAlbum = ratedMetadata.trailingAnchor.constraint(lessThanOrEqualTo: albumLabel.leadingAnchor, constant: -14)
        let sNoAlbum = ratedMetadata.trailingAnchor.constraint(lessThanOrEqualTo: dislikeButton.leadingAnchor, constant: -12)

        self.titleTrailingWithAlbum = tWithAlbum
        self.titleTrailingNoAlbum = tNoAlbum
        self.subtitleTrailingWithAlbum = sWithAlbum
        self.subtitleTrailingNoAlbum = sNoAlbum

        NSLayoutConstraint.activate([
            // Índice
            indexLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: NativeTrackIndexMetrics.leading),
            indexLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            indexLabel.widthAnchor.constraint(equalToConstant: NativeTrackIndexMetrics.width),

            playingIconView.centerXAnchor.constraint(equalTo: indexLabel.trailingAnchor, constant: -12),
            playingIconView.centerYAnchor.constraint(equalTo: indexLabel.centerYAnchor),
            playW,
            playH,

            // Artwork
            artworkImageView.leadingAnchor.constraint(equalTo: indexLabel.trailingAnchor, constant: 10),
            artworkImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            artW,
            artH,

            jamMarker.widthAnchor.constraint(equalToConstant: JamRowMarkerView.size),
            jamMarker.heightAnchor.constraint(equalToConstant: JamRowMarkerView.size),
            jamMarker.trailingAnchor.constraint(equalTo: artworkImageView.trailingAnchor, constant: 4),
            jamMarker.bottomAnchor.constraint(equalTo: artworkImageView.bottomAnchor, constant: 4),

            // Título
            titleLabel.leadingAnchor.constraint(equalTo: artworkImageView.trailingAnchor, constant: 12),
            titleLabel.bottomAnchor.constraint(equalTo: centerYAnchor, constant: -1.5),

            // Subtítulo (Artista • Álbum)
            ratedMetadata.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            ratedMetadata.topAnchor.constraint(equalTo: centerYAnchor, constant: 1.5),

            // Álbum separado (opcional)
            albumLabel.trailingAnchor.constraint(equalTo: dislikeButton.leadingAnchor, constant: -16),
            albumLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            albumLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 160),

            // Botón Dislike
            disToLike,
            dislikeButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            dislikeW,
            dislikeH,

            // Botón Like
            likeButton.trailingAnchor.constraint(equalTo: durationLabel.leadingAnchor, constant: -8),
            likeButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            likeW,
            likeH,

            // Duración
            durationLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            durationLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            durationLabel.widthAnchor.constraint(equalToConstant: 44),

            // Handle Reordenar (mismo centro que la duración)
            reorderHandleImageView.centerXAnchor.constraint(equalTo: durationLabel.centerXAnchor),
            reorderHandleImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            reorderW,
            reorderH,

            // Same trailing slot as duration/reorder; proposals never reserve extra width.
            addToQueueButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            addCenter,
            addWSlot,
            addHSlot,

            // Activación inicial sin álbum separado
            tNoAlbum,
            sNoAlbum
        ])
    }

    @objc private func onLikeClicked() {
        guard let track = boundTrack else { return }
        DispatchQueue.main.async { [weak self] in
            self?.onLike?(track)
        }
    }

    @objc private func onDislikeClicked() {
        guard let track = boundTrack else { return }
        DispatchQueue.main.async { [weak self] in
            self?.onDislike?(track)
        }
    }

    func updateHover(isHovered: Bool) {
        isPointerHovered = isHovered
        updateActionVisibility()
    }

    func setAddToQueueAction(_ action: (() -> Void)?) {
        onAddToQueue = action
        addToQueueButton.toolTip = L10n.text("menu.add_to_queue")
        addToQueueButton.setAccessibilityLabel(L10n.text("menu.add_to_queue"))
        updateActionVisibility()
    }

    @objc private func onAddToQueueClicked() {
        let action = onAddToQueue
        DispatchQueue.main.async { action?() }
    }

    func updateSelection(isSelected: Bool) {
        // Selection highlights belong to the table and do not reveal floating actions.
    }

    func updateCreditFocus(_ isFocused: Bool) {
        isCreditFocused = isFocused
        updateActionVisibility()
    }

    func refreshLocalization() {
        if let track = boundTrack {
            ratedMetadata.badge.rating = track.contentRating
            titleLabel.toolTip = track.title + "\n" + ContentRatingMetadata.label(track.contentRating)
            titleLabel.setAccessibilityHelp(track.contentRating == .unknown ? ContentRatingMetadata.label(.unknown) : nil)
        }
        if let track = boundTrack, track.artists.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let suffix = includesAlbumInSubtitle ? track.displayAlbum.map { " • \($0)" } ?? "" : ""
            subtitleLabel.configureFeatured(track:track,isTitle:false,suffix:suffix) { [weak self] id,name in self?.onArtistDestination?(id,name) }
            subtitleLabel.setAccessibilityLabel(subtitleLabel.stringValue)
        }
        let like = L10n.text(isLiked ? "detail.track.unlike" : "detail.track.like")
        let dislike = L10n.text("queue.track.dislikeRemove")
        likeButton.toolTip = like
        likeButton.setAccessibilityLabel(like)
        dislikeButton.toolTip = dislike
        dislikeButton.setAccessibilityLabel(L10n.text("queue.track.dislikeRemoveAX"))
        artworkImageView.setAccessibilityLabel(L10n.text("detail.track.artwork"))
        reorderHandleImageView.setAccessibilityLabel(L10n.text("queue.track.reorderSong"))
        reorderHandleImageView.toolTip = L10n.text("queue.track.reorderSong")
        addToQueueButton.toolTip = L10n.text("menu.add_to_queue")
        addToQueueButton.setAccessibilityLabel(L10n.text("menu.add_to_queue"))
    }

    var containsKeyboardFocus: Bool {
        var responder = window?.firstResponder
        while let current = responder {
            guard let view = current as? NSView else { return false }
            if view === self { return true }
            responder = view.superview
        }
        return false
    }

    private func updateActionVisibility() {
        let controlsAreActive = isPointerHovered || isCreditFocused || containsKeyboardFocus
        let offersAdd = onAddToQueue != nil
        if showsAddToQueueBesideLike {
            // The add button takes the duration slot while the row is active.
            durationLabel.isHidden = (isReorderable || offersAdd) && controlsAreActive
            reorderHandleImageView.isHidden = !(isReorderable && !offersAdd && controlsAreActive)
            addToQueueButton.isHidden = !(offersAdd && controlsAreActive)
            addToQueueButton.alphaValue = controlsAreActive ? 0.70 : 0
            likeButton.isHidden = false
            dislikeButton.isHidden = !controlsAreActive
            likeButton.alphaValue = 1
            dislikeButton.alphaValue = controlsAreActive ? 0.70 : 0
        } else {
            durationLabel.isHidden = (isReorderable || offersAdd) && controlsAreActive
            reorderHandleImageView.isHidden = !(isReorderable && !offersAdd && controlsAreActive)
            addToQueueButton.isHidden = !(offersAdd && controlsAreActive)
            addToQueueButton.alphaValue = 1.0
            likeButton.isHidden = false
            dislikeButton.isHidden = !controlsAreActive
            likeButton.alphaValue = 1
            dislikeButton.alphaValue = controlsAreActive ? 0.70 : 0
        }
    }

    /// Marks who put the track in a Jam queue; `nil` clears it. Reset by `configure`.
    func setJamMarker(_ marker: JamRowMarker?) {
        jamMarker.apply(marker)
    }

    func setPreviousAppearance(_ previous: Bool) {
        titleLabel.alphaValue = previous ? 0.65 : 1
        subtitleLabel.alphaValue = previous ? 0.75 : 1
        artworkImageView.alphaValue = previous ? 0.6 : 1
    }

    /// Sidebar recommendations sit on a chromatic surface instead of a dark table.
    func setSidebarRecommendationAppearance() {
        if !showsAddToQueueBesideLike {
            showsAddToQueueBesideLike = true
            updateRecommendationConstraints()
        }
        titleLabel.textColor = .white
        subtitleLabel.textColor = NSColor.white.withAlphaComponent(0.85)
        indexLabel.textColor = NSColor.white.withAlphaComponent(0.75)
        durationLabel.textColor = NSColor.white.withAlphaComponent(0.8)
        addToQueueButton.contentTintColor = NSColor.white.withAlphaComponent(0.65)
    }

    private func updateRecommendationConstraints() {
        if showsAddToQueueBesideLike {
            addToQueueCenterDurationConstraint?.isActive = false
            addToQueueWidthDurationConstraint?.isActive = false
            addToQueueHeightDurationConstraint?.isActive = false
            dislikeToAddToQueueConstraint?.isActive = false

            addToQueueWidthConstraint?.isActive = true
            addToQueueHeightConstraint?.isActive = true
            addToQueueToLikeConstraint?.isActive = true
            dislikeToLikeConstraint?.isActive = true
        } else {
            addToQueueToLikeConstraint?.isActive = false
            dislikeToAddToQueueConstraint?.isActive = false
            addToQueueWidthConstraint?.isActive = false
            addToQueueHeightConstraint?.isActive = false

            addToQueueCenterDurationConstraint?.isActive = true
            addToQueueWidthDurationConstraint?.isActive = true
            addToQueueHeightDurationConstraint?.isActive = true
            dislikeToLikeConstraint?.isActive = true
        }
    }

    func configure(
        track: SongItemRecord,
        index: Int,
        isCurrentTrack: Bool,
        isPlaying: Bool,
        isLiked: Bool,
        hideAlbum: Bool,
        showAlbumInSubtitle: Bool,
        isReorderable: Bool,
        rowHeight: CGFloat
    ) {
        if showsAddToQueueBesideLike {
            showsAddToQueueBesideLike = false
            updateRecommendationConstraints()
        }
        onAddToQueue = nil
        jamMarker.apply(nil)
        setPreviousAppearance(false)
        imageFetchTask?.cancel()
        imageFetchTask = nil
        imageRequestID = nil
        self.boundTrack = track
        includesAlbumInSubtitle = showAlbumInSubtitle
        self.currentVideoId = track.videoId
        self.isReorderable = isReorderable
        self.isLiked = isLiked
        self.isCurrentTrack = isCurrentTrack
        isPointerHovered = false
        isCreditFocused = containsKeyboardFocus

        let isCompact = rowHeight <= 48.0
        let isLarge = rowHeight >= 60.0

        let titleFontSize: CGFloat = isCompact ? 13.0 : (isLarge ? 14.0 : 13.5)
        let subtitleFontSize: CGFloat = isCompact ? 11.5 : (isLarge ? 12.0 : 12.0)

        // 1. Estado de reproducción e índice
        if isCurrentTrack {
            indexLabel.isHidden = true
            playingIconView.isHidden = false
            let symbolName = isPlaying ? "speaker.wave.3.fill" : "speaker.fill"
            let iconPtSize: CGFloat = isCompact ? 11.5 : 13.0
            let iconConfig = NSImage.SymbolConfiguration(pointSize: iconPtSize, weight: .semibold)
            playingIconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?.withSymbolConfiguration(iconConfig)
            titleLabel.textColor = .labelColor
            titleLabel.font = .systemFont(ofSize: titleFontSize, weight: .semibold)
        } else {
            indexLabel.isHidden = false
            playingIconView.isHidden = true
            indexLabel.stringValue = "\(index + 1)"
            indexLabel.font = .monospacedDigitSystemFont(ofSize: subtitleFontSize, weight: .regular)
            titleLabel.textColor = .labelColor
            titleLabel.font = .systemFont(ofSize: titleFontSize, weight: .medium)
        }

        // 2. Metadatos
        ratedMetadata.badge.rating = track.contentRating
        titleLabel.configureFeatured(track:track,isTitle:true) { [weak self] id,name in self?.onArtistDestination?(id,name) }

        let suffix = showAlbumInSubtitle ? track.displayAlbum.map { " • \($0)" } ?? "" : ""
        subtitleLabel.configureFeatured(track:track,isTitle:false,suffix:suffix) { [weak self] id,name in self?.onArtistDestination?(id,name) }
        subtitleLabel.setAccessibilityLabel(subtitleLabel.stringValue)
        subtitleLabel.font = .systemFont(ofSize: subtitleFontSize, weight: .regular)
        ratedMetadata.badge.fontSize = subtitleFontSize
        subtitleLabel.textColor = .secondaryLabelColor

        let usesSeparateAlbum = !hideAlbum && !showAlbumInSubtitle
        albumLabel.stringValue = usesSeparateAlbum ? (track.displayAlbum ?? "") : ""
        albumLabel.font = .systemFont(ofSize: subtitleFontSize, weight: .regular)
        albumLabel.isHidden = !usesSeparateAlbum

        if usesSeparateAlbum {
            titleTrailingNoAlbum?.isActive = false
            subtitleTrailingNoAlbum?.isActive = false
            titleTrailingWithAlbum?.isActive = true
            subtitleTrailingWithAlbum?.isActive = true
        } else {
            titleTrailingWithAlbum?.isActive = false
            subtitleTrailingWithAlbum?.isActive = false
            titleTrailingNoAlbum?.isActive = true
            subtitleTrailingNoAlbum?.isActive = true
        }

        updatePlaybackDuration(nil)
        durationLabel.font = .systemFont(ofSize: subtitleFontSize, weight: .regular)

        // 3. Botones Like & Dislike adaptativos
        let buttonSize: CGFloat = isCompact ? 18.0 : (isLarge ? 22.0 : 20.0)
        likeButtonWidthConstraint?.constant = buttonSize
        likeButtonHeightConstraint?.constant = buttonSize
        dislikeButtonWidthConstraint?.constant = buttonSize
        dislikeButtonHeightConstraint?.constant = buttonSize
        addToQueueWidthConstraint?.constant = buttonSize
        addToQueueHeightConstraint?.constant = buttonSize

        let buttonSymbolPtSize: CGFloat = isCompact ? 12.0 : (isLarge ? 14.0 : 13.0)
        let buttonSymbolConfig = NSImage.SymbolConfiguration(pointSize: buttonSymbolPtSize, weight: .regular)
        addToQueueButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?.withSymbolConfiguration(buttonSymbolConfig)

        let heartSymbol = isLiked ? "heart.fill" : "heart"
        likeButton.image = NSImage(systemSymbolName: heartSymbol, accessibilityDescription: L10n.text(isLiked ? "detail.track.unlike" : "detail.track.like"))?.withSymbolConfiguration(buttonSymbolConfig)
        likeButton.contentTintColor = isLiked ? .white : NSColor.white.withAlphaComponent(0.65)
        likeButton.setAccessibilityLabel(L10n.text(isLiked ? "detail.track.unlike" : "detail.track.like"))

        dislikeButton.image = NSImage(systemSymbolName: "hand.thumbsdown", accessibilityDescription: L10n.text("queue.track.dislikeRemove"))?.withSymbolConfiguration(buttonSymbolConfig)
        dislikeButton.contentTintColor = NSColor.white.withAlphaComponent(0.65)
        updateActionVisibility()

        // Handle de reordenar
        let handleW: CGFloat = isCompact ? 16.0 : 18.0
        let handleH: CGFloat = isCompact ? 14.0 : 16.0
        reorderHandleWidthConstraint?.constant = handleW
        reorderHandleHeightConstraint?.constant = handleH
        let handleConfig = NSImage.SymbolConfiguration(pointSize: isCompact ? 12.0 : 13.5, weight: .regular)
        reorderHandleImageView.image = NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: L10n.text("detail.track.reorder"))?.withSymbolConfiguration(handleConfig)
        reorderHandleImageView.isHidden = true

        // Icono de reproducción
        let playIconSize: CGFloat = isCompact ? 12.0 : 14.0
        playingIconWidthConstraint?.constant = playIconSize
        playingIconHeightConstraint?.constant = playIconSize

        // 4. Adaptación de tamaño de carátula según altura de fila
        let artSize: CGFloat = isLarge ? 48.0 : (isCompact ? 36.0 : 40.0)
        artworkWidthConstraint?.constant = artSize
        artworkHeightConstraint?.constant = artSize
        artworkImageView.layer?.cornerRadius = AppTheme.artworkThumbnailRadius

        // 5. Restablecer acciones después de actualizar el tamaño y estado.
        updateActionVisibility()

        // 6. Miniatura Desacoplada (0ms de impacto en SwiftUI)
        loadThumbnail(for: track, targetSize: CGSize(width: artSize, height: artSize))
    }

    /// Catalog cards can omit duration even after the player has resolved the stream.
    /// This is display-only; voting callbacks retain the original bound occurrence.
    func updatePlaybackDuration(_ duration: String?) {
        let catalogDuration = boundTrack?.duration?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let catalogDuration, !catalogDuration.isEmpty {
            durationLabel.stringValue = catalogDuration
        } else {
            durationLabel.stringValue = isCurrentTrack ? (duration ?? "—:—") : ""
        }
    }

    private func loadThumbnail(for track: SongItemRecord, targetSize: CGSize) {
        imageFetchTask?.cancel()
        imageFetchTask = nil
        let requestID = UUID()
        imageRequestID = requestID

        guard let thumbUrlString = track.thumbnail,
              let url = ImageURLHelper.optimizedThumbnailURL(from: thumbUrlString, targetPixelSize: Int(targetSize.width * 2))
        else {
            artworkImageView.image = nil
            return
        }

        // Fast-path en RAM: lectura sincrónica de memoria sin esperas ni tareas
        if let cached = ImageCache.shared.imageFromMemoryCache(for: url, targetSize: targetSize) {
            artworkImageView.image = cached
            imageRequestID = nil
            return
        }

        // Carga en segundo plano fuera de SwiftUI
        artworkImageView.image = nil
        let expectedVideoId = track.videoId
        imageFetchTask = Task(priority: .utility) { @MainActor [weak self] in
            let loaded = await ImageCache.shared.image(for: url, targetSize: targetSize)
            guard !Task.isCancelled else { return }
            guard let self,
                  self.currentVideoId == expectedVideoId,
                  self.imageRequestID == requestID else { return }
            self.artworkImageView.image = loaded
            self.imageRequestID = nil
            self.imageFetchTask = nil
        }
    }
}
