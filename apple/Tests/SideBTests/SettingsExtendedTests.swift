import Foundation
import Testing
import SideBCore
@testable import SideB

@Suite("Configuración ampliada: preferencias, almacenamiento y reproducción")
struct SettingsExtendedTests {

    private func makeDefaults(_ tag: String) -> UserDefaults {
        let suite = "com.fefucho.SideB.SettingsExtendedTests.\(tag).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeSong(_ id: String, title: String? = nil) -> SongItemRecord {
        SongItemRecord(
            videoId: id,
            title: title ?? "Track \(id)",
            artists: "Artist",
            album: "Album",
            duration: "3:00",
            thumbnail: nil,
            artistId: nil,
            albumId: nil,
            setVideoId: nil
        )
    }

    // MARK: - AppPreferences

    @Test @MainActor func appPreferencesDefaultsPreserveLegacyBehavior() {
        let defaults = makeDefaults("defaults")
        let prefs = AppPreferences(preferences: defaults)
        #expect(prefs.playOnStart == false)
        #expect(prefs.enableHistory == true)
        #expect(prefs.autoplay == true)
        #expect(prefs.stickyShuffle == false)
        #expect(prefs.persistedShuffleEnabled == false)
        #expect(prefs.preventDuplicates == false)
    }

    @Test @MainActor func appPreferencesRoundTripPersistence() {
        let defaults = makeDefaults("roundtrip")
        let first = AppPreferences(preferences: defaults)
        first.playOnStart = true
        first.enableHistory = false
        first.autoplay = false
        first.stickyShuffle = true
        first.persistedShuffleEnabled = true
        first.preventDuplicates = true

        let reloaded = AppPreferences(preferences: defaults)
        #expect(reloaded.playOnStart == true)
        #expect(reloaded.enableHistory == false)
        #expect(reloaded.autoplay == false)
        #expect(reloaded.stickyShuffle == true)
        #expect(reloaded.persistedShuffleEnabled == true)
        #expect(reloaded.preventDuplicates == true)
    }

    // MARK: - UpdateService

    @Test @MainActor func updateServicePersistsAutoCheckAndResetsSkippedVersion() {
        let defaults = makeDefaults("updater")
        let updater = UpdateService(preferences: defaults)
        #expect(updater.autoCheckUpdates == true)
        #expect(updater.skippedVersion == nil)

        updater.autoCheckUpdates = false
        updater.skipVersion("2.4.0")
        #expect(updater.skippedVersion == "2.4.0")
        #expect(updater.shouldNotifyUser(for: "2.4.0", manual: false) == false)
        #expect(updater.shouldNotifyUser(for: "2.4.0", manual: true) == true)

        let reloaded = UpdateService(preferences: defaults)
        #expect(reloaded.autoCheckUpdates == false)
        #expect(reloaded.skippedVersion == "2.4.0")

        reloaded.resetSkippedVersion()
        #expect(reloaded.skippedVersion == nil)
        #expect(reloaded.shouldNotifyUser(for: "2.4.0", manual: false) == true)
    }

    // MARK: - Normalización de volumen

    @Test func loudnessMultiplierAttenuatesPositiveLoudnessWithoutAmplifying() {
        #expect(AudioPlayerService.loudnessMultiplier(loudnessDb: 6.0, normalize: false) == 1.0)
        #expect(AudioPlayerService.loudnessMultiplier(loudnessDb: nil, normalize: true) == 1.0)
        #expect(AudioPlayerService.loudnessMultiplier(loudnessDb: .nan, normalize: true) == 1.0)
        #expect(AudioPlayerService.loudnessMultiplier(loudnessDb: 0.0, normalize: true) == 1.0)
        #expect(AudioPlayerService.loudnessMultiplier(loudnessDb: -5.0, normalize: true) == 1.0)

        let minusSixDb = AudioPlayerService.loudnessMultiplier(loudnessDb: 6.0, normalize: true)
        #expect(abs(minusSixDb - Float(pow(10.0, -6.0 / 20.0))) < 0.001)
        #expect(minusSixDb > 0.49 && minusSixDb < 0.51)

        // Valores extremos se acotan a -24 dB para evitar silencio total por metadatos corruptos.
        let extreme = AudioPlayerService.loudnessMultiplier(loudnessDb: 99.0, normalize: true)
        let capped = AudioPlayerService.loudnessMultiplier(loudnessDb: 24.0, normalize: true)
        #expect(abs(extreme - capped) < 0.0001)
    }

    @Test @MainActor func audioPlayerServiceAppliesNormalizeVolumeLiveAndPersists() {
        let defaults = makeDefaults("normalize")
        let audio = AudioPlayerService(preferences: defaults, preferencePrefix: "test")
        #expect(audio.normalizeVolume == true)

        audio.volume = 0.8
        audio.setCurrentTrackLoudnessDb(6.0)
        let expectedAttenuated = AudioPlayerService.outputVolume(
            forSlider: 0.8,
            exponential: false,
            loudnessDb: 6.0,
            normalizeVolume: true
        )
        #expect(abs(audio.avPlayer.volume - expectedAttenuated) < 0.001)

        audio.normalizeVolume = false
        #expect(abs(audio.avPlayer.volume - 0.8) < 0.001)

        let reloaded = AudioPlayerService(preferences: defaults, preferencePrefix: "test")
        #expect(reloaded.normalizeVolume == false)
    }

    // MARK: - Reproducción: autoplay, stickyShuffle y preventDuplicates

    @Test @MainActor func autoplayDisabledBlocksCollectionAutomixButPreservesExplicitRadio() {
        let defaults = makeDefaults("autoplay")
        let prefs = AppPreferences(preferences: defaults)
        prefs.autoplay = false
        let audio = AudioPlayerService(preferences: defaults, preferencePrefix: "test")
        let store = PlaybackStateStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("autoplay-\(UUID().uuidString)"))
        let player = PlayerViewModel(rustCore: nil, audioService: audio, playbackStore: store, appPreferences: prefs)

        let tracks = [makeSong("a"), makeSong("b")]
        player.playAlbum(browseId: "MPRE1", title: "Album", tracks: tracks, startingAt: 1)
        player.queueManager.appendRadioTracks([makeSong("rec1")])
        #expect(player.canAutoplayCurrentQueue == false)

        // Al terminar el álbum con autoplay=false, no debe promover recomendaciones.
        player.playNext(isManualSkip: false)
        #expect(player.currentTrack?.videoId == "b")

        // En una radio explícita, autoplay=false NO bloquea la radio.
        player.playWithRadio(makeSong("seed"))
        player.queueManager.appendRadioTracks([makeSong("radio1")])
        #expect(player.canAutoplayCurrentQueue == true)
        player.playNext(isManualSkip: false)
        #expect(player.currentTrack?.videoId == "radio1")
    }

    @Test @MainActor func stickyShufflePersistsAcrossAlbumsAndSessions() {
        let defaults = makeDefaults("sticky")
        let prefs = AppPreferences(preferences: defaults)
        prefs.stickyShuffle = true
        let storeDir = FileManager.default.temporaryDirectory.appendingPathComponent("sticky-\(UUID().uuidString)")
        let audio1 = AudioPlayerService(preferences: defaults, preferencePrefix: "s1")
        let player1 = PlayerViewModel(
            rustCore: nil,
            audioService: audio1,
            playbackStore: PlaybackStateStore(directory: storeDir),
            appPreferences: prefs
        )

        let album1 = [makeSong("a1"), makeSong("a2"), makeSong("a3")]
        let album2 = [makeSong("b1"), makeSong("b2"), makeSong("b3")]
        player1.playAlbum(browseId: "A1", title: "One", tracks: album1)
        #expect(player1.queueManager.isShuffle == false)

        player1.queueManager.toggleShuffle()
        #expect(player1.queueManager.isShuffle == true)
        #expect(prefs.persistedShuffleEnabled == true)

        // Cambiar de álbum con stickyShuffle=true mantiene el modo aleatorio.
        player1.playAlbum(browseId: "A2", title: "Two", tracks: album2, startingAt: 0, shuffle: false)
        #expect(player1.queueManager.isShuffle == true)

        // Nueva sesión (nueva instancia con el mismo UserDefaults) conserva el aleatorio.
        let prefsReloaded = AppPreferences(preferences: defaults)
        let audio2 = AudioPlayerService(preferences: defaults, preferencePrefix: "s2")
        let player2 = PlayerViewModel(
            rustCore: nil,
            audioService: audio2,
            playbackStore: PlaybackStateStore(directory: storeDir),
            appPreferences: prefsReloaded
        )
        player2.playAlbum(browseId: "A1", title: "One", tracks: album1, startingAt: 0, shuffle: false)
        #expect(player2.queueManager.isShuffle == true)

        // Desactivar stickyShuffle vuelve al comportamiento normal (apaga aleatorio al cambiar de álbum).
        prefsReloaded.stickyShuffle = false
        player2.playAlbum(browseId: "A2", title: "Two", tracks: album2, startingAt: 0, shuffle: false)
        #expect(player2.queueManager.isShuffle == false)
    }

    @Test @MainActor func preventDuplicatesSkipsExistingAndBatchDuplicatesWhenEnqueueing() {
        let defaults = makeDefaults("dups")
        let prefs = AppPreferences(preferences: defaults)
        let audio = AudioPlayerService(preferences: defaults, preferencePrefix: "dups")
        let store = PlaybackStateStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dups-\(UUID().uuidString)"))
        let player = PlayerViewModel(rustCore: nil, audioService: audio, playbackStore: store, appPreferences: prefs)

        let s1 = makeSong("v1")
        let s2 = makeSong("v2")
        let s3 = makeSong("v3")

        player.playAlbum(browseId: "A", title: "A", tracks: [s1, s2])
        #expect(player.queueManager.queue.map(\.videoId) == ["v1", "v2"])

        prefs.preventDuplicates = true
        player.addToQueue(tracks: [s1, s3, s3, s2])
        #expect(player.queueManager.queue.map(\.videoId) == ["v1", "v2", "v3"])

        player.playNext(song: s2)
        #expect(player.queueManager.queue.map(\.videoId) == ["v1", "v2", "v3"])

        prefs.preventDuplicates = false
        player.addToQueue(song: s1)
        #expect(player.queueManager.queue.map(\.videoId) == ["v1", "v2", "v3", "v1"])
    }

    // MARK: - Almacenamiento

    @Test func storageManagerCalculatesSizesClearsAndFormatsBytes() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("sideb-storage-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let dataDir = root.appendingPathComponent("Data", isDirectory: true)
        let playbackDir = dataDir.appendingPathComponent("PlaybackQueueExperiment", isDirectory: true)
        let imageDir = root.appendingPathComponent("Images", isDirectory: true)
        let artworkDir = root.appendingPathComponent("AnimatedArtwork", isDirectory: true)
        let artworkSub = artworkDir.appendingPathComponent("nested", isDirectory: true)

        try FileManager.default.createDirectory(at: playbackDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: imageDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: artworkSub, withIntermediateDirectories: true)

        try Data(repeating: 1, count: 1024).write(to: dataDir.appendingPathComponent("sideb.db"))
        try Data(repeating: 2, count: 512).write(to: dataDir.appendingPathComponent("sideb.db-wal"))
        try Data(repeating: 3, count: 256).write(to: dataDir.appendingPathComponent("ignored.txt"))
        try Data(repeating: 4, count: 2048).write(to: playbackDir.appendingPathComponent("queue.json"))
        try Data(repeating: 5, count: 4096).write(to: imageDir.appendingPathComponent("cover.jpg"))
        try Data(repeating: 6, count: 3072).write(to: artworkSub.appendingPathComponent("clip.mp4"))

        #expect(AppStorageManager.directorySize(at: root.appendingPathComponent("missing")) == 0)
        #expect(AppStorageManager.databaseSize(in: dataDir) == 1536)

        let usage = await AppStorageManager.measure(
            core: nil,
            dataDirectory: dataDir,
            imageCacheDirectory: imageDir,
            animatedArtworkDirectory: artworkDir,
            visualProviderSize: { 500 }
        )
        #expect(usage.animatedArtworkBytes == 3072)
        #expect(usage.visualProviderBytes == 500)
        #expect(usage.imageCacheBytes == 4096)
        #expect(usage.databaseBytes == 1536)
        #expect(usage.playbackStateBytes == 2048)
        #expect(usage.totalBytes == 11252)

        let remaining = AppStorageManager.clearDirectoryContents(at: artworkDir)
        #expect(remaining == 0)
        #expect(FileManager.default.fileExists(atPath: artworkDir.path))

        #expect(AppStorageManager.formatBytes(nil) == "—")
        #expect(AppStorageManager.formatBytes(0, emptyLabel: "Empty") == "Empty")
        #expect(AppStorageManager.formatBytes(512) == "512 B")
        #expect(AppStorageManager.formatBytes(1536) == "1.5 KB")
        #expect(AppStorageManager.formatBytes(2 * 1024 * 1024) == "2.0 MB")
        #expect(AppStorageManager.formatBytes(2 * 1024 * 1024 * 1024) == "2.00 GB")
    }

    // MARK: - Apariencia: FullscreenBackdropStyle

    @Test func fullscreenBackdropStyleResolvesAndHasLocalizedTitles() {
        #expect(FullscreenBackdropStyle.resolve(nil) == .artwork)
        #expect(FullscreenBackdropStyle.resolve("unknown") == .artwork)
        #expect(FullscreenBackdropStyle.resolve("artwork") == .artwork)
        #expect(FullscreenBackdropStyle.resolve("solid") == .solid)
        for style in FullscreenBackdropStyle.allCases {
            #expect(!style.title.isEmpty)
        }
    }
}
