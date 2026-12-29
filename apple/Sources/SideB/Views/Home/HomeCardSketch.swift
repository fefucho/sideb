import AppKit
import SideBCore

/// `HomeItemView` dibujada. La tarjeta es la dueña del diseño; esto lo repite y `CardSketchTests` compara las dos
/// imágenes, así que un cambio en una sola se nota.
extension HomeItemView {
    private static let titleStyle = TrackRowTextStyle(font: largeTitleFont, tone: .primary, wraps: true)
    private static let detailStyle = TrackRowTextStyle(font: largeMetadataFont, wraps: true)
    private static let typeStyle = TrackRowTextStyle(font: largeMetadataFont, clips: true)
    private static let creditStyle = TrackRowTextStyle(font: largeMetadataFont)
    private static let bulletStyle = TrackRowTextStyle(font: largeMetadataFont, tone: .tertiary, clips: true)
    private static let compactTitleStyle = TrackRowTextStyle(font: .systemFont(ofSize: 13, weight: .semibold), tone: .primary, wraps: true)
    private static let compactCreditStyle = TrackRowTextStyle(font: compactArtistMeasureFont)
    private static func compactLinkStyle(isEnabled: Bool) -> TrackRowTextStyle {
        TrackRowTextStyle(font: .systemFont(ofSize: 11.5, weight: .medium), tone: isEnabled ? .secondary : .tertiary)
    }
    /// Un botón apoya su texto en el borde y un poco más abajo que una etiqueta.
    private static func buttonText(x: CGFloat, width: CGFloat, isEnabled: Bool) -> CGRect {
        CGRect(x: x - 2, y: isEnabled ? 31.5 : 32, width: width + 8, height: 17)
    }

    /// `nil` cuando no hay nada que dibujar aparte: sin carátula se arma la de verdad, que muestra un ícono.
    static func sketch(record: HomeItemRecord, style: HomeSectionStyle, width: CGFloat, linksArtists: Bool) -> CardSketch? {
        let isCompact = style == .compactSong
        guard let url = ImageURLHelper.optimizedThumbnailURL(from: record.thumbnail, targetPixelSize: isCompact ? 112 : 320) else { return nil }
        let title = record.title.isEmpty ? displayType(for: record) : record.title
        let linked = linksArtists && record.kind == "song"
        let artist = linked ? SongItemRecord(fromHomeItem: record).displayArtistRuns.map(\.text).joined() : cleanArtistName(from: record)
        if isCompact { return compact(record, title: title, artist: artist, linked: linked, url: url, width: width) }

        let hasLink = record.kind == "playlist" && record.artistRuns.contains { $0.id?.isEmpty == false }
        let subtitle = record.kind == "playlist" && !hasLink ? ProviderText.line(record.subtitle) : ""
        let showsArtist = linked || (!artist.isEmpty && record.kind != "artist" && (record.kind != "playlist" || hasLink))
        let detail = showsArtist ? artist : subtitle

        let titleFrame = CGRect(x: 0, y: width + 11, width: width,
                                height: displayedLines(for: title, width: width, font: largeTitleFont) * 18)
        var elements: [TrackRowElement] = [.text(title, titleStyle, titleFrame)]
        let y = titleFrame.maxY + 3
        var x: CGFloat = 0
        if record.effectiveContentRating != .unknown {
            let side = ContentRatingBadgeMetrics.side(for: largeMetadataFont.pointSize)
            elements.append(.badge(record.effectiveContentRating, CGRect(x: 0, y: y + (17 - side) / 2, width: side, height: side)))
            x = side + ContentRatingBadgeMetrics.gap
        }
        let type = displayType(for: record)
        let typeWidth = ceil((type as NSString).size(withAttributes: [.font: largeMetadataFont]).width)
        elements.append(.text(type, typeStyle, CGRect(x: x, y: y, width: typeWidth, height: 17)))
        if !detail.isEmpty {
            let separator = x + typeWidth + 5
            elements.append(.text("•", bulletStyle, CGRect(x: separator, y: y, width: 8, height: 17)))
            let space = max(0, width - x - typeWidth - 15)
            let lines = linked ? 1 : displayedLines(for: detail, width: space, font: largeMetadataFont)
            elements.append(.text(detail, linked ? creditStyle : detailStyle,
                                  CGRect(x: separator + 10, y: y, width: max(0, width - separator - 10), height: lines * 16)))
        }
        return CardSketch(artwork: CGRect(x: 0, y: 0, width: width, height: width),
                          radius: record.kind == "artist" ? width / 2 : AppTheme.artworkCardRadius,
                          url: url, target: CGSize(width: 156, height: 156), elements: elements,
                          label: spokenLabel(for: record, playing: false))
    }

    // MARK: Destacadas

    private static let overlayColor = NSColor.white.withAlphaComponent(0.72)

    /// Celda del mosaico (`mosaic`) o tarjeta grande de colección.
    static func featuredSketch(record: HomeItemRecord, size: CGSize, mosaic: HomeMosaicSize?, finish: HomeAlbumCardStyle,
                               summary: String, session: String) -> CardSketch? {
        guard size.width > 0, let request = featuredArtworkRequest(song: mosaic != nil, collection: mosaic == nil, size: mosaic ?? .small),
              let url = ImageURLHelper.optimizedThumbnailURL(from: record.thumbnail, targetPixelSize: request.pixels) else { return nil }
        let title = record.title.isEmpty ? displayType(for: record) : record.title
        let hasLink = record.artistRuns.contains { $0.id?.isEmpty == false }
        let showsArtist = record.kind != "artist" && (mosaic == nil || record.kind != "playlist" || hasLink)
        let artist = showsArtist ? cleanArtistName(from: record) : ""
        let label = spokenLabel(for: record, playing: false)
        guard let mosaic else {
            return collection(record, title: title, artist: artist, summary: summary, width: size.width, url: url, target: request.target,
                              finish: finish, session: session, label: label)
        }
        let metrics = HomeMosaicCellStyle.make(mosaic)
        let right = max(metrics.inset, size.width - metrics.inset - (mosaic == .large ? metrics.playReserve : 0))
        let artistY = size.height - metrics.bottom - metrics.artistLineHeight
        let width = max(0, right - metrics.inset)
        var elements: [TrackRowElement] = [.overlay(.init(
            string: line(title, font: .systemFont(ofSize: metrics.titleSize, weight: metrics.titleWeight), color: .white, kern: metrics.titleTracking, clips: true),
            frame: CGRect(x: metrics.inset, y: artistY - metrics.titleLineHeight, width: width, height: metrics.titleLineHeight), fade: 18, hasShadow: true))]
        if !artist.isEmpty {
            elements.append(.overlay(.init(string: line(artist, font: .systemFont(ofSize: metrics.artistSize), color: overlayColor),
                                           frame: CGRect(x: metrics.inset, y: artistY, width: width, height: metrics.artistLineHeight), hasShadow: true)))
        }
        if mosaic == .large {
            // La grande muestra siempre Play.
            let side = metrics.playDiameter
            let circle = CGRect(x: size.width - metrics.playGap - side, y: size.height - metrics.playGap - side, width: side, height: side)
            let icon = (side * 0.43).rounded()
            elements += [.disc(.white, circle),
                         .symbol(playSymbolSketch, CGRect(x: circle.midX - icon / 2, y: circle.midY - icon / 2, width: icon, height: icon))]
        }
        return CardSketch(artwork: CGRect(origin: .zero, size: size), radius: 10, url: url, target: request.target, elements: elements, label: label,
                          finish: .scrim(fraction: metrics.gradientFraction, cover: record.thumbnail, session: session))
    }

    private static let playSymbolSketch = TrackRowSymbol(name: "play.fill", pointSize: 13, weight: .regular, opacity: 1, tint: mosaicPlayIcon)

    private static func line(_ text: String, font: NSFont, color: NSColor, kern: CGFloat = 0, clips: Bool = false) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = clips ? .byClipping : .byTruncatingTail
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .kern: kern, .paragraphStyle: paragraph])
    }

    private static func collection(_ record: HomeItemRecord, title: String, artist: String, summary: String, width: CGFloat, url: URL,
                                   target: CGSize, finish: HomeAlbumCardStyle, session: String, label: String) -> CardSketch {
        typealias Metrics = HomeCollectionCardMetrics
        let palette = HomeCollectionCardPalette.make(finish)
        let x = Metrics.paddingSide, textWidth = max(0, width - 2 * Metrics.paddingSide)
        var y = width + Metrics.paddingTop
        func row(_ height: CGFloat, gap: CGFloat = 0) -> CGRect {
            defer { y += height + gap }
            return CGRect(x: x, y: y, width: textWidth, height: height)
        }
        let badge = line(HomeCollectionBadge.text(kind: record.kind, subtitle: record.subtitle), font: .systemFont(ofSize: 10, weight: .bold),
                         color: palette.muted, kern: 1.2)
        var elements: [TrackRowElement] = [.overlay(.init(string: badge, frame: row(Metrics.badgeHeight, gap: Metrics.badgeBottom)))]
        elements.append(.text(title, TrackRowTextStyle(font: .systemFont(ofSize: 17, weight: .bold), tone: .custom(palette.title)), row(Metrics.titleHeight)))
        let artistRow = row(Metrics.artistHeight, gap: Metrics.summaryGap)
        if !artist.isEmpty {
            elements.append(.overlay(.init(string: line(artist, font: collectionArtistFont, color: palette.artist), frame: artistRow)))
        }
        elements.append(.text(summary, TrackRowTextStyle(font: .systemFont(ofSize: 12), tone: .custom(palette.muted), wraps: true), row(Metrics.summaryHeight)))
        return CardSketch(artwork: CGRect(x: 0, y: 0, width: width, height: width), radius: Metrics.cornerRadius, url: url, target: target,
                          elements: elements, label: label, finish: .panel(finish, cover: record.thumbnail, session: session))
    }

    private static func compact(_ record: HomeItemRecord, title: String, artist: String, linked: Bool, url: URL, width: CGFloat) -> CardSketch {
        let leading: CGFloat = 58, trailing: CGFloat = 38
        let space = max(0, width - leading - trailing)
        var elements: [TrackRowElement] = [.text(title, compactTitleStyle, CGRect(x: leading, y: 5, width: space, height: 23))]
        var x = leading
        if record.effectiveContentRating != .unknown {
            let side = ContentRatingBadgeMetrics.side(for: compactArtistMeasureFont.pointSize)
            elements.append(.badge(record.effectiveContentRating, CGRect(x: x, y: 30 + (17 - side) / 2, width: side, height: side)))
            x += side + ContentRatingBadgeMetrics.gap
        }
        let name = cleanArtistName(from: record)
        let artistWidth = artist.isEmpty ? 0
            : min(ceil((name as NSString).size(withAttributes: [.font: compactArtistMeasureFont]).width) + 2, max(0, space - (x - leading)))
        if artistWidth > 0 {
            let hasPage = (record.artistId ?? record.artistRuns.first { $0.id?.isEmpty == false }?.id)?.isEmpty == false
            elements.append(linked ? .text(artist, compactCreditStyle, CGRect(x: x, y: 30, width: artistWidth, height: 17))
                : .text(artist, compactLinkStyle(isEnabled: hasPage), buttonText(x: x, width: artistWidth, isEnabled: hasPage)))
        }
        if record.kind == "song", let album = cleanAlbumName(from: record), !album.isEmpty {
            var albumX = x + artistWidth + 3
            if artistWidth > 0 {
                elements.append(.text("•", bulletStyle, CGRect(x: albumX, y: 30, width: 10, height: 17)))
                albumX += 10
            }
            let albumWidth = max(0, width - albumX - trailing)
            if albumWidth > 4 {
                let hasPage = record.albumId?.isEmpty == false
                elements.append(.text(album, compactLinkStyle(isEnabled: hasPage), buttonText(x: albumX, width: albumWidth, isEnabled: hasPage)))
            }
        }
        return CardSketch(artwork: CGRect(x: 6, y: 6, width: 44, height: 44), radius: AppTheme.artworkThumbnailRadius,
                          url: url, target: CGSize(width: 48, height: 48), elements: elements,
                          label: spokenLabel(for: record, playing: false))
    }
}
