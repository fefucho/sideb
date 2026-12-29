import SwiftUI
import SideBCore

/// Lista nueva en dos columnas: cómo va quedando a la izquierda y, a la derecha, sus datos y las canciones para sumar.
struct PlaylistCreatorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: PlaylistCreatorModel
    @FocusState private var nameFocused: Bool
    let onSaved: (String) -> Void

    init(core: SideBCore, player: PlayerViewModel, song: SongItemRecord? = nil, onSaved: @escaping (String) -> Void) {
        let queued = [player.currentTrack].compactMap { $0 } + player.queueManager.queue
        let client = PlaylistCreatorModel.Client(
            create: { try await core.createPlaylist(title: $0, description: $1, privacy: $2) },
            add: { try await core.addToPlaylist(playlistId: $0, videoId: $1) },
            search: { try await core.searchSongs(query: $0, recordHistory: false) },
            songs: { source in
                switch source {
                case .playing: return queued
                case .recent: return try await core.getHistory().flatMap(\.items)
                case .liked: return try await core.getPlaylist(playlistId: "LM").items
                }
            })
        _model = State(initialValue: PlaylistCreatorModel(client: client, song: song, hasPlaybackQueue: !queued.isEmpty))
        self.onSaved = onSaved
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if model.missing.isEmpty {
                Text(L10n.text("detail.playlistEditor.createTitle")).font(.title2.bold())
                HStack(alignment: .top, spacing: 24) {
                    preview.frame(width: 248)
                    editor.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            } else {
                missingSongs
            }
            if let error = model.errorMessage {
                Text(error.text).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            footer
        }
        .padding(24)
        .frame(width: 860, height: 590)
        .interactiveDismissDisabled(!model.isUntouched || model.isSaving)
        .onExitCommand { if model.isUntouched, !model.isSaving { dismiss() } }
        .onAppear { nameFocused = true }
        .task(id: model.source) { await model.loadSource() }
        .task(id: model.trimmedQuery) { await model.search() }
    }

    // MARK: - Vista previa

    private var preview: some View {
        VStack(alignment: .leading, spacing: 14) {
            cover.frame(width: 216, height: 216)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.artworkHeroRadius, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 14, y: 7)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(model.trimmedName.isEmpty ? L10n.text("detail.playlistEditor.createTitle") : model.trimmedName)
                    .font(.system(size: 18, weight: .bold)).lineLimit(2)
                    .foregroundStyle(model.trimmedName.isEmpty ? .secondary : .primary)
                Text(model.facts).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            if model.chosen.isEmpty {
                Text(L10n.text("detail.playlistCreator.empty")).font(.system(size: 13)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(model.chosen, id: \.videoId) { song in
                            PlaylistCreatorSongRow(song: song, symbol: "xmark", isAdded: false,
                                label: L10n.text("detail.playlistCreator.removeSong", args: [song.title])) { model.toggle(song) }
                        }
                    }
                }.scrollIndicators(.automatic)
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .disabled(model.isSaving)
    }

    @ViewBuilder private var cover: some View {
        let covers = PlaylistDraft.covers(model.chosen)
        if covers.count == 4 {
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { artwork(covers[0], edge: 108); artwork(covers[1], edge: 108) }
                GridRow { artwork(covers[2], edge: 108); artwork(covers[3], edge: 108) }
            }
        } else if let first = covers.first {
            artwork(first, edge: 216)
        } else {
            let hue = PlaylistDraft.hue(for: model.name)
            LinearGradient(colors: [Color(hue: hue, saturation: 0.62, brightness: 0.67),
                                    Color(hue: (hue + 0.105).truncatingRemainder(dividingBy: 1), saturation: 0.65, brightness: 0.3)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    if let initial = model.trimmedName.first {
                        Text(String(initial).uppercased()).font(.system(size: 76, weight: .bold)).foregroundStyle(.white.opacity(0.88))
                    } else {
                        Image(systemName: "music.note.list").font(.system(size: 60)).foregroundStyle(.white.opacity(0.88))
                    }
                }
        }
    }

    private func artwork(_ thumbnail: String, edge: CGFloat) -> some View {
        CachedAsyncImage(url: ImageURLHelper.optimizedThumbnailURL(from: thumbnail, targetPixelSize: Int(edge * 2)),
                         targetSize: CGSize(width: edge, height: edge)) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: { Rectangle().fill(Color.primary.opacity(0.08)) }
            .frame(width: edge, height: edge).clipped()
    }

    // MARK: - Datos y canciones

    private var editor: some View {
        VStack(alignment: .leading, spacing: 16) {
            PlaylistFields(name: $model.name, description: $model.description, privacy: $model.privacy, nameFocused: $nameFocused)
            Text(L10n.text("detail.playlistCreator.add")).font(.system(size: 15, weight: .bold))
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField(L10n.text("detail.playlistCreator.search"), text: $model.query).textFieldStyle(.plain)
                    .accessibilityLabel(L10n.text("detail.playlistCreator.search"))
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel(L10n.text("detail.search.clear"))
                }
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(Color.primary.opacity(0.07), in: Capsule())
            if model.trimmedQuery.isEmpty {
                HStack(spacing: SideBControlMetrics.categorySpacing) {
                    ForEach(model.sources) { source in
                        Button(source.title) { model.source = source }
                            .buttonStyle(SideBControlStyle(size: .utility, selected: model.source == source))
                            .accessibilityAddTraits(model.source == source ? .isSelected : [])
                    }
                }
            }
            results
        }
        .disabled(model.isSaving)
    }

    @ViewBuilder private var results: some View {
        let offered = model.offered
        if offered.isEmpty {
            Group {
                if model.trimmedQuery.isEmpty ? model.isLoadingSource : model.isSearching {
                    ProgressView().controlSize(.small)
                } else if model.searchFailed {
                    Text(L10n.text("detail.playlistCreator.searchFailed"))
                } else if model.trimmedQuery.isEmpty {
                    Text(L10n.text("detail.playlistCreator.noSuggestions"))
                } else {
                    Text(L10n.text("detail.playlistCreator.noResults", args: [model.trimmedQuery]))
                }
            }
            .font(.system(size: 13)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(offered, id: \.videoId) { song in
                        let added = model.contains(song)
                        PlaylistCreatorSongRow(song: song, symbol: added ? "checkmark" : "plus", isAdded: added,
                            label: L10n.text(added ? "detail.playlistCreator.removeSong" : "detail.playlistCreator.addSong", args: [song.title])) {
                                model.toggle(song)
                            }
                    }
                }
            }.scrollIndicators(.automatic)
        }
    }

    // MARK: - Cierre

    private var missingSongs: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.text("detail.playlistCreator.partialTitle")).font(.title2.bold())
            Text(L10n.text("detail.playlistCreator.partialBody", args: [model.trimmedName])).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(model.missing, id: \.videoId) { PlaylistCreatorSongRow(song: $0) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Spacer()
            if model.missing.isEmpty {
                Button(L10n.text("common.cancel")) { dismiss() }.disabled(model.isSaving)
            } else {
                Button(L10n.text("detail.playlistCreator.open")) { finish() }.disabled(model.isSaving)
            }
            Button(saveTitle) { Task { await save() } }
                .buttonStyle(.borderedProminent)
                .tint(.sidebAccent)
                .disabled(model.isSaving || model.trimmedName.isEmpty)
        }
    }

    private var saveTitle: String {
        guard model.isSaving else { return L10n.text(model.missing.isEmpty ? "common.create" : "common.retry") }
        let total = model.missing.isEmpty ? model.chosen.count : model.missing.count
        guard model.createdId != nil, total > 0 else { return L10n.text("detail.playlistCreator.creating") }
        return L10n.text("detail.playlistCreator.adding", args: [String(min(model.progress + 1, total)), String(total)])
    }

    private func save() async {
        let finished = await model.save()
        if model.createdId != nil { NotificationCenter.default.post(name: .sideBPlaylistsChanged, object: nil) }
        if finished { finish() }
    }

    private func finish() {
        if let id = model.createdId { onSaved(id) }
        dismiss()
    }
}

/// Nombre, descripción y visibilidad: se ven igual al crear y al editar.
struct PlaylistFields: View {
    @Binding var name: String
    @Binding var description: String
    @Binding var privacy: String
    var nameFocused: FocusState<Bool>.Binding? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(L10n.text("detail.playlistEditor.name"))
                    Spacer()
                    Text("\(name.count)/\(PlaylistDraft.nameLimit)").monospacedDigit().fontWeight(.regular)
                        .foregroundStyle(name.count > PlaylistDraft.nameLimit ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary))
                        .accessibilityHidden(true)
                }.font(.system(size: 12, weight: .semibold))
                if let nameFocused { nameField.focused(nameFocused) } else { nameField }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.text("detail.playlistEditor.description")).font(.system(size: 12, weight: .semibold))
                TextField(L10n.text("detail.playlistCreator.descriptionPlaceholder"), text: $description, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(1...3)
                    .accessibilityLabel(L10n.text("detail.playlistEditor.description"))
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.text("detail.playlistEditor.visibility")).font(.system(size: 12, weight: .semibold))
                HStack(spacing: 8) {
                    choice("PUBLIC", title: "detail.playlistEditor.public", hint: "detail.playlistCreator.publicHint", symbol: "globe")
                    choice("UNLISTED", title: "detail.playlistEditor.unlisted", hint: "detail.playlistCreator.unlistedHint", symbol: "link")
                    choice("PRIVATE", title: "detail.playlistEditor.private", hint: "detail.playlistCreator.privateHint", symbol: "lock")
                }
            }
        }
    }

    private var nameField: some View {
        TextField(L10n.text("detail.playlistCreator.namePlaceholder"), text: $name)
            .textFieldStyle(.roundedBorder)
            .accessibilityLabel(L10n.text("detail.playlistEditor.name"))
    }

    private func choice(_ value: String, title: String, hint: String, symbol: String) -> some View {
        let selected = privacy == value
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button { privacy = value } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: symbol).frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.text(title)).font(.system(size: 13, weight: .semibold))
                    Text(L10n.text(hint)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Color.sidebAccent.opacity(0.28) : Color.primary.opacity(0.05), in: shape)
            .overlay(shape.strokeBorder(selected ? Color.sidebAccentHighlight : Color.primary.opacity(0.12), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct PlaylistCreatorSongRow: View {
    let song: SongItemRecord
    var symbol: String? = nil
    var isAdded = false
    var label = ""
    var action: () -> Void = {}
    @State private var hovering = false

    var body: some View {
        HydratedContent(row: 36, height: 46, leading: 6) { row }
    }

    @ViewBuilder private var row: some View {
        if let symbol {
            Button(action: action) {
                HStack(spacing: 10) {
                    summary
                    Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isAdded ? Color.white : Color.secondary)
                        .frame(width: 24, height: 24)
                        .background(isAdded ? Color.sidebAccent : Color.primary.opacity(0.08), in: Circle())
                }
                .padding(.horizontal, 6).frame(height: 46)
                .background(Color.primary.opacity(hovering ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(label)
            .accessibilityLabel(label)
        } else {
            summary.padding(.horizontal, 6).frame(height: 46)
        }
    }

    private var summary: some View {
        HStack(spacing: 10) {
            CachedAsyncImage(url: ImageURLHelper.optimizedThumbnailURL(from: song.thumbnail, targetPixelSize: 80),
                             targetSize: CGSize(width: 36, height: 36)) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Rectangle().fill(Color.primary.opacity(0.08))
                    .overlay(Image(systemName: "music.note").font(.system(size: 13)).foregroundStyle(.secondary))
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.artworkThumbnailRadius, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(song.displayArtist).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let duration = song.duration {
                Text(duration).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}
