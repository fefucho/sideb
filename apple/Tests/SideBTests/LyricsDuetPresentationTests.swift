import AVFoundation
import Foundation
import SideBCore
import SwiftUI
import Testing
@testable import SideB

/// A no-pointer core that intercepts every Rust call used by settings and fetch.
final class LyricsDuetSettingsCore: SideBCore, @unchecked Sendable {
    private(set) var settings: [String: String] = [:]
    private(set) var lastQuery: (title: String, artist: String, album: String?)?
    private(set) var searchFlagAtFetch: String?
    private let info: KaraokeLyricsInfo?

    required init(unsafeFromRawPointer pointer: UnsafeMutableRawPointer) {
        info = nil
        super.init(unsafeFromRawPointer: pointer)
    }

    init(info: KaraokeLyricsInfo? = nil, settings: [String: String] = [:]) {
        self.info = info
        self.settings = settings
        super.init(noPointer: .init())
    }

    override func getSetting(key: String) -> String? { settings[key] }
    override func setSetting(key: String, value: String) { settings[key] = value }

    override func getKaraokeLyrics(videoId: String, title: String, artist: String,
        album: String?, durationSecs: UInt64?, forceRefresh: Bool) async throws -> KaraokeLyricsInfo? {
        lastQuery = (title, artist, album)
        searchFlagAtFetch = settings["lyrics_search:\(videoId)"]
        return info
    }
}

@Suite("Letras experimentales: dúos a izquierda y derecha")
struct LyricsDuetPresentationTests {
    private func line(_ text: String, agent: String?, start: Double, role: String? = nil,
                      group: String? = nil) -> ExperimentalLyricLine {
        ExperimentalLyricLine(startMS: start, endMS: start + 900, text: text,
                              role: role, agent: agent, groupID: group)
    }

    @Test("Sólo v + 1…4 dígitos es un cantante individual; v1000 es grupo")
    func parseSingerNumber() {
        #expect(ExperimentalLyricsDocument.parseSingerNumber("v1") == 1)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("V2") == 2)
        #expect(ExperimentalLyricsDocument.parseSingerNumber(" v12 ") == 12)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("v9999") == 9999)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("v1000") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("v10000") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("v") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("vx") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("v-1") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("v١") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("singer") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber("") == nil)
        #expect(ExperimentalLyricsDocument.parseSingerNumber(nil) == nil)
    }

    @Test("Dos cantantes forman un dúo: v2 a la derecha; v1, grupo y sin agente a la izquierda")
    func basicDuetSides() {
        let document = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("Uno", agent: "v1", start: 0),
            line("Dos", agent: "v2", start: 1000),
            line("Todos", agent: "v1000", start: 2000),
            line("Nadie", agent: nil, start: 3000),
            line("Dos otra vez", agent: "V2", start: 4000)
        ])
        #expect(document.isDuet)
        #expect(document.singerNumbers == [1, 2])
        #expect(document.oppositeSideLineIndices == [1, 4])
        #expect(!document.isOppositeSide(lineIndex: 0))
        #expect(document.isOppositeSide(lineIndex: 1))
        #expect(!document.isOppositeSide(lineIndex: 2))
        #expect(!document.isOppositeSide(lineIndex: 3))
        #expect(!document.isOppositeSide(lineIndex: 99))
    }

    @Test("El lado alterna por posición en la lista ordenada, no por el número")
    func sidesAlternateBySortedPosition() {
        let four = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("d", agent: "v4", start: 0),
            line("c", agent: "v3", start: 1000),
            line("b", agent: "v2", start: 2000),
            line("a", agent: "v1", start: 3000)
        ])
        #expect(four.singerNumbers == [1, 2, 3, 4])
        #expect(four.oppositeSideLineIndices == [0, 2])

        let sparse = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("a", agent: "v1", start: 0),
            line("c", agent: "v3", start: 1000)
        ])
        #expect(sparse.isDuet)
        #expect(sparse.oppositeSideLineIndices == [1])
    }

    @Test("Un solo cantante, o sólo grupo, no es dúo y queda a la izquierda")
    func soloIsNotDuet() {
        let solo = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("Uno", agent: "v1", start: 0),
            line("Coro", agent: "v1000", start: 1000),
            line("Uno", agent: "v1", start: 2000)
        ])
        #expect(!solo.isDuet)
        #expect(solo.oppositeSideLineIndices.isEmpty)
        let plain = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("Sin agente", agent: nil, start: 0)
        ])
        #expect(!plain.isDuet)
        #expect(plain.singerNumbers.isEmpty)
    }

    @Test("El coro de fondo siempre queda del lado de su voz principal, aun con cantante propio (como Windows)")
    func backgroundInheritsLead() throws {
        let document = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("Uno", agent: "v1", start: 0, group: "g1"),
            line("Dos", agent: "v2", start: 1000, group: "g2"),
            line("(eco)", agent: nil, start: 1200, role: "background", group: "g2"),
            line("(grupo)", agent: "v1000", start: 1300, role: "background", group: "g2"),
            line("(uno)", agent: "v1", start: 1400, role: "background", group: "g2"),
            line("(eco uno)", agent: nil, start: 200, role: "background", group: "g1")
        ])
        #expect(document.isOppositeSide(lineIndex: 2))
        #expect(document.isOppositeSide(lineIndex: 3))
        // «(uno)» canta v1 pero acompaña a v2: el grupo no se parte en dos columnas.
        #expect(document.isOppositeSide(lineIndex: 4))
        #expect(!document.isOppositeSide(lineIndex: 5))
        let second = try #require(document.presentationGroups.first { $0.leadLineIndex == 1 })
        #expect(document.isOppositeSide(group: second))
        let first = try #require(document.presentationGroups.first { $0.leadLineIndex == 0 })
        #expect(!document.isOppositeSide(group: first))
    }

    @Test("La etiqueta de cantante aparece sólo en la primera línea no vacía de su turno")
    func singerTurnLabels() {
        let document = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("Hola", agent: "v1", start: 0),
            line("Sigo yo", agent: "v1", start: 1000),
            line("", agent: "v2", start: 1500),
            line("Ahora yo", agent: "v2", start: 2000),
            line("(fondo)", agent: "v1", start: 2500, role: "background"),
            line("Sigo yo también", agent: "v2", start: 3000),
            line("Vuelvo", agent: " v1 ", start: 4000),
            line("Sin nombre", agent: "v3", start: 5000)
        ], singers: ["v1": "Ana", "v2": " Bruno "])
        #expect(document.singerTurnLabel(at: 0) == "Ana")
        #expect(document.singerTurnLabel(at: 1) == nil)
        #expect(document.singerTurnLabel(at: 2) == nil)
        #expect(document.singerTurnLabel(at: 3) == "Bruno")
        #expect(document.singerTurnLabel(at: 4) == nil)
        #expect(document.singerTurnLabel(at: 5) == nil)
        #expect(document.singerTurnLabel(at: 6) == "Ana")
        #expect(document.singerTurnLabel(at: 7) == nil)
        #expect(document.singerTurnLabel(at: -1) == nil)
        #expect(document.singerTurnLabel(at: 42) == nil)
    }

    @Test("Sin nombres de cantantes el inicializador existente no produce etiquetas")
    func noSingersNoLabels() {
        let document = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            line("Uno", agent: "v1", start: 0),
            line("Dos", agent: "v2", start: 1000)
        ])
        #expect(document.singers.isEmpty)
        #expect(document.singerTurnLabel(at: 0) == nil)
        #expect(document.singerTurnLabel(at: 1) == nil)
    }

    @Test("Las columnas de dúo sólo se separan desde 460 pt de ancho")
    func duetInset() {
        #expect(ExperimentalLyricsDuetLayout.inset(textWidth: 459, isDuet: true) == 0)
        #expect(abs(ExperimentalLyricsDuetLayout.inset(textWidth: 460, isDuet: true) - 64.4) < 0.0001)
        #expect(abs(ExperimentalLyricsDuetLayout.inset(textWidth: 800, isDuet: true) - 112) < 0.0001)
        #expect(ExperimentalLyricsDuetLayout.inset(textWidth: 800, isDuet: false) == 0)
        #expect(ExperimentalLyricsDuetLayout.inset(textWidth: .infinity, isDuet: true) == 0)
        #expect(ExperimentalLyricsDuetLayout.alignment(oppositeSide: true) == .trailing)
        #expect(ExperimentalLyricsDuetLayout.alignment(oppositeSide: false) == .leading)
        #expect(ExperimentalLyricsDuetLayout.Side.trailing.scaleAnchor == .trailing)
        #expect(ExperimentalLyricsDuetLayout.Side.leading.scaleAnchor == .leading)
    }

    @Test("El adaptador del core conserva los agentes y detecta el dúo")
    @MainActor
    func fetchedAgentsBuildDuet() async throws {
        let info = KaraokeLyricsInfo(provider: "Synthetic duet", isSynced: true, instrumental: false, lines: [
            KaraokeLineInfo(timeMs: 0, endTimeMs: 900, text: "Uno", words: [], translation: nil,
                            role: nil, agent: "v1", groupId: nil, section: nil, romanized: nil),
            KaraokeLineInfo(timeMs: 1000, endTimeMs: 1900, text: "Dos", words: [], translation: nil,
                            role: nil, agent: "v2", groupId: nil, section: nil, romanized: " ")
        ], singers: [:])
        let core = LyricsDuetSettingsCore(info: info)
        let request = ExperimentalLyricsRequest(playbackID: UUID(), sessionID: UUID(), videoID: "duet",
            title: "Dúo", artist: "Ana & Bruno", album: "Álbum", durationSeconds: 10)
        let result = try await ExperimentalLyricsController.fetch(request, forceRefresh: false, core: core)
        let document = try #require(result)
        #expect(document.isDuet)
        #expect(document.oppositeSideLineIndices == [1])
        #expect(!document.hasRomanization, "una romanización vacía no cuenta")
    }

    @Test("El adaptador del core trae la romanización y los nombres de cantantes")
    @MainActor
    func fetchedRomanizationAndSingers() async throws {
        let info = KaraokeLyricsInfo(provider: "Synthetic KPOE", isSynced: true, instrumental: false, lines: [
            KaraokeLineInfo(timeMs: 0, endTimeMs: 900, text: "사랑해", words: [], translation: "Te quiero",
                            role: nil, agent: "v1", groupId: nil, section: nil, romanized: "saranghae"),
            KaraokeLineInfo(timeMs: 1000, endTimeMs: 1900, text: "Dos", words: [], translation: nil,
                            role: nil, agent: "v2", groupId: nil, section: nil, romanized: nil)
        ], singers: ["v1": "Ana", "v2": "Bruno"])
        let core = LyricsDuetSettingsCore(info: info)
        let request = ExperimentalLyricsRequest(playbackID: UUID(), sessionID: UUID(), videoID: "kpoe",
            title: "Canción", artist: "Ana & Bruno", album: nil, durationSeconds: 10)
        let document = try #require(try await ExperimentalLyricsController.fetch(request, forceRefresh: false, core: core))
        #expect(document.hasRomanization)
        #expect(document.lines[0].romanized == "saranghae")
        #expect(document.lines[1].romanized == nil)
        #expect(document.singerTurnLabel(at: 0) == "Ana")
        #expect(document.singerTurnLabel(at: 1) == "Bruno")
    }
}

@Suite("Preferencias globales de letras (paridad Windows sideb.lyrics.v1)", .serialized)
struct LyricsPreferencesTests {
    private func defaults() -> UserDefaults {
        let name = "sideb.tests.lyrics.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test("Sin valores guardados valen los predeterminados de Windows")
    func defaultsMatchWindows() {
        let store = defaults()
        #expect(LyricsPreferences.defaultSource(store) == "auto")
        #expect(LyricsPreferences.mode(store) == .karaoke)
        #expect(LyricsPreferences.wordMotion(store))
        #expect(LyricsPreferences.showTranslations(store))
        #expect(LyricsPreferences.showRomanization(store))
        #expect(LyricsPreferences.fontSize(store) == 36)
    }

    @Test("Valores guardados, fuente desconocida y tamaño fuera de rango")
    func storedValues() {
        let store = defaults()
        store.set("lrclib", forKey: LyricsPreferences.Key.defaultSource)
        store.set("reading", forKey: LyricsPreferences.Key.mode)
        store.set(false, forKey: LyricsPreferences.Key.showRomanization)
        store.set(31.0, forKey: LyricsPreferences.Key.fontSize)
        #expect(LyricsPreferences.defaultSource(store) == "lrclib")
        #expect(LyricsPreferences.mode(store) == .reading)
        #expect(!LyricsPreferences.showRomanization(store))
        #expect(LyricsPreferences.fontSize(store) == 32)
        store.set("spotify", forKey: LyricsPreferences.Key.defaultSource)
        store.set(90.0, forKey: LyricsPreferences.Key.fontSize)
        #expect(LyricsPreferences.defaultSource(store) == "auto")
        #expect(LyricsPreferences.fontSize(store) == 48)
        #expect(LyricsPreferences.clampedFontSize(.nan) == 36)
        #expect(LyricsPreferences.clampedFontSize(3) == 20)
        #expect(LyricsPreferences.sourceIDs.first == "auto")
        #expect(LyricsPreferences.sourceIDs.count == 10)
    }
}

@Suite("Letras experimentales: búsqueda manual, desfase y proveedores")
@MainActor
struct LyricsManualSearchAndOffsetTests {
    private func request(video: String = "track") -> ExperimentalLyricsRequest {
        ExperimentalLyricsRequest(playbackID: UUID(), sessionID: UUID(), videoID: video,
                                  title: "Original", artist: "Artista", album: "Álbum", durationSeconds: 180)
    }

    @Test("Una búsqueda manual cambia la identidad de la petición")
    func manualSearchRequestIdentity() {
        var key = request()
        #expect(!key.isManualSearch)
        let original = key
        key.customTitle = "Otro título"
        #expect(key.isManualSearch)
        #expect(key != original)
        var artistOnly = original
        artistOnly.customArtist = "Otra artista"
        #expect(artistOnly.isManualSearch)
    }

    @Test("Fetch normal marca lyrics_search=0 y usa los metadatos de la pista")
    func automaticFetch() async throws {
        let core = LyricsDuetSettingsCore()
        _ = try await ExperimentalLyricsController.fetch(request(), forceRefresh: false, core: core)
        #expect(core.searchFlagAtFetch == "0")
        #expect(core.settings["lyrics_source:track"] == "auto")
        let query = try #require(core.lastQuery)
        #expect(query.title == "Original")
        #expect(query.artist == "Artista")
        #expect(query.album == "Álbum")
    }

    @Test("Fetch manual marca lyrics_search=1 antes de pedir y omite el álbum")
    func manualFetch() async throws {
        let core = LyricsDuetSettingsCore()
        var key = request()
        key.customTitle = "Buscado"
        key.customArtist = "Cantante"
        _ = try await ExperimentalLyricsController.fetch(key, forceRefresh: true, core: core)
        #expect(core.searchFlagAtFetch == "1")
        let query = try #require(core.lastQuery)
        #expect(query.title == "Buscado")
        #expect(query.artist == "Cantante")
        #expect(query.album == nil)

        var titleOnly = request()
        titleOnly.customTitle = "Sólo título"
        _ = try await ExperimentalLyricsController.fetch(titleOnly, forceRefresh: false, core: core)
        #expect(core.lastQuery?.artist == "Artista")
        #expect(core.lastQuery?.album == nil)
    }

    @Test("El desfase por pista se guarda redondeado y se lee acotado")
    func persistedOffset() {
        let core = LyricsDuetSettingsCore()
        #expect(ExperimentalLyricsController.savedOffsetMS(for: "a", core: core) == 0)
        ExperimentalLyricsController.saveOffsetMS(-200.4, for: "a", core: core)
        #expect(core.settings["lyrics_offset:a"] == "-200")
        #expect(ExperimentalLyricsController.savedOffsetMS(for: "a", core: core) == -200)
        ExperimentalLyricsController.saveOffsetMS(9000, for: "b", core: core)
        #expect(core.settings["lyrics_offset:b"] == "5000")
        ExperimentalLyricsController.saveOffsetMS(.nan, for: "c", core: core)
        #expect(core.settings["lyrics_offset:c"] == "0")

        let stored = LyricsDuetSettingsCore(settings: [
            "lyrics_offset:low": "-9000", "lyrics_offset:bad": "abc",
            "lyrics_offset:inf": "inf", "lyrics_offset:space": " 300 "
        ])
        #expect(ExperimentalLyricsController.savedOffsetMS(for: "low", core: stored) == -5000)
        #expect(ExperimentalLyricsController.savedOffsetMS(for: "bad", core: stored) == 0)
        #expect(ExperimentalLyricsController.savedOffsetMS(for: "inf", core: stored) == 0)
        #expect(ExperimentalLyricsController.savedOffsetMS(for: "space", core: stored) == 300)
    }

    @Test("El panel acota el desfase inicial")
    func panelClampsOffset() {
        #expect(ExperimentalLyricsPanel.clampedOffset(7000) == 5000)
        #expect(ExperimentalLyricsPanel.clampedOffset(-7000) == -5000)
        #expect(ExperimentalLyricsPanel.clampedOffset(.infinity) == 0)
        #expect(ExperimentalLyricsPanel.clampedOffset(-200) == -200)
    }

    @Test("El panel acepta las nuevas opciones sin cambiar las llamadas existentes")
    func panelInitializerCompatibility() {
        let document = ExperimentalLyricsDocument(provider: "fixture", instrumental: false, lines: [
            .init(startMS: 0, endMS: 1000, text: "Uno", agent: "v1"),
            .init(startMS: 1000, endMS: 2000, text: "Dos", agent: "v2")
        ])
        let player = AVPlayer()
        let legacy = ExperimentalLyricsPanel(document: document, player: player, playbackIdentity: UUID(),
                                             duration: 10, onSeek: { _ in })
        #expect(legacy.initialOffsetMS == 0)
        #expect(legacy.onManualSearch == nil)
        #expect(!legacy.isManualSearch)
        var searched: (String, String)?
        let wired = ExperimentalLyricsPanel(document: document, player: player, playbackIdentity: UUID(),
                                            duration: 10, onSeek: { _ in }, initialOffsetMS: 8000,
                                            onOffsetChange: { _ in },
                                            onManualSearch: { searched = ($0, $1) },
                                            onResetManualSearch: {}, isManualSearch: true,
                                            trackTitle: "Dúo", trackArtist: "Ana")
        #expect(wired.initialOffsetMS == 5000)
        #expect(wired.isManualSearch)
        wired.onManualSearch?("Título", "Artista")
        #expect(searched?.0 == "Título")
        #expect(searched?.1 == "Artista")
    }

    @Test("Los nueve proveedores siguen el orden por defecto del core")
    func providers() {
        #expect(LyricsSourceOptions.providers ==
                ["auto", "unison", "lyricsplus", "lrcred", "boidu", "lrclib", "youtube", "netease", "qq", "kugou"])
        #expect(LyricsSourceOptions.labels ==
                ["Unison", "LyricsPlus", "Lrc.Red", "Boidu", "LRCLIB", "YouTube Music", "Netease", "QQ Music", "Kugou"])
        #expect(LyricsSourceOptions.labels.count == LyricsSourceOptions.providers.count - 1)
    }
}

@Suite("Lyrics offset cache")
struct LyricsOffsetCacheTests {
    @Test func readsTheCoreOncePerTrackAndKeepsSavedValues() {
        let cache = LyricsOffsetCache()
        var loads = 0
        let load = { () -> Double in loads += 1; return 250 }
        #expect(cache.offsetMS(for: "a", load: load) == 250)
        #expect(cache.offsetMS(for: "a", load: load) == 250)
        #expect(loads == 1)
        cache.store(-500, for: "a")
        #expect(cache.offsetMS(for: "a", load: load) == -500)
        #expect(cache.offsetMS(for: "b", load: load) == 250)
        #expect(loads == 2)
    }

    @Test func decodesSourceChoicesOncePerJSONValue() {
        let cache = LyricsOffsetCache()
        #expect(cache.sources(json: #"{"v":"lrclib"}"#) == ["v": "lrclib"])
        #expect(cache.sources(json: "not json").isEmpty)
        #expect(cache.sources(json: "{}").isEmpty)
    }
}
