# PLAN-038 - Toda la app sabe cuántos ítems hay y arma sólo lo que se mira

Rama `perf/listas-virtuales`, desde `eacab98` más los 42 archivos sin confirmar del rework que ya estaban en `SIDE B/`.
`git diff refs/sideb/base-listas` muestra sólo este trabajo. Nada está confirmado todavía.

## Pedido

Muchos ítems sin romper el rendimiento (objetivo 120 fps), lugares vacíos sin nombres mientras se pasa rápido, y sin
perder la cola real ni el shuffle real de una playlist de 1000 canciones o más. Se toma la utilidad de Spotify, no su
aspecto. Después el usuario pidió lo mismo para **toda** la interfaz, vertical y horizontal, de manera sistemática.

## La regla

| Estado | Cuándo | Qué se hace |
| --- | --- | --- |
| Rápido | más de 3.000 pt/s, hasta bajar de 2.000 | Sólo el lugar vacío. No se arma ni se pide nada, tampoco carátulas. Vale también para filas ya armadas. |
| Lento | cualquier otro desplazamiento | Lo que entre en 2 ms por cuadro, como dibujo sin controles. |
| Quieta | 80 ms sin moverse | Se completa lo que está a la vista: 4 ms por paso en Mac, 6 ms por cuadro en Windows. |

- La lista entera de una playlist se pide sólo al reproducir, mezclar, buscar u ordenar. Si no, la página de 100 a la vista.
- Un salto suelto (tecla, volver a una página) no es desplazar. Con el teclado, la fila que recibe el foco ya está armada.
- Un clic sobre un dibujo le llega a la pieza real.

## Cómo se aplica: un solo mecanismo por plataforma

Hay un detector global, una cola de armado y un freno de carátulas. Una lista nueva **no se registra**: usa una pieza.

| | Mac | Windows |
| --- | --- | --- |
| Mecanismo | `Views/Common/ScrollHydration.swift` | `lib/scroll/hydration.ts` |
| Tarjetas | `HydratedCollectionItem` | `<Hydrated>` o `MediaCard` |
| Filas de tabla | `ScrollHydration.shared.place(in:kind:)` y `RetainedRows` | `<Hydrated>` dentro de `VirtualStack` |
| SwiftUI | `HydratedContent` | - |
| Pieza cara de armar | `CardSketch`, o `isCardSketch` en SwiftUI | - |
| Lista liviana y corta | lista de excepciones con motivo | `content-visibility:auto` o excepción con motivo |

Una prueba en cada plataforma recorre el código y **falla si aparece una lista de canciones, tarjetas o carátulas que no
use la pieza**: `everyListUsesTheSharedLoadingRule` (Swift) y `hydration.test.mjs` (Windows).

En Mac se midió el costo real: una fila de SwiftUI cuesta varios milisegundos al armarla y también al volver a
engancharla. Por eso el lugar vacío vale para filas ya armadas y el acomodo cuenta dentro del tiempo del paso.

## Qué falló en la primera versión

`build-0300` se dio por buena con datos de prueba y sin cuenta. Con la cuenta real y la ventana maximizada se trababa, dejaba
Inicio a medio cargar y las playlists dejaban de cargar más abajo. Causas encontradas:

1. Al frenar, cada tarjeta visible recibía todos sus controles, y macOS los mantiene en cada cuadro (FIX-443).
2. Las filas y varias páginas no usaban el desplazamiento fluido de macOS (FIX-444, FIX-445, FIX-446).
3. Una página de playlist que se dejaba de mirar terminaba en silencio y nadie la volvía a pedir (FIX-441, FIX-442).
4. Las animaciones reacomodaban toda la página en cada cuadro (FIX-447).

Las reglas que salieron de ahí están en [GUIA-UI-FLUIDA.md](../GUIA-UI-FLUIDA.md).

## Hecho

- Núcleo: `innertube/src/paging.rs`, `playlist_rest` (hasta 6 páginas a la vez) y `playlist_page_at` (cualquier fila).
- Mac: playlists, cola, Inicio, Explorar, Biblioteca, barra lateral, Buscar, Artista, recomendaciones y creador de listas.
- Mac, cola: `playPlaylistPage` suena desde la página y completa hacia ambos lados.
- Mac, animaciones: panel Ahora suena, pantalla completa y barra lateral.
- Windows: playlists, cola, tarjetas de todas las páginas, Buscar, recomendaciones, catálogos y barra lateral.
- Windows, cola: con shuffle activado, al llegar el resto se mezcla con todo lo pendiente (`queue.rs`, `append_source`).

## Mediciones

Mac M1 Pro, app real con cuenta y ventana maximizada, gestos de trackpad simulados y cuadros mostrados según Instruments
(Hitches). «Antes» es la versión previa a FIX-444…447. Máximo posible: 120. Entre pasadas varía unos 5 puntos.

| Pantalla | Antes | Después | Build |
| --- | --- | --- | --- |
| Inicio, vertical, recién abierta | 120 | 120 | 0302 |
| Inicio, Speed Dial | 58–79 (filas de Inicio) | 120 | 0302 |
| Inicio, «Mixes for you» | 58–79 (filas de Inicio) | 120 | 0301 |
| Me gusta (1.937 canciones) | 120 | 119 | 0301 |
| Biblioteca › Todo | 61–63 | 120 | 0301 |
| Barra lateral | 68–86 | 120 | 0301 |
| Abrir y cerrar el panel | 83–96 | 75–94 | 0301 |
| Abrir y cerrar la pantalla completa | 83–114 | 78–107 | 0301 |

- **Las animaciones no ganaron fluidez con la cuenta real**, aunque en la copia sin cuenta sí (panel 79–84 → 75–112,
  pantalla completa 85–106 → 105–117). Arrancan sin las esperas fijas de antes, pero armar el contenido las frena 33 a 38 ms.
- **Corrección (2026-12-28):** la tabla cuenta cuadros mostrados, y ahí suma cualquier cosa que se mueva en pantalla. Contando
  los pasos de la app en las mismas trazas: Me gusta 116–119, Biblioteca 109–128 (66 en el gesto lento), barra lateral 111–120,
  **Inicio vertical 74–96 y sus filas 75** por segundo. En Inicio falta confirmar cuánto se nota.
- Abrir y cerrar la barra lateral con cuenta (`build-0303`): 38–55 pasos por segundo en Inicio y 23–49 en pantalla completa. Los
  115–120 que figuraban acá, medidos sin cuenta, eran cuadros mostrados.
- `build-0301` se trababa al repetir gestos sobre una misma fila; `build-0302` lo corrige (FIX-445).

## Pendiente

- Build y prueba en una PC con Windows: tipos y pruebas pasan en Mac, el rendimiento allá no se midió.
- Animaciones del panel y la pantalla completa: aligerar o armar antes su contenido.
- Barra lateral: que se muevan capas ya dibujadas en vez de cambiar el ancho de la columna en cada cuadro.
- Explorar se vio en negro varios segundos una vez, al abrirla desde Me gusta con un gesto en curso (`build-0302`). No se
  pudo repetir en cinco intentos con la copia sin cuenta.
- Las filas de la cola siguen con todos sus controles.
- El límite de pedidos de YouTube, sin probar. Biblioteca: YouTube no dice el total, así que crece a medida que se desplaza.
