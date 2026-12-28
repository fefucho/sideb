import SideBCore
import Testing
@testable import SideB

/// Same cases as `windows/scripts/detail-redesign.test.mjs`.
@MainActor struct CollectionDetailTests {
    private enum Failure: Error { case expected }

    private func song(_ id: String, duration: String? = "3:00", thumbnail: String? = nil, isUpload: Bool = false) -> SongItemRecord {
        SongItemRecord(videoId: id, title: "Song \(id)", artists: "Artist", album: nil, duration: duration, thumbnail: thumbnail,
                       artistId: nil, albumId: nil, setVideoId: nil, isVideo: false, isUpload: isUpload, library: nil)
    }
    private func card(_ id: String, _ subtitle: String) -> BrowseCardRecord {
        BrowseCardRecord(kind: "album", id: id, title: id, subtitle: subtitle, thumbnail: nil, duration: nil)
    }

    @Test func theHeaderSaysTheSongCountOnceAndKeepsTheCreditApart() {
        #expect(CollectionFacts.make(["138 views • 96 tracks • 7 hours, 1 minute"], loaded: 96, language: .es)
            == CollectionFacts(credit: nil, summary: "96 canciones · 7 h 1 min · 138 vistas"))
        #expect(CollectionFacts.make(["96 tracks"], loaded: 96, matches: 5, language: .es).summary == "5 de 96 canciones")
        #expect(CollectionFacts.make(["100 songs"], loaded: 98, language: .es).summary == "98 de 100 canciones disponibles")
        #expect(CollectionFacts.make(["100 songs"], loaded: 50, isPartial: true, language: .es).summary == "100 canciones")
        #expect(CollectionFacts.make([nil], loaded: 50, isPartial: true, language: .es).summary == "50 canciones cargadas")
        #expect(CollectionFacts.make(["Made for someone • 12 songs"], loaded: 12, language: .en).credit == "Made for someone")
    }

    @Test func releasesOrderByYearWithUndatedOnesLast() {
        let cards = [card("b", "Album • 2014"), card("undated", "Album"), card("a", "Album • 2023"), card("c", "Single • 2014")]
        #expect(ArtistReleases.year(of: card("1999", "Album")) == nil, "a year in the title is not a release year")
        #expect(ArtistReleases.ordered(cards, by: .newest).map(\.id) == ["a", "b", "c", "undated"])
        #expect(ArtistReleases.ordered(cards, by: .oldest).map(\.id) == ["b", "c", "a", "undated"])
        #expect(ArtistReleases.ordered(cards, by: .name).map(\.id) == ["a", "b", "c", "undated"])
        #expect(ArtistReleases.canOrder(cards))
        #expect(!ArtistReleases.canOrder([card("x", "Album"), card("y", "Album"), card("z", "Album • 2020")]))
        #expect(ArtistReleases.artistId(catalog: "MPADUC123") == "UC123")
        #expect(ArtistReleases.artistId(catalog: "UC123") == nil)
    }

    @Test func theDraftFollowsTheLimitsOfAPlaylist() {
        #expect(PlaylistDraft.problem(name: "Mía", description: "") == nil)
        for name in [" ", "a<b", String(repeating: "a", count: 151)] { #expect(PlaylistDraft.problem(name: name, description: "") != nil) }
        #expect(PlaylistDraft.problem(name: "Mía", description: String(repeating: "a", count: 5_001)) != nil)
        #expect(PlaylistDraft.totalDuration([song("a", duration: "59:30"), song("b", duration: "12:30"), song("c", duration: nil)]) == "1 h 12 min")
        #expect(PlaylistDraft.totalDuration([song("a", duration: "2:00:00")]) == "2 h")
        #expect(PlaylistDraft.totalDuration([]) == nil)
        #expect(PlaylistDraft.covers(["a", "b", "c"].map { song($0, thumbnail: $0) }).count == 1)
        #expect(PlaylistDraft.covers(["a", "b", "c", "d", "e"].map { song($0, thumbnail: $0) }).count == 4)
        #expect(PlaylistDraft.hue(for: "Verano") == PlaylistDraft.hue(for: " verano "))
        #expect(PlaylistDraft.unique([song("a"), song("a"), song("b", isUpload: true), song("c")]).map(\.videoId) == ["a", "c"])
    }

    @MainActor private final class Account {
        var created: [String] = []
        var added: [String] = []
        var failing: Set<String> = []
        var rejectsCreation = false
        var client: PlaylistCreatorModel.Client {
            .init(create: { name, _, _ in
                      if self.rejectsCreation { throw Failure.expected }
                      self.created.append(name)
                      return "PL1"
                  },
                  add: { _, videoId in
                      if self.failing.contains(videoId) { throw Failure.expected }
                      self.added.append(videoId)
                  },
                  search: { _ in [] },
                  songs: { _ in [] })
        }
    }

    @Test func songsThatFailAreNamedAndOnlyThoseAreRetried() async {
        let account = Account()
        account.failing = ["a"]
        let model = PlaylistCreatorModel(client: account.client, song: song("z"), hasPlaybackQueue: false)
        #expect(model.sources == [.recent, .liked], "without a queue there is nothing playing to offer")
        #expect(model.isUntouched, "the song it was opened with is not a draft")
        #expect(await model.save() == false)
        #expect(model.errorMessage != nil && account.created.isEmpty, "a name is required first")

        model.name = " Noche "
        model.toggle(song("a"))
        #expect(!model.isUntouched)
        #expect(await model.save() == false)
        #expect(account.created == ["Noche"])
        #expect(model.missing.map(\.videoId) == ["a"])
        account.failing = []
        #expect(await model.save())
        #expect(account.created == ["Noche"], "the playlist is created once")
        #expect(account.added == ["z", "a"])
    }

    @Test func aRejectedCreationKeepsEverythingChosen() async {
        let account = Account()
        account.rejectsCreation = true
        let model = PlaylistCreatorModel(client: account.client, hasPlaybackQueue: true)
        #expect(model.source == .playing)
        model.name = "Noche"
        model.toggle(song("a")); model.toggle(song("b")); model.toggle(song("b"))
        #expect(await model.save() == false)
        #expect(model.errorMessage != nil && model.createdId == nil && !model.isSaving)
        #expect(model.name == "Noche" && model.chosen.map(\.videoId) == ["a"])
    }
}
