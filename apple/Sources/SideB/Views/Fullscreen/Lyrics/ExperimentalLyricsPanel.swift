import SwiftUI
import AVFoundation

@MainActor
struct ExperimentalLyricsPanel: View {
    let document: ExperimentalLyricsDocument
    let player: AVPlayer
    let playbackIdentity: UUID
    let duration: Double
    let seekSnapshot: AudioPlayerSeekSnapshot
    let onSeek: (Double) -> Void
    let onShowOriginalLyrics: () -> Void
    let onRefresh: () -> Void
    let isRefreshing: Bool
    var source: String = "auto"
    var onSelectSource: (String) -> Void = { _ in }
    var showsControls = true
    /// Persisted per-track offset supplied by the parent; changes are reported back.
    var initialOffsetMS: Double = 0
    var onOffsetChange: ((Double) -> Void)? = nil
    /// Manual title/artist search. The option is hidden when the parent does not handle it.
    var onManualSearch: ((String, String) -> Void)? = nil
    var onResetManualSearch: (() -> Void)? = nil
    var isManualSearch = false
    var trackTitle = ""
    var trackArtist = ""

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var clock = ExperimentalLyricsClock()
    @State private var presentation: LyricsPresentationSettings
    // Every track starts from the global lyrics preferences (Settings → Lyrics); the menu
    // toggles change the current track only, as on Windows.
    @State private var showTranslation = LyricsPreferences.showTranslations()
    @State private var showRomanization = LyricsPreferences.showRomanization()
    @State private var wordMotion = LyricsPreferences.wordMotion()
    @State private var offsetMS: Double = 0
    @State private var cachedItems: (document: ExperimentalLyricsDocument, duration: Double, items: [ExperimentalLyricsDisplayItem])
    @State private var recenterRevision: UInt64 = 0
    @State private var visibleItemIDs: Set<String> = []
    @State private var isShowingSearch = false
    @State private var searchTitle = ""
    @State private var searchArtist = ""

    init(document: ExperimentalLyricsDocument, player: AVPlayer, playbackIdentity: UUID,
         duration: Double, seekSnapshot: AudioPlayerSeekSnapshot = .idle, onSeek: @escaping (Double) -> Void,
         onShowOriginalLyrics: @escaping () -> Void = {}, onRefresh: @escaping () -> Void = {},
         isRefreshing: Bool = false, presentation: LyricsPresentationSettings? = nil,
         source: String = "auto", onSelectSource: @escaping (String) -> Void = { _ in },
         showsControls: Bool = true, initialOffsetMS: Double = 0,
         onOffsetChange: ((Double) -> Void)? = nil,
         onManualSearch: ((String, String) -> Void)? = nil,
         onResetManualSearch: (() -> Void)? = nil, isManualSearch: Bool = false,
         trackTitle: String = "", trackArtist: String = "") {
        self.showsControls = showsControls
        self.initialOffsetMS = Self.clampedOffset(initialOffsetMS)
        self.onOffsetChange = onOffsetChange
        self.onManualSearch = onManualSearch
        self.onResetManualSearch = onResetManualSearch
        self.isManualSearch = isManualSearch
        self.trackTitle = trackTitle
        self.trackArtist = trackArtist
        _offsetMS = State(initialValue: Self.clampedOffset(initialOffsetMS))
        self.source = source
        self.onSelectSource = onSelectSource
        self.document = document
        self.player = player
        self.playbackIdentity = playbackIdentity
        self.duration = duration
        self.seekSnapshot = seekSnapshot
        self.onSeek = onSeek
        self.onShowOriginalLyrics = onShowOriginalLyrics
        self.onRefresh = onRefresh
        self.isRefreshing = isRefreshing
        _presentation = State(initialValue: presentation ?? LyricsPresentationSettings())
        _cachedItems = State(initialValue: (document, duration, Self.items(document: document, duration: duration)))
    }

    private var mode: ExperimentalLyricsMode { presentation.mode }
    private var canFollow: Bool { document.hasLineTimings }
    private var isFollowing: Bool { presentation.experimentalScroll.isFollowing }

    var body: some View {
        Group {
            if document.instrumental {
                VStack(spacing: 10) {
                    Image(systemName: "music.note").font(.system(size: 34))
                    Text(L10n.text("lyrics.experimental.instrumental")).font(.title3.weight(.semibold))
                    Text(L10n.text("lyrics.experimental.instrumental.detail")).font(.callout)
                }
                .foregroundStyle(.white.opacity(0.80))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                lyricsScroll
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if showsControls {
                controls
                    .padding(.trailing, 8)
                    .popover(isPresented: $isShowingSearch, arrowEdge: .bottom) { searchForm }
            }
        }
        .background(ExperimentalLyricsVisibility { clock.setVisible($0) }.frame(width: 0, height: 0))
        .onAppear { startClock(recenterAfterUpdate: false) }
        .onDisappear {
            presentation.experimentalScroll.invalidatePending()
            presentation.followState.invalidateRequests()
            clock.stop()
        }
        .onChange(of: lifecycleInput) { previous, next in
            let newOccurrence = previous.playbackIdentity != next.playbackIdentity
            presentation.experimentalScroll.documentChanged(newOccurrence: newOccurrence)
            presentation.followState.documentChanged(newOccurrence: newOccurrence)
            visibleItemIDs.removeAll()
            if newOccurrence {
                offsetMS = initialOffsetMS
                showTranslation = LyricsPreferences.showTranslations()
                showRomanization = LyricsPreferences.showRomanization()
                wordMotion = LyricsPreferences.wordMotion()
            }
            startClock(recenterAfterUpdate: true)
        }
        .onChange(of: duration) { _, next in
            let previousIDs = cachedItems.items.map(\.id)
            let previousTarget = scrollTarget
            let updatedItems = Self.items(document: document, duration: next)
            cachedItems = (document, next, updatedItems)
            clock.updateDuration(next)
            let nextIDs = updatedItems.map(\.id)
            if scrollTarget != previousTarget || Self.layoutPrefixChanged(previous: previousIDs, next: nextIDs, upTo: scrollTarget) {
                recenterRevision &+= 1
            }
        }
        .onChange(of: seekSnapshot) { _, next in clock.reconcileSeek(next) }
        .onChange(of: mode) { _, _ in configureClock() }
        .onChange(of: offsetMS) { _, _ in configureClock() }
        // A persisted value can arrive after mount (e.g. a late settings read).
        .onChange(of: initialOffsetMS) { _, next in
            if offsetMS != next { offsetMS = next }
        }
        .onChange(of: wordMotion) { _, _ in configureClock() }
        .onChange(of: reduceMotion) { _, _ in configureClock() }
    }

    private var controls: some View {
        LyricsOptionsMenu(
            isShowingNewLyrics: true,
            onToggleLyrics: onShowOriginalLyrics,
            onRefresh: onRefresh,
            isRefreshing: isRefreshing
        ) {
            Section {
                Text(L10n.text("lyrics.experimental.source", args: [document.provider]))
                Text(timingDescription)
            }
            LyricsSourceOptions(source: source, onSelect: onSelectSource)
            if onManualSearch != nil {
                Section {
                    Button(L10n.text("lyrics.experimental.search")) {
                        searchTitle = trackTitle
                        searchArtist = trackArtist
                        isShowingSearch = true
                    }
                    if isManualSearch, let onResetManualSearch {
                        Button(L10n.text("lyrics.experimental.search.reset"), action: onResetManualSearch)
                    }
                }
            }
            LyricsPresentationOptions(settings: presentation)
            Toggle(L10n.text("lyrics.experimental.wordMotion"), isOn: $wordMotion)
                .help(L10n.text("lyrics.experimental.wordMotion.help"))
            if document.hasTranslations {
                Toggle(L10n.text("lyrics.experimental.translation"), isOn: $showTranslation)
            }
            if document.hasRomanization {
                Toggle(L10n.text("lyrics.experimental.romanization"), isOn: $showRomanization)
            }
            if document.hasLineTimings {
                Section(L10n.text("lyrics.experimental.offset")) {
                    Text(String(format: "%+.1f s", offsetMS / 1000))
                    // Positive offset advances the lyric clock relative to the audio.
                    Button(L10n.text("lyrics.experimental.offset.earlier")) { setOffset(offsetMS + 100) }
                    Button(L10n.text("lyrics.experimental.offset.later")) { setOffset(offsetMS - 100) }
                    Button(L10n.text("lyrics.experimental.offset.reset")) { setOffset(0) }
                        .disabled(offsetMS == 0)
                }
            }
        }
    }

    /// Only a user adjustment is reported, never the initial or per-occurrence sync,
    /// so opening a track does not write a default offset for it.
    private func setOffset(_ value: Double) {
        let next = Self.clampedOffset(value)
        guard next != offsetMS else { return }
        offsetMS = next
        onOffsetChange?(next)
    }

    static func clampedOffset(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(5000, max(-5000, value.rounded()))
    }

    private var trimmedSearch: (title: String, artist: String) {
        (searchTitle.trimmingCharacters(in: .whitespacesAndNewlines),
         searchArtist.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var searchForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.text("lyrics.experimental.search"))
                .font(.headline)
            TextField(L10n.text("lyrics.experimental.search.title"), text: $searchTitle)
                .textFieldStyle(.roundedBorder)
                .onSubmit(submitSearch)
            TextField(L10n.text("lyrics.experimental.search.artist"), text: $searchArtist)
                .textFieldStyle(.roundedBorder)
                .onSubmit(submitSearch)
            HStack {
                if isManualSearch, let onResetManualSearch {
                    Button(L10n.text("lyrics.experimental.search.reset")) {
                        isShowingSearch = false
                        onResetManualSearch()
                    }
                }
                Spacer(minLength: 12)
                Button(L10n.text("lyrics.experimental.search.submit"), action: submitSearch)
                    .keyboardShortcut(.defaultAction)
                    .disabled(trimmedSearch.title.isEmpty)
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func submitSearch() {
        let query = trimmedSearch
        guard !query.title.isEmpty, let onManualSearch else { return }
        isShowingSearch = false
        onManualSearch(query.title, query.artist)
    }

    private var lyricsScroll: some View {
        GeometryReader { geometry in
            let horizontalPadding = LyricsLayoutMetrics.horizontalMargin
            let textWidth = LyricsLayoutMetrics.textWidth(viewportWidth: geometry.size.width)
            let duetInset = ExperimentalLyricsDuetLayout.inset(textWidth: textWidth, isDuet: document.isDuet)
            let verticalPadding = LyricsLayoutMetrics.verticalPadding(viewportHeight: geometry.size.height, canFollow: canFollow)
            let fontSize = presentation.fontSize(in: geometry.size)
            ScrollViewReader { proxy in
                let currentItems = currentDisplayItems
                let isIntro = clock.interludes.contains { $0.id == clock.activeInterludeID && $0.kind == .intro }
                let rawFocused = isIntro ? nil : clock.focusIndex
                let focused = rawFocused.flatMap { document.lines.indices.contains($0) ? $0 : nil }
                let active = clock.activeLineIndices
                let target = scrollTarget
                let focusAnchor = focused.flatMap { document.presentationAnchorIndex(for: $0) }
                let focusOrdinal = currentItems.first { $0.group?.anchorLineIndex == focusAnchor }?.ordinal ?? (isIntro ? -1 : 0)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(currentItems) { item in
                            if let group = item.group {
                                lyricGroup(group,
                                           distance: ExperimentalLyricsStyle.visualDistance(abs(item.ordinal - focusOrdinal)),
                                           focused: focused, active: active, duetInset: duetInset, fontSize: fontSize,
                                           onSeek: { seek($0, target: item.id, using: proxy) })
                                    .frame(width: textWidth,
                                           alignment: document.isOppositeSide(group: group) ? .trailing : .leading)
                                    .padding(.vertical, mode == .karaoke ? 10 : 8)
                                    .id(item.id)
                                    .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                                        clock.setPresentationGroupVisible(id: item.id, visible: isVisible)
                                        recordItemVisibility(id: item.id, isVisible: isVisible, in: currentItems)
                                    }
                            } else if let interlude = item.interlude {
                                ExperimentalLyricsInterludeRow(
                                    interlude: interlude, clock: clock,
                                    isActive: clock.activeInterludeID == interlude.id,
                                    offsetMS: offsetMS,
                                    staticPresentation: reduceMotion || !wordMotion || mode != .karaoke,
                                    increasedContrast: contrast == .increased
                                )
                                .frame(width: textWidth, alignment: .leading)
                                .id(item.id)
                                .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                                    clock.setInterludeVisible(id: interlude.id, visible: isVisible)
                                    recordItemVisibility(id: item.id, isVisible: isVisible, in: currentItems)
                                }
                            }
                        }
                    }
                    .frame(width: textWidth, alignment: .leading)
                    .padding(.horizontal, horizontalPadding)
                    .padding(.top, verticalPadding.top)
                    .padding(.bottom, verticalPadding.bottom)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .scrollIndicators(.hidden)
                .mask { LyricsViewportMask(height: geometry.size.height, increasedContrast: contrast == .increased) }
                .onScrollPhaseChange { _, phase in
                    if canFollow && (phase == .tracking || phase == .interacting) {
                        presentation.noteUserScrolled()
                        updateManualReadingAnchor(in: currentItems)
                    }
                }
                .overlay(alignment: .bottom) {
                    if canFollow && !isFollowing {
                        Button {
                            presentation.noteFollowResumed()
                            if let command = presentation.experimentalScroll.resumeFollowing(
                                activeTarget: target,
                                reduceMotion: reduceMotion
                            ) {
                                applyImmediately(command, using: proxy)
                            }
                        } label: {
                            SideBControlLabel(title: L10n.text("fullscreen.returnToCurrentLyric"), symbol: "location.fill")
                        }
                        .buttonStyle(SideBControlStyle())
                        .padding(.bottom, 12)
                        .accessibilityLabel(L10n.text("fullscreen.resumeLyricsTracking"))
                    }
                }
                .onChange(of: target) { _, next in
                    if let command = presentation.experimentalScroll.activeTargetChanged(
                        to: next,
                        canFollow: canFollow,
                        reduceMotion: reduceMotion
                    ) {
                        scheduleCommand(command, using: proxy)
                    }
                }
                .onChange(of: geometry.size) { _, _ in recenterForLayout(using: proxy) }
                .onChange(of: fontSize) { _, _ in recenterForLayout(using: proxy) }
                .onChange(of: showTranslation) { _, _ in recenterForLayout(using: proxy) }
                .onChange(of: showRomanization) { _, _ in recenterForLayout(using: proxy) }
                .onChange(of: mode) { _, _ in recenterForLayout(using: proxy) }
                .onChange(of: recenterRevision) { _, _ in recenterForLayout(using: proxy) }
                .onAppear {
                    if let command = presentation.experimentalScroll.restoreOnAppear(
                        activeTarget: target,
                        canFollow: canFollow
                    ) {
                        scheduleCommand(command, using: proxy)
                    }
                }
            }
        }
    }

    private func lyricGroup(_ group: ExperimentalLyricsPresentationGroup, distance: Int,
                            focused: Int?, active: Set<Int>, duetInset: CGFloat, fontSize: CGFloat,
                            onSeek: @escaping (Double) -> Void) -> some View {
        let lines = document.lines
        let validIndices = group.lineIndices.filter { lines.indices.contains($0) }
        return VStack(alignment: document.isOppositeSide(group: group) ? .trailing : .leading, spacing: 8) {
            ForEach(validIndices, id: \.self) { index in
                if lines.indices.contains(index) {
                    let opposite = document.isOppositeSide(lineIndex: index)
                    ExperimentalLyricsRow(
                        oppositeSide: opposite, turnLabel: document.singerTurnLabel(at: index),
                        line: lines[index], lineIndex: index, clock: clock,
                        isFocused: index == focused, isAnimated: active.contains(index) || !document.hasLineTimings,
                        isPast: isPast(index, focused: focused), distance: distance,
                        backgroundVoice: group.backgroundLineIndices.contains(index),
                        karaoke: mode == .karaoke, offsetMS: offsetMS,
                        fontSize: fontSize, showTranslation: showTranslation, showRomanization: showRomanization,
                        reduceMotion: reduceMotion, increasedContrast: contrast == .increased,
                        wordMotion: wordMotion, isFollowing: isFollowing, onSeek: onSeek
                    )
                    // Opposite-edge insets turn the two singers into conversational columns.
                    .padding(.leading, opposite ? duetInset : 0)
                    .padding(.trailing, opposite ? 0 : duetInset)
                }
            }
        }
    }

    private var scrollTarget: String? {
        if let waiting = clock.interludes.first(where: { $0.id == clock.activeInterludeID }) {
            return waiting.id
        }
        return clock.focusIndex.flatMap { document.presentationAnchorIndex(for: $0) }.map { "line:\($0)" }
    }

    private var timingDescription: String {
        if document.hasWordTimings { return L10n.text("lyrics.experimental.timing.words") }
        if document.hasLineTimings { return L10n.text("lyrics.experimental.timing.lines") }
        return L10n.text("lyrics.experimental.timing.plain")
    }

    private func isPast(_ index: Int, focused: Int?) -> Bool {
        guard let focused,
              document.lines.indices.contains(focused),
              document.lines.indices.contains(index),
              let focusStart = document.lines[focused].effectiveStartMS,
              let start = document.lines[index].effectiveStartMS else { return false }
        return start < focusStart
    }

    private func seek(_ lineMS: Double, target: String, using proxy: ScrollViewProxy) {
        guard let seconds = ExperimentalLyricsSeekTarget.audioSeconds(lineMS: lineMS, offsetMS: offsetMS, duration: duration) else { return }
        presentation.noteFollowResumed()
        let command = presentation.experimentalScroll.seek(to: target, reduceMotion: reduceMotion)
        clock.notifySeek(toAudioSeconds: seconds)
        applyImmediately(command, using: proxy)
        onSeek(seconds)
    }

    private func recenterForLayout(using proxy: ScrollViewProxy) {
        if let command = presentation.experimentalScroll.recenterForLayoutChange(
            activeTarget: scrollTarget,
            canFollow: canFollow,
            reduceMotion: reduceMotion
        ) {
            scheduleCommand(command, using: proxy)
        }
    }

    private func scheduleCommand(_ command: LyricsScrollCoordinator<String>.Command, using proxy: ScrollViewProxy) {
        Task { @MainActor in
            await Task.yield()
            guard presentation.experimentalScroll.canApply(command) else { return }
            applyImmediately(command, using: proxy)
        }
    }

    private func applyImmediately(_ command: LyricsScrollCoordinator<String>.Command, using proxy: ScrollViewProxy) {
        if command.animated && !reduceMotion {
            withAnimation(.spring(response: ExperimentalLyricsStyle.focusTransitionDuration, dampingFraction: 0.96)) {
                proxy.scrollTo(command.target, anchor: .activeLyric)
            }
        } else {
            proxy.scrollTo(command.target, anchor: .activeLyric)
        }
    }

    private func recordItemVisibility(id: String, isVisible: Bool, in items: [ExperimentalLyricsDisplayItem]) {
        let changed = isVisible ? visibleItemIDs.insert(id).inserted : visibleItemIDs.remove(id) != nil
        if changed && !isFollowing {
            updateManualReadingAnchor(in: items)
        }
    }

    private func updateManualReadingAnchor(in items: [ExperimentalLyricsDisplayItem]) {
        guard !isFollowing else { return }
        let orderedVisible = items.filter { visibleItemIDs.contains($0.id) }
        guard !orderedVisible.isEmpty else { return }
        let midAnchor = orderedVisible[orderedVisible.count / 2].id
        presentation.experimentalScroll.recordVisibleManualAnchor(midAnchor)
    }

    private static func layoutPrefixChanged(previous: [String], next: [String], upTo target: String?) -> Bool {
        guard let target else { return previous != next }
        let prevIdx = previous.firstIndex(of: target)
        let nextIdx = next.firstIndex(of: target)
        guard let prevIdx, let nextIdx, prevIdx == nextIdx else { return true }
        return previous[...prevIdx] != next[...nextIdx]
    }

    private func startClock(recenterAfterUpdate: Bool) {
        presentation.activate(playbackIdentity)
        cachedItems = (document, duration, Self.items(document: document, duration: duration))
        clock.start(player: player, document: document, duration: duration,
                    playbackIdentity: playbackIdentity, seekSnapshot: seekSnapshot)
        configureClock()
        if recenterAfterUpdate {
            recenterRevision &+= 1
        }
    }

    private var currentDisplayItems: [ExperimentalLyricsDisplayItem] {
        if cachedItems.document == document && cachedItems.duration == duration {
            return cachedItems.items
        }
        return Self.items(document: document, duration: duration)
    }

    private func configureClock() {
        clock.configure(animateWords: mode == .karaoke, offsetMS: offsetMS,
                        animateInterludes: mode == .karaoke && !reduceMotion && wordMotion)
    }

    private static func items(document: ExperimentalLyricsDocument, duration: Double) -> [ExperimentalLyricsDisplayItem] {
        ExperimentalLyricsDisplayItem.sequence(document: document, duration: duration)
    }

    private var lifecycleInput: ExperimentalLyricsPanelInput {
        .init(document: document, playbackIdentity: playbackIdentity)
    }
}

private struct ExperimentalLyricsPanelInput: Equatable {
    let document: ExperimentalLyricsDocument
    let playbackIdentity: UUID
}

/// Manual scrolling wins until an explicit lyric click/return or a new occurrence.
/// Request generations also prevent a deferred resize/refresh from stealing it back.
struct ExperimentalLyricsFollowState {
    private(set) var isFollowing = true
    private var revision: UInt64 = 0

    mutating func userScrolled() { isFollowing = false; invalidateRequests() }
    mutating func resume() { isFollowing = true; invalidateRequests() }
    mutating func documentChanged(newOccurrence: Bool) {
        if newOccurrence { isFollowing = true }
        invalidateRequests()
    }
    mutating func invalidateRequests() { revision &+= 1 }
    mutating func beginRequest() -> UInt64? {
        guard isFollowing else { return nil }
        invalidateRequests()
        return revision
    }
    func canApply(_ request: UInt64) -> Bool { isFollowing && revision == request }
}

enum ExperimentalLyricsSeekTarget {
    static func audioSeconds(lineMS: Double, offsetMS: Double, duration: Double) -> Double? {
        guard lineMS.isFinite, lineMS >= 0, offsetMS.isFinite else { return nil }
        let seconds = max(0, (lineMS - offsetMS) / 1000)
        guard seconds.isFinite else { return nil }
        return duration.isFinite && duration > 0 ? min(duration, seconds) : seconds
    }
}

/// Duet columns only when there is room for them; narrow panels keep full width.
enum ExperimentalLyricsDuetLayout {
    static let minimumColumnWidth: CGFloat = 460
    static let insetFraction: CGFloat = 0.14

    static func inset(textWidth: CGFloat, isDuet: Bool) -> CGFloat {
        guard isDuet, textWidth.isFinite, textWidth >= minimumColumnWidth else { return 0 }
        return textWidth * insetFraction
    }

    static func alignment(oppositeSide: Bool) -> Side {
        oppositeSide ? .trailing : .leading
    }

    /// One coherent edge for stack, frame, multiline text and context scale.
    struct Side: Equatable {
        let horizontal: HorizontalAlignment
        let frame: Alignment
        let text: TextAlignment
        let scaleAnchor: UnitPoint

        static var leading: Side { Side(horizontal: .leading, frame: .leading, text: .leading, scaleAnchor: .leading) }
        static var trailing: Side { Side(horizontal: .trailing, frame: .trailing, text: .trailing, scaleAnchor: .trailing) }
    }
}

@MainActor
private struct ExperimentalLyricsRow: View {
    let oppositeSide: Bool
    let turnLabel: String?
    let line: ExperimentalLyricLine
    let lineIndex: Int
    let clock: ExperimentalLyricsClock
    let isFocused: Bool
    let isAnimated: Bool
    let isPast: Bool
    let distance: Int
    let backgroundVoice: Bool
    let karaoke: Bool
    let offsetMS: Double
    let fontSize: CGFloat
    let showTranslation: Bool
    var showRomanization = false
    let reduceMotion: Bool
    let increasedContrast: Bool
    let wordMotion: Bool
    let isFollowing: Bool
    let onSeek: (Double) -> Void

    private var rowFontSize: CGFloat { backgroundVoice ? max(18, fontSize * 0.68) : fontSize }
    private var active: Bool { isFocused || isAnimated }
    private var accessibleText: String {
        var text = backgroundVoice ? L10n.text("lyrics.experimental.voice.background") + ". " + line.text : line.text
        if let turnLabel { text = turnLabel + ". " + text }
        if showTranslation, let translation = line.translation { text += ". " + translation }
        return text
    }

    var body: some View {
        let side = ExperimentalLyricsDuetLayout.alignment(oppositeSide: oppositeSide)
        let lyric = VStack(alignment: side.horizontal, spacing: 7) {
            if karaoke && line.hasWordTiming {
                // Only word-active rows subscribe to frame position. A completed focus
                // uses its fixed end timestamp while focus persists through a gap.
                let time = isAnimated
                    ? clock.positionMS + offsetMS
                    : (isPast ? Double.greatestFiniteMagnitude
                       : (isFocused && clock.completedFocusIndex == self.lineIndex ? line.effectiveEndMS ?? 0 : 0))
                ExperimentalKaraokeText(line: line, timeMS: time, active: active,
                                       reduceMotion: reduceMotion, increasedContrast: increasedContrast,
                                       fontSize: rowFontSize, wordMotion: wordMotion, alignment: side.text)
            } else {
                LyricsPhraseText(text: line.text, fontSize: rowFontSize, karaoke: karaoke, alignment: side.text)
            }
            if showRomanization, let romanized = line.romanized {
                Text(romanized)
                    .font(.system(size: max(13, rowFontSize * 0.62), weight: .semibold))
                    .foregroundStyle(.white.opacity(increasedContrast ? 0.95 : 0.72))
                    .multilineTextAlignment(side.text)
            }
            if showTranslation, let translation = line.translation, !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(translation)
                    .font(.system(size: max(13, rowFontSize * 0.57)))
                    .foregroundStyle(.white.opacity(increasedContrast ? 0.95 : 0.80))
                    .multilineTextAlignment(side.text)
            }
        }
        .modifier(LyricsContextPresentation(karaoke: karaoke, active: active, distance: distance,
                                           isFollowing: isFollowing, reduceMotion: reduceMotion,
                                           increasedContrast: increasedContrast,
                                           scaleAnchor: side.scaleAnchor))
        let content = VStack(alignment: side.horizontal, spacing: 4) {
            if let turnLabel {
                Text(turnLabel)
                    .font(.system(size: max(11, rowFontSize * 0.42), weight: .semibold))
                    .foregroundStyle(.white.opacity(increasedContrast ? 0.90 : 0.55))
                    .lineLimit(1)
                    .multilineTextAlignment(side.text)
            }
            lyric
        }
        .frame(maxWidth: .infinity, alignment: side.frame)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibleText)

        if let start = line.effectiveStartMS {
            Button { onSeek(start) } label: { content }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibleText)
                .accessibilityAddTraits(isFocused ? [.isSelected] : [])
                .accessibilityHint(L10n.text("fullscreen.goToLyricLine"))
        } else { content }
    }
}

@MainActor
private struct ExperimentalLyricsInterludeRow: View {
    let interlude: ExperimentalLyricsInterlude
    let clock: ExperimentalLyricsClock
    let isActive: Bool
    let offsetMS: Double
    let staticPresentation: Bool
    let increasedContrast: Bool

    var body: some View {
        // Reserve stable geometry so the row cannot collapse during a simultaneous
        // focus/scroll transition at the next vocal entrance. Hidden rows never tick.
        let progress = isActive && !staticPresentation ? interlude.progress(at: clock.positionMS + offsetMS) : 1
        ExperimentalLyricsInterludeIndicator(progress: progress, increasedContrast: increasedContrast)
            .opacity(isActive ? 1 : 0)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.text(accessibilityKey))
            .accessibilityHidden(!isActive)
    }

    private var accessibilityKey: String {
        switch interlude.kind {
        case .intro: "lyrics.experimental.wait.intro"
        case .interlude: "lyrics.experimental.wait.interlude"
        case .outro: "lyrics.experimental.wait.outro"
        }
    }
}

/// Stateless drawing keeps the indicator tied to the media clock and makes paused
/// and reduced-motion presentations independent of an animation timer.
struct ExperimentalLyricsInterludeIndicator: View {
    let progress: Double
    let increasedContrast: Bool

    var body: some View {
        let value = progress.isFinite ? min(1, max(0, progress)) : 0
        HStack(spacing: 10) {
            ForEach(0..<3) { index in
                let fill = min(1, max(0, value * 3 - Double(index)))
                Circle()
                    .fill(.white.opacity(increasedContrast ? 0.65 + 0.35 * fill : 0.22 + 0.78 * fill))
                    .frame(width: 14, height: 14)
                    .scaleEffect(0.52 + 0.48 * fill)
                    .shadow(color: .white.opacity(increasedContrast ? 0 : 0.45 * fill), radius: 16)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Overlay shared by loaded lyrics and the original/loading/empty states.
/// Its controls never take height away from the lyrics viewport.
struct LyricsOptionsMenu<Options: View>: View {
    let isShowingNewLyrics: Bool
    let onToggleLyrics: () -> Void
    let onRefresh: () -> Void
    let isRefreshing: Bool
    @ViewBuilder let options: () -> Options

    var body: some View {
        Menu {
            options()
            Section {
                if isShowingNewLyrics {
                    Button(L10n.text("lyrics.experimental.refresh"), action: onRefresh)
                        .disabled(isRefreshing)
                }
                Button(L10n.text(isShowingNewLyrics ? "lyrics.experimental.returnToCurrent" : "lyrics.experimental.tryNew"),
                       action: onToggleLyrics)
                    .disabled(isRefreshing && !isShowingNewLyrics)
                    .accessibilityIdentifier("lyrics.experimental.switch")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.text("lyrics.experimental.options"))
        .accessibilityLabel(L10n.text("lyrics.experimental.options"))
        .accessibilityIdentifier("lyrics.options")
        .windowGestureRegion(.excluded)
    }
}
