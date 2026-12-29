import SwiftUI
import UniformTypeIdentifiers
import SideBCore

private func settingsText(_ es: String, _ en: String) -> String {
    L10n.language == .es ? es : en
}

/// Secciones que agrupan las categorías en la barra lateral de Configuración.
enum SettingsSection: String, CaseIterable, Identifiable {
    case app
    case content
    case account

    var id: String { rawValue }

    var title: String {
        switch self {
        case .app: return L10n.text("settings.section.app")
        case .content: return L10n.text("settings.section.content")
        case .account: return L10n.text("settings.section.account")
        }
    }
}

/// Categorías del panel de configuración de Side B
enum SettingsCategory: String, CaseIterable, Identifiable, Sendable {
    case general
    case playback
    case lyrics
    case appearance
    case shortcuts
    case homeFeed
    case visualProviders
    case account
    case storage

    var id: String { rawValue }

    var section: SettingsSection {
        switch self {
        case .general, .playback, .lyrics, .appearance, .shortcuts: return .app
        case .homeFeed, .visualProviders: return .content
        case .account, .storage: return .account
        }
    }

    var titleKey: String {
        switch self {
        case .general: return "settings.category.general"
        case .playback: return "settings.category.playback"
        case .lyrics: return "settings.category.lyrics"
        case .appearance: return "settings.category.appearance"
        case .visualProviders: return "settings.category.visualProviders"
        case .homeFeed: return "settings.category.homeFeed"
        case .account: return "settings.category.account"
        case .storage: return "settings.category.storage"
        case .shortcuts: return "settings.category.shortcuts"
        }
    }

    var subtitleKey: String {
        switch self {
        case .general: return "settings.subtitle.general"
        case .playback: return "settings.subtitle.playback"
        case .lyrics: return "settings.subtitle.lyrics"
        case .appearance: return "settings.subtitle.appearance"
        case .visualProviders: return "settings.subtitle.visualProviders"
        case .homeFeed: return "settings.subtitle.homeFeed"
        case .account: return "settings.subtitle.account"
        case .storage: return "settings.subtitle.storage"
        case .shortcuts: return "settings.subtitle.shortcuts"
        }
    }

    var title: String { L10n.text(titleKey) }
    var subtitle: String { L10n.text(subtitleKey) }

    func title(language: AppLanguage) -> String { L10n.text(titleKey, language: language) }
    func subtitle(language: AppLanguage) -> String { L10n.text(subtitleKey, language: language) }

    /// Nombre de SF Symbol. Siempre contorno, sin relleno, para mantener un trazo uniforme.
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .playback: return "play.circle"
        case .lyrics: return "text.quote"
        case .appearance: return "circle.lefthalf.filled"
        case .shortcuts: return "command"
        case .homeFeed: return "house"
        case .visualProviders: return "quote.bubble"
        case .account: return "person.crop.circle"
        case .storage: return "internaldrive"
        }
    }
}

private struct HighlightedSettingIDKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

private extension EnvironmentValues {
    var highlightedSettingID: String? {
        get { self[HighlightedSettingIDKey.self] }
        set { self[HighlightedSettingIDKey.self] = newValue }
    }
}

private struct SettingsScrollRequest: Equatable {
    let token = UUID()
    let targetID: String
    let anchor: UnitPoint
}

/// Panel de Configuración: barra lateral por secciones y listas agrupadas al estilo de Música.
struct SettingsModalView: View {
    var homeViewModel: HomeViewModel
    var accountViewModel: AccountViewModel? = nil
    var playerViewModel: PlayerViewModel? = nil
    var cookieStorage: CookieStorage? = nil
    var rustCore: SideBCore? = nil
    var onLoginRequested: (() -> Void)? = nil
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedCategory: SettingsCategory = .general
    @State private var searchQuery: String = ""
    @FocusState private var isSearchFocused: Bool
    @State private var highlightedSettingID: String?
    @State private var highlightClearTask: Task<Void, Never>?
    @State private var scrollRequest: SettingsScrollRequest?

    // App Preferences
    @AppStorage(HomeAppearance.solidBackgroundKey, store: HomeAppearance.preferences)
    private var useSolidHomeBackground = false

    @AppStorage(HomeAppearance.fullscreenBackdropKey, store: HomeAppearance.preferences)
    private var fullscreenBackdropRaw = FullscreenBackdropStyle.artwork.rawValue

    @AppStorage(HomeAppearance.albumCardStyleKey, store: HomeAppearance.preferences)
    private var albumCardStyleRawValue = HomeAlbumCardStyle.tinted.rawValue

    @AppStorage(SidebarStyle.preferenceKey, store: HomeAppearance.preferences)
    private var sidebarStyleRawValue = SidebarStyle.collection.rawValue

    @AppStorage(HomeAppearance.contentBorderKey, store: HomeAppearance.preferences)
    private var contentBorderRaw = ContentBorderStyle.default.rawValue

    @AppStorage(HomeAppearance.animatedArtworkKey, store: HomeAppearance.preferences)
    private var animatedArtworkEnabled = true

    @AppStorage(QueuePreferences.selectionKey, store: HomeAppearance.preferences)
    private var queueSelectionRaw = QueueRecommendationSelection.advance.rawValue

    @AppStorage(SidebarBottomContentPreferences.preferenceKey, store: HomeAppearance.preferences)
    private var sidebarBottomContentRaw = SidebarBottomContent.queue.rawValue

    // States for Storage, Updates & Home customization
    private enum StorageClearTarget: Equatable {
        case artwork, visualProvider, images
    }
    @State private var storageUsage: AppStorageUsage?
    @State private var isLoadingStorage = false
    @State private var clearingTarget: StorageClearTarget?
    @State private var storageError = false
    @State private var isCheckingUpdates = false
    @State private var categoryFilterText = ""
    @State private var draggingSource: String?
    @State private var draggingCategory: String?

    private var appPreferences: AppPreferences { AppPreferences.shared }
    private var audioService: AudioPlayerService { playerViewModel?.audioService ?? AudioPlayerService.shared }
    private var updateService: UpdateService { UpdateService.shared }

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingCategories: [SettingsCategory] {
        SettingsSearchEngine.matchingCategories(query: searchQuery)
    }

    private var matchingSettingItems: [SettingsSearchItem] {
        Array(SettingsSearchEngine.matchingSettings(query: searchQuery).prefix(8))
    }

    private var rules: [HomeRecommendationSourceRule] {
        homeViewModel.recommendationSettings.sources(for: homeViewModel.featuredCollectionKind)
    }

    private var homeCategories: [HomeCategoryOption] {
        guard !categoryFilterText.isEmpty else { return homeViewModel.receivedCategories }
        return homeViewModel.receivedCategories.filter {
            L10n.providerHeading($0.title).localizedStandardContains(categoryFilterText)
        }
    }

    /// El feed de Inicio usa dos columnas, por eso admite más ancho que el resto.
    private var detailMaxWidth: CGFloat {
        selectedCategory == .homeFeed ? 980 : 720
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebarView
                .frame(width: 248)

            Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1)

            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(SettingsPresentation.detailSurface)
        .frame(minWidth: SettingsPresentation.minimumSize.width, minHeight: SettingsPresentation.minimumSize.height)
        .background {
            Button("") {
                isSearchFocused = true
            }
            .keyboardShortcut("f", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .background {
            // Esc cierra aunque ningún control tenga el foco: `onExitCommand` sólo llega por la cadena de foco.
            Button("", action: handleEscape)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onExitCommand(perform: handleEscape)
        .sheet(isPresented: updateService.sheetBinding(inSettings: true)) {
            UpdateModalSheet()
        }
        .onAppear { updateService.isSettingsOpen = true }
        .onDisappear {
            updateService.isSettingsOpen = false
            highlightClearTask?.cancel()
            highlightClearTask = nil
        }
        .task(id: selectedCategory == .storage) {
            if selectedCategory == .storage {
                await refreshStorageUsage()
            }
        }
    }

    private func handleEscape() {
        if isSearchFocused && !searchQuery.isEmpty {
            searchQuery = ""
        } else {
            onClose()
        }
    }

    // MARK: - Search Navigation

    private func selectCategory(_ category: SettingsCategory) {
        clearHighlight()
        selectedCategory = category
        scrollRequest = SettingsScrollRequest(targetID: "settings-top", anchor: .top)
    }

    private func jumpToSetting(_ item: SettingsSearchItem) {
        clearHighlight()
        selectedCategory = item.category
        let targetID = item.id
        scrollRequest = SettingsScrollRequest(targetID: targetID, anchor: .center)
        highlightClearTask = Task { @MainActor in
            await Task.yield()
            if reduceMotion {
                highlightedSettingID = targetID
            } else {
                withAnimation(.easeOut(duration: 0.18)) {
                    highlightedSettingID = targetID
                }
            }
            try? await Task.sleep(for: .milliseconds(1800))
            guard !Task.isCancelled else { return }
            if reduceMotion {
                highlightedSettingID = nil
            } else {
                withAnimation(.easeOut(duration: 0.3)) {
                    highlightedSettingID = nil
                }
            }
        }
    }

    private func clearHighlight() {
        highlightClearTask?.cancel()
        highlightClearTask = nil
        highlightedSettingID = nil
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.primary.opacity(0.12)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(L10n.text("settings.close"))
                .accessibilityLabel(L10n.text("settings.close"))
                Text(L10n.text("settings.title"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            searchField
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 6)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(SettingsSection.allCases) { section in
                        let items = matchingCategories.filter { $0.section == section }
                        if !items.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(section.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 10)
                                    .padding(.bottom, 3)
                                ForEach(items) { category in
                                    SettingsSidebarItem(
                                        category: category,
                                        isSelected: selectedCategory == category
                                    ) {
                                        selectCategory(category)
                                    }
                                }
                            }
                        }
                    }

                    if !trimmedQuery.isEmpty && !matchingSettingItems.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            Divider()
                                .opacity(0.2)
                                .padding(.horizontal, 4)
                                .padding(.bottom, 6)
                            Text(L10n.text("settings.search.matches"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 10)
                                .padding(.bottom, 3)
                            ForEach(matchingSettingItems) { item in
                                SettingsSearchMatchRow(
                                    item: item,
                                    detail: SettingsSearchEngine.matchDetail(for: item, query: searchQuery)
                                ) {
                                    jumpToSetting(item)
                                }
                            }
                        }
                    }

                    if matchingCategories.isEmpty {
                        Text(L10n.text("settings.search.noResults"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .frame(maxHeight: .infinity)
        .background(SettingsPresentation.sidebarSurface)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(L10n.text("settings.searchPlaceholder"), text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isSearchFocused)
                .onSubmit {
                    guard !trimmedQuery.isEmpty else { return }
                    if let firstItem = matchingSettingItems.first {
                        jumpToSetting(firstItem)
                    } else if let firstCategory = matchingCategories.first {
                        selectCategory(firstCategory)
                    }
                }
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                    isSearchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text("settings.search.clear"))
            } else {
                Text("⌘F")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(isSearchFocused ? 0.10 : 0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSearchFocused ? Color.sidebAccentHighlight.opacity(0.7) : Color.clear, lineWidth: 1)
        )
    }

    // MARK: - Detail

    private var detailView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 26) {
                    Color.clear
                        .frame(height: 0)
                        .id("settings-top")

                    VStack(alignment: .leading, spacing: 5) {
                        Text(selectedCategory.title)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.primary)
                            .accessibilityAddTraits(.isHeader)
                        Text(selectedCategory.subtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }

                    switch selectedCategory {
                    case .general:
                        generalSettingsView
                    case .playback:
                        playbackSettingsView
                    case .lyrics:
                        lyricsSettingsView
                    case .appearance:
                        appearanceSettingsView
                    case .visualProviders:
                        visualProvidersSettingsView
                    case .homeFeed:
                        homeFeedSettingsView
                    case .account:
                        accountSettingsView
                    case .storage:
                        storageSettingsView
                    case .shortcuts:
                        shortcutsSettingsView
                    }
                }
                .frame(maxWidth: detailMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 36)
                .padding(.top, 34)
                .padding(.bottom, 32)
            }
            .environment(\.highlightedSettingID, highlightedSettingID)
            .onChange(of: scrollRequest) { _, request in
                guard let request else { return }
                Task { @MainActor in
                    await Task.yield()
                    if reduceMotion {
                        proxy.scrollTo(request.targetID, anchor: request.anchor)
                    } else {
                        withAnimation(.easeInOut(duration: 0.28)) {
                            proxy.scrollTo(request.targetID, anchor: request.anchor)
                        }
                    }
                }
            }
        }
    }

    // MARK: - General

    private var generalSettingsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: L10n.text("settings.group.language")) {
                SettingsRow(title: L10n.text("settings.language"), settingID: "language") {
                    Picker(L10n.text("settings.language"), selection: Binding(
                        get: { L10n.language },
                        set: { AppLanguageStore.shared.setLanguage($0) }
                    )) {
                        ForEach(AppLanguage.allCases, id: \.rawValue) { language in
                            Text(verbatim: language.nativeName).tag(language)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }

            SettingsGroup(title: L10n.text("settings.group.startup")) {
                SettingsRow(
                    title: L10n.text("settings.playOnStart"),
                    subtitle: L10n.text("settings.playOnStart.hint"),
                    settingID: "play-on-start"
                ) {
                    SettingsSwitch(title: L10n.text("settings.playOnStart"), isOn: Binding(
                        get: { appPreferences.playOnStart },
                        set: { appPreferences.playOnStart = $0 }
                    ))
                }
            }

            SettingsGroup(title: L10n.text("menu.search")) {
                SettingsRow(
                    title: L10n.text("settings.search.showVideos"),
                    subtitle: L10n.text("settings.search.showVideos.hint"),
                    settingID: "search-videos"
                ) {
                    SettingsSwitch(title: L10n.text("settings.search.showVideos"), isOn: Binding(
                        get: { SearchPreferences.shared.showVideos },
                        set: { SearchPreferences.shared.showVideos = $0 }
                    ))
                }
            }

            SettingsGroup(title: L10n.text("settings.group.updates")) {
                SettingsRow(
                    title: L10n.text("update.installed") + ": Side B " + updateService.currentVersion,
                    subtitle: updateStatusSummary,
                    settingID: "check-updates"
                ) {
                    Button {
                        isCheckingUpdates = true
                        Task {
                            await updateService.checkForUpdates(manual: true)
                            isCheckingUpdates = false
                        }
                    } label: {
                        if isCheckingUpdates {
                            ProgressView()
                                .controlSize(.small)
                                .frame(minWidth: 96)
                        } else {
                            Text(L10n.text("menu.check_updates"))
                        }
                    }
                    .disabled(isCheckingUpdates)
                }

                SettingsRow(
                    title: L10n.text("settings.autoCheckUpdates"),
                    subtitle: L10n.text("settings.autoCheckUpdates.hint"),
                    settingID: "auto-updates"
                ) {
                    SettingsSwitch(title: L10n.text("settings.autoCheckUpdates"), isOn: Binding(
                        get: { updateService.autoCheckUpdates },
                        set: { updateService.autoCheckUpdates = $0 }
                    ))
                }

                if let skipped = updateService.skippedVersion {
                    SettingsRow(
                        title: L10n.text("settings.skippedVersion"),
                        subtitle: L10n.text("settings.skippedVersion.hint", args: [skipped]),
                        settingID: "skipped-version"
                    ) {
                        Button(L10n.text("settings.resetSkipped")) {
                            updateService.resetSkippedVersion()
                        }
                    }
                }
            }
        }
    }

    private var updateStatusSummary: String {
        switch updateService.state {
        case .idle, .upToDate:
            return L10n.text("settings.updates.upToDate")
        case .checking:
            return L10n.text("settings.updates.checking")
        case .available(let info):
            return L10n.text("settings.updates.available", args: [info.version])
        case .failed(let msg):
            return msg
        default:
            return ""
        }
    }

    // MARK: - Reproducción

    private var playbackSettingsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: L10n.text("settings.group.playbackBehavior")) {
                SettingsRow(
                    title: L10n.text("settings.autoplay"),
                    subtitle: L10n.text("settings.autoplay.hint"),
                    settingID: "autoplay"
                ) {
                    SettingsSwitch(title: L10n.text("settings.autoplay"), isOn: Binding(
                        get: { appPreferences.autoplay },
                        set: { appPreferences.autoplay = $0 }
                    ))
                }

                SettingsRow(
                    title: L10n.text("settings.stickyShuffle"),
                    subtitle: L10n.text("settings.stickyShuffle.hint"),
                    settingID: "sticky-shuffle"
                ) {
                    SettingsSwitch(title: L10n.text("settings.stickyShuffle"), isOn: Binding(
                        get: { appPreferences.stickyShuffle },
                        set: { appPreferences.stickyShuffle = $0 }
                    ))
                }

                SettingsRow(
                    title: L10n.text("settings.preventDuplicates"),
                    subtitle: L10n.text("settings.preventDuplicates.hint"),
                    settingID: "prevent-duplicates"
                ) {
                    SettingsSwitch(title: L10n.text("settings.preventDuplicates"), isOn: Binding(
                        get: { appPreferences.preventDuplicates },
                        set: { appPreferences.preventDuplicates = $0 }
                    ))
                }
            }

            SettingsGroup(
                title: L10n.text("queue.settings.title"),
                footer: L10n.text("queue.selection.hint")
            ) {
                SettingsRow(title: L10n.text("queue.selection.label"), settingID: "queue-selection") {
                    Picker(L10n.text("queue.selection.label"), selection: Binding(
                        get: { QueueRecommendationSelection.resolve(queueSelectionRaw).rawValue },
                        set: { queueSelectionRaw = $0 }
                    )) {
                        ForEach(QueueRecommendationSelection.allCases, id: \.rawValue) { mode in
                            Text(L10n.text(mode.labelKey)).tag(mode.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }

            SettingsGroup(title: L10n.text("settings.group.audio")) {
                SettingsRow(
                    title: L10n.text("settings.normalizeVolume"),
                    subtitle: L10n.text("settings.normalizeVolume.hint"),
                    settingID: "normalize-volume"
                ) {
                    SettingsSwitch(title: L10n.text("settings.normalizeVolume"), isOn: Binding(
                        get: { audioService.normalizeVolume },
                        set: { audioService.normalizeVolume = $0 }
                    ))
                }

                SettingsRow(
                    title: L10n.text("settings.exponentialVolume"),
                    subtitle: L10n.text("settings.exponentialVolume.hint"),
                    settingID: "exponential-volume"
                ) {
                    SettingsSwitch(title: L10n.text("settings.exponentialVolume"), isOn: Binding(
                        get: { audioService.exponentialVolume },
                        set: { audioService.exponentialVolume = $0 }
                    ))
                }
            }

            SettingsGroup(
                title: L10n.text("settings.sidebarBottomContent.cardTitle"),
                footer: L10n.text("settings.sidebarBottomContent.hint")
            ) {
                SettingsRow(title: L10n.text("settings.sidebarBottomContent.label"), settingID: "sidebar-bottom") {
                    Picker(L10n.text("settings.sidebarBottomContent.label"), selection: Binding(
                        get: { SidebarBottomContent.resolve(sidebarBottomContentRaw).rawValue },
                        set: { sidebarBottomContentRaw = $0 }
                    )) {
                        ForEach(SidebarBottomContent.allCases) { option in
                            Text(L10n.text(option.labelKey)).tag(option.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
        }
    }

    // MARK: - Apariencia

    private var appearanceSettingsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: L10n.text("settings.appearance")) {
                SettingsRow(title: L10n.text("settings.sidebarLayout"), settingID: "sidebar-layout") {
                    Picker(L10n.text("settings.sidebarLayout"), selection: Binding(
                        get: { SidebarStyle.resolve(sidebarStyleRawValue).rawValue },
                        set: { sidebarStyleRawValue = $0 }
                    )) {
                        ForEach(SidebarStyle.allCases) { style in
                            Text(style.title).tag(style.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                SettingsRow(
                    title: L10n.text("settings.homeBackground"),
                    subtitle: L10n.text("settings.homeBackground.hint"),
                    settingID: "home-background"
                ) {
                    Picker(L10n.text("settings.homeBackground"), selection: $useSolidHomeBackground) {
                        Text(L10n.text("settings.homeBackground.ambient")).tag(false)
                        Text(L10n.text("settings.homeBackground.solid")).tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                SettingsRow(
                    title: L10n.text("settings.fullscreenBackdrop"),
                    subtitle: L10n.text("settings.fullscreenBackdrop.hint"),
                    settingID: "fullscreen-backdrop"
                ) {
                    Picker(L10n.text("settings.fullscreenBackdrop"), selection: Binding(
                        get: { FullscreenBackdropStyle.resolve(fullscreenBackdropRaw).rawValue },
                        set: { fullscreenBackdropRaw = $0 }
                    )) {
                        ForEach(FullscreenBackdropStyle.allCases) { style in
                            Text(style.title).tag(style.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                SettingsRow(
                    title: L10n.text("settings.contentBorder"),
                    subtitle: L10n.text("settings.contentBorder.hint"),
                    settingID: "content-border"
                ) {
                    Picker(L10n.text("settings.contentBorder"), selection: Binding(
                        get: { ContentBorderStyle.resolve(contentBorderRaw).rawValue },
                        set: { contentBorderRaw = $0 }
                    )) {
                        ForEach(ContentBorderStyle.allCases) { style in Text(style.title).tag(style.rawValue) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                SettingsRow(
                    title: L10n.text("settings.albumCardStyle"),
                    subtitle: L10n.text("settings.albumCardStyle.hint"),
                    settingID: "album-card-style"
                ) {
                    Picker(L10n.text("settings.albumCardStyle"), selection: Binding(
                        get: { HomeAlbumCardStyle(rawValue: albumCardStyleRawValue)?.rawValue ?? HomeAlbumCardStyle.tinted.rawValue },
                        set: { albumCardStyleRawValue = $0 }
                    )) {
                        Text(L10n.text("settings.albumCardStyle.tinted")).tag(HomeAlbumCardStyle.tinted.rawValue)
                        Text(L10n.text("settings.albumCardStyle.white")).tag(HomeAlbumCardStyle.white.rawValue)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }

            SettingsGroup(title: L10n.text("settings.animatedArtwork")) {
                SettingsRow(
                    title: L10n.text("settings.animatedArtwork"),
                    subtitle: L10n.text("settings.animatedArtwork.hint"),
                    settingID: "animated-artwork"
                ) {
                    SettingsSwitch(title: L10n.text("settings.animatedArtwork"), isOn: $animatedArtworkEnabled)
                }
            }
        }
    }

    // MARK: - Letras

    private var lyricsSettingsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            LyricsSettings()
            LyricsSourcesSettings(rustCore: rustCore)
                .settingsSearchHighlight(id: "lyrics-sources")
        }
    }

    // MARK: - Proveedores visuales

    private var visualProvidersSettingsView: some View {
        SettingsGroup {
            VisualProviderSettings()
                .settingsSearchHighlight(id: "visual-providers")
        }
    }

    // MARK: - Inicio

    private var homeFeedSettingsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: L10n.text("settings.featured")) {
                SettingsRow(title: L10n.text("settings.featuredKind"), settingID: "home-featured") {
                    Picker(L10n.text("settings.featuredKind"), selection: Binding(
                        get: { homeViewModel.featuredCollectionKind },
                        set: { homeViewModel.setFeaturedCollectionKind($0) }
                    )) {
                        Text(L10n.text("settings.albums")).tag(HomeFeaturedCollectionKind.albums)
                        Text(L10n.text("settings.playlists")).tag(HomeFeaturedCollectionKind.playlists)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) {
                    sourcesGroup.frame(minWidth: 400, maxWidth: .infinity)
                    categoriesGroup.frame(minWidth: 400, maxWidth: .infinity)
                }
                VStack(alignment: .leading, spacing: 24) {
                    sourcesGroup
                    categoriesGroup
                }
            }
        }
    }

    private var sourcesGroup: some View {
        let currentRules = rules
        return SettingsGroup(
            title: L10n.text("settings.group.sources"),
            footer: L10n.text("settings.sourcesHint")
        ) {
            ForEach(Array(currentRules.enumerated()), id: \.element.id) { index, rule in
                sourceRow(rule, index: index, count: currentRules.count)
            }

            if homeViewModel.allFeaturedSourcesDisabled {
                Text(L10n.text("settings.enableSource"))
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button(L10n.text("settings.restoreSources")) {
                    var settings = homeViewModel.recommendationSettings
                    settings.setSources(
                        HomeRecommendationSettings.default.sources(for: homeViewModel.featuredCollectionKind),
                        for: homeViewModel.featuredCollectionKind
                    )
                    homeViewModel.setRecommendationSettings(settings)
                }
                .controlSize(.small)
            }
        }
        .settingsSearchHighlight(id: "home-sources")
    }

    private var categoriesGroup: some View {
        SettingsGroup(
            title: L10n.text("settings.categories"),
            footer: L10n.text("settings.categoriesHint") + "\n" + orderDescription
        ) {
            if homeViewModel.receivedCategories.count > 6 {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField(L10n.text("settings.searchCategory"), text: $categoryFilterText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                }
            }

            ForEach(homeCategories) { category in
                categoryRow(category)
            }

            HStack(spacing: 8) {
                Button(L10n.text("settings.showAll")) {
                    var settings = homeViewModel.recommendationSettings
                    settings.hiddenCategoryKeys = []
                    homeViewModel.setRecommendationSettings(settings)
                }
                Button(L10n.text("settings.youtubeOrder")) {
                    setCategoryOrder(.youtube)
                }
                Button(L10n.text("settings.restoreOrder")) {
                    setCategoryOrder(.sideB)
                }
                Spacer()
            }
            .controlSize(.small)
        }
        .settingsSearchHighlight(id: "home-categories")
    }

    private var orderDescription: String {
        switch homeViewModel.recommendationSettings.categoryOrderMode {
        case .sideB: return L10n.text("settings.orderSideB")
        case .youtube: return L10n.text("settings.orderYouTube")
        case .custom: return L10n.text("settings.orderCustom")
        }
    }

    private func setCategoryOrder(_ mode: HomeCategoryOrderMode) {
        var settings = homeViewModel.recommendationSettings
        settings.categoryOrderMode = mode
        settings.categoryOrder = []
        homeViewModel.setRecommendationSettings(settings)
    }

    private func sourceRow(_ rule: HomeRecommendationSourceRule, index: Int, count: Int) -> some View {
        let title = rule.source.title
        return HStack(spacing: 10) {
            dragHandle(title: title).onDrag {
                draggingSource = rule.id
                return NSItemProvider(object: NSString(string: "source:\(rule.id)"))
            }

            Text(title)
                .font(.system(size: 13))
                .lineLimit(1)

            Spacer(minLength: 8)

            moveButtons(id: "source-\(rule.id)", title: title, index: index, count: count) { delta in
                moveSource(rule.id, delta: delta)
            }

            SettingsSwitch(title: title, isOn: Binding(get: {
                rule.enabled
            }, set: { enabled in
                var settings = homeViewModel.recommendationSettings
                var updated = rules
                if let idx = updated.firstIndex(where: { $0.id == rule.id }) { updated[idx].enabled = enabled }
                settings.setSources(updated, for: homeViewModel.featuredCollectionKind)
                homeViewModel.setRecommendationSettings(settings)
            }))
        }
        .contentShape(Rectangle())
        .onDrop(of: [UTType.utf8PlainText], isTargeted: nil) { _ in
            guard let source = draggingSource else { return false }
            draggingSource = nil
            moveSource(source, before: rule.id)
            return true
        }
    }

    private func categoryRow(_ category: HomeCategoryOption) -> some View {
        let heading = L10n.providerHeading(category.title)
        let allCategories = homeViewModel.receivedCategories
        let index = allCategories.firstIndex(where: { $0.id == category.id }) ?? 0
        return HStack(spacing: 10) {
            dragHandle(title: heading).onDrag {
                draggingCategory = category.id
                return NSItemProvider(object: NSString(string: "category:\(category.id)"))
            }

            Text(heading)
                .font(.system(size: 13))
                .lineLimit(1)

            Spacer(minLength: 8)

            moveButtons(id: "category-\(category.id)", title: heading, index: index, count: allCategories.count) { delta in
                moveCategory(category.id, delta: delta)
            }

            SettingsSwitch(title: heading, isOn: Binding(get: {
                homeViewModel.recommendationSettings.isCategoryVisible(key: category.id)
            }, set: { visible in
                var settings = homeViewModel.recommendationSettings
                settings.hiddenCategoryKeys.removeAll { $0 == category.id }
                if !visible { settings.hiddenCategoryKeys.append(category.id) }
                homeViewModel.setRecommendationSettings(settings)
            }))
        }
        .contentShape(Rectangle())
        .onDrop(of: [UTType.utf8PlainText], isTargeted: nil) { _ in
            guard let source = draggingCategory else { return false }
            draggingCategory = nil
            moveCategory(source, before: category.id)
            return true
        }
    }

    private func dragHandle(title: String) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.tertiary)
            .frame(width: 16, height: 24)
            .help(L10n.text("settings.drag", args: [title]))
            .accessibilityLabel(L10n.text("settings.dragAX", args: [title]))
    }

    private func moveButtons(id: String, title: String, index: Int, count: Int, move: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            Button { move(-1) } label: { Image(systemName: "chevron.up").frame(width: 20, height: 22) }
                .disabled(index == 0)
                .accessibilityLabel(L10n.text("settings.up", args: [title]))
            Button { move(1) } label: { Image(systemName: "chevron.down").frame(width: 20, height: 22) }
                .disabled(index >= count - 1)
                .accessibilityLabel(L10n.text("settings.down", args: [title]))
        }
        .buttonStyle(.plain)
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.secondary)
    }

    private func moveSource(_ id: String, delta: Int? = nil, before target: String? = nil) {
        var updated = rules
        guard let index = updated.firstIndex(where: { $0.id == id }) else { return }
        let destination = delta.map { min(max(index + $0, 0), updated.count - 1) }
            ?? target.flatMap { target in updated.firstIndex(where: { $0.id == target }) } ?? index
        guard destination != index else { return }
        let rule = updated.remove(at: index)
        updated.insert(rule, at: destination)
        var settings = homeViewModel.recommendationSettings
        settings.setSources(updated, for: homeViewModel.featuredCollectionKind)
        homeViewModel.setRecommendationSettings(settings)
    }

    private func moveCategory(_ id: String, delta: Int? = nil, before target: String? = nil) {
        var order = homeViewModel.receivedCategories.map(\.id)
        guard let index = order.firstIndex(of: id) else { return }
        let destination = delta.map { min(max(index + $0, 0), order.count - 1) }
            ?? target.flatMap { order.firstIndex(of: $0) } ?? index
        guard destination != index else { return }
        order.insert(order.remove(at: index), at: destination)
        var settings = homeViewModel.recommendationSettings
        order.append(contentsOf: settings.categoryOrder.filter { !order.contains($0) })
        settings.categoryOrderMode = .custom
        settings.categoryOrder = order
        homeViewModel.setRecommendationSettings(settings)
    }

    // MARK: - Cuenta

    private var accountSettingsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup {
                if let accountVM = accountViewModel, accountVM.isLoggedIn, let account = accountVM.account {
                    HStack(spacing: 14) {
                        if let thumb = account.thumbnail, let url = URL(string: thumb) {
                            AsyncImage(url: url) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Circle().fill(Color.primary.opacity(0.12))
                            }
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                        } else {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.system(size: 52))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(.secondary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.name ?? L10n.text("account.user"))
                                .font(.system(size: 15, weight: .semibold))
                            if let handle = account.handle {
                                Text(handle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            if let email = account.email {
                                Text(email)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        Spacer()

                        Button(L10n.text("account.sign_out")) {
                            if let core = rustCore, let storage = cookieStorage {
                                accountVM.logout(core: core, storage: storage)
                            }
                        }
                    }
                } else {
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 40, weight: .light))
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.text("account.guest_mode"))
                                .font(.system(size: 14, weight: .semibold))
                            Text(settingsText(
                                "Iniciá sesión para sincronizar tus listas de reproducción, 'Me gusta' y recomendaciones.",
                                "Sign in to sync your playlists, likes, and personalized recommendations."))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer()

                        Button(L10n.text("account.sign_in_ellipsis")) {
                            onLoginRequested?()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }

            SettingsGroup(
                title: L10n.text("settings.group.privacy"),
                footer: L10n.text("settings.privacy.footer")
            ) {
                SettingsRow(
                    title: L10n.text("settings.enableHistory"),
                    subtitle: L10n.text("settings.enableHistory.hint"),
                    settingID: "enable-history"
                ) {
                    SettingsSwitch(title: L10n.text("settings.enableHistory"), isOn: Binding(
                        get: { appPreferences.enableHistory },
                        set: { appPreferences.enableHistory = $0 }
                    ))
                }

                SettingsRow(title: L10n.text("settings.privacy.sessionStorage"), settingID: "session-storage") {
                    Text("Apple Keychain")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SettingsRow(title: L10n.text("settings.privacy.cacheIdentity"), settingID: "cache-identity") {
                    Text(cookieStorage?.homeCacheIdentity() ?? "guest")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            SettingsGroup(
                title: L10n.text("settings.privacy.servicesTitle"),
                footer: L10n.text("settings.privacy.services")
            ) {
                externalServiceRow("settings.privacy.lyrics", detail: "settings.privacy.lyrics.detail")
                externalServiceRow("settings.privacy.genius", detail: "settings.privacy.genius.detail")
                externalServiceRow("settings.privacy.artwork", detail: "settings.privacy.artwork.detail")
                externalServiceRow("settings.privacy.spotify", detail: "settings.privacy.spotify.detail")
                externalServiceRow("settings.privacy.github", detail: "settings.privacy.github.detail")
            }
            .settingsSearchHighlight(id: "external-services")
        }
    }

    private func externalServiceRow(_ titleKey: String, detail detailKey: String) -> some View {
        SettingsRow(title: L10n.text(titleKey)) {
            Text(L10n.text(detailKey))
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: - Almacenamiento

    private struct StorageSegment: Identifiable {
        let id: String
        let label: String
        let bytes: UInt64
        let color: Color
    }

    private var storageSegments: [StorageSegment] {
        let usage = storageUsage ?? .empty
        let dataBytes = usage.databaseBytes.addingReportingOverflow(usage.playbackStateBytes).partialValue
        return [
            StorageSegment(id: "artwork", label: L10n.text("settings.storage.artworkCache"), bytes: usage.animatedArtworkBytes, color: Color(red: 0.83, green: 0.61, blue: 0.33)),
            StorageSegment(id: "visual", label: L10n.text("settings.storage.visualProviderCache"), bytes: usage.visualProviderBytes, color: Color(red: 0.48, green: 0.61, blue: 0.88)),
            StorageSegment(id: "images", label: L10n.text("settings.storage.imageCache"), bytes: usage.imageCacheBytes, color: Color(red: 0.82, green: 0.42, blue: 0.44)),
            StorageSegment(id: "data", label: L10n.text("settings.storage.database"), bytes: dataBytes, color: Color(red: 0.49, green: 0.51, blue: 0.58)),
        ]
    }

    private var storageSettingsView: some View {
        let emptyLabel = L10n.text("settings.storage.empty")
        return VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: L10n.text("settings.group.storageOverview")) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.text("settings.storage.total"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Text(AppStorageManager.formatBytes(storageUsage?.totalBytes))
                                .font(.system(size: 22, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                        }
                        Spacer()
                        Button {
                            Task { await refreshStorageUsage() }
                        } label: {
                            if isLoadingStorage {
                                ProgressView()
                                    .controlSize(.small)
                                    .frame(minWidth: 72)
                            } else {
                                Text(L10n.text("settings.storage.refresh"))
                            }
                        }
                        .disabled(isLoadingStorage || clearingTarget != nil)
                    }

                    storageUsageBar

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach(storageSegments) { segment in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(segment.color)
                                    .frame(width: 8, height: 8)
                                Text(segment.label)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Text(AppStorageManager.formatBytes(storageUsage == nil ? nil : segment.bytes, emptyLabel: emptyLabel))
                                    .font(.system(size: 11.5))
                                    .monospacedDigit()
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .settingsSearchHighlight(id: "storage-overview")
            }

            SettingsGroup(title: L10n.text("settings.group.caches")) {
                SettingsRow(
                    title: L10n.text("settings.storage.artworkCache"),
                    subtitle: L10n.text("settings.storage.artworkCache.hint"),
                    settingID: "storage-artwork"
                ) {
                    HStack(spacing: 10) {
                        Text(AppStorageManager.formatBytes(storageUsage?.animatedArtworkBytes, emptyLabel: emptyLabel))
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Button(clearingTarget == .artwork ? L10n.text("settings.storage.clearing") : L10n.text("settings.storage.clear")) {
                            Task { await clearStorage(.artwork) }
                        }
                        .disabled(clearingTarget != nil || AnimatedArtworkManager.shared.isClearing || (storageUsage?.animatedArtworkBytes ?? 0) == 0)
                    }
                }

                SettingsRow(
                    title: L10n.text("settings.storage.visualProviderCache"),
                    subtitle: L10n.text("settings.storage.visualProviderCache.hint"),
                    settingID: "storage-visual-provider"
                ) {
                    HStack(spacing: 10) {
                        Text(AppStorageManager.formatBytes(storageUsage?.visualProviderBytes, emptyLabel: emptyLabel))
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Button(clearingTarget == .visualProvider ? L10n.text("settings.storage.clearing") : L10n.text("settings.storage.clear")) {
                            Task { await clearStorage(.visualProvider) }
                        }
                        .disabled(clearingTarget != nil || (storageUsage?.visualProviderBytes ?? 0) == 0)
                    }
                }

                SettingsRow(
                    title: L10n.text("settings.storage.imageCache"),
                    subtitle: L10n.text("settings.storage.imageCache.hint"),
                    settingID: "storage-images"
                ) {
                    HStack(spacing: 10) {
                        Text(AppStorageManager.formatBytes(storageUsage?.imageCacheBytes, emptyLabel: emptyLabel))
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Button(clearingTarget == .images ? L10n.text("settings.storage.clearing") : L10n.text("settings.storage.clear")) {
                            Task { await clearStorage(.images) }
                        }
                        .disabled(clearingTarget != nil || (storageUsage?.imageCacheBytes ?? 0) == 0)
                    }
                }
            }

            SettingsGroup(title: L10n.text("settings.group.localFiles")) {
                SettingsRow(
                    title: L10n.text("settings.storage.database"),
                    subtitle: L10n.text("settings.storage.database.hint"),
                    settingID: "storage-database"
                ) {
                    Text(AppStorageManager.formatBytes(storageUsage?.databaseBytes, emptyLabel: emptyLabel))
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                SettingsRow(
                    title: L10n.text("settings.storage.playbackState"),
                    subtitle: L10n.text("settings.storage.playbackState.hint"),
                    settingID: "storage-playback-state"
                ) {
                    Text(AppStorageManager.formatBytes(storageUsage?.playbackStateBytes, emptyLabel: emptyLabel))
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                SettingsRow(
                    title: L10n.text("settings.storage.openFolder"),
                    subtitle: L10n.text("settings.storage.openFolder.hint"),
                    settingID: "storage-folder"
                ) {
                    Button(L10n.text("settings.storage.openFolderAction")) {
                        AppStorageManager.revealDataFolder()
                    }
                }
            }

            if storageError {
                Text(L10n.text("settings.storage.error"))
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
            }
        }
    }

    private var storageUsageBar: some View {
        let total = max(Double(storageUsage?.totalBytes ?? 0), 1)
        let activeSegments = storageSegments.filter { $0.bytes > 0 }
        return GeometryReader { proxy in
            HStack(spacing: 2) {
                ForEach(activeSegments) { segment in
                    let fraction = max(Double(segment.bytes) / total, 0.02)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(segment.color)
                        .frame(width: max(4, proxy.size.width * fraction))
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 8)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.08))
        )
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    @MainActor
    private func refreshStorageUsage() async {
        guard !isLoadingStorage else { return }
        isLoadingStorage = true
        storageError = false
        storageUsage = await AppStorageManager.measure(core: rustCore)
        isLoadingStorage = false
    }

    @MainActor
    private func clearStorage(_ target: StorageClearTarget) async {
        guard clearingTarget == nil else { return }
        clearingTarget = target
        storageError = false
        do {
            switch target {
            case .artwork:
                let remaining = try await AppStorageManager.clearAnimatedArtworkCache(core: rustCore)
                if remaining > 0 { storageError = true }
            case .visualProvider:
                let remaining = await AppStorageManager.clearVisualProviderCache()
                if remaining > 0 { storageError = true }
            case .images:
                let remaining = await AppStorageManager.clearImageCache()
                if remaining > 0 { storageError = true }
            }
        } catch {
            storageError = true
        }
        clearingTarget = nil
        storageUsage = await AppStorageManager.measure(core: rustCore)
    }

    // MARK: - Atajos

    private var shortcutsSettingsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: settingsText("Reproducción", "Playback")) {
                shortcutRow(label: settingsText("Reproducir / Pausar", "Play / Pause"),
                            keys: [settingsText("Espacio", "Space")])
                shortcutRow(label: settingsText("Pista siguiente", "Next Track"), keys: ["⌘", "→"])
                shortcutRow(label: settingsText("Pista anterior", "Previous Track"), keys: ["⌘", "←"])
                shortcutRow(label: settingsText("Subir / Bajar volumen", "Volume Up / Down"), keys: ["⌘", "↑ / ↓"])
                shortcutRow(label: settingsText("Silenciar / Restaurar volumen", "Mute / Unmute"), keys: ["⌘", "M"])
            }
            .settingsSearchHighlight(id: "shortcuts-list")

            SettingsGroup(title: settingsText("Navegación y ventana", "Navigation & Window")) {
                shortcutRow(label: settingsText("Abrir Configuración", "Open Settings"), keys: ["⌘", ","])
                shortcutRow(label: L10n.text("settings.shortcuts.searchSettings"), keys: ["⌘", "F"])
                shortcutRow(label: settingsText("Búsqueda rápida", "Quick Search"), keys: ["⌘", "K"])
                shortcutRow(label: settingsText("Nueva lista de reproducción", "New Playlist"), keys: ["⌘", "N"])
                shortcutRow(label: settingsText("Mostrar / Ocultar barra lateral", "Toggle Sidebar"), keys: ["⌘", "S"])
                shortcutRow(label: settingsText("Historial: Atrás", "History: Back"), keys: ["⌘", "["])
                shortcutRow(label: settingsText("Historial: Adelante", "History: Forward"), keys: ["⌘", "]"])
                shortcutRow(label: settingsText("Pantalla completa interactiva", "Interactive Fullscreen"), keys: ["⌘", "F"])
                shortcutRow(label: settingsText("Cerrar ventana / Cancelar", "Close Window / Dismiss"), keys: ["Esc"])
            }
        }
    }

    private func shortcutRow(label: String, keys: [String]) -> some View {
        SettingsRow(title: label) {
            HStack(spacing: 4) {
                ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                    SettingsKeycap(key)
                }
            }
        }
    }
}

// MARK: - Sidebar items

private struct SettingsSidebarItem: View {
    let category: SettingsCategory
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: category.icon)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.sidebAccentHighlight) : AnyShapeStyle(.secondary))
                    .frame(width: 20)

                Text(category.title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(isSelected ? 0.12 : (isHovering ? 0.05 : 0)))
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SettingsSearchMatchRow: View {
    let item: SettingsSearchItem
    /// Part of the explanation that holds the query, when the title alone does not show why it matched.
    let detail: String?
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title())
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Text(item.category.title)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(isHovering ? 0.07 : 0))
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

// MARK: - Search anchor & highlight modifier

private struct SettingsSearchHighlightModifier: ViewModifier {
    let settingID: String?
    @Environment(\.highlightedSettingID) private var highlightedSettingID

    private var isHighlighted: Bool {
        guard let settingID else { return false }
        return highlightedSettingID == settingID
    }

    func body(content: Content) -> some View {
        if let settingID {
            content
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.sidebAccentHighlight.opacity(isHighlighted ? 0.18 : 0))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.sidebAccentHighlight.opacity(isHighlighted ? 0.6 : 0), lineWidth: 1)
                        )
                        .padding(.horizontal, -6)
                        .padding(.vertical, -4)
                )
                .id(settingID)
        } else {
            content
        }
    }
}

private extension View {
    func settingsSearchHighlight(id: String?) -> some View {
        modifier(SettingsSearchHighlightModifier(settingID: id))
    }
}

// MARK: - Grouped list components

/// Grupo de filas con esquinas continuas y separadores finos entre filas.
struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .accessibilityAddTraits(.isHeader)
            }

            Group(subviews: content()) { rows in
                VStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { index in
                        rows[index]
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if index < rows.count - 1 {
                            Divider()
                                .opacity(0.45)
                                .padding(.leading, 14)
                        }
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
            )

            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// Fila estándar: título (y descripción opcional) a la izquierda, control a la derecha.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var settingID: String? = nil
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            trailing()
        }
        .settingsSearchHighlight(id: settingID)
    }
}

/// Interruptor compacto con etiqueta accesible pero oculta.
struct SettingsSwitch: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(title, isOn: $isOn)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            // Con el tinte blanco de la ventana encendido y apagado se veían iguales.
            .tint(.sidebAccent)
    }
}

private struct SettingsKeycap: View {
    let label: String
    init(_ label: String) { self.label = label }

    var body: some View {
        Text(label)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, label.count > 1 ? 7 : 0)
            .frame(minWidth: 24, minHeight: 22)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.09))
            )
    }
}
