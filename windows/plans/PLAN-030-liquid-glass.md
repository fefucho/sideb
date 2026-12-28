# PLAN-030 — Liquid Glass y animaciones fluidas opcionales en Windows

- Fecha: 2026-12-27 (America/Montevideo).
- Estado: **primera versión en `build-0011`; tras la prueba del usuario se rehízo el material y se sumaron las animaciones. Compilado en `build-0012`, donde el borde le resultó demasiado blanco: rehecho, con panel de ajuste en vivo y extendido al resto de la interfaz. Compilado en `build-0013`. Falta que elija los valores.** Registro: [FIX-419](../../FIXES.md#fix-419), [FIX-422](../../FIXES.md#fix-422), [FIX-423](../../FIXES.md#fix-423), [FIX-424](../../FIXES.md#fix-424), [FIX-425](../../FIXES.md#fix-425).
- Objetivo: ofrecer, apagados por defecto, un vidrio y unas animaciones parecidos a los de macOS.
- Alcance: `windows/src/`. Sin cambios de `core/`, Tauri ni Apple.
- Referencias: [PLAN-025](PLAN-025-windows-visual-redesign.md), [PLAN-029](PLAN-029-windows-ui-rework.md) (GEN-01), [rust-glass](https://github.com/MasterKPG/rust-glass) (MIT/Apache-2.0).

## Decisiones

- **No se usa rust-glass como biblioteca.** Sólo dobla lo que dibuja ella misma, y la interfaz la dibuja WebView2. Se portaron sus fórmulas de lente y de brillo a un filtro SVG que WebView2 aplica como `backdrop-filter`.
- **Dos interruptores independientes en Configuración › Apariencia › Efectos**, apagados por defecto. Apagados, todo queda exactamente como estaba.
- **Dónde se aplica:** en toda la interfaz, en dos niveles (FIX-425). Lente real en lo que flota sobre contenido: barra de reproducción, navegación, búsqueda, barra lateral «Flotante», menús, ventanas, avisos y botones sobre portadas. Sólo cuerpo y borde en CSS, sin costo de placa de video, en los botones y campos que están sobre la página lisa.
- **Transparente y con reflejos, con un piso de legibilidad.** La primera versión limitaba tanto el brillo (36 %) y el color (72 %) que el usuario la sintió simple. Ahora el fondo llega a 50 % de brillo, casi no desenfoca y el borde refleja lo que tiene al lado. El color se apaga a medida que el vidrio se aclara, así ninguna tapa deja el título por debajo de 3,2 de contraste. Es menos legible que el acrílico sobre tapas claras.
- **El borde es un hilo, no un marco.** Medio píxel, luz desde arriba y puntas apagadas, como en la captura de macOS. La fuerza la da la deformación.
- **Los valores se ajustan en vivo** desde un panel flotante (`glass/tuning.ts`, nueve controles de 0 a 100 y tres estilos). El usuario lo usa para decir cuál es la configuración buena, que pasa a ser la de fábrica.
- **Animaciones con los resortes de macOS** (`response`/`damping`), en CSS y WAAPI, sin bibliotecas nuevas. Si Windows tiene las animaciones apagadas, no corren.
- **Windows manda:** sin transparencias o con contraste alto, queda la superficie lisa aunque la opción esté encendida.
- **Sin separación de colores** en el borde: sumaba 1–2 ms por cuadro en el prototipo y casi no se notaba.

## Pasos

- [x] Prototipo y medición en la RX 6750 XT a 2560×1400: el acrílico cuesta 9–10 ms por cuadro y la lente suma 0,2–0,6 ms.
- [x] Lente (`lens.ts`), acción (`liquidGlass.ts`) y estilos (`glass.css`).
- [x] Preferencia, interruptor, textos ES/EN y buscador de ajustes.
- [x] Pruebas, capturas en cuatro tamaños de ventana, contraste, cambio de tamaño en vivo y escala 120 %.
- [x] Verificación completa y build numerada: `build-0011`, con FIX-418 y FIX-420.
- [x] Material nuevo después de la prueba del usuario: 7,6 ms por cuadro contra 6,8 del acrílico, medido en la misma placa.
- [x] Animaciones: respuesta al tocar, selección que se desliza, búsqueda y menús que salen de su botón, reproductor lateral y pantalla completa que crecen desde la barra, barra lateral que entra y sale.
- [x] Borde fino y panel «Ajustar» para cambiar el vidrio en vivo (FIX-424).
- [x] Vidrio en el resto de los botones, menús y ventanas, por pedido del usuario (FIX-425).
- [x] Compilar FIX-424 y FIX-425: `build-0013`.
- [ ] Recibir los valores elegidos, ponerlos como los de fábrica y decidir si el panel queda.
- [ ] Medir el costo en la placa de video con menús, ventanas y tapas, sin un juego abierto.
- [ ] Opinión del usuario en la app instalada: fuerza del vidrio, velocidad de las animaciones y fluidez con una canción sonando.
