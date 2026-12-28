import Testing
@testable import SideB

struct SettingsModalTests {
    @Test func allCategoriesAreDefinedWithUniqueIdentifiers() {
        let categories = SettingsCategory.allCases
        #expect(categories.count == 9)

        let ids = Set(categories.map(\.id))
        #expect(ids.count == 9)
        #expect(ids.contains("lyrics"))
        #expect(SettingsCategory.lyrics.section == .app)
        #expect(ids.contains("general"))
        #expect(ids.contains("playback"))
        #expect(ids.contains("appearance"))
        #expect(ids.contains("visualProviders"))
        #expect(ids.contains("homeFeed"))
        #expect(ids.contains("account"))
        #expect(ids.contains("storage"))
        #expect(ids.contains("shortcuts"))
        #expect(SettingsCategory.storage.section == .account)
    }

    @Test func categoriesHaveNonEmptyTitlesAndIconsInBothLanguages() {
        for category in SettingsCategory.allCases {
            #expect(!category.icon.isEmpty)
            for language in AppLanguage.allCases {
                let title = category.title(language: language)
                let subtitle = category.subtitle(language: language)
                #expect(!title.isEmpty)
                #expect(title != category.titleKey)
                #expect(!subtitle.isEmpty)
                #expect(subtitle != category.subtitleKey)
            }
        }
    }

    @Test func searchIndexHasUniqueIDsAndResolvedLocalizations() {
        let items = SettingsSearchEngine.items
        #expect(!items.isEmpty)
        let ids = Set(items.map(\.id))
        #expect(ids.count == items.count)

        for item in items {
            for language in AppLanguage.allCases {
                let title = item.title(language: language)
                #expect(!title.isEmpty)
                #expect(title != item.titleKey)
                if let subtitleKey = item.subtitleKey, let subtitle = item.subtitle(language: language) {
                    #expect(!subtitle.isEmpty)
                    #expect(subtitle != subtitleKey)
                }
            }
        }
    }

    @Test func aMatchInsideTheExplanationIsShown() throws {
        let item = try #require(SettingsSearchEngine.items.first { $0.id == "external-services" })
        let detail = try #require(SettingsSearchEngine.matchDetail(for: item, query: "ARTÍSTA", language: .es))
        #expect(detail.hasPrefix("…") && detail.contains("artista"), "case and accents are ignored")
        #expect(SettingsSearchEngine.matchDetail(for: item, query: "side b", language: .es) == nil, "the title already shows it")
        #expect(SettingsSearchEngine.matchDetail(for: item, query: "github", language: .es) == nil, "a synonym has no fragment")
        #expect(SettingsSearchEngine.excerpt("Corto y claro", around: "claro") == "Corto y claro")
    }

    @Test func searchMatchesIndividualRowsCaseAndDiacriticInsensitive() {
        #expect(SettingsSearchEngine.matchingSettings(query: "   ", language: .es).isEmpty)
        #expect(SettingsSearchEngine.matchingCategories(query: "", language: .es) == SettingsCategory.allCases)

        let loudnessMatches = SettingsSearchEngine.matchingSettings(query: "normalizar", language: .es)
        #expect(loudnessMatches.contains(where: { $0.id == "normalize-volume" && $0.category == .playback }))

        let accentFree = SettingsSearchEngine.matchingSettings(query: "reproduccion automatica", language: .es)
        #expect(accentFree.contains(where: { $0.id == "autoplay" && $0.category == .playback }))

        let finderMatches = SettingsSearchEngine.matchingSettings(query: "finder", language: .en)
        #expect(finderMatches.contains(where: { $0.id == "storage-folder" && $0.category == .storage }))

        let backdropMatches = SettingsSearchEngine.matchingSettings(query: "pantalla completa", language: .es)
        #expect(backdropMatches.contains(where: { $0.id == "fullscreen-backdrop" && $0.category == .appearance }))

        let historyMatches = SettingsSearchEngine.matchingSettings(query: "incognito", language: .es)
        #expect(historyMatches.contains(where: { $0.id == "enable-history" && $0.category == .account }))

        let categoriesForRow = SettingsSearchEngine.matchingCategories(query: "replaygain", language: .en)
        #expect(categoriesForRow == [.playback])

        #expect(SettingsSearchEngine.matchingSettings(query: "genius", language: .es).contains { $0.id == "external-services" })
        #expect(SettingsSearchEngine.matchingCategories(query: "lrclib", language: .es) == [.lyrics])

        #expect(SettingsSearchEngine.matchingSettings(query: "zzzz-no-match-999", language: .es).isEmpty)
        #expect(SettingsSearchEngine.matchingCategories(query: "zzzz-no-match-999", language: .es).isEmpty)
    }
}
