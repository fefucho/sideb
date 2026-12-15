import SwiftUI

struct LyricsSourceOptions: View {
    let source: String
    let onSelect: (String) -> Void
    /// Default core order. `auto` is first; labels map the remaining provider IDs.
    static let providers = ["auto", "unison", "lyricsplus", "lrcred", "boidu", "lrclib",
                            "youtube", "netease", "qq", "kugou"]
    static let labels = ["Unison", "LyricsPlus", "Lrc.Red", "Boidu", "LRCLIB",
                         "YouTube Music", "Netease", "QQ Music", "Kugou"]
    private var providers: [String] { Self.providers }
    private var labels: [String] { Self.labels }
    var body: some View {
        Menu(L10n.text("lyrics.source.choose")) {
            ForEach(Array(providers.enumerated()), id: \.element) { index, id in
                Button { onSelect(id) } label: {
                    let title = index == 0 ? L10n.text("lyrics.source.auto") : labels[index - 1]
                    if source == id { Label(title, systemImage: "checkmark") } else { Text(title) }
                }
            }
        }
    }
}
