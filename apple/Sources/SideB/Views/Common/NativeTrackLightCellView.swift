import AppKit
import SideBCore

/// What a track row looks like, without the controls that make it interactive.
struct TrackRowAppearance: Equatable {
    /// `nil` while the song has not been loaded: the row keeps its place and shows neutral bars.
    var track: SongItemRecord?
    var index: Int
    var isCurrentTrack = false
    var isPlaying = false
    var isLiked = false
    var hideAlbum = false
    var showAlbumInSubtitle = false
    var rowHeight: CGFloat = 52
}

/// The pieces of a row, placed exactly where the interactive cell puts them.
enum TrackRowElement: Equatable {
    /// Text over a picture: one line, with its own colours, and a shadow so it stays readable.
    struct Overlay: Equatable {
        var string: NSAttributedString
        var frame: CGRect
        /// Width of the right edge that fades out instead of ending in an ellipsis.
        var fade: CGFloat = 0
        var hasShadow = false
    }

    case text(String, TrackRowTextStyle, CGRect)
    case overlay(Overlay)
    case disc(NSColor, CGRect)
    case symbol(TrackRowSymbol, CGRect)
    case badge(ContentRating, CGRect)
    case bar(CGRect)

    var frame: CGRect {
        switch self {
        case .text(_, _, let frame), .symbol(_, let frame), .badge(_, let frame), .bar(let frame), .disc(_, let frame): frame
        case .overlay(let overlay): overlay.frame
        }
    }

    /// `scale`: pixels per point of the bitmap being drawn. Without it, the ones of the view's window.
    @MainActor static func draw(_ elements: [Self], in view: NSView, scale: CGFloat? = nil) {
        func aligned(_ frame: CGRect) -> CGRect {
            guard let scale else { return view.backingAlignedRect(frame, options: .alignAllEdgesNearest) }
            func pixel(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
            let x = pixel(frame.minX), y = pixel(frame.minY)
            return CGRect(x: x, y: y, width: pixel(frame.maxX) - x, height: pixel(frame.maxY) - y)
        }
        for element in elements {
            switch element {
            case .text(let text, let style, let frame):
                TrackRowText.draw(text, style: style, in: aligned(frame), view: view)
            case .overlay(var overlay):
                overlay.frame = aligned(overlay.frame)
                TrackRowText.draw(overlay, scale: scale ?? view.window?.backingScaleFactor ?? 2, view: view)
            case .disc(let color, let frame):
                color.setFill()
                NSBezierPath(ovalIn: frame).fill()
            case .symbol(let symbol, let frame):
                guard let image = symbol.image else { continue }
                // A button draws its icon at its own size; an image view shrinks it to fit.
                let fit = min(1, frame.width / image.size.width, frame.height / image.size.height)
                let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
                let target = CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height)
                image.draw(in: aligned(target), from: .zero,
                           operation: .sourceOver, fraction: symbol.fraction, respectFlipped: true, hints: nil)
            case .badge(let rating, let frame):
                NativeContentRatingBadge.draw(rating, in: aligned(frame))
            case .bar(let frame):
                NSColor.white.withAlphaComponent(0.09).setFill()
                NSBezierPath(roundedRect: frame, xRadius: 3, yRadius: 3).fill()
            }
        }
    }
}

struct TrackRowTextStyle: Hashable {
    enum Tone: Hashable { case primary, secondary, tertiary, custom(NSColor) }
    var font: NSFont
    var tone: Tone = .secondary
    var alignment: NSTextAlignment = .left
    /// Several lines wrap, and the last one gets the ellipsis.
    var wraps = false
    /// Cut at the edge instead of an ellipsis.
    var clips = false

    @MainActor private static var heights: [NSFont: CGFloat] = [:]

    /// Height an `NSTextField` with this font asks for.
    @MainActor var lineHeight: CGFloat {
        if let known = Self.heights[font] { return known }
        let cell = NSTextFieldCell(textCell: "Ág")
        cell.font = font
        let height = cell.cellSize.height
        Self.heights[font] = height
        return height
    }

    var color: NSColor {
        switch tone {
        case .primary: .labelColor
        case .secondary: .secondaryLabelColor
        case .tertiary: .tertiaryLabelColor
        case .custom(let color): color
        }
    }
}

struct TrackRowSymbol: Hashable {
    let name: String
    let pointSize: CGFloat
    let weight: NSFont.Weight
    let opacity: CGFloat
    var tint: NSColor = .white
    /// Applied when drawing. A palette colour with alpha is applied twice, once per layer of the symbol.
    var fraction: CGFloat = 1

    @MainActor private static var images: [Self: NSImage] = [:]

    /// Rows repeat the same handful of icons, so each one is rendered once.
    @MainActor var image: NSImage? {
        if let known = Self.images[self] { return known }
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(.init(paletteColors: [opacity < 1 ? tint.withAlphaComponent(opacity) : tint]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return nil }
        Self.images[self] = image
        return image
    }
}

/// Geometry and texts per presentation. The interactive cells own the design; this mirrors it and
/// `TrackRowLightCellTests` compares both, pixel by pixel.
@MainActor
enum TrackRowLayout {
    struct Artwork: Equatable {
        let frame: CGRect
        let pixels: Int
    }

    static func supports(_ presentation: TrackTablePresentation) -> Bool { presentation != .queue }

    static func artwork(_ presentation: TrackTablePresentation, rowHeight: CGFloat, size: CGSize) -> Artwork {
        switch presentation {
        case .collectionAlbum, .collectionPlaylist:
            let layout = CollectionTrackColumnLayout.make(width: size.width, height: size.height,
                                                          showsAlbum: presentation == .collectionPlaylist)
            return Artwork(frame: layout.artwork, pixels: 88)
        case .standard, .queue:
            let side: CGFloat = rowHeight >= 60 ? 48 : (rowHeight <= 48 ? 36 : 40)
            let x = NativeTrackIndexMetrics.leading + NativeTrackIndexMetrics.width + 10
            return Artwork(frame: CGRect(x: x, y: (size.height - side) / 2, width: side, height: side),
                           pixels: Int(side * 2))
        }
    }

    static func elements(_ row: TrackRowAppearance, presentation: TrackTablePresentation, size: CGSize) -> [TrackRowElement] {
        switch presentation {
        case .collectionAlbum: collection(row, size: size, showsAlbum: false)
        case .collectionPlaylist: collection(row, size: size, showsAlbum: true)
        case .standard, .queue: standard(row, size: size)
        }
    }

    // MARK: Album and playlist pages

    private static let collectionTitle = TrackRowTextStyle(font: .systemFont(ofSize: 15.5, weight: .medium), tone: .primary)
    private static let collectionCurrentTitle = TrackRowTextStyle(font: .systemFont(ofSize: 15.5, weight: .semibold), tone: .primary)
    private static let collectionText = TrackRowTextStyle(font: .systemFont(ofSize: 13.5))
    private static let collectionDuration = TrackRowTextStyle(font: .systemFont(ofSize: 13.5), alignment: .right)
    private static let collectionPlays = TrackRowTextStyle(font: .monospacedDigitSystemFont(ofSize: 13.5, weight: .regular), alignment: .right)
    private static let collectionIndex = TrackRowTextStyle(font: CollectionTrackMetrics.indexFont, alignment: .right)

    private static func collection(_ row: TrackRowAppearance, size: CGSize, showsAlbum: Bool) -> [TrackRowElement] {
        let layout = CollectionTrackColumnLayout.make(width: size.width, height: size.height, showsAlbum: showsAlbum)
        var elements: [TrackRowElement] = []
        if row.track == nil {
            // Sin datos no se muestra ni el número: sólo el lugar de la canción.
        } else if row.isCurrentTrack {
            elements.append(.symbol(speaker(row.isPlaying, pointSize: 15.5),
                                    CGRect(x: layout.index.maxX - 18, y: layout.index.midY - 8, width: 16, height: 16)))
        } else {
            elements.append(.text("\(row.index + 1)", collectionIndex, layout.index))
        }
        guard let track = row.track else {
            elements.append(bar(in: layout.song, height: 11, fill: titleFill(row.index)))
            elements.append(bar(in: layout.artist, height: 9, fill: creditFill(row.index)))
            if showsAlbum { elements.append(bar(in: layout.album, height: 9, fill: titleFill(row.index + 2))) }
            return elements
        }
        elements.append(.text(track.title, row.isCurrentTrack ? collectionCurrentTitle : collectionTitle, layout.song))
        elements += credit(track, style: collectionText, fontSize: 13.5, in: layout.artist)
        if showsAlbum {
            elements.append(.text(track.displayAlbum ?? "", collectionText, layout.album))
        } else if let plays = PlayCountFormatter.display(track.playCount) {
            elements.append(.text(plays, collectionPlays, layout.plays))
        }
        elements.append(.text(track.duration ?? "—", collectionDuration, layout.duration))
        elements.append(.symbol(TrackRowSymbol(name: row.isLiked ? "heart.fill" : "heart", pointSize: 15.5,
                                               weight: .regular, opacity: row.isLiked ? 1 : 0.65), layout.like))
        elements.append(.symbol(TrackRowSymbol(name: "ellipsis", pointSize: 15.5, weight: .semibold, opacity: 1), layout.menu))
        return elements
    }

    // MARK: Library, search and history

    private struct StandardStyles {
        let title, currentTitle, text, index, duration: TrackRowTextStyle
        let textSize: CGFloat

        init(titleSize: CGFloat, textSize: CGFloat) {
            self.textSize = textSize
            title = TrackRowTextStyle(font: .systemFont(ofSize: titleSize, weight: .medium), tone: .primary)
            currentTitle = TrackRowTextStyle(font: .systemFont(ofSize: titleSize, weight: .semibold), tone: .primary)
            text = TrackRowTextStyle(font: .systemFont(ofSize: textSize))
            index = TrackRowTextStyle(font: .monospacedDigitSystemFont(ofSize: textSize, weight: .regular), alignment: .right)
            duration = TrackRowTextStyle(font: .systemFont(ofSize: textSize), tone: .tertiary, alignment: .right)
        }
    }

    private static let compactStyles = StandardStyles(titleSize: 13, textSize: 11.5)
    private static let regularStyles = StandardStyles(titleSize: 13.5, textSize: 12)
    private static let largeStyles = StandardStyles(titleSize: 14, textSize: 12)

    private static func standard(_ row: TrackRowAppearance, size: CGSize) -> [TrackRowElement] {
        let isCompact = row.rowHeight <= 48, isLarge = row.rowHeight >= 60
        let styles = isCompact ? compactStyles : (isLarge ? largeStyles : regularStyles)
        let middle = size.height / 2
        func line(_ style: TrackRowTextStyle, x: CGFloat, width: CGFloat) -> CGRect {
            CGRect(x: x - labelInset, y: middle - style.lineHeight / 2, width: width + labelInset * 2, height: style.lineHeight)
        }
        var elements: [TrackRowElement] = []
        let indexEnd = NativeTrackIndexMetrics.leading + NativeTrackIndexMetrics.width
        if row.track == nil {
            // Igual que arriba: el lugar, sin número.
        } else if row.isCurrentTrack {
            let side: CGFloat = isCompact ? 12 : 14
            elements.append(.symbol(speaker(row.isPlaying, pointSize: isCompact ? 11.5 : 13),
                                    CGRect(x: indexEnd - 12 - side / 2, y: middle - side / 2, width: side, height: side)))
        } else {
            elements.append(.text("\(row.index + 1)", styles.index,
                                  line(styles.index, x: NativeTrackIndexMetrics.leading, width: NativeTrackIndexMetrics.width)))
        }
        let menuStart = size.width - 18 - (isCompact ? 22 : 24)
        let durationStart = menuStart - 8 - 44
        let duration = line(styles.duration, x: durationStart, width: 44)
        let start = artwork(.standard, rowHeight: row.rowHeight, size: size).frame.maxX + 12
        let titleStyle = row.isCurrentTrack ? styles.currentTitle : styles.title
        func title(until end: CGFloat) -> CGRect {
            CGRect(x: start - labelInset, y: middle - 1.5 - titleStyle.lineHeight,
                   width: max(0, end - start + labelInset * 2), height: titleStyle.lineHeight)
        }
        func subtitle(until end: CGFloat) -> CGRect {
            CGRect(x: start, y: middle + 1.5, width: max(0, end - start), height: styles.text.lineHeight)
        }
        guard let track = row.track else {
            elements.append(bar(in: title(until: menuStart - 12), height: 9, fill: titleFill(row.index) * 0.5))
            elements.append(bar(in: subtitle(until: menuStart - 12), height: 8, fill: creditFill(row.index) * 0.5))
            return elements
        }
        let album = track.displayAlbum?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let showsAlbum = !album.isEmpty && (row.showAlbumInSubtitle || !row.hideAlbum)
        var end = menuStart - 12, creditEnd = menuStart - 12
        if showsAlbum {
            let text = (row.showAlbumInSubtitle ? "• " : "") + album
            // Up to the next half point, as Auto Layout sizes a label.
            let natural = (TrackRowText.width(of: text, style: styles.text) * 2).rounded(.up) / 2
            let width = min(160, natural - labelInset * 2)
            let albumStart = durationStart - 12 - width
            elements.append(.text(text, styles.text, line(styles.text, x: albumStart, width: width)))
            end = albumStart - 14
            creditEnd = row.showAlbumInSubtitle ? albumStart - 6 : end
        }
        elements.append(.text(track.title, titleStyle, title(until: end)))
        elements += credit(track, style: styles.text, fontSize: styles.textSize, in: subtitle(until: creditEnd))
        elements.append(.text(track.duration ?? "", styles.duration, duration))
        return elements
    }

    // MARK: Pieces

    /// Auto Layout aligns a label by its glyphs, two points inside its frame on each side.
    private static let labelInset: CGFloat = 2

    /// Artist line with its content badge in front, both centred as `NativeRatedMetadata` does.
    private static func credit(_ track: SongItemRecord, style: TrackRowTextStyle, fontSize: CGFloat, in frame: CGRect) -> [TrackRowElement] {
        let height = style.lineHeight
        var text = CGRect(x: frame.minX - labelInset, y: frame.midY - height / 2,
                          width: frame.width + labelInset * 2, height: height)
        let artist = track.displayArtistRuns.map(\.text).joined()
        guard track.contentRating != .unknown else { return [.text(artist, style, text)] }
        let side = ContentRatingBadgeMetrics.side(for: fontSize)
        let badge = CGRect(x: frame.minX, y: frame.midY - side / 2, width: side, height: side)
        text.origin.x += side + ContentRatingBadgeMetrics.gap
        text.size.width = max(0, frame.maxX - text.minX)
        return [.badge(track.contentRating, badge), .text(artist, style, text)]
    }

    private static func speaker(_ isPlaying: Bool, pointSize: CGFloat) -> TrackRowSymbol {
        TrackRowSymbol(name: isPlaying ? "speaker.wave.3.fill" : "speaker.fill", pointSize: pointSize, weight: .semibold, opacity: 1)
    }

    private static func bar(in frame: CGRect, height: CGFloat, fill: CGFloat) -> TrackRowElement {
        .bar(CGRect(x: frame.minX + 2, y: frame.midY - height / 2, width: frame.width * fill, height: height))
    }

    // Uneven widths, but stable for each row: a row must not change shape every time it comes back.
    private static func titleFill(_ index: Int) -> CGFloat { [0.62, 0.44, 0.71, 0.53, 0.38, 0.58, 0.49][index % 7] }
    private static func creditFill(_ index: Int) -> CGFloat { [0.46, 0.61, 0.38, 0.54, 0.42][index % 5] }
}

/// Text through the same cell `NSTextField` uses, so glyphs and ellipsis land on the same pixels.
@MainActor
enum TrackRowText {
    private static let cell: NSTextFieldCell = {
        let cell = NSTextFieldCell(textCell: "")
        cell.isBezeled = false
        cell.isBordered = false
        cell.drawsBackground = false
        cell.lineBreakMode = .byTruncatingTail
        cell.truncatesLastVisibleLine = true
        return cell
    }()

    static func draw(_ text: String, style: TrackRowTextStyle, in frame: CGRect, view: NSView) {
        guard !text.isEmpty, frame.width > 0 else { return }
        configure(text, style)
        cell.drawInterior(withFrame: frame, in: view)
    }

    private static let overlayCell: NSTextFieldCell = {
        let cell = NSTextFieldCell(textCell: "")
        cell.isBezeled = false
        cell.isBordered = false
        cell.drawsBackground = false
        return cell
    }()

    static func draw(_ overlay: TrackRowElement.Overlay, scale: CGFloat, view: NSView) {
        guard overlay.string.length > 0, overlay.frame.width > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        overlayCell.lineBreakMode = overlay.fade > 0 ? .byClipping : .byTruncatingTail
        overlayCell.attributedStringValue = overlay.string
        context.saveGState()
        defer { context.restoreGState() }
        if overlay.fade > 0 { context.clip(to: overlay.frame) }
        // Shadows are measured in pixels, with y pointing up.
        if overlay.hasShadow {
            context.setShadow(offset: CGSize(width: 0, height: -scale), blur: 4 * scale, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        }
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        overlayCell.drawInterior(withFrame: overlay.frame, in: view)
        if overlay.fade > 0 {
            context.setShadow(offset: .zero, blur: 0, color: nil)
            context.setBlendMode(.destinationIn)
            let gradient = CGGradient(colorsSpace: nil, colors: [NSColor.black.cgColor, NSColor.clear.cgColor] as CFArray, locations: [0, 1])!
            context.drawLinearGradient(gradient, start: CGPoint(x: overlay.frame.maxX - overlay.fade, y: 0),
                                       end: CGPoint(x: overlay.frame.maxX, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        context.endTransparencyLayer()
    }

    static func width(of text: String, style: TrackRowTextStyle) -> CGFloat {
        configure(text, style)
        return cell.cellSize.width
    }

    private static func configure(_ text: String, _ style: TrackRowTextStyle) {
        if cell.font != style.font { cell.font = style.font }
        if cell.alignment != style.alignment { cell.alignment = style.alignment }
        let lineBreak: NSLineBreakMode = style.wraps ? .byWordWrapping : (style.clips ? .byClipping : .byTruncatingTail)
        if cell.lineBreakMode != lineBreak { cell.wraps = style.wraps; cell.lineBreakMode = lineBreak }
        cell.textColor = style.color
        cell.stringValue = text
    }
}

/// What a row is unless someone is using it: the same picture as the interactive cell, drawn in one
/// pass by one view instead of a dozen. The table swaps it for the real cell under the pointer, when
/// it is selected or playing, or right away if someone clicks it.
final class NativeTrackLightCellView: NSTableCellView, NativeTrackCellPresenting {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("NativeTrackLightCellView")

    private(set) var appearanceState = TrackRowAppearance(track: nil, index: 0)
    private var presentation: TrackTablePresentation = .standard
    private let artworkLayer = CALayer()
    private var artworkRequest: Task<Void, Never>?
    private var artworkURL: URL?
    var onPress: (() -> Void)?
    var onMenu: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        artworkLayer.cornerRadius = AppTheme.artworkThumbnailRadius
        artworkLayer.masksToBounds = true
        artworkLayer.contentsGravity = .resizeAspect
        artworkLayer.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
        // Contents and position change with the row, never on their own: no implicit fades.
        artworkLayer.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull(), "opacity": NSNull()]
        layer?.addSublayer(artworkLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    var isPlaceholder: Bool { appearanceState.track == nil }
    var needsArtwork: Bool { artworkLayer.contents == nil && artworkRequest == nil && artworkURL != nil }

    func show(_ next: TrackRowAppearance, presentation: TrackTablePresentation) {
        guard next != appearanceState || presentation != self.presentation else { return }
        let sameCover = next.track?.thumbnail == appearanceState.track?.thumbnail && presentation == self.presentation
        appearanceState = next
        self.presentation = presentation
        needsDisplay = true
        if !sameCover || next.track == nil { resetArtwork() }
    }

    private func resetArtwork() {
        artworkRequest?.cancel()
        artworkRequest = nil
        artworkLayer.contents = nil
        let pixels = TrackRowLayout.artwork(presentation, rowHeight: appearanceState.rowHeight, size: bounds.size).pixels
        artworkURL = appearanceState.track?.thumbnail.flatMap {
            ImageURLHelper.optimizedThumbnailURL(from: $0, targetPixelSize: pixels)
        }
        if let artworkURL, let ready = ImageCache.shared.imageFromMemoryCache(for: artworkURL, targetSize: artworkSize) {
            setArtwork(ready)
        }
    }

    private var artworkSize: CGSize {
        TrackRowLayout.artwork(presentation, rowHeight: appearanceState.rowHeight, size: bounds.size).frame.size
    }

    /// Covers are only asked for once the row is going to stay long enough to be seen.
    func loadArtwork() {
        guard needsArtwork, let url = artworkURL else { return }
        let size = artworkSize
        artworkRequest = Task { @MainActor [weak self] in
            let image = await ImageCache.shared.image(for: url, targetSize: size)
            guard !Task.isCancelled, let self, self.artworkURL == url else { return }
            self.artworkRequest = nil
            if let image { self.setArtwork(image) } else { self.artworkURL = nil }
        }
    }

    private func setArtwork(_ image: NSImage) {
        artworkLayer.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed { needsDisplay = true; needsLayout = true }
    }

    override func layout() {
        super.layout()
        artworkLayer.frame = TrackRowLayout.artwork(presentation, rowHeight: appearanceState.rowHeight, size: bounds.size).frame
    }

    override func draw(_ dirtyRect: NSRect) {
        TrackRowElement.draw(TrackRowLayout.elements(appearanceState, presentation: presentation, size: bounds.size), in: self)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        artworkRequest?.cancel()
        artworkRequest = nil
    }

    // MARK: Accessibility

    // Tools that read the window without VoiceOver still find every song, and can play it or open its menu.
    override func isAccessibilityElement() -> Bool { !isPlaceholder }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? {
        guard let track = appearanceState.track else { return nil }
        return [track.title, track.displayArtist, track.displayAlbum ?? "", track.duration ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    override func accessibilityPerformPress() -> Bool { onPress?(); return onPress != nil }
    override func accessibilityPerformShowMenu() -> Bool { onMenu?(); return onMenu != nil }

    // MARK: NativeTrackCellPresenting

    func configure(track: SongItemRecord, index: Int, isCurrentTrack: Bool, isPlaying: Bool, isLiked: Bool,
                   hideAlbum: Bool, showAlbumInSubtitle: Bool, isReorderable: Bool, rowHeight: CGFloat) {
        show(TrackRowAppearance(track: track, index: index, isCurrentTrack: isCurrentTrack, isPlaying: isPlaying,
                                isLiked: isLiked, hideAlbum: hideAlbum, showAlbumInSubtitle: showAlbumInSubtitle,
                                rowHeight: rowHeight), presentation: presentation)
    }
    func updateHover(isHovered: Bool) {}
    func updateSelection(isSelected: Bool) {}
    func updateCreditFocus(_ isFocused: Bool) {}
    func refreshLocalization() { needsDisplay = true }
    var containsKeyboardFocus: Bool { false }
}
