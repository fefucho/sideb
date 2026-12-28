/**
 * Liquid Glass (Configuración › Apariencia, off by default): `use:liquidGlass={'capsule' | 'panel' | 'sheet' | null}`.
 *
 * Swaps the acrylic of a floating surface for a lens. WebView2 can run an SVG filter as `backdrop-filter`, so each
 * surface gets one that bends what is behind it (`lens.ts`) and `styles/glass.css` applies it. While the option is off,
 * or Windows asks for no transparency or high contrast, the node is left untouched and keeps its acrylic.
 *
 * Only what floats over covers needs a lens. Buttons, chips and fields sit on the plain page, where there is nothing to
 * bend: `installLiquidGlass` marks the window and `glass.css` gives them the same body and rim at no cost.
 */
import { derived, get } from 'svelte/store';
import { mediaQuery } from '$lib/appearance/mediaQuery';
import { appearance } from '$lib/appearance/preferences';
import { displacementScale, glassTone, mapPieces, mapPixels, materialFor, type GlassMaterial, type GlassShape, type MapPiece } from './lens';
import { glassTuning, materialOf } from './tuning';

const supported = () => typeof ResizeObserver !== 'undefined' && !!globalThis.CSS?.supports?.('backdrop-filter', 'url(#glass)');

export const liquidGlassActive = derived(
  [appearance, mediaQuery('(prefers-reduced-transparency: reduce)'), mediaQuery('(forced-colors: active)')],
  ([preferences, opaque, contrast]) => preferences.liquidGlass && !opaque && !contrast && supported(),
);

const svgNamespace = 'http://www.w3.org/2000/svg';
function set(element: Element, attributes: Record<string, string | number>) {
  for (const [key, value] of Object.entries(attributes)) element.setAttribute(key, String(value));
}
function svg(name: string, attributes: Record<string, string | number> = {}, ...children: Element[]): SVGElement {
  const element = document.createElementNS(svgNamespace, name);
  set(element, attributes);
  element.append(...children);
  return element;
}

/** Painted maps by piece, shared by every surface of the same height; only moving the controls ever needs more than a handful. */
const maps = new Map<string, string>();
function mapImage({ source }: MapPiece, radius: number, material: GlassMaterial): string {
  const key = [...Object.values(source), radius, material.inner, material.innerHeight, material.rim].join();
  let image = maps.get(key);
  if (image === undefined) {
    const { columns, rows, pixels } = mapPixels(source, radius, material);
    const canvas = document.createElement('canvas');
    canvas.width = columns; canvas.height = rows;
    canvas.getContext('2d')?.putImageData(new ImageData(pixels, columns, rows), 0, 0);
    if (maps.size > 150) maps.clear();
    maps.set(key, image = canvas.toDataURL());
  }
  return image;
}

let container: SVGElement | undefined, sequence = 0;

/**
 * Bend, then remap only the brightness so covers keep their colour while text on top stays readable. The rim goes last:
 * plain light plus the bent cover itself, brighter, which is what makes the outline look like it reflects what is around.
 */
function createFilter() {
  const luma = '.2126 .7152 .0722 0 0';
  const tone = ['R', 'G', 'B'].map(channel => svg(`feFunc${channel}`, { type: 'table' }));
  const color = svg('feColorMatrix', { in: 'bent', type: 'matrix', result: 'color' });
  // light + colour · (1 − fade · light); the colour comes stored around .5.
  const body = svg('feComposite', { in: 'light', in2: 'color', operator: 'arithmetic', k3: 2, k4: -1, result: 'body' });
  const glow = svg('feComposite', { in: 'rim', in2: 'bent', operator: 'arithmetic', k3: 0, k4: 0, result: 'glow' });
  const merge = svg('feMerge', { result: 'map' });
  const displacement = svg('feDisplacementMap', { in: 'SourceGraphic', in2: 'map', xChannelSelector: 'R', yChannelSelector: 'G', result: 'bent' });
  const filter = svg('filter', { id: `liquid-glass-${++sequence}`, x: 0, y: 0, filterUnits: 'userSpaceOnUse', primitiveUnits: 'userSpaceOnUse', 'color-interpolation-filters': 'sRGB' },
    svg('feFlood', { 'flood-color': 'rgb(128 128 0)', result: 'flat' }),
    merge,
    displacement,
    svg('feColorMatrix', { in: 'bent', type: 'matrix', values: `${luma} ${luma} ${luma} 0 0 0 1 0`, result: 'luma' }),
    svg('feComponentTransfer', { in: 'luma', result: 'light' }, ...tone),
    color,
    body,
    svg('feColorMatrix', { in: 'map', type: 'matrix', values: '0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 0 0 1 0', result: 'rim' }),
    glow,
    svg('feComposite', { in: 'body', in2: 'glow', operator: 'arithmetic', k1: 0, k2: 1, k3: 1, k4: 0 }));
  container ??= svg('svg', { width: 0, height: 0, style: 'position:absolute;pointer-events:none', 'aria-hidden': 'true' });
  if (!container.isConnected) document.body.append(container);
  container.append(filter);

  let images: SVGElement[] = [];
  return {
    id: filter.id,
    paint(material: GlassMaterial) {
      const chroma = [0, 1, 2].map(row => [.2126, .7152, .0722].map((weight, column) => material.saturation / 2 * ((row === column ? 1 : 0) - weight)).join(' ') + ' 0 .5').join(' ');
      const tableValues = Array.from({ length: 33 }, (_, i) => glassTone(material, i / 32).toFixed(4)).join(' ');
      for (const channel of tone) set(channel, { tableValues });
      set(color, { values: `${chroma} 0 0 0 1 0` });
      set(body, { k1: -2 * material.fade, k2: 1 + material.fade });
      set(glow, { k1: material.reflection, k2: material.shine });
    },
    fit(material: GlassMaterial, width: number, height: number, radius: number) {
      const fitted = materialFor(material, height), pieces = mapPieces(width, height, radius, fitted);
      if (images.length !== pieces.length) {
        for (const image of images) image.remove();
        images = pieces.map((_, i) => svg('feImage', { preserveAspectRatio: 'none', result: `map${i}` }));
        merge.before(...images);
        merge.replaceChildren(svg('feMergeNode', { in: 'flat' }), ...images.map((_, i) => svg('feMergeNode', { in: `map${i}` })));
      }
      set(filter, { width, height });
      set(displacement, { scale: displacementScale(fitted) });
      pieces.forEach((piece, i) => {
        set(images[i], { x: piece.x, y: piece.y, width: piece.width, height: piece.height });
        const href = mapImage(piece, radius, fitted);
        if (images[i].getAttribute('href') !== href) images[i].setAttribute('href', href);
      });
    },
    remove() { filter.remove(); },
  };
}

function cornerRadius(node: HTMLElement, width: number, height: number): number {
  const declared = getComputedStyle(node).borderTopLeftRadius, value = parseFloat(declared) || 0;
  return Math.min(declared.endsWith('%') ? value / 100 * width : value, width / 2, height / 2);
}

export function liquidGlass(node: HTMLElement, shape: GlassShape | null) {
  let active = false, tuning = get(glassTuning), glass: ReturnType<typeof createFilter> | undefined, observer: ResizeObserver | undefined;
  let width = 0, height = 0;
  function clear() {
    observer?.disconnect(); observer = undefined;
    if (!glass) return;
    glass.remove(); glass = undefined;
    delete node.dataset.liquidGlass;
    node.style.removeProperty('--liquid-glass'); node.style.removeProperty('--glass-shadow');
  }
  function draw(repaint: boolean) {
    if (!shape || !width || !height) return;
    const material = materialOf(shape, tuning), first = !glass;
    glass ??= createFilter();
    glass.fit(material, width, height, cornerRadius(node, width, height));
    if (!first && !repaint) return;
    glass.paint(material);
    node.style.setProperty('--liquid-glass', `blur(${material.blur.toFixed(1)}px) url(#${glass.id})`);
    node.style.setProperty('--glass-shadow', String(tuning.shadow / 50));
    node.dataset.liquidGlass = shape;
  }
  function apply() {
    clear();
    if (!active || !shape) return;
    observer = new ResizeObserver(entries => {
      const size = entries.at(-1)?.borderBoxSize[0];
      if (!size?.inlineSize || !size.blockSize) return;
      width = size.inlineSize; height = size.blockSize;
      draw(false);
    });
    observer.observe(node, { box: 'border-box' });
  }
  const unsubscribe = [
    glassTuning.subscribe(value => { tuning = value; if (glass) draw(true); }),
    liquidGlassActive.subscribe(value => { active = value; apply(); }),
  ];
  return {
    update(next: GlassShape | null) { if (next !== shape) { shape = next; apply(); } },
    destroy() { for (const stop of unsubscribe) stop(); clear(); },
  };
}

/** Sizes of the round buttons that show up over a cover (▶, …, pin). Each size shares one lens: a page can hold hundreds. */
const DISCS = [30, 32, 34, 40];
export function installLiquidGlass(): () => void {
  const root = document.documentElement;
  let discs: ReturnType<typeof createFilter>[] = [];
  const names = ['--glass-veil', '--glass-edge', '--glass-line', '--glass-shadow', ...DISCS.map(size => `--glass-disc-${size}`)];
  function clear() {
    for (const disc of discs) disc.remove();
    discs = [];
    delete root.dataset.glass;
    for (const name of names) root.style.removeProperty(name);
  }
  const unsubscribe = derived([liquidGlassActive, glassTuning], values => values).subscribe(([active, tuning]) => {
    if (!active) { clear(); return; }
    const material = materialOf('capsule', tuning);
    if (!discs.length) discs = DISCS.map(createFilter);
    DISCS.forEach((size, i) => { discs[i].fit(material, size, size, size / 2); discs[i].paint(material); });
    const values = [material.low, material.shine, `${(material.rim * 1.6).toFixed(2)}px`, tuning.shadow / 50, ...discs.map(disc => `blur(${material.blur.toFixed(1)}px) url(#${disc.id})`)];
    names.forEach((name, i) => root.style.setProperty(name, String(values[i])));
    root.dataset.glass = '';
  });
  return () => { unsubscribe(); clear(); };
}
