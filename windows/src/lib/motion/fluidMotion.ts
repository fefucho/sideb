/**
 * Fluid animations (Configuración › Apariencia, off by default). `styles/motion.css` holds everything that only needs
 * CSS; it applies while <html> carries `data-fluid-motion`. Here goes the answer to a press: the control sinks, the
 * floating surface under it (`data-floating`) grows a little and lights up where it was touched, and both spring back.
 * Windows without animations wins over the option.
 */
import { derived } from 'svelte/store';
import { mediaQuery } from '$lib/appearance/mediaQuery';
import { appearance } from '$lib/appearance/preferences';
import { interfaceZoom } from '$lib/appearance/zoom';
import { springDuration, springLinear, springs } from './spring';

export const fluidMotionActive = derived([appearance, mediaQuery('(prefers-reduced-motion: reduce)')],
  ([preferences, reduced]) => preferences.fluidMotion && !reduced);

/** A quick click is shorter than the way down: the press is held this long so it can be seen. */
const HOLD_MS = 110;
/** The change is a few px whatever the size, so a row barely moves and a round button clearly does. */
const sink = (width: number) => 1 - Math.min(.14, 5 / width);
const grow = (width: number) => 1 + Math.min(.1, 5 / width);

function press(node: HTMLElement, frames: Record<string, [from: string, to: string]>) {
  if (!node.animate) return () => {};
  const down = node.animate(frames, { duration: HOLD_MS, easing: 'cubic-bezier(.2, .8, .4, 1)', fill: 'forwards' });
  const start = performance.now();
  return () => setTimeout(() => {
    const style = getComputedStyle(node);
    const back = Object.fromEntries(Object.entries(frames).map(([name, [rest]]) =>
      [name, [name === 'scale' ? style.scale : style.getPropertyValue(name), rest]]));
    down.cancel();
    node.animate(back, { duration: springDuration(springs.press), easing: springLinear(springs.press) });
  }, Math.max(0, HOLD_MS - (performance.now() - start)));
}

/** Turns the option on and off for the whole window. Returns the way to remove it. */
export function installFluidMotion(): () => void {
  const root = document.documentElement;
  const names = Object.entries(springs).map(([name, spring]) => [`--spring-${name}`, `${springDuration(spring)}ms ${springLinear(spring)}`]);
  let release: (() => void)[] = [];
  function up() { for (const run of release) run(); release = []; }
  function down(event: PointerEvent) {
    up();
    if (event.button !== 0 || !(event.target instanceof Element)) return;
    const control = event.target.closest<HTMLElement>('button, [role="button"], [role="switch"]');
    if (!control || control.matches(':disabled, [aria-disabled="true"], [data-tauri-drag-region]')) return;
    const surface = control.closest<HTMLElement>('[data-floating]');
    if (control !== surface) release.push(press(control, { scale: ['1', String(sink(control.offsetWidth))] }));
    if (!surface) return;
    const box = surface.getBoundingClientRect(), zoom = interfaceZoom(surface);
    surface.style.setProperty('--press-x', `${(event.clientX - box.left) / zoom}px`);
    surface.style.setProperty('--press-y', `${(event.clientY - box.top) / zoom}px`);
    release.push(press(surface, { scale: ['1', String(grow(surface.offsetWidth))], '--press-light': ['0', '.34'] }));
  }
  const events = ['pointerup', 'pointercancel', 'dragend', 'blur'] as const;
  function stop() {
    up();
    delete root.dataset.fluidMotion;
    for (const [name] of names) root.style.removeProperty(name);
    window.removeEventListener('pointerdown', down, true);
    for (const name of events) window.removeEventListener(name, up, true);
  }
  const unsubscribe = fluidMotionActive.subscribe(active => {
    stop();
    if (!active) return;
    root.dataset.fluidMotion = '';
    for (const [name, value] of names) root.style.setProperty(name, value);
    window.addEventListener('pointerdown', down, true);
    for (const name of events) window.addEventListener(name, up, true);
  });
  return () => { unsubscribe(); stop(); };
}
