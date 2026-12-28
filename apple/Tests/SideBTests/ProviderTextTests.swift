import Testing
@testable import SideB

/// Same cases as `windows/scripts/provider-text.test.mjs`, with the wording of the Mac catalog («lista»).
struct ProviderTextTests {
    @Test func unitsDurationsAndKindsReadInSpanishAndEnglishStaysAsReceived() throws {
        let listeners = try #require(PlayCountFormatter.display("161M", language: .es))
        let subscribers = try #require(PlayCountFormatter.display("32.7M", language: .es))
        let cases = [
            "138 views • 96 tracks • 7 hours, 1 minute": "138 vistas • 96 canciones • 7 h 1 min",
            "1 song • 6 minutes, 14 seconds": "1 canción • 6 min 14 s",
            "Album • Kanye West • 2008": "Álbum • Kanye West • 2008",
            "161M monthly audience": "\(listeners) de oyentes mensuales",
            "32.7M subscribers": "\(subscribers) de suscriptores",
            "450K subscribers": "450 mil suscriptores",
            "Made for ": "Hecha para ",
            "Made for someone • 100 songs": "Hecha para someone • 100 canciones",
            "Auto playlist": "Lista automática",
            "No views": "Sin vistas",
            "100+ hours": "100+ h",
            "Kanye West, Don Toliver, Airbag, and more": "Kanye West, Don Toliver, Airbag y más",
            "Updated 3 days ago": "Actualizada hace 3 días",
        ]
        for (raw, expected) in cases {
            #expect(ProviderText.line(raw, language: .es) == expected)
            #expect(ProviderText.line(raw, language: .en) == raw)
        }
        #expect(ProviderText.line(nil, language: .es).isEmpty)
    }

    @Test func namesAreNeverTranslated() {
        for name in ["Earth, Wind & Fire", "Songs in the Key of Life", "24K Magic", "My Supermix", ""] {
            #expect(ProviderText.line(name, language: .es) == name)
        }
        #expect(ProviderText.heading("Doja Cat", language: .es) == "Doja Cat")
        #expect(ProviderText.label("Otra cosa", language: .es) == "Otra cosa")
    }

    @Test func headingsFiltersDatesAndCredits() {
        let headings = [
            "Song mixes": "Mixes de canciones", "Fans might also like": "A sus fans también les gusta",
            "Playlists by Duki": "Listas de Duki", "Playlists": "Listas", "Feel good": "Buen ánimo",
        ]
        for (raw, expected) in headings { #expect(ProviderText.heading(raw, language: .es) == expected) }
        #expect(ProviderText.heading("Song mixes", language: .en) == "Song mixes")
        #expect(["Songs", "Albums", "Shuffle", "Workout"].map { ProviderText.label($0, language: .es) }
            == ["Canciones", "Álbumes", "Aleatorio", "Entrenamiento"])
        let dates = ["Today", "Last week", "Monday", "June 2024", "September", "September 1, 2009", "Jan 3, 2024"]
        #expect(dates.map { ProviderText.date($0, language: .es) }
            == ["Hoy", "La semana pasada", "Lunes", "Junio de 2024", "Septiembre", "1 de septiembre de 2009", "3 de ene. de 2024"])
        #expect(ProviderText.date("Last week", language: .en) == "Last week")
        #expect(ProviderText.credit("Mastered At", language: .en) == "Mastered At")
    }
}
