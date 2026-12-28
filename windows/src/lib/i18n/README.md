# Idioma de la app Windows

Los 688 textos compartidos se generan directamente de `apple/Localization/fragments/`; `catalog.json` no se edita a mano. `windows.json` contiene sólo claves `windows.*` para funciones específicas del destino. Español con voseo; conservar el glosario editorial Apple (Ahora suena, Acceso rápido, reproducción aleatoria) con dos palabras propias de Windows: «playlist» (no «lista de reproducción») y «portada» (no «carátula»).

`windows-overrides.json` cambia la redacción de claves compartidas sólo en Windows: mismas claves, mismos argumentos y ambos idiomas que `catalog.json`, que sigue intacto. Se usa para ese glosario; una función nueva de Windows va en `windows.json`.

Desde la raíz: `node windows/scripts/sync-localizations.mjs` para actualizar y `--check` para comprobar ambos idiomas, argumentos y plurales. La suite frontend ejecuta la comprobación. Vite incluye ambos JSON mediante imports estáticos, sin depender del filesystem de la máquina de desarrollo.

Svelte importa `t`, `language` y `setLanguage` desde `$lib/i18n` y usa `$t('common.cancel')`. Los plurales se resuelven con `count('common.songCount', cantidad, $language)`. La preferencia `sideb.ui.language.v1` pertenece a la instalación, con español predeterminado/respaldo; no cambia cuenta, rankings, consultas ni reproducción. Si el almacenamiento está deshabilitado, la preferencia sigue funcionando en la sesión.

Guardar errores nuevos como `message(clave, argumentos)` y resolverlos al presentar con `resolveMessage(descriptor, $language)`. El adaptador `translateOwnText` sólo se aplica a etiquetas/errores anteriores de la app; nunca a nombres, títulos, letras, descripciones o notas externas. Los textos del proveedor llegan siempre en inglés (los filtros y secciones se reconocen por esos nombres) y se traducen sólo al dibujarlos, con `presentation.ts`: `providerHeading` (secciones), `providerLabel` (filtros, géneros y acciones cortas), `providerText` (renglones de datos y unidades) y `providerDate` (fechas). El diccionario es `provider-terms.json`; lo que no se reconoce queda como vino. Nunca aplicarlos a nombres de canciones, álbumes, artistas o playlists ni al dato guardado.

Cambiar idioma no introduce claves de identidad, reinicios de controladores, consultas ni limpieza de cachés. No usar idioma en bloques `{#key}`, estados de reproducción ni parámetros de red. La comprobación automática no acredita Narrator, audio ni gestos físicos.
