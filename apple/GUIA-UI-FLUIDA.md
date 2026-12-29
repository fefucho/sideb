# Cómo hacer una pantalla que no se trabe

Para cualquier pantalla nueva de Side B en Mac. Cada regla sale de una medición de la app real; al final está cómo medir.
La versión de Windows tiene su propio resumen abajo.

## Lo esencial

A 120 fps cada cuadro dura **8,3 ms**. Lo que no entra en ese tiempo se ve como un salto.

1. **Saber cuántos hay, cargar sólo lo que se mira.** La lista mide lo que va a medir completa desde el principio.
2. **Una tarjeta quieta es un dibujo, no un conjunto de botones.** Los controles aparecen sólo en la que tiene el puntero.
3. **El desplazamiento lo hace macOS, no la app.** Si la app participa en cada cuadro, salta aunque esté libre.
4. **Una animación mueve una capa ya dibujada.** No vuelve a acomodar la página en cada cuadro.

## Qué usar

| Necesito | Usar | No usar |
| --- | --- | --- |
| Lista de canciones, corta o de miles | `NativeTrackTableView` | `List`, `LazyVStack` |
| Cuadrícula que puede crecer | `ExploreCatalogGridView`, `LibraryCollectionViewport` | `LazyVGrid` |
| Fila horizontal de tarjetas | `RailScrollView` con `NSCollectionView` | `ScrollView(.horizontal)` |
| Lista o cuadrícula de la barra lateral | `SidebarCollectionList` | `LazyVStack` |
| Página corta de SwiftUI (cabecera y unas filas) | `PageScroll` | `ScrollView` |
| Cuadrícula corta dentro de `PageScroll` | `TileGrid` | `LazyVGrid`: sus filas quedan encimadas |
| Tarjeta o fila | dibujo con `CardSketch` + pieza real al pasar el puntero | botones y menús en todas |
| Panel, hoja o pantalla que entra y sale | `SlidingSurface` | `.offset`/`.opacity` animados |
| Página que cambia de ancho por una animación | `HeldPageWidth` (página) / `WindowWideSurface` (lo que la tapa) | seguir el ancho en cada cuadro |

`ScrollView` de SwiftUI queda sólo para hojas y listas cortas anotadas, con motivo, en la lista de excepciones de
`FluidScrollTests`.

## Carga de los ítems

- **Rápido** (más de 3.000 pt/s): sólo el lugar vacío, sin nombre ni carátula. No se arma ni se pide nada.
- **Lento**: lo que entre en 2 ms por cuadro. **Quieta**: se completa lo que está a la vista.
- Los ítems pasan por `ScrollHydration` (`HydratedCollectionItem` en tarjetas, `place(in:kind:)` en tablas). No hay que
  registrar la lista en ningún lado.
- Una página que falla o llega con menos canciones **se vuelve a pedir o deja el hueco marcado**. Nunca termina en
  silencio: así era como las playlists dejaban de cargar más abajo.
- **La cola no depende de la vista.** Reproducir, mezclar, buscar u ordenar piden la lista entera. Una pantalla nunca le
  pasa a la cola «las filas que tengo cargadas».

## Desplazamiento

- Un área que redefine `scrollWheel` vuelve al modo viejo de macOS y salta. Si hace falta intervenir, hay que declarar
  `override class var isCompatibleWithResponsiveScrolling: Bool { true }` y decidir evento por evento, sin recordar nada. Los
  eventos que no se mueven (apoyar los dedos, soltar) van siempre a `super`: si falta el final, el área se traba.
- Si el documento no es una tabla o colección nativa, redefinir `prepareContent(in:)`. Sin eso cada paso espera a la app:
  es la diferencia entre 62 y 120 fps.
- AppKit **no** le pasa a la página el gesto vertical que empieza sobre una fila horizontal. `RailScrollView` ya lo hace.
- No sacarle la barra horizontal a una fila (`hasHorizontalScroller = false` en un `NSScrollView` común): AppKit ignora
  `scrollToItems`, y dejan de andar las flechas y VoiceOver. `RailScrollView` la conserva sin dibujarla.
- Para medir el alto de un contenido de SwiftUI, `onGeometryChange`. Con una `PreferenceKey` el valor llegaba en cero.

## Animaciones

- La página cambia de ancho **una vez por transición**, no en cada cuadro.
- Una vista chica que tiene que seguir un borde (la carátula y la barra lateral) lee la posición real de ese borde en cada cuadro (`SidebarReserveReader`). No la hagas llegar tarde ni con otra animación: se ve como un salto.
- Al achicar la página, usá `sideBTrailingOverlap` hasta que termine la animación. Si no, queda una franja vacía a la derecha.
- Al medir, contá los **pasos de la app** (`hitches-updates`), no los cuadros mostrados: si hay otra cosa animándose, siempre da 120.
- Mirá la animación **grabada cuadro por cuadro**, no sólo los fps: el salto de FIX-448 no se notaba en las mediciones.
- Lo grande se mueve con Core Animation sobre su capa: sigue a la velocidad de la pantalla aunque la app esté ocupada.
- Nada de esperas fijas antes de empezar. Lo que tapa y lo tapado no se desvanecen a la vez.
- Entrada 0,3 s y salida 0,18 s (`SlidingSurfaceTiming`). Respetar Reducir movimiento.

## Lo que no hay que romper

Clic, doble clic, menú contextual, teclado, foco, VoiceOver, arrastre, posición guardada al volver y dos copias de la misma
canción. Con VoiceOver o navegación completa por teclado, todas las tarjetas visibles tienen sus controles reales.

## Antes de darla por terminada

1. `swift test`: `everyListUsesTheSharedLoadingRule` y `noNewScrollAreaFallsBackToTheSlowPath` avisan si algo se salió.
2. Probar **la app de verdad, con una cuenta real y la ventana maximizada**. Los datos de prueba dieron «120 fps» en una
   versión que con la cuenta real se trababa.
3. Medir cuadros mostrados con Instruments (Hitches), con la app al frente. **Mirar que la página se haya movido**: una
   página quieta también da 120.
4. Recorrerla rápido hasta el final y volver: tiene que cargar todo lo que quede a la vista. Después, varios gestos
   seguidos en los dos sentidos **sobre la misma fila**: un solo gesto no muestra si se traba.
5. Una pantalla corta se mide yendo y viniendo. Si el gesto llega al borde, lo que queda es una imagen quieta.

## Windows

Mismas ideas con otras piezas: `<Hydrated>` y `VirtualStack` para los ítems, `lib/scroll/hydration.ts` para la carga,
`aheadPages.ts` para las páginas de playlists. Animar sólo `transform` y `opacity`. `scripts/hydration.test.mjs` avisa si
una lista no usa la pieza. **El rendimiento en una PC todavía no se midió.**
