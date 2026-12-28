import SwiftUI

/// Settings → Lyrics (port of Windows `LyricsSettings.svelte`, FIX-368): the defaults every
/// track starts from. Provider order and activation stay in `LyricsSourcesSettings`.
struct LyricsSettings: View {
    @AppStorage(LyricsPreferences.Key.defaultSource) private var defaultSource = "auto"
    @AppStorage(LyricsPreferences.Key.mode) private var mode = ExperimentalLyricsMode.karaoke.rawValue
    @AppStorage(LyricsPreferences.Key.wordMotion) private var wordMotion = true
    @AppStorage(LyricsPreferences.Key.showTranslations) private var showTranslations = true
    @AppStorage(LyricsPreferences.Key.showRomanization) private var showRomanization = true
    @AppStorage(LyricsPreferences.Key.fontSize) private var fontSize = LyricsPreferences.defaultFontSize

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: L10n.text("settings.lyrics.display")) {
                SettingsRow(title: L10n.text("settings.lyrics.mode"), subtitle: L10n.text("settings.lyrics.mode.hint"), settingID: "lyrics-mode") {
                    Picker(L10n.text("settings.lyrics.mode"), selection: $mode) {
                        Text(L10n.text("lyrics.experimental.mode.karaoke")).tag(ExperimentalLyricsMode.karaoke.rawValue)
                        Text(L10n.text("lyrics.experimental.mode.reading")).tag(ExperimentalLyricsMode.reading.rawValue)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                SettingsRow(title: L10n.text("settings.lyrics.fontSize"), subtitle: L10n.text("settings.lyrics.fontSize.hint"), settingID: "lyrics-font-size") {
                    HStack(spacing: 8) {
                        Slider(value: Binding(get: { LyricsPreferences.clampedFontSize(fontSize) },
                                              set: { fontSize = LyricsPreferences.clampedFontSize($0) }),
                               in: LyricsPreferences.fontSizeRange, step: LyricsPreferences.fontSizeStep)
                            .frame(width: 160)
                            .accessibilityLabel(L10n.text("settings.lyrics.fontSize"))
                            .accessibilityValue("\(Int(LyricsPreferences.clampedFontSize(fontSize))) pt")
                        Text("\(Int(LyricsPreferences.clampedFontSize(fontSize))) pt")
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                }
                SettingsRow(title: L10n.text("settings.lyrics.wordMotion"), subtitle: L10n.text("settings.lyrics.wordMotion.hint"), settingID: "lyrics-word-motion") {
                    SettingsSwitch(title: L10n.text("settings.lyrics.wordMotion"), isOn: $wordMotion)
                }
                SettingsRow(title: L10n.text("settings.lyrics.translations"), subtitle: L10n.text("settings.lyrics.translations.hint"), settingID: "lyrics-translations") {
                    SettingsSwitch(title: L10n.text("settings.lyrics.translations"), isOn: $showTranslations)
                }
                SettingsRow(title: L10n.text("settings.lyrics.romanization"), subtitle: L10n.text("settings.lyrics.romanization.hint"), settingID: "lyrics-romanization") {
                    SettingsSwitch(title: L10n.text("settings.lyrics.romanization"), isOn: $showRomanization)
                }
                SettingsRow(title: L10n.text("settings.lyrics.resetAppearance"), subtitle: L10n.text("settings.lyrics.resetAppearance.hint"), settingID: "lyrics-reset-appearance") {
                    Button(L10n.text("settings.lyrics.reset"), action: resetAppearance)
                        .controlSize(.small)
                        .disabled(isDefaultAppearance)
                        .accessibilityLabel(L10n.text("settings.lyrics.resetAppearance"))
                }
            }

            SettingsGroup(title: L10n.text("settings.lyrics.sourceGroup"), footer: L10n.text("settings.lyrics.defaultSource.hint")) {
                SettingsRow(title: L10n.text("settings.lyrics.defaultSource"), settingID: "lyrics-default-source") {
                    Picker(L10n.text("settings.lyrics.defaultSource"), selection: Binding(
                        get: { LyricsPreferences.sourceIDs.contains(defaultSource) ? defaultSource : "auto" },
                        set: { defaultSource = $0 }
                    )) {
                        ForEach(LyricsPreferences.sourceIDs, id: \.self) { id in
                            Text(id == "auto" ? L10n.text("settings.lyrics.defaultSource.auto")
                                              : LyricsSourceEntry(id: id, enabled: true).name).tag(id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
        }
    }

    private var isDefaultAppearance: Bool {
        mode == ExperimentalLyricsMode.karaoke.rawValue && wordMotion && showTranslations && showRomanization
            && LyricsPreferences.clampedFontSize(fontSize) == LyricsPreferences.defaultFontSize
    }

    /// Only this group: the preferred source and the source order are chosen elsewhere.
    private func resetAppearance() {
        mode = ExperimentalLyricsMode.karaoke.rawValue
        wordMotion = true
        showTranslations = true
        showRomanization = true
        fontSize = LyricsPreferences.defaultFontSize
    }
}
