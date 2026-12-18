import AppKit
import Foundation
import SideBCore

/// Desglose real de espacio en disco usado por Side B en macOS.
public struct AppStorageUsage: Equatable, Sendable {
    public let animatedArtworkBytes: UInt64
    public let visualProviderBytes: UInt64
    public let imageCacheBytes: UInt64
    public let databaseBytes: UInt64
    public let playbackStateBytes: UInt64

    public var totalBytes: UInt64 {
        animatedArtworkBytes
            .addingReportingOverflow(visualProviderBytes).partialValue
            .addingReportingOverflow(imageCacheBytes).partialValue
            .addingReportingOverflow(databaseBytes).partialValue
            .addingReportingOverflow(playbackStateBytes).partialValue
    }

    public static let empty = AppStorageUsage(
        animatedArtworkBytes: 0,
        visualProviderBytes: 0,
        imageCacheBytes: 0,
        databaseBytes: 0,
        playbackStateBytes: 0
    )

    public init(
        animatedArtworkBytes: UInt64,
        visualProviderBytes: UInt64,
        imageCacheBytes: UInt64,
        databaseBytes: UInt64,
        playbackStateBytes: UInt64
    ) {
        self.animatedArtworkBytes = animatedArtworkBytes
        self.visualProviderBytes = visualProviderBytes
        self.imageCacheBytes = imageCacheBytes
        self.databaseBytes = databaseBytes
        self.playbackStateBytes = playbackStateBytes
    }
}

/// Cálculo y limpieza segura del almacenamiento local y cachés de macOS.
enum AppStorageManager {
    private static let databaseFilenames = ["sideb.db", "sideb.db-wal", "sideb.db-shm"]

    /// Suma recursiva de archivos regulares dentro de un directorio (0 si no existe).
    nonisolated static func directorySize(at url: URL) -> UInt64 {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return 0
        }
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: []
        ) else {
            return 0
        }
        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  values.isSymbolicLink != true,
                  let size = values.fileSize,
                  size > 0 else {
                continue
            }
            let (next, overflow) = total.addingReportingOverflow(UInt64(size))
            total = overflow ? UInt64.max : next
        }
        return total
    }

    /// Tamaño de la base de datos SQLite principal y sus archivos WAL/SHM.
    nonisolated static func databaseSize(in dataDirectory: URL) -> UInt64 {
        var total: UInt64 = 0
        for name in databaseFilenames {
            let fileURL = dataDirectory.appendingPathComponent(name)
            if let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
               values.isRegularFile == true,
               let size = values.fileSize,
               size > 0 {
                let (next, overflow) = total.addingReportingOverflow(UInt64(size))
                total = overflow ? UInt64.max : next
            }
        }
        return total
    }

    /// Elimina los elementos dentro de un directorio sin borrar el directorio raíz y retorna los bytes restantes.
    @discardableResult
    nonisolated static func clearDirectoryContents(at url: URL) -> UInt64 {
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
            for item in items {
                try? fm.removeItem(at: item)
            }
        }
        return directorySize(at: url)
    }

    /// Formatea bytes en B / KB / MB / GB con etiquetas consistentes para la UI.
    nonisolated static func formatBytes(_ bytes: UInt64?, emptyLabel: String? = nil) -> String {
        guard let bytes else { return "—" }
        if bytes == 0 {
            return emptyLabel ?? "0 MB"
        }
        let kb: Double = 1024
        let mb: Double = 1024 * 1024
        let gb: Double = 1024 * 1024 * 1024
        let value = Double(bytes)
        if value < kb {
            return "\(bytes) B"
        } else if value < mb {
            return String(format: "%.1f KB", value / kb)
        } else if value < gb {
            return String(format: "%.1f MB", value / mb)
        } else {
            return String(format: "%.2f GB", value / gb)
        }
    }

    @MainActor
    static func measure(
        core: SideBCore?,
        dataDirectory: URL = HomeLabConfiguration.appSupportURL,
        imageCacheDirectory: URL = HomeLabConfiguration.imageCacheURL,
        animatedArtworkDirectory: URL? = nil,
        visualProviderSize: (() async -> UInt64)? = nil
    ) async -> AppStorageUsage {
        let artworkDir = animatedArtworkDirectory ?? AnimatedArtworkManager.shared.cacheDirectory
        let vpBytes: UInt64
        if let visualProviderSize {
            vpBytes = await visualProviderSize()
        } else {
            vpBytes = await VisualProviderHost.shared.cacheSize()
        }

        let animatedBytes: UInt64
        if let core, let measured = try? await core.getAnimatedArtworkCacheSize(cacheDir: artworkDir.path) {
            animatedBytes = measured
        } else {
            animatedBytes = await Task.detached(priority: .utility) {
                Self.directorySize(at: artworkDir)
            }.value
        }

        let playbackDir = dataDirectory.appendingPathComponent("PlaybackQueueExperiment", isDirectory: true)
        let (images, database, playback) = await Task.detached(priority: .utility) {
            let images = Self.directorySize(at: imageCacheDirectory)
            let db = Self.databaseSize(in: dataDirectory)
            let playback = Self.directorySize(at: playbackDir)
            return (images, db, playback)
        }.value

        return AppStorageUsage(
            animatedArtworkBytes: animatedBytes,
            visualProviderBytes: vpBytes,
            imageCacheBytes: images,
            databaseBytes: database,
            playbackStateBytes: playback
        )
    }

    @MainActor
    @discardableResult
    static func clearAnimatedArtworkCache(core: SideBCore?) async throws -> UInt64 {
        let dir = AnimatedArtworkManager.shared.cacheDirectory
        return try await AnimatedArtworkManager.shared.clear {
            if let core {
                return try await core.clearAnimatedArtworkCache(cacheDir: dir.path)
            }
            return await Task.detached(priority: .utility) {
                Self.clearDirectoryContents(at: dir)
            }.value
        }
    }

    @MainActor
    @discardableResult
    static func clearVisualProviderCache() async -> UInt64 {
        _ = await VisualProviderHost.shared.clearCache()
        return await VisualProviderHost.shared.cacheSize()
    }

    @MainActor
    @discardableResult
    static func clearImageCache() async -> UInt64 {
        await ImageCache.shared.clearDiskCache()
    }

    @MainActor
    static func revealDataFolder(at url: URL = HomeLabConfiguration.appSupportURL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
