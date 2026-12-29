# PLAN-037 — Llevar a Mac los cambios reales del rework de Windows

- Fecha: 2026-12-28 (America/Montevideo).
- Estado: **código escrito, compila y pasa las pruebas en el CI de macOS** ([macOS CI 52282349425](https://github.com/fefucho/sideb/actions/runs/52282349425), `e45e9a5`, 2026-12-28). Se escribió desde Windows, sin ver la app en una Mac. La casilla marcada no incluye revisión visual.
- Pedido del usuario: «fijate q hay que pasar a macos que son los cambios reales y no arreglos de widnwos y hacelos tambien».
- Origen: FIX-376…FIX-426 y PAR-071…PAR-077. Registro: [FIX-427](../../FIXES.md#fix-427) (A, B, C, K, L), [FIX-428](../../FIXES.md#fix-428) (D, E, F), [FIX-429](../../FIXES.md#fix-429) (G), [FIX-430](../../FIXES.md#fix-430) (H, I, M).
- Alcance: `apple/`. Sin cambios de `core/`; Windows sólo recibe regenerado el catálogo de textos compartidos.

## Entra: comportamiento o contenido que en Mac faltaba

- [x] A. Textos y créditos del proveedor en el idioma de la app (FIX-379, FIX-405).
- [x] B. Búsqueda: sin «Mejor resultado» cuando nada coincide, sin filas de título invisible, filtro sin nombre como «Todo», acciones traducidas (FIX-391, FIX-392, FIX-416).
- [x] C. Biblioteca: salida cuando la búsqueda no encuentra nada y orden de los fijados en el menú (FIX-382).
- [x] D. «Ver todo» de un artista ordenado por año (FIX-388).
- [x] E. Creador de playlists con vista previa y canciones (FIX-389).
- [x] F. Datos de playlist y álbum en un renglón, con la cantidad dicha una vez y «5 de 96» al filtrar (FIX-386).
- [x] G. Configuración: privacidad que nombra los servicios, confirmar antes de desinstalar, restablecer la apariencia de Letras aparte de las fuentes, nombres del Feed (FIX-408…FIX-411).
- [x] H. Duración y salto antes de cargar el audio (FIX-400, FIX-417).
- [x] I. Letra que se adapta al panel y línea cantada más arriba (FIX-404).
- [ ] J. La ventana recuerda tamaño y lugar (FIX-380): **sin cambios**. SwiftUI guarda el marco de la ventana por su cuenta y nada en el código lo desactiva; hay que comprobarlo en una Mac antes de agregar otro mecanismo que compita con ese.
- [x] K. Barra lateral en cuadrícula: sólo la cantidad (FIX-394).
- [x] L. Explorar sin las dos tarjetas que repiten pestañas (FIX-383).
- [x] M. Título que no entra: se mueve una sola vez por canción (FIX-399).

## Correcciones después de probar `build-0246`

El usuario abrió la primera build en Mac y mandó seis capturas. Todas las correcciones tienen pruebas y se vieron en `build-0247`; lo que falta mirar está en los límites de cada FIX.

- [x] N. Categorías de Biblioteca alineadas con la página ([FIX-431](../../FIXES.md#fix-431)).
- [x] O. Botones de lista y álbum al lado de la carátula ([FIX-432](../../FIXES.md#fix-432)). Completa F, que sólo había llevado los datos.
- [x] P. El contenido pasa por detrás del reproductor lateral ([FIX-433](../../FIXES.md#fix-433)).
- [x] Q. Números de canción sin «…» ([FIX-434](../../FIXES.md#fix-434)).
- [x] R. Configuración sólida sobre toda la ventana ([FIX-435](../../FIXES.md#fix-435)).
- [x] S. La lista lateral se desvanece contra sus pestañas ([FIX-436](../../FIXES.md#fix-436)).

## No entra

- **Ya estaba en Mac:** ancho ajustable del panel lateral, próximas canciones, agregar a la cola al final de la fila en Relacionado, fin de un Jam (devuelve la cola propia), menús nativos, buscador de Configuración con las filas que coinciden.
- **Propio de Windows:** Liquid Glass y animaciones (en Mac son del sistema), acrílico, barras de scroll, velo de los botones de la ventana, navegación de arriba, menú de cuenta, escala de interfaz, medidas de cada página, tabla de canciones, plegado de la barra lateral.
- **A decidir:** mosaico de Inicio de dos o tres filas según el alto (FIX-384). En Mac el alto está fijo en carriles nativos y pruebas; conviene hacerlo con la app a la vista.

## Verificación

- Hecho en Windows: sintaxis con tree-sitter, catálogos con `sync-localizations.mjs --portable --check` (1.225 claves) y lectura del diff contrastando las API usadas con el código existente. Nada de esto detecta errores de tipos.
- Escritas y aprobadas en el CI de macOS: `ProviderTextTests`, `SearchRelevanceTests`, `CollectionDetailTests`, y casos en `QuickSearchPresentationTests`, `SettingsModalTests`, `LyricSeekPlaybackTests`, `LyricsScrollCoordinatorTests` y `PlayerBarTitleMotionTests`.
- **CI de macOS:** `build_xcframework.sh` y `swift test --package-path apple --no-parallel` aprobados en [macOS CI 52282349425](https://github.com/fefucho/sideb/actions/runs/52282349425).
- **Pendiente en Mac:** build numerada y revisión visual y de audio. Nada de esto se da por hecho.
- **`build-0246` (`eacab98`, 2026-12-28):** compiló y abrió; el usuario encontró los puntos N a S.
- **`build-0247`:** N a S revisados en pantalla. Aparecieron dos detalles, corregidos para `build-0248`: la cabecera de Biblioteca corrida durante la primera carga (FIX-431) y las filas de un álbum entrando debajo del panel (FIX-433).
- **`build-0248`:** cabecera de Biblioteca comprobada. Apareció un error anterior, tarjetas viejas encimadas al abrir el panel, corregido para `build-0249` ([FIX-437](../../FIXES.md#fix-437)).
- **`build-0249`:** `compiled`, fuentes estables, firma verificada, 382 pruebas XCTest y 822 de Swift Testing sin fallos. Falta ver en pantalla FIX-437 y el margen de las filas de un álbum.
