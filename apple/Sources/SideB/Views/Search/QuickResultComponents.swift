import SwiftUI
import AppKit
import SideBCore

// MARK: - QuickResultCardRow

struct QuickResultCardRow: View {
    let card: BrowseCardRecord
    var isHero: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isLoading: Bool = false
    /// Quick-search density: 32 pt artwork, 40 pt rows, and no type label (the subtitle already has it).
    var compact = false
    var onPlay: (() -> Void)? = nil
    var menuProvider: (() -> NSMenu?)? = nil
    let onSelect: () -> Void

    @State private var isHovered: Bool = false
    private var artSize: CGFloat { compact ? 32 : 42 }

    private var isArtist: Bool {
        card.kind.lowercased() == "artist"
    }

    var body: some View {
        let isCollection = ["album", "playlist"].contains(card.kind.lowercased())
        let activationLabel = L10n.text(isArtist || isCollection ? "search.open_card" : "search.play_card", args: [card.title])
        let artwork = Group {
            if let thumb = card.thumbnail,
               let url = ImageURLHelper.optimizedThumbnailURL(from: thumb, targetPixelSize: isHero ? 120 : 96) {
                CachedAsyncImage(url: url, targetSize: CGSize(width: artSize, height: artSize)) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    placeholderIcon
                }
                .frame(width: artSize, height: artSize)
                .clipShape(isArtist ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: AppTheme.artworkThumbnailRadius, style: .continuous)))
                .overlay(isArtist
                    ? AnyView(Circle().stroke(Color.white.opacity(0.12), lineWidth: 0.5))
                    : AnyView(RoundedRectangle(cornerRadius: AppTheme.artworkThumbnailRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.5)))
            } else {
                placeholderIcon
            }
        }
        HStack(spacing: compact ? 10 : 12) {
            if isCollection, let onPlay {
                MediaArtworkControls(
                    isCollection: true,
                    isActive: isActive,
                    isPlaying: isPlaying,
                    isLoading: isLoading,
                    showsIndicator: isActive,
                    accessibilityTitle: card.title,
                    onOpen: onSelect,
                    onPlay: onPlay,
                    menuProvider: menuProvider
                ) { artwork }
                    .frame(width: artSize, height: artSize)
            } else if let onPlay, !isArtist {
                MediaArtworkControls(
                    isCollection: false,
                    accessibilityTitle: card.title,
                    onOpen: onSelect,
                    onPlay: onPlay,
                    menuProvider: menuProvider
                ) { artwork }
                    .frame(width: artSize, height: artSize)
            } else {
                Button(action: onSelect) { artwork }
                    .buttonStyle(.plain)
                    .mediaCardFocusControl()
            }

            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(card.title)
                        .font(.system(size: compact ? 13 : 15, weight: isHero ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    ContentRatedMetadata(rating: card.contentRating, fontSize: 12) {
                        HStack(spacing: 4) {
                            if !compact {
                                Text(kindDisplayName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(isHero ? .primary : .secondary)
                            }

                            if let sub = card.subtitle, !sub.isEmpty {
                                if !compact {
                                    Text("•")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.tertiary)
                                }

                                Text(ProviderText.line(sub))
                                    .font(.system(size: compact ? 11 : 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .mediaCardFocusControl()
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer()

            if isArtist || isCollection {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isHovered ? Color.primary : Color.secondary.opacity(0.6))
                    .padding(.trailing, 4)
            }
        }
            .padding(.horizontal, 10)
            .frame(minHeight: compact ? 40 : 58)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? Color.white.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        .mediaCardActivation(label: activationLabel, action: onSelect)
        .mediaCardSurface()
        .onHover { isHovered = $0 }
    }

    private var kindDisplayName: String {
        switch card.kind.lowercased() {
        case "artist": return L10n.text("search.filter.artists")
        case "album": return L10n.text("metadata.album")
        case "playlist": return L10n.text("metadata.playlist")
        case "song": return L10n.text("metadata.song")
        default: return card.kind.capitalized
        }
    }

    private var placeholderIcon: some View {
        ZStack {
            if isArtist {
                Circle().fill(Color.white.opacity(0.06))
                Image(systemName: "person.fill")
                    .font(.system(size: isHero ? 16 : 14))
                    .foregroundStyle(.secondary)
            } else {
                RoundedRectangle(cornerRadius: AppTheme.artworkThumbnailRadius, style: .continuous).fill(Color.white.opacity(0.06))
                Image(systemName: card.kind == "album" ? "opticaldisc" : "music.note")
                    .font(.system(size: isHero ? 16 : 14))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: artSize, height: artSize)
    }
}

// MARK: - QuickResultSongRow

struct QuickResultSongRow: View {
    let song: SongItemRecord
    var onFeatured: ((String?, String) -> Void)? = nil
    var onArtist: (() -> Void)? = nil
    var onAlbum: (() -> Void)? = nil
    var menuProvider: (() -> NSMenu?)? = nil
    var compact = false
    let onSelect: () -> Void

    @State private var isHovered: Bool = false
    private var artSize: CGFloat { compact ? 32 : 42 }

    var body: some View {
        HStack(spacing: compact ? 10 : 12) {
            MediaArtworkControls(
                isCollection: false,
                accessibilityTitle: song.title,
                onOpen: onSelect,
                onPlay: onSelect,
                menuProvider: menuProvider
            ) {
                if let thumb = song.thumbnail,
                   let url = ImageURLHelper.optimizedThumbnailURL(from: thumb, targetPixelSize: 96) {
                    CachedAsyncImage(url: url, targetSize: CGSize(width: artSize, height: artSize)) { image in
                        image.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: { quickSongPlaceholder }
                        .frame(width: artSize, height: artSize)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.artworkThumbnailRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: AppTheme.artworkThumbnailRadius, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 0.5))
                } else {
                    quickSongPlaceholder
                }
            }
            .frame(width: artSize, height: artSize)

            VStack(alignment: .leading, spacing: compact ? 1.5 : 2.5) {
                if let onFeatured {
                    FeaturedTrackTitle(track: song, font: .system(size: compact ? 13 : 15, weight: .medium), color: .primary, pointSize: compact ? 13 : 15, onNavigate: onFeatured)
                } else { Text(song.title).font(.system(size: compact ? 13 : 15, weight: .medium)).foregroundStyle(.primary).lineLimit(1).allowsHitTesting(false) }

                ContentRatedMetadata(rating: song.contentRating, fontSize: 12) {
                    HStack(spacing: 4) {
                        Text(L10n.text(song.isVideo ? "search.filter.videos" : "metadata.song")).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary.opacity(0.8))
                            .allowsHitTesting(false)
                        if !song.artists.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !song.artistRuns.isEmpty {
                            Text("•").font(.system(size: 10)).foregroundStyle(.tertiary).allowsHitTesting(false)
                        }
                        if let onFeatured {
                            TrackArtistLinks(track: song, font: .system(size: 12), color: .secondary,
                                hoverColor: .primary, onNavigate: onFeatured)
                        } else if let onArtist {
                            Button(action: onArtist) {
                                Text(song.artists).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .mediaCardFocusControl()
                        } else {
                            Text(song.artists).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                                .allowsHitTesting(false)
                        }
                        if let album = song.album, !album.isEmpty, let onAlbum {
                            Text("•").font(.system(size: 10)).foregroundStyle(.tertiary)
                            Button(action: onAlbum) {
                                Text(album).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .mediaCardFocusControl()
                        } else if let album = song.album, !album.isEmpty {
                            Text("•").font(.system(size: 10)).foregroundStyle(.tertiary).allowsHitTesting(false)
                            Text(album).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).allowsHitTesting(false)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let duration = song.duration {
                Text(duration).font(.system(size: 12).monospacedDigit()).foregroundStyle(.tertiary).allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: compact ? 40 : 58)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(isHovered ? Color.white.opacity(0.08) : Color.clear))
        .contentShape(Rectangle())
        .mediaCardActivation(label: "Reproducir \(song.title)", action: onSelect)
        .mediaCardSurface()
        .onHover { isHovered = $0 }
    }

    private var quickSongPlaceholder: some View {
        RoundedRectangle(cornerRadius: AppTheme.artworkThumbnailRadius, style: .continuous)
            .fill(Color.white.opacity(0.06))
            .frame(width: artSize, height: artSize)
            .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
    }
}
