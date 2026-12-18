import Foundation

/// Global lyrics preferences, the macOS counterpart of Windows `sideb.lyrics.v1` (FIX-368).
/// They are the defaults every track starts from; the panel menu still changes the current
/// track only. Per-track choices (`lyrics.sources`, offsets, manual searches) stay separate.
enum LyricsPreferences {
    enum Key {
        static let defaultSource = "sideb.lyrics.defaultSource"
        static let mode = "sideb.lyrics.mode"
        static let wordMotion = "sideb.lyrics.wordMotion"
        static let showTranslations = "sideb.lyrics.showTranslations"
        static let showRomanization = "sideb.lyrics.showRomanization"
        static let fontSize = "sideb.lyrics.fontSize"
    }

    static let fontSizeRange: ClosedRange<Double> = 20...48
    static let fontSizeStep: Double = 2
    static let defaultFontSize = Double(ExperimentalLyricsStyle.defaultFontSize)

    /// `auto` plus the provider IDs the core understands for `lyrics_source:<id>`.
    static var sourceIDs: [String] { ["auto"] + LyricsSourceEntry.defaultOrder }

    static func defaultSource(_ defaults: UserDefaults = .standard) -> String {
        let value = defaults.string(forKey: Key.defaultSource) ?? "auto"
        return sourceIDs.contains(value) ? value : "auto"
    }

    static func mode(_ defaults: UserDefaults = .standard) -> ExperimentalLyricsMode {
        defaults.string(forKey: Key.mode) == "reading" ? .reading : .karaoke
    }

    static func wordMotion(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: Key.wordMotion) as? Bool ?? true
    }

    static func showTranslations(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: Key.showTranslations) as? Bool ?? true
    }

    static func showRomanization(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: Key.showRomanization) as? Bool ?? true
    }

    static func fontSize(_ defaults: UserDefaults = .standard) -> CGFloat {
        CGFloat(clampedFontSize(defaults.object(forKey: Key.fontSize) as? Double ?? defaultFontSize))
    }

    /// Same rule as Windows `clampLyricsFontSize`: 20–48 in steps of 2.
    static func clampedFontSize(_ value: Double) -> Double {
        guard value.isFinite else { return defaultFontSize }
        let stepped = (value / fontSizeStep).rounded() * fontSizeStep
        return min(fontSizeRange.upperBound, max(fontSizeRange.lowerBound, stepped))
    }
}
