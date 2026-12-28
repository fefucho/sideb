import SideBCore
import Testing
@testable import SideB

/// Same cases as `windows/scripts/search-relevance.test.mjs`.
struct SearchRelevanceTests {
    private func card(_ title: String, _ artists: String = "", kind: String = "song") -> BrowseCardRecord {
        BrowseCardRecord(kind: kind, id: title, title: title, subtitle: artists, thumbnail: nil, duration: nil)
    }
    private func section(_ id: String, _ layout: String, _ items: [BrowseCardRecord]) -> SearchSectionRecord {
        SearchSectionRecord(id: id, title: "", layout: layout, items: items, songs: [],
            primaryItemIndex: layout == "top" ? 0 : nil, relatedItemIndices: [],
            moreQuery: nil, moreParams: nil, moreBrowseId: nil,
            actions: layout == "top" ? [SearchActionRecord(title: "Play", videoId: "x", playlistId: nil, browseId: nil, params: nil)] : [])
    }
    private func page(_ top: BrowseCardRecord, _ rest: [BrowseCardRecord] = [],
                      correction: SearchPageCorrectionRecord? = nil) -> SearchPageRecord {
        SearchPageRecord(chips: [], correction: correction,
                         sections: [section("top", "top", [top]), section("rest", "list", rest)], continuation: nil)
    }

    @Test func onlyTextThatResemblesNothingLosesItsTopResult() {
        let noise = page(card("Wwwm8LBGyeXp9l6Dkjqv+mPL2bTiL5fI", "FIREES"),
                         [card("//zzxxxY// マ [yabujin / digicore]", "_Lyra04"), card("Djadja (Remix)", "Aya Nakamura"),
                          card("Gzshzi", "xCxYxDxGx"), card("Sign of the Times", "Harry Styles")])
        #expect(SearchRelevance.isUnrelated(noise, query: "qzxwvkjq zzxq"))
        #expect(!SearchRelevance.isUnrelated(noise, query: "harry"), "one matching row is enough")
        let related: [(String, String, String)] = [
            ("jay-z", "JAY-Z", ""), ("JAY Z 4:44", "4:44", "JAŸ-Z"), ("bjonce", "Halo", "Beyoncé"), ("metalica", "Metallica", ""),
            ("dua", "Levitating", "Dua Lipa"), ("badbunny", "Bad Bunny", ""), ("radiohead2024", "Creep", "Radiohead"),
            ("tpab", "To Pimp a Butterfly", "Kendrick Lamar"), ("ye", "Kanye West", ""),
            ("nadie sabe lo que", "NADIE SABE", "Bad Bunny"),
            ("el mató", "La síntesis O'Konor", "Él Mató a un Policía Motorizado"),
        ]
        for (query, title, artists) in related {
            #expect(!SearchRelevance.isUnrelated(page(card(title, artists)), query: query), "\(query)")
        }
    }

    @Test func otherAlphabetsCorrectionsAndPagesWithoutATopResultStayAsTheyCome() {
        #expect(!SearchRelevance.isUnrelated(page(card("紅蓮華", "LiSA"), [card("残酷な天使のテーゼ", "高橋洋子")]), query: "shingeki no kyojin"))
        #expect(!SearchRelevance.isUnrelated(page(card("First Love", "Hikaru Utada")), query: "宇多田ヒカル"))
        let corrected = SearchPageCorrectionRecord(query: "dua lipa", applied: true, params: nil, originalQuery: nil, originalParams: nil)
        #expect(!SearchRelevance.isUnrelated(page(card("Levitating", "Dua Lipa"), correction: corrected), query: "zzxq"))
        let list = SearchPageRecord(chips: [], correction: nil, sections: [section("rest", "list", [card("Levitating")])], continuation: nil)
        #expect(!SearchRelevance.isUnrelated(list, query: "zzxq"))
        #expect(!SearchRelevance.isUnrelated(nil, query: "zzxq"))
        #expect(!SearchRelevance.isUnrelated(page(card("Levitating")), query: "  "))
    }

    @Test func withoutATopResultTheSameRowsAreAnOrdinaryList() {
        let original = page(card("A"), [card("B")]), plain = SearchRelevance.withoutTopResult(original)
        #expect(plain.sections.map(\.layout) == ["list", "list"])
        #expect(plain.sections.map(\.items.count) == [1, 1])
        #expect(plain.sections[0].primaryItemIndex == nil && plain.sections[0].actions.isEmpty)
        #expect(plain.sections[1] == original.sections[1])
        #expect(original.sections[0].layout == "top")
    }

    @Test func rowsWhoseTitleCannotBeSeenAreNotResults() {
        for title in [nil, "", "   ", "\u{3164}", "\u{2800}\u{200B}", "\u{FEFF}"] as [String?] {
            #expect(!SearchRelevance.hasVisibleTitle(title))
        }
        for title in ["A", "4:44", "...", "🎵", "宇多田"] { #expect(SearchRelevance.hasVisibleTitle(title)) }
    }

    @Test func principalActionsStartWithTheMixAndSayWhatTheyDo() {
        func action(_ title: String, video: String? = nil, playlist: String? = nil, browse: String? = nil) -> SearchActionRecord {
            SearchActionRecord(title: title, videoId: video, playlistId: playlist, browseId: browse, params: nil)
        }
        let ordered = ProviderPrincipalAction.ordered([
            action("Shuffle", playlist: "RDAOx"), action("Play", video: "v"), action("Open", browse: "UC"), action("Mix", playlist: "RDEMx"),
        ])
        #expect(ordered.map(\.kind) == [.mix, .play, .shuffle, .open])
        #expect(ordered.map(\.action.title) == ["Mix", "Play", "Shuffle", "Open"])
        #expect(ordered.last?.symbol == nil)
        let same = ProviderPrincipalAction.ordered([action("Play", video: "first"), action("Play", video: "second")])
        #expect(same.map(\.action.videoId) == ["first", "second"], "the provider's order breaks ties")
    }
}
