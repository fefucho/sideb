import SideBCore
import SwiftUI
import UniformTypeIdentifiers

/// Orden y activación de las fuentes de letras. Lee y escribe `lyrics_providers` y
/// `lyrics_prefer_words` con las mismas reglas que `provider_order` del core.
struct LyricsSourcesSettings: View {
    var rustCore: SideBCore?

    @State private var providers: [LyricsSourceEntry] = LyricsSourceEntry.defaults
    @State private var preferWords = true
    @State private var customized = false
    @State private var draggingSource: String?

    var body: some View {
        SettingsGroup(title: L10n.text("lyrics.sources.title"), footer: L10n.text("lyrics.sources.hint")) {
            SettingsRow(title: L10n.text("lyrics.sources.preferWords"), subtitle: L10n.text("lyrics.sources.preferWordsHint")) {
                SettingsSwitch(title: L10n.text("lyrics.sources.preferWords"), isOn: Binding(
                    get: { preferWords },
                    set: { enabled in
                        preferWords = enabled
                        rustCore?.setSetting(key: LyricsSourceEntry.preferWordsSetting, value: enabled ? "true" : "false")
                    }
                ))
            }

            ForEach(Array(providers.enumerated()), id: \.element.id) { index, entry in
                sourceRow(entry, index: index)
            }

            if !providers.contains(where: \.enabled) {
                Text(L10n.text("lyrics.sources.noneEnabled"))
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button(L10n.text("lyrics.sources.reset")) { reset() }
                    .controlSize(.small)
                    .help(L10n.text("lyrics.sources.resetHint"))
                    .disabled(!customized)
            }
        }
        .task(id: rustCore != nil) { load() }
    }

    private func sourceRow(_ entry: LyricsSourceEntry, index: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: 16, height: 24)
                .accessibilityHidden(true)
                .onDrag {
                    draggingSource = entry.id
                    return NSItemProvider(object: NSString(string: "lyrics-source:\(entry.id)"))
                }

            Text(rank(at: index))
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(entry.enabled ? .primary : .secondary)
                .padding(.horizontal, 6)
                .frame(minWidth: 22, minHeight: 20)
                .background(Capsule().fill(Color.primary.opacity(entry.enabled ? 0.1 : 0.05)))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.system(size: 13))
                        .lineLimit(1)
                    Text(entry.kindTitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(entry.kind == .words ? Color.white : Color.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(entry.kind == .words ? Color.sidebAccentHighlight.opacity(0.45) : Color.primary.opacity(0.09))
                        )
                }
                Text(entry.about)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .opacity(entry.enabled ? 1 : 0.55)

            Spacer(minLength: 8)

            HStack(spacing: 0) {
                Button { move(entry.id, to: index - 1) } label: { Image(systemName: "chevron.up").frame(width: 20, height: 22) }
                    .disabled(index == 0)
                    .accessibilityLabel(L10n.text("lyrics.sources.moveUp", args: [entry.name]))
                    .help(L10n.text("lyrics.sources.moveUp", args: [entry.name]))
                Button { move(entry.id, to: index + 1) } label: { Image(systemName: "chevron.down").frame(width: 20, height: 22) }
                    .disabled(index >= providers.count - 1)
                    .accessibilityLabel(L10n.text("lyrics.sources.moveDown", args: [entry.name]))
                    .help(L10n.text("lyrics.sources.moveDown", args: [entry.name]))
            }
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)

            SettingsSwitch(title: entry.name, isOn: Binding(
                get: { entry.enabled },
                set: { enabled in
                    var updated = providers
                    if let position = updated.firstIndex(where: { $0.id == entry.id }) { updated[position].enabled = enabled }
                    save(updated)
                }
            ))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text(L10n.text("lyrics.sources.moveUp", args: [entry.name]))) { move(entry.id, to: index - 1) }
        .accessibilityAction(named: Text(L10n.text("lyrics.sources.moveDown", args: [entry.name]))) { move(entry.id, to: index + 1) }
        .onDrop(of: [UTType.utf8PlainText], isTargeted: nil) { _ in
            guard let source = draggingSource else { return false }
            draggingSource = nil
            guard let destination = providers.firstIndex(where: { $0.id == entry.id }) else { return false }
            move(source, to: destination)
            return true
        }
    }

    private func rank(at index: Int) -> String {
        guard providers[index].enabled else { return "—" }
        return String(providers[...index].filter(\.enabled).count)
    }

    private func load() {
        let stored = rustCore?.getSetting(key: LyricsSourceEntry.providersSetting)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let setting = stored?.isEmpty == false ? stored : nil
        let boiduLegacy = rustCore?.getSetting(key: LyricsSourceEntry.boiduLegacySetting) != "false"
        providers = LyricsSourceEntry.order(setting: setting, boiduLegacyEnabled: boiduLegacy)
        customized = setting != nil
        preferWords = rustCore?.getSetting(key: LyricsSourceEntry.preferWordsSetting) != "false"
    }

    private func move(_ id: String, to destination: Int) {
        guard let index = providers.firstIndex(where: { $0.id == id }),
              providers.indices.contains(destination), destination != index else { return }
        var updated = providers
        updated.insert(updated.remove(at: index), at: destination)
        save(updated)
    }

    private func save(_ updated: [LyricsSourceEntry]) {
        providers = updated
        customized = true
        rustCore?.setSetting(key: LyricsSourceEntry.providersSetting, value: LyricsSourceEntry.setting(for: updated))
    }

    private func reset() {
        // Una cadena vacía equivale a la ausencia del ajuste: el core vuelve al orden predeterminado.
        rustCore?.setSetting(key: LyricsSourceEntry.providersSetting, value: "")
        let boiduLegacy = rustCore?.getSetting(key: LyricsSourceEntry.boiduLegacySetting) != "false"
        providers = LyricsSourceEntry.order(setting: nil, boiduLegacyEnabled: boiduLegacy)
        customized = false
    }
}

/// Una fuente de letras en el orden de prioridad del usuario.
struct LyricsSourceEntry: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case words, synced }

    static let providersSetting = "lyrics_providers"
    static let preferWordsSetting = "lyrics_prefer_words"
    static let boiduLegacySetting = "lyrics_boidu"
    static let defaultOrder = ["unison", "lyricsplus", "lrcred", "boidu", "lrclib", "youtube", "netease", "qq", "kugou"]
    static var defaults: [LyricsSourceEntry] { defaultOrder.map { LyricsSourceEntry(id: $0, enabled: true) } }

    let id: String
    var enabled: Bool

    var name: String {
        switch id {
        case "unison": return "Unison"
        case "lyricsplus": return "LyricsPlus"
        case "lrcred": return "Lrc.Red"
        case "boidu": return "Boidu"
        case "lrclib": return "LRCLIB"
        case "youtube": return "YouTube Music"
        case "netease": return "Netease"
        case "qq": return "QQ Music"
        case "kugou": return "Kugou"
        default: return id
        }
    }

    var kind: Kind {
        switch id {
        case "unison", "lyricsplus", "lrcred", "boidu": return .words
        default: return .synced
        }
    }

    var kindTitle: String {
        switch kind {
        case .words: return L10n.text("lyrics.sources.kind.words")
        case .synced: return L10n.text("lyrics.sources.kind.synced")
        }
    }

    var about: String {
        switch id {
        case "unison": return L10n.text("lyrics.sources.about.unison")
        case "lyricsplus": return L10n.text("lyrics.sources.about.lyricsplus")
        case "lrcred": return L10n.text("lyrics.sources.about.lrcred")
        case "boidu": return L10n.text("lyrics.sources.about.boidu")
        case "lrclib": return L10n.text("lyrics.sources.about.lrclib")
        case "youtube": return L10n.text("lyrics.sources.about.youtube")
        case "netease": return L10n.text("lyrics.sources.about.netease")
        case "qq": return L10n.text("lyrics.sources.about.qq")
        case "kugou": return L10n.text("lyrics.sources.about.kugou")
        default: return ""
        }
    }

    /// Igual que `provider_order` del core: `"lrclib,-boidu,unison"` define orden y `-` desactiva.
    /// Se ignoran IDs desconocidos o repetidos; los no mencionados se agregan activos en su
    /// posición predeterminada, salvo Boidu, que hereda el ajuste anterior `lyrics_boidu`.
    static func order(setting: String?, boiduLegacyEnabled: Bool) -> [LyricsSourceEntry] {
        var result: [LyricsSourceEntry] = []
        for rawToken in (setting ?? "").split(separator: ",", omittingEmptySubsequences: false) {
            let token = rawToken.trimmingCharacters(in: .whitespaces)
            let disabled = token.hasPrefix("-")
            let raw = disabled ? String(token.dropFirst()).trimmingCharacters(in: .whitespaces) : token
            guard let id = defaultOrder.first(where: { $0.caseInsensitiveCompare(raw) == .orderedSame }),
                  !result.contains(where: { $0.id == id }) else { continue }
            result.append(LyricsSourceEntry(id: id, enabled: !disabled))
        }
        for id in defaultOrder where !result.contains(where: { $0.id == id }) {
            result.append(LyricsSourceEntry(id: id, enabled: id != "boidu" || boiduLegacyEnabled))
        }
        return result
    }

    /// Forma canónica guardada en `lyrics_providers`.
    static func setting(for entries: [LyricsSourceEntry]) -> String {
        entries.map { $0.enabled ? $0.id : "-\($0.id)" }.joined(separator: ",")
    }
}
