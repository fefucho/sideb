import Foundation
import Observation

/// Preferencias generales y de reproducción persistidas por instalación (independientes de cuenta).
@MainActor
@Observable
public final class AppPreferences {
    public static let shared = AppPreferences()

    static let playOnStartKey = "sideb.preferences.playOnStart.v1"
    static let enableHistoryKey = "sideb.preferences.enableHistory.v1"
    static let autoplayKey = "sideb.preferences.autoplay.v1"
    static let stickyShuffleKey = "sideb.preferences.stickyShuffle.v1"
    static let persistedShuffleKey = "sideb.preferences.persistedShuffle.v1"
    static let preventDuplicatesKey = "sideb.preferences.preventDuplicates.v1"

    @ObservationIgnored private let preferences: UserDefaults

    public var playOnStart: Bool {
        didSet {
            guard playOnStart != oldValue else { return }
            preferences.set(playOnStart, forKey: Self.playOnStartKey)
        }
    }

    public var enableHistory: Bool {
        didSet {
            guard enableHistory != oldValue else { return }
            preferences.set(enableHistory, forKey: Self.enableHistoryKey)
        }
    }

    public var autoplay: Bool {
        didSet {
            guard autoplay != oldValue else { return }
            preferences.set(autoplay, forKey: Self.autoplayKey)
        }
    }

    public var stickyShuffle: Bool {
        didSet {
            guard stickyShuffle != oldValue else { return }
            preferences.set(stickyShuffle, forKey: Self.stickyShuffleKey)
        }
    }

    /// Último estado de aleatorio elegido por el usuario; se reutiliza entre colas/sesiones si `stickyShuffle` está activo.
    public var persistedShuffleEnabled: Bool {
        didSet {
            guard persistedShuffleEnabled != oldValue else { return }
            preferences.set(persistedShuffleEnabled, forKey: Self.persistedShuffleKey)
        }
    }

    public var preventDuplicates: Bool {
        didSet {
            guard preventDuplicates != oldValue else { return }
            preferences.set(preventDuplicates, forKey: Self.preventDuplicatesKey)
        }
    }

    public convenience init() {
        self.init(preferences: HomeAppearance.preferences)
    }

    public init(preferences: UserDefaults) {
        self.preferences = preferences
        self.playOnStart = preferences.object(forKey: Self.playOnStartKey) as? Bool ?? false
        self.enableHistory = preferences.object(forKey: Self.enableHistoryKey) as? Bool ?? true
        self.autoplay = preferences.object(forKey: Self.autoplayKey) as? Bool ?? true
        self.stickyShuffle = preferences.object(forKey: Self.stickyShuffleKey) as? Bool ?? false
        self.persistedShuffleEnabled = preferences.object(forKey: Self.persistedShuffleKey) as? Bool ?? false
        self.preventDuplicates = preferences.object(forKey: Self.preventDuplicatesKey) as? Bool ?? false
    }
}
