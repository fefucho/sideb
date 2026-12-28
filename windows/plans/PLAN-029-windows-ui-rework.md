# PLAN-029 — Revisión y arreglo de la interfaz de Windows

- Fecha: 2026-12-27 (America/Montevideo).
- Estado: **primera y segunda vuelta implementadas y compiladas (`build-0009`), pendiente de aceptación del usuario en la app instalada**. Revisión del usuario: 2026-12-27. Registro: [FIX-376](../../FIXES.md#fix-376) a [FIX-417](../../FIXES.md#fix-417).
- Objetivo: corregir cortes, desfases y estilos desparejos de la interfaz Windows en todos los tamaños de ventana, sin cambiar funciones.
- Alcance: `windows/src/` (componentes, estilos, textos) y `windows/src-tauri/` (tamaño/posición de ventana, liberación de cola heredada de Jam y seek restaurado). Sin cambios de `core/` ni de Apple.
- Referencias: [PLAN-025](PLAN-025-windows-visual-redesign.md), [PLAN-020](PLAN-020-horizontal-scroll-controls.md), [AUDIT-002](AUDIT-002-ui-parity.md); FIX-132, FIX-168, FIX-174, FIX-180, FIX-218, FIX-251, FIX-261, FIX-315, FIX-341, FIX-363, FIX-367, FIX-369.
- Después de este plan: Liquid Glass, retomado por el usuario el 2026-12-27 en [PLAN-030](PLAN-030-liquid-glass.md).

## Método

App instalada 1.6.0 con cuenta real, a 960×640, 1100×720, 1440×900 y maximizada (2048×1152 px CSS, escala 125 %), más un barrido de 960 a 1600 px y capturas con el mouse encima. 492 capturas, sin reproducir ni modificar la cuenta. El informe con recortes, causas, propuestas y bocetos está en `windows/.cache/ui-audit/INFORME.html`: contiene datos de la cuenta, por eso queda fuera de Git.

No se vio: reproducción en curso, estados sin sesión, sin red, de error o de carga, Jam activo, diálogo de actualización, otras escalas de pantalla ni teclado (salvo una captura de foco).

## Causa principal comprobada

El desenfoque de las superficies de vidrio no funciona en la app: `getComputedStyle` devuelve `none` en la barra, los botones y la barra lateral. El código escribe `backdrop-filter` y `-webkit-backdrop-filter`; lightningcss 1.33 (minificador de Vite 8) conserva sólo la segunda, que Edge 159 no reconoce. Reproducido con ese minificador; sin la línea `-webkit-` conserva la estándar.

## Pasos

- [x] Revisión del usuario: 124 puntos para arreglar, dos para dejar así y seis sin marcar.
- [x] Etapa 1, piezas comunes: cabecera, títulos de sección, flechas, tarjetas, diálogos, barras de scroll, velo de arriba e idioma.
- [x] Etapa 2, páginas: Biblioteca, Explorar, Inicio, Historial, playlist, álbum, artista y creador de playlists.
- [x] Etapa 3, búsqueda, barra lateral, navegación y menús.
- [x] Etapa 4, reproductor lateral, barra de reproducción y pantalla completa.
- [x] Etapa 5, Configuración.
- [x] Etapa 6, tamaño y lugar de la ventana.
- [x] Mismo recorrido de capturas sobre un banco con respuestas grabadas, en los cuatro tamaños.
- [x] Segunda vuelta (16 puntos aprobados tras revisar `SIN-MARCAR.html`): `GEN-01`, `NAV-06`, `CON-07`, `CON-08`, `CON-09`, `CON-11`, `CON-15`, `CON-16`, `BIB-02`, `INI-03`, `BUS-12`, `FUL-03`, `FUL-05`, `LAT-07`, `LAT-12` y `BAR-04`, más revisión visual completa (`ronda2`) y build local `build-0009`.
- [ ] Aceptación del usuario en la app, pantalla por pantalla.

## Decisiones del usuario

- GEN-03: el degradado de arriba, más suave que en el boceto.
- GEN-06: el lugar de las flechas se elige en Configuración › Apariencia. De inicio van en la línea del título.
- GEN-14: además de unificar el nombre, rediseñar el creador de playlists.
- PLA-01: los botones van siempre al lado de la portada, nunca en una fila de abajo.
- FUL-01: en Relacionado, un botón para agregar a la cola en lugar de «…». El menú completo sigue con clic derecho.
- LAT-07: además de la cola, mostrar los recomendados.
- ART-04: la discografía se ordena por año, con subtítulos por año.
- FUL-08: queda como está.
- FUL-07: queda como está por ahora; **quizás** se retome más adelante (la pantalla completa repite lo que muestra la barra).
- **Segunda vuelta (2026-12-27):** aprobar los 16 puntos pendientes/parciales y dejar **`CON-13` (página de Artista)** para un rediseño dedicado más adelante (manteniendo funciones, con imágenes más grandes y sin depender tanto del color de fondo).

## Sin marcar en la revisión

- GEN-02 se hizo igual: el pedido inicial decía que no quería barras horizontales en ningún lado.
- PLA-13 se hizo como parte de PLA-01.
- PLA-12 y PLA-14 quedaron resueltos con otros arreglos: el buscador de la playlist es una cápsula con lupa, y con los botones en una sola fila la ventana mínima muestra cuatro canciones y media.
- GEN-01 (desenfoque recuperado sin `-webkit-backdrop-filter` y barra con más cuerpo) y NAV-06 (mismo orden `Inicio · Biblioteca · Explorar` y nombres visibles) resueltos en la segunda vuelta ([FIX-414](../../FIXES.md#fix-414), [FIX-415](../../FIXES.md#fix-415)).

## Quedó parcial en la primera vuelta — cerrado en la segunda

- BIB-02: resuelto ([FIX-415](../../FIXES.md#fix-415)). Con umbral `tight < 710 px`, cuadrícula/lista pasa al menú de orden y las cinco pestañas entran enteras también en `S` y `M` con el panel lateral abierto.
- INI-03: resuelto ([FIX-416](../../FIXES.md#fix-416)). Colecciones destacadas de 1–3 tarjetas pasan a formato horizontal acotado (`<= 656 px`) y 1–2 colecciones se emparejan junto al primer estante corto en `L`/`XL`.
- BUS-12: resuelto ([FIX-416](../../FIXES.md#fix-416)). `relevance.ts` degrada «Mejor resultado» irrelevante en página y buscador rápido antes de agrupar por categorías y muestra un aviso claro.
- FUL-03: resuelto ([FIX-417](../../FIXES.md#fix-417)). Relacionado muestra tres columnas en `XL`, con botones flotando sobre el final desvanecido de columnas angostas y flechas en el encabezado.
- FUL-05: resuelto ([FIX-417](../../FIXES.md#fix-417)). `QueueStateDto::release_jam()` pasa la cola heredada de Jam a `manual` al salir (`jam_leave`) y al restaurar tras reiniciar, reactivando `can_automix_queue` y el prefetch de radio.
- LAT-07: resuelto ([FIX-417](../../FIXES.md#fix-417)). En ventanas bajas (`S`/`M`) se muestra la próxima canción en una línea («Sigue: …») sobre Recomendaciones.
- LAT-12: resuelto ([FIX-417](../../FIXES.md#fix-417)). La máscara lateral de `HorizontalNavigation` desvanece por completo el filtro antes de la flecha (`46 px`).
- BAR-04: resuelto ([FIX-417](../../FIXES.md#fix-417)). La duración sale de la cola al abrir y el progreso permite hacer seek desde el inicio (cargando la pista en pausa en ese punto).

## Segunda mirada: la app como conjunto (16)

Terminó después de la revisión del usuario y se presentó el 2026-12-27 en `windows/.cache/ui-rework/SIN-MARCAR.html`, junto con los seis sin marcar. Todos los puntos aprobados se cerraron en la segunda vuelta ([FIX-414](../../FIXES.md#fix-414) a [FIX-417](../../FIXES.md#fix-417)); sólo **`CON-13`** queda pospuesto a pedido del usuario para un rediseño completo posterior de Artista.

| ID | Tipo | Gravedad | Hallazgo | Estado |
|---|---|---|---|---|
| CON-01 | error | alta | Barras de scroll horizontales clásicas en Biblioteca, Explorar, Álbum, Artista y Búsqueda mientras Inicio ya las oculta | hecho |
| CON-02 | error | alta | El botón «…» de Relacionado se encima al «▶» sobre la tapa de 44 px, al revés de las filas compactas de Inicio | hecho |
| CON-03 | error | alta | En el Buscador rápido las filas de artista salen corridas 10 px a la izquierda, más altas, con otro hover y avatar cuadrado | hecho |
| CON-04 | error | alta | Barras de acciones y filtros desfasadas, con botones de distinta altura y saltos de fila entre Biblioteca, Explorar, Playlist y Álbum | hecho |
| CON-05 | error | alta | Navegación superior inconsistente: < > invaden el reproductor lateral, TopNav invierte Explorar/Biblioteca y Configuración deja 40 px sin velo | hecho ([FIX-415](../../FIXES.md#fix-415)) |
| CON-06 | error | alta | En playlists propias el corazón se pega a 1 px de la duración y la Cola recorta títulos sin elipsis dejando 100 px vacíos | hecho |
| CON-07 | error | alta | Búsqueda muestra un chip vacío al filtrar, mezcla inglés/español en botones principales y achica el botón «…» a 32 px frente a 40 px | hecho ([FIX-416](../../FIXES.md#fix-416)) |
| CON-08 | error | media | Seis esquemas distintos de fila de canción y corazón en distinto color y orden según la pantalla | hecho ([FIX-417](../../FIXES.md#fix-417)) |
| CON-09 | error | media | Barra inferior, panel lateral y pantalla completa discrepan en acciones, orden de pestañas y color rojo del volumen lateral | hecho ([FIX-417](../../FIXES.md#fix-417)) |
| CON-10 | error | media | En Biblioteca vista lista, el botón Fijar flota afuera del hover y deja huecos verticales de 36 px entre ítems | hecho |
| CON-11 | mejora | media | Cuatro formatos distintos de «Ver todo», cinco estilos de buscador y tres de selector desplegable entre pantallas | hecho ([FIX-415](../../FIXES.md#fix-415)) |
| CON-12 | mejora | media | Las tarjetas de medios invierten las esquinas de ▶ y … entre secciones e incluso dentro de Inicio | hecho |
| CON-13 | error | media | Márgenes izquierdos, divisores, cabeceras de detalle y tamaños H1/H2 cambian entre pantallas y dentro de la misma vista | pospuesto: rediseño futuro de Artista (imágenes más grandes, sin depender del color de fondo) |
| CON-14 | mejora | media | En ventanas XL (2560×1440), Biblioteca corta los carriles en 6 tarjetas dejando 727 px vacíos y las tablas estiran 1300 px la lectura | hecho |
| CON-15 | mejora | baja | Menús, modales e indicadores de selección hablan idiomas visuales distintos y Configuración no es accesible fuera de Inicio | hecho ([FIX-415](../../FIXES.md#fix-415)) |
| CON-16 | mejora | baja | Vocabulario propio incoherente («Playlists» vs «Lista de reproducción») y encabezados/metadatos en inglés sin traducir | hecho ([FIX-415](../../FIXES.md#fix-415)) |

## Hallazgos (132)

### En toda la app

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| GEN-01 | error | alta | El vidrio perdió el desenfoque en toda la app |
| GEN-02 | error | alta | Hay barras de scroll horizontales en Explorar, Biblioteca, artista, álbum y resultados de búsqueda |
| GEN-03 | error | alta | Al bajar, el contenido se encima con minimizar, maximizar y cerrar |
| GEN-04 | error | media | Los títulos se cortan a mitad de letra o pierden el «feat.» aunque haya lugar |
| GEN-05 | error | media | La app mezcla inglés y español en casi todas las pantallas |
| GEN-06 | error | media | Las flechas de las filas tapan contenido y chocan con el botón redondo del reproductor |
| GEN-07 | error | media | Los artistas de una tarjeta se recortan uno por uno y no se entiende quién es: "La D... , La Filarmónica de ..." |
| GEN-08 | error | media | Al pasar el mouse, ▶ y «…» cambian de lugar, tamaño y color según la tarjeta |
| GEN-09 | error | media | El corazón apagado parece un «Me gusta» ya puesto |
| GEN-10 | error | media | Los artistas son redondos en unas pantallas y cuadrados en otras |
| GEN-11 | error | media | Siguen las barras de scroll verticales viejas en el buscador, la cola, Genius, Información, Relacionado y Configuración |
| GEN-12 | mejora | media | En pantalla grande el nombre del álbum se corta con mil píxeles vacíos al lado |
| GEN-13 | mejora | media | La app no recuerda el tamaño ni el lugar de la ventana |
| GEN-14 | error | baja | Lo mismo se llama «playlist», «lista» y «lista de reproducción» |
| GEN-15 | error | baja | Sobra un espacio antes del paréntesis: «(feat. Alicia Keys )» |
| GEN-16 | mejora | baja | Cada página arma su cabecera con medidas distintas |

### Biblioteca

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| BIB-01 | error | alta | Los controles de la cabecera de Biblioteca tienen tres alturas y no están en línea |
| BIB-02 | error | alta | Las pestañas de Biblioteca se cortan en toda ventana de menos de unos 1343 px |
| BIB-03 | error | alta | La pestaña elegida queda escondida: en S no se sabe si estás en Álbumes o en Artistas |
| BIB-04 | mejora | alta | Orden propuesto para la cabecera de Biblioteca, en ventana chica y en ventana grande |
| BIB-05 | error | media | «Nueva lista de reproducción» usa un texto largo teniendo ya uno corto, el que usa la Mac |
| BIB-06 | error | media | La vista de lista está casi vacía: filas de 92 px con 36 px muertos cada una |
| BIB-07 | error | media | La chinche aparece suelta debajo de la tarjeta, fuera de lo que estás señalando |
| BIB-08 | error | media | En las cuadrículas de Biblioteca quedan unos 85 px vacíos entre una fila y la siguiente |
| BIB-09 | mejora | media | En pantallas anchas los estantes de «Todo» muestran seis tarjetas y dejan un cuarto vacío |
| BIB-10 | error | baja | El subtítulo dice «Made for, …», con una coma de más |
| BIB-11 | mejora | baja | Buscar algo que no existe responde con lenguaje técnico y sin salida |

### Explorar

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| EXP-01 | error | alta | En la ventana mínima, la pestaña "Momentos" de Explorar queda cortada y tapada por la flecha, incluso cuando es la elegida |
| EXP-02 | mejora | media | Lanzamientos y Rankings aparecen repetidos en Explorar: pestaña, tarjeta gigante y "Ver todo" |

### Playlist y álbum

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| PLA-01 | error | alta | La fila de botones cambia de forma hasta cuatro veces al achicar la ventana |
| PLA-02 | error | alta | Ordenar queda 20 px más arriba que Reproducir y Buscar 24 px más abajo |
| PLA-03 | error | alta | La descripción se abre por debajo de la barra lateral y del reproductor |
| PLA-04 | error | alta | El corazón se pega a la duración en las playlists propias |
| PLA-05 | error | alta | Tus Me Gusta muestra un botón Guardar que no hace nada |
| PLA-06 | error | media | Filtrar corre las columnas 48 px |
| PLA-07 | error | media | Datos en inglés y contados dos veces en la cabecera |
| PLA-08 | error | media | Títulos de columna corridos respecto de su columna |
| PLA-09 | error | media | "más" aparece cuando no hace falta y falta cuando sí |
| PLA-10 | error | media | Ordenar está dos veces y significa dos cosas distintas |
| PLA-11 | mejora | media | En la playlist propia hay cinco botones por fila y un hueco vacío de 136 px |
| PLA-12 | mejora | media | Buscar canciones parece texto suelto, no un buscador |
| PLA-13 | mejora | media | Guardar compite con Reproducir y cambia de ancho al tocarlo |
| PLA-14 | mejora | media | En la ventana mínima se ven apenas dos canciones |
| PLA-15 | mejora | media | En álbum no se puede dar Me gusta desde la fila |
| PLA-16 | error | baja | El corrector subraya en rojo lo que se busca |
| PLA-17 | error | baja | Hueco raro entre la duración y el corazón en una playlist generada |
| PLA-18 | mejora | baja | Los diálogos usan botones más chicos que el resto de la app |
| PLA-19 | mejora | baja | La columna de reproducciones no dice qué es |

### Buscador y resultados

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| BUS-01 | error | alta | Buscador rápido: las filas de artistas y álbumes están corridas 8 px a la izquierda y miden distinto que las de canciones |
| BUS-02 | error | alta | Aparece una pastilla vacía al principio de los filtros cuando hay uno elegido |
| BUS-03 | error | media | En las listas filtradas las canciones arrancan 10 px más adentro que el título y que los álbumes y artistas |
| BUS-04 | error | media | El «×» de borrar un reciente caería encima de la duración en las canciones |
| BUS-05 | mejora | media | En ventana chica, el encabezado de Búsqueda y el reproductor dejan la mitad del alto para los resultados |
| BUS-06 | mejora | media | La tarjeta principal de resultados no dice «Mejor resultado» y deja un hueco enorme en pantallas grandes |
| BUS-07 | error | baja | Las búsquedas de texto tienen el ícono mínimo y no se alinean con las canciones |
| BUS-08 | error | baja | «Borrar» de Recientes casi no se distingue sobre el fondo oscuro |
| BUS-09 | mejora | baja | Con la navegación superior, el buscador mide 298 px, corta su texto de ayuda y no coincide con el panel que abre |
| BUS-10 | mejora | baja | Moverse con flechas en el buscador rápido no resaltaría la fila completa |
| BUS-11 | mejora | baja | Los álbumes y artistas filtrados ocupan una sola columna y dejan vacía la pantalla grande |
| BUS-12 | mejora | baja | Una búsqueda sin sentido igual muestra «Mejor resultado» y filas sin título |

### Pantalla completa

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| FUL-01 | error | alta | En Relacionado, ▶ y … quedan encimados en la tapa de 44 px |
| FUL-02 | error | alta | La cola corta casi todos los títulos y deja un hueco vacío al lado |
| FUL-03 | error | alta | En Relacionado, las flechas tapan canciones y la columna de al lado asoma cortada |
| FUL-04 | error | media | Las filas de Relacionado empiezan 52 px más adentro que su título |
| FUL-05 | error | media | La cola dice "Spotify Jam" aunque no haya ningún Jam activo |
| FUL-06 | mejora | media | En S, la pantalla completa le deja a la portada 243 px y al panel 340, por la barra lateral abierta |
| FUL-07 | mejora | media | La pantalla completa repite la barra: dos veces canción y corazón, dos accesos a letras y dos formas de cerrar |
| FUL-08 | mejora | media | La cola pone «Ahora suena» arriba de canciones que ya sonaron y de las que vienen |
| FUL-09 | error | baja | El botón de opciones de las letras cambia de forma y de lugar entre Letras y Genius |
| FUL-10 | mejora | baja | En S y M las pestañas de la pantalla completa quedan en tres íconos sin nombre |
| FUL-11 | mejora | baja | Las listas de la pantalla completa se cortan de golpe a mitad de fila antes de la barra |
| FUL-12 | mejora | baja | El encabezado "Recomendaciones" repite la pestaña y empuja la lista hacia abajo |

### Reproductor lateral

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| LAT-01 | error | alta | El reproductor lateral tapa casi la mitad de la página en la ventana de arranque |
| LAT-02 | error | alta | La letra sincronizada no entra en ventanas chicas |
| LAT-03 | error | alta | Con el panel abierto, la tabla de la playlist aplasta el nombre de la canción |
| LAT-04 | error | media | Los controles saltan hasta 440 px al pasar de Ahora suena a Letras o Cola |
| LAT-05 | error | media | En la ventana mínima el título se angosta con la portada y queda en unos 150 px |
| LAT-06 | error | media | El título en movimiento muestra letras partidas en los dos bordes y sigue en pausa |
| LAT-07 | mejora | media | En pantalla grande queda un vacío de unos 350 px debajo de "A continuación" |
| LAT-08 | mejora | media | Las flechas Atrás y Adelante de la página quedan arriba del reproductor |
| LAT-09 | mejora | media | Nada avisa que debajo de la portada hay recomendaciones |
| LAT-10 | mejora | media | El panel mide siempre 380 px: 40 % de la ventana mínima y 19 % de la maximizada |
| LAT-11 | error | baja | Los márgenes y las distancias cambian de una pestaña a otra del panel |
| LAT-12 | error | baja | Con el panel abierto, Inicio corta el saludo y las flechas tapan los filtros |

### Barra de reproducción

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| BAR-01 | error | alta | En la ventana mínima, al título de la barra le quedan 35 px: se lee «Empir» y el artista es «J» |
| BAR-02 | error | media | Al abrir el volumen quedan tapadas las letras, Genius y Conexiones, y en S y M también "…" |
| BAR-03 | error | baja | El panel de Conexiones pisa el borde de la barra y tapa el progreso |
| BAR-04 | mejora | baja | Con la canción en pausa al abrir la app no se sabe cuánto dura ni se puede mover |
| BAR-05 | mejora | baja | Los botones de la barra tienen distinto tono, tamaño y separación según el grupo |

### Inicio e Historial

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| INI-01 | error | alta | La tercera fila de "Acceso rápido" queda detrás de la barra de reproducción al abrir la app |
| INI-02 | error | media | En las tarjetas de álbum la duración se parte en dos renglones ("• 1 / h") y "Álbum" se repite |
| INI-03 | mejora | media | En pantalla grande quedan huecos enormes: filas con una a tres tarjetas y páginas casi vacías |
| INI-04 | error | baja | Las tarjetas de "Song mixes" arrancan 16 px a la derecha de su título |
| INI-05 | mejora | baja | El espacio entre secciones de Inicio es desparejo: unos 80–95 px después de tarjetas y 45 después de filas chicas |

### Artista

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| ART-01 | error | media | En la ficha de artista a 960 px el botón «…» se cae solo a otra fila |
| ART-02 | error | media | «Canciones principales» está metida para adentro y la línea divisoria no llega a los márgenes |
| ART-03 | mejora | media | Las canciones principales muestran una raya en vez de la duración, y nada más |
| ART-04 | mejora | baja | La página «Ver todo» no dice de qué artista es |
| ART-05 | mejora | baja | Las tarjetas de estante miden 180 px en Biblioteca y 144 en artista |
| ART-06 | mejora | baja | «más» flota separado de la biografía y los botones quedan pegados al texto |

### Barra lateral izquierda, navegación y menús

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| NAV-01 | error | alta | Con la lateral oculta, los botones de arriba quedan encima del título y de las tapas y se pierden |
| NAV-02 | error | media | La lateral muestra muy pocas listas y suma una barra con flechitas |
| NAV-03 | error | media | Los menús «…» se abren encima de su propio botón |
| NAV-04 | error | baja | El menú de cuenta mezcla tamaños de letra y separaciones |
| NAV-05 | mejora | baja | En la lateral en cuadrícula se corta justo la cantidad de canciones |
| NAV-06 | mejora | baja | Los destinos cambian de orden al ocultar la lateral y quedan sólo como íconos |

### Configuración

| ID | Tipo | Gravedad | Hallazgo |
|---|---|---|---|
| CFG-01 | error | alta | Al desplazar, el título y las filas quedan cortados al ras del borde de arriba |
| CFG-02 | error | alta | Las fuentes de letras están en "Proveedores visuales" y no en "Letras" |
| CFG-03 | error | alta | Boidu se prende y apaga en dos lugares, y uno puede dejar de tener efecto |
| CFG-04 | error | alta | La barra lateral de la app asoma cortada por encima del fondo oscurecido |
| CFG-05 | mejora | alta | Feed de Inicio tiene dos listas casi iguales y no se entiende qué controla cada una |
| CFG-06 | error | media | "Vaciar caché de carátulas animadas" se sale del margen derecho |
| CFG-07 | error | media | El título y las tarjetas saltan de lugar al cambiar de sección |
| CFG-08 | error | media | Botones, desplegables y selector tienen alturas y formas distintas para el mismo papel |
| CFG-09 | error | media | El texto de privacidad dice que no se envía nada a terceros, pero otra sección dice lo contrario |
| CFG-10 | mejora | media | Dos columnas en Feed de Inicio: filas de distinta altura y un hueco grande a la izquierda |
| CFG-11 | mejora | media | La tarjeta de Spotify Canvas está armada distinto que todas las demás |
| CFG-12 | mejora | media | El estado de la canción actual parece un error de configuración |
| CFG-13 | mejora | media | El buscador muestra una sección sin decir por qué y no marca dónde estás |
| CFG-14 | mejora | media | La caché de carátulas animadas está repetida en Apariencia y Almacenamiento |
| CFG-15 | mejora | media | "Restablecer letras" no dice qué borra y también cambia la fuente |
| CFG-16 | mejora | media | "Desinstalar y borrar token" actúa sin preguntar y se ve igual que cualquier botón |
| CFG-17 | mejora | media | Hay textos técnicos o difíciles de entender en varias opciones |
| CFG-18 | mejora | media | En ventanas chicas el panel desperdicia lugar y obliga a desplazar casi todo |
| CFG-19 | error | baja | La vista previa de la letra no muestra el tamaño elegido |
| CFG-20 | error | baja | Las filas de fuentes de letras no coinciden con las demás filas |
| CFG-21 | mejora | baja | Las explicaciones van a veces dentro de la fila y a veces debajo de la tarjeta |
| CFG-22 | mejora | baja | General arma un grupo entero para cada opción suelta |
| CFG-23 | mejora | baja | Almacenamiento cuelga de "Cuenta" y Cuenta también habla de almacenamiento |
| CFG-24 | mejora | baja | Los botones de restaurar tienen nombres, lados y estados distintos |
| CFG-25 | mejora | baja | Las medidas de disco usan punto decimal y la leyenda se corta en dos renglones |
| CFG-26 | mejora | baja | Los títulos de grupo del menú tienen poco contraste |

## Comprobaciones de cierre

### Primera vuelta (`build-0007`)
- `pnpm check`: 573 archivos, 0 errores y 0 advertencias.
- `pnpm test`: 781 pruebas, 781 aprobadas, 0 fallos (2026-12-27).
- `pnpm build`: correcto. `sync-localizations --check`: 1165 claves.
- `horizontal-navigation-browser`: 26 casos en Edge a 1000 y 600 px.
- Ventana: 13 pruebas de Rust (`cargo test --lib window_state`) y siete aperturas reales seguidas sin correrse ni crecer.
- App real en WebView2 a 960×640, 1100×720 y maximizada: Inicio, Biblioteca, Explorar, playlist y panel lateral, sin barras horizontales. Sólo lectura de la cuenta.
- Revisión visual de todas las áreas en S, M, L y XL, en el banco de Edge con respuestas grabadas (`windows/.cache/ui-rework/ANTES-DESPUES.html`, fuera de Git).
- Build local previa: `builds/windows/build-0007/sideb-windows.exe` (`compiled`, conservada; `build-0006` es anterior al arreglo de la ventana).

### Segunda vuelta (`build-0009`, 2026-12-27)
- `pnpm check`: 0 errores y 0 advertencias.
- `node scripts/sync-localizations.mjs --check`: 1165 claves ES/EN verificadas.
- `pnpm test`: **788 pruebas, 788 aprobadas, 0 fallos, 0 omitidas** (incluye `glass-css.test.mjs`, `search-relevance.test.mjs`, casos nuevos de `canPairFeatured` en `page-layout.test.mjs`, `BUS-12` en `search-categories.test.mjs`, `CON-07` en `search-principal-dom.test.mjs`, `LAT-07` en `sidebar-content-components.test.mjs` y `INI-03` en `home-collection-row-dom.test.mjs`).
- `pnpm build`: correcto; verificado en `windows/build/_app/immutable/assets/2.*.css` que sobreviven **36** declaraciones estándar `backdrop-filter:` (`GEN-01`).
- Rust (`verify` completo): **780 pruebas aprobadas, 0 fallos** (`innertube` 113, `sideb-core` 207 y 209 con `windows-bridge`, `player` 5, `sideb-windows --lib` 215 incluidos `release_jam` y `can_automix_queue`, `spotify-canvas` 7, `spotify-jam` 24; 24 pruebas live ignoradas).
- Revisión visual de `ronda2` y recapturas tras retoques (`r2-inicio`, `r2-ajustes`, `r2-buscar`, `r2-biblio`, `r2-explorar`, `r2-arriba`, `r2-full-1`, `r2-full-2`, `r2-lado`, `r2-lista-extra`, `r2-fix-inicio`, `r2-fix-buscar`, `r2-fix-biblio`, `r2-fix-explorar-lista` y `jayz__L`) en S, M, L y XL sobre el banco de Edge; servidor `vite.banco.config.mjs` cerrado al finalizar.
- Build local numerada: **`builds/windows/build-0009/sideb-windows.exe`** (`BUILD.json`: `status: compiled`, `configuration: release`, `sourceChangedDuringBuild: false`, 10 hashes SHA256 de entregables verificados). El intento `builds/windows/build-0008` se conserva como diagnóstico fallido por política de ejecución de PowerShell (`Restricted`) antes de correr con `PSExecutionPolicyPreference=Bypass` en proceso.

### Revisión posterior (2026-12-27, sin build)
- Lectura del código y capturas de la segunda vuelta: cuatro correcciones de medidas en Búsqueda, Inicio y Biblioteca ([FIX-418](../../FIXES.md#fix-418)). No están en `build-0009`.
- `pnpm check`: 0 errores; 10/10 pruebas de los archivos afectados; capturas nuevas en el banco de Edge. Falta correr `pnpm test` completo y compilar.

Sin probar en app instalada / en vivo: crear o editar playlists con cuenta real, agregar a la cola y seguir letras con música sonando, seek sobre sesión restaurada con audio real (`BAR-04`), salir de un Jam real verificando automix (`FUL-05`), desenfoque real en WebView2 con «Reducir transparencia», y ventana con varios monitores. Pendiente para un plan posterior: rediseño completo de la página de Artista (`CON-13`).
