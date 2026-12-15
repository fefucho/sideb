import { writable } from 'svelte/store';

export type HomeBackground = 'artwork' | 'solid';
export type FullscreenBackdropStyle = 'artwork' | 'solid';
export type SidebarLayout = 'list' | 'grid';
export type AlbumCardStyle = 'white' | 'tinted';
export type SidebarStyle = 'solid' | 'floating';
export type SidebarCollapseMode = 'icons' | 'hidden';
export const interfaceScaleOptions = [0.85, 0.9, 0.95, 1, 1.05, 1.1, 1.15, 1.2] as const;
export type InterfaceScale = (typeof interfaceScaleOptions)[number];

export function normalizeInterfaceScale(value: unknown): InterfaceScale {
  if (typeof value !== 'number' || !Number.isFinite(value)) return 1;
  let closest: InterfaceScale = 1;
  let minDiff = Infinity;
  for (const option of interfaceScaleOptions) {
    const diff = Math.abs(option - value);
    if (diff < minDiff) {
      minDiff = diff;
      closest = option;
    }
  }
  return closest;
}

/** `scrollIndicator`: overlay scroll bar on page scrollers (FIX-367). Off by default at the user's request; the
 * classic Windows bar stays hidden either way so content reaches the window edge. */
export interface AppearancePreferences {
  version: 1;
  homeBackground: HomeBackground;
  fullscreenBackdrop: FullscreenBackdropStyle;
  sidebarLayout: SidebarLayout;
  animatedArtwork: boolean;
  albumCardStyle: AlbumCardStyle;
  sidebarStyle: SidebarStyle;
  sidebarCollapseMode: SidebarCollapseMode;
  sidebarCollapsed: boolean;
  scrollIndicator: boolean;
  interfaceScale: InterfaceScale;
}
export const appearanceKey = 'sideb.appearance.v1';
export const appearanceDefaults = (): AppearancePreferences => ({
  version: 1,
  homeBackground: 'artwork',
  fullscreenBackdrop: 'artwork',
  sidebarLayout: 'list',
  animatedArtwork: true,
  albumCardStyle: 'tinted',
  sidebarStyle: 'solid',
  sidebarCollapseMode: 'icons',
  sidebarCollapsed: false,
  scrollIndicator: false,
  interfaceScale: 1,
});

export function decodeAppearance(value: unknown): AppearancePreferences {
  if (!value || typeof value !== 'object' || (value as { version?: unknown }).version !== 1) return appearanceDefaults();
  const raw = value as Record<string, unknown>;
  return {
    version: 1,
    homeBackground: raw.homeBackground === 'solid' ? 'solid' : 'artwork',
    fullscreenBackdrop: raw.fullscreenBackdrop === 'solid' ? 'solid' : 'artwork',
    sidebarLayout: raw.sidebarLayout === 'grid' ? 'grid' : 'list',
    animatedArtwork: raw.animatedArtwork !== false,
    albumCardStyle: raw.albumCardStyle === 'white' ? 'white' : 'tinted',
    sidebarStyle: raw.sidebarStyle === 'floating' ? 'floating' : 'solid',
    sidebarCollapseMode: raw.sidebarCollapseMode === 'hidden' ? 'hidden' : 'icons',
    sidebarCollapsed: raw.sidebarCollapsed === true,
    scrollIndicator: raw.scrollIndicator === true,
    interfaceScale: normalizeInterfaceScale(raw.interfaceScale),
  };
}

type PreferenceStorage = Pick<Storage, 'getItem' | 'setItem'>;
function browserStorage(): PreferenceStorage | undefined {
  try { return globalThis.localStorage; } catch { return undefined; }
}

/** Installation appearance stays independent of account-specific recommendations and library data. */
export function createAppearancePreferences(storage = browserStorage()) {
  let current = appearanceDefaults();
  try { current = decodeAppearance(JSON.parse(storage?.getItem(appearanceKey) ?? 'null')); } catch { /* Use defaults for unavailable or malformed storage. */ }
  const store = writable(current);
  function update(patch: Partial<Omit<AppearancePreferences, 'version'>>) {
    current = decodeAppearance({ ...current, ...patch });
    try { storage?.setItem(appearanceKey, JSON.stringify(current)); } catch { /* Keep the session usable when storage is blocked/full. */ }
    store.set(current);
  }
  return {
    subscribe: store.subscribe,
    setHomeBackground: (homeBackground: HomeBackground) => update({ homeBackground }),
    setFullscreenBackdrop: (fullscreenBackdrop: FullscreenBackdropStyle) => update({ fullscreenBackdrop }),
    setSidebarLayout: (sidebarLayout: SidebarLayout) => update({ sidebarLayout }),
    setAnimatedArtwork: (animatedArtwork: boolean) => update({ animatedArtwork }),
    setAlbumCardStyle: (albumCardStyle: AlbumCardStyle) => update({ albumCardStyle }),
    setSidebarStyle: (sidebarStyle: SidebarStyle) => update({ sidebarStyle }),
    setSidebarCollapseMode: (sidebarCollapseMode: SidebarCollapseMode) => update({ sidebarCollapseMode }),
    setSidebarCollapsed: (sidebarCollapsed: boolean) => update({ sidebarCollapsed }),
    setScrollIndicator: (scrollIndicator: boolean) => update({ scrollIndicator }),
    setInterfaceScale: (interfaceScale: number) => update({ interfaceScale: normalizeInterfaceScale(interfaceScale) }),
    toggleSidebarCollapsed: () => update({ sidebarCollapsed: !current.sidebarCollapsed }),
    toggleSidebarLayout: () => update({ sidebarLayout: current.sidebarLayout === 'list' ? 'grid' : 'list' }),
  };
}

export const appearance = createAppearancePreferences();
