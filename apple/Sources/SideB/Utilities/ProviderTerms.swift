import Foundation

/// Nombres que YouTube Music y Genius mandan en inglés, con su versión en español. La clave se compara ya normalizada
/// (minúsculas y espacios simples). Las claves no se pueden repetir: un literal de diccionario con duplicados aborta.
/// Equivale a `windows/src/lib/i18n/provider-terms.json`; en Mac una playlist se nombra «lista».
enum ProviderTerms {
    static let headings: [String: String] = [
        "song mixes": "Mixes de canciones", "listen together": "Para escuchar en compañía",
        "your daily discover": "Tu descubrimiento del día", "daily discover": "Descubrimiento del día",
        "featured playlists": "Listas destacadas", "featured playlists for you": "Listas destacadas para vos",
        "community playlists": "Listas de la comunidad", "releases for you": "Lanzamientos para vos",
        "new releases for you": "Lanzamientos para vos", "other versions": "Otras versiones",
        "fans might also like": "A sus fans también les gusta", "similar artists": "Artistas similares",
        "top songs": "Canciones más escuchadas", "popular songs": "Canciones populares", "popular": "Populares",
        "trending": "Tendencias", "trending songs for you": "Canciones en tendencia para vos",
        "trending community playlists": "Listas de la comunidad en tendencia",
        "music videos for you": "Videos musicales para vos", "new music videos": "Videos musicales nuevos",
        "music videos": "Videos musicales", "live performances": "Presentaciones en vivo",
        "live performances for you": "Presentaciones en vivo para vos", "covers and remixes": "Versiones y remixes",
        "long listens": "Para escuchar de corrido", "today's hits": "Éxitos de hoy", "today's biggest hits": "Los éxitos de hoy",
        "charts": "Rankings", "top music videos": "Videos más vistos", "top artists": "Artistas más escuchados",
        "moods & genres": "Momentos y géneros", "moods and genres": "Momentos y géneros", "moods & moments": "Momentos",
        "moods and moments": "Momentos", "for you": "Para vos", "genres": "Géneros",
        "new albums & singles": "Álbumes y sencillos nuevos", "albums & singles": "Álbumes y sencillos",
        "singles & eps": "Sencillos y EP", "singles and eps": "Sencillos y EP", "singles": "Sencillos", "albums": "Álbumes",
        "songs": "Canciones", "videos": "Videos", "artists": "Artistas", "playlists": "Listas", "podcasts": "Podcasts",
        "episodes": "Episodios", "latest episodes": "Últimos episodios", "profiles": "Perfiles", "featured on": "Aparece en",
        "about": "Información", "top result": "Mejor resultado", "more from this artist": "Más de este artista",
        "you might also like": "También te puede gustar", "more like this": "Más como esto", "today": "Hoy", "yesterday": "Ayer",
        "this week": "Esta semana", "last week": "La semana pasada", "this month": "Este mes", "last month": "El mes pasado",
        "this year": "Este año", "last year": "El año pasado", "older": "Antes"
    ]

    static let actions: [String: String] = [
        "shuffle": "Aleatorio", "mix": "Mix", "radio": "Radio", "play": "Reproducir", "all": "Todo", "library": "Biblioteca"
    ]

    static let moods: [String: String] = [
        "relax": "Relajación", "chill": "Tranquilo", "energize": "Energía", "energy boosters": "Para levantar",
        "feel good": "Buen ánimo", "commute": "En camino", "romance": "Romance", "party": "Fiesta", "sad": "Tristeza",
        "sleep": "Para dormir", "workout": "Entrenamiento", "focus": "Concentración", "gaming": "Para jugar",
        "african": "Africana", "arabic": "Árabe", "blues": "Blues", "bollywood & indian": "Bollywood e India",
        "brazilian": "Brasileña", "christian & gospel": "Cristiana y góspel", "classical": "Clásica",
        "country & americana": "Country y americana", "cumbia": "Cumbia", "dance & electronic": "Dance y electrónica",
        "dance & electronica": "Dance y electrónica", "decades": "Décadas", "family": "Familia",
        "folk & acoustic": "Folk y acústica", "hip-hop": "Hip-hop", "indian": "India",
        "indie & alternative": "Indie y alternativa", "indonesian": "Indonesia", "korean": "Coreana", "latin": "Latina",
        "r&b & soul": "R&B y soul", "r&b and soul": "R&B y soul", "reggae & caribbean": "Reggae y caribeña",
        "regional mexican": "Regional mexicana", "seasonal": "De temporada",
        "soundtracks & musicals": "Bandas sonoras y musicales", "thai": "Tailandesa", "turkish": "Turca",
        "vietnamese": "Vietnamita"
    ]

    static let kinds: [String: String] = [
        "album": "Álbum", "single": "Sencillo", "ep": "EP", "song": "Canción", "video": "Video", "artist": "Artista",
        "playlist": "Lista", "auto playlist": "Lista automática", "podcast": "Podcast", "episode": "Episodio",
        "profile": "Perfil", "station": "Estación", "no views": "Sin vistas", "public": "Pública", "private": "Privada",
        "unlisted": "No listada"
    ]

    static let days: [String: String] = [
        "monday": "lunes", "tuesday": "martes", "wednesday": "miércoles", "thursday": "jueves", "friday": "viernes",
        "saturday": "sábado", "sunday": "domingo"
    ]

    static let months: [String: String] = [
        "january": "enero", "february": "febrero", "march": "marzo", "april": "abril", "may": "mayo", "june": "junio",
        "july": "julio", "august": "agosto", "september": "septiembre", "october": "octubre", "november": "noviembre",
        "december": "diciembre"
    ]

    static let monthAbbreviations: [String: String] = [
        "jan": "ene", "feb": "feb", "mar": "mar", "apr": "abr", "jun": "jun", "jul": "jul", "aug": "ago", "sep": "sep",
        "oct": "oct", "nov": "nov", "dec": "dic"
    ]

    static let credits: [String: String] = [
        "mastered at": "Masterizada en", "mixed at": "Mezclada en", "recorded at": "Grabada en", "engineered at": "Grabada en",
        "published by": "Editorial", "publisher": "Editorial", "distributor": "Distribuidora",
        "distributed by": "Distribuida por", "manufactured by": "Fabricada por", "marketed by": "Comercializada por",
        "label": "Sello", "copyright ©": "Copyright ©", "phonographic copyright ℗": "Derechos fonográficos ℗",
        "licensed to": "Licenciada a", "featuring": "Con", "featured artists": "Artistas invitados", "producer": "Producción",
        "producers": "Producción", "co-producer": "Coproducción", "additional production": "Producción adicional",
        "additional producer": "Producción adicional", "executive producer": "Producción ejecutiva",
        "vocal producer": "Producción vocal", "vocal producers": "Producción vocal", "writers": "Composición",
        "songwriter": "Composición", "composer": "Composición", "lyricist": "Letra", "arranger": "Arreglos",
        "strings arranger": "Arreglos de cuerdas", "vocal arranger": "Arreglos vocales", "engineer": "Ingeniería",
        "recording engineer": "Ingeniería de grabación", "vocal engineer": "Ingeniería de voces", "mixing engineer": "Mezcla",
        "mix engineer": "Mezcla", "mixer": "Mezcla", "mastering engineer": "Masterización", "mastering": "Masterización",
        "mixing": "Mezcla", "immersive mixing engineer": "Mezcla inmersiva", "assistant engineer": "Asistencia de ingeniería",
        "assistant engineers": "Asistencia de ingeniería", "assistant recording engineer": "Asistencia de grabación",
        "assistant mixing engineer": "Asistencia de mezcla", "assistant mixing engineers": "Asistencia de mezcla",
        "assistant mastering engineer": "Asistencia de masterización", "programmer": "Programación",
        "drum programmer": "Programación de batería", "vocals": "Voces", "lead vocals": "Voz principal",
        "background vocals": "Coros", "backing vocals": "Coros", "additional vocals": "Voces adicionales",
        "additional background vocals": "Coros adicionales", "choir": "Coro", "spoken word": "Recitado", "guitar": "Guitarra",
        "guitars": "Guitarras", "acoustic guitar": "Guitarra acústica", "electric guitar": "Guitarra eléctrica",
        "lead guitar": "Guitarra solista", "rhythm guitar": "Guitarra rítmica", "bass": "Bajo", "bass guitar": "Bajo",
        "drums": "Batería", "percussion": "Percusión", "tambourine": "Pandereta", "piano": "Piano", "keyboards": "Teclados",
        "keyboard": "Teclado", "synthesizer": "Sintetizador", "organ": "Órgano", "strings": "Cuerdas", "violin": "Violín",
        "viola": "Viola", "cello": "Chelo", "trumpet": "Trompeta", "trombone": "Trombón", "saxophone": "Saxofón",
        "horns": "Vientos", "flute": "Flauta", "harmonica": "Armónica", "horn arranger": "Arreglos de vientos",
        "conductor": "Dirección", "a&r": "A&R", "samples": "Samples", "video director": "Dirección del video",
        "video producer": "Producción del video", "video director of photography": "Fotografía del video",
        "video editor": "Edición del video", "art direction": "Dirección de arte", "artwork": "Arte de tapa",
        "cover art": "Arte de tapa", "photography": "Fotografía", "release date": "Fecha de lanzamiento"
    ]
}
