/**
 * Look of the Liquid Glass, adjustable live (Configuración › Apariencia › Liquid Glass › Ajustar). Every value goes from
 * 0 to 100 so it can be read out loud and copied; `materialOf` turns them into the numbers the lens works with.
 */
import { writable } from 'svelte/store';
import type { GlassMaterial, GlassShape } from './lens';

export const glassKeys = ['edge', 'thickness', 'reflection', 'bend', 'blur', 'veil', 'brightness', 'color', 'shadow'] as const;
export type GlassKey = (typeof glassKeys)[number];
export type GlassTuning = Record<GlassKey, number>;

/** `mac` is the default: compared with the macOS app, where the rim is a hairline that fades towards the ends. */
export const glassPresets = {
  mac: { edge: 30, thickness: 10, reflection: 60, bend: 75, blur: 8, veil: 40, brightness: 40, color: 70, shadow: 50 },
  clear: { edge: 20, thickness: 5, reflection: 80, bend: 100, blur: 0, veil: 15, brightness: 60, color: 80, shadow: 40 },
  frosted: { edge: 30, thickness: 10, reflection: 25, bend: 45, blur: 60, veil: 45, brightness: 25, color: 60, shadow: 50 },
} satisfies Record<string, GlassTuning>;
export type GlassPreset = keyof typeof glassPresets;
export const glassDefaults: GlassTuning = glassPresets.mac;

const key = 'sideb.glass.v1';
export function decodeGlassTuning(value: unknown): GlassTuning {
  const raw = (value && typeof value === 'object' ? value : {}) as Record<string, unknown>;
  return Object.fromEntries(glassKeys.map(name => {
    const stored = raw[name];
    return [name, typeof stored === 'number' && Number.isFinite(stored) ? Math.round(Math.min(100, Math.max(0, stored))) : glassDefaults[name]];
  })) as GlassTuning;
}
export const sameTuning = (a: GlassTuning, b: GlassTuning) => glassKeys.every(name => a[name] === b[name]);

function createGlassTuning() {
  let current = glassDefaults;
  try { current = decodeGlassTuning(JSON.parse(globalThis.localStorage?.getItem(key) ?? 'null')); } catch { /* Default look for unavailable or malformed storage. */ }
  const store = writable(current);
  return {
    subscribe: store.subscribe,
    set(next: Partial<GlassTuning>) {
      current = decodeGlassTuning({ ...current, ...next });
      // The default is not stored: whoever never changed it keeps getting the current one.
      try {
        if (sameTuning(current, glassDefaults)) globalThis.localStorage?.removeItem(key);
        else globalThis.localStorage?.setItem(key, JSON.stringify(current));
      } catch { /* Keep it for this session. */ }
      store.set(current);
    },
  };
}
export const glassTuning = createGlassTuning();
/** The floating panel with the controls. */
export const glassTunerOpen = writable(false);

const between = (from: number, to: number, value: number) => from + (to - from) * value / 100;
/** Bars and buttons follow every control. The sidebar and what opens on top of the page (menus, windows, notices) share the rim but
   keep their own softer, darker body: they hold a lot of text. */
export function materialOf(shape: GlassShape, tuning: GlassTuning): GlassMaterial {
  const rim = { shine: between(0, .6, tuning.edge), rim: between(.3, 1.8, tuning.thickness), reflection: between(0, 1.6, tuning.reflection) };
  if (shape === 'sheet') return { ...rim, inner: 34, innerHeight: 22, outer: 3, outerHeight: 4, blur: 30, low: .13, high: .27, slope: .34, saturation: .45, fade: 0 };
  if (shape === 'panel') return { ...rim, inner: 30, innerHeight: 24, outer: 4, outerHeight: 5, blur: 10, low: .1, high: .26, slope: .42, saturation: .9, fade: 0 };
  const inner = between(0, 90, tuning.bend), low = between(0, .3, tuning.veil);
  return {
    ...rim, inner, innerHeight: 36, outer: Math.min(4, inner / 10), outerHeight: 5, blur: between(0, 16, tuning.blur),
    low, high: Math.max(low + .05, between(.2, .95, tuning.brightness)), slope: .8, saturation: between(0, 2, tuning.color), fade: 1.4,
  };
}
