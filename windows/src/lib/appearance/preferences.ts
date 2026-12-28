import { writable } from 'svelte/store';

export type HomeBackground = 'artwork' | 'solid';
export type FullscreenBackdropStyle = 'artwork' | 'solid';
export type SidebarLayout = 'list' | 'grid';
export type AlbumCardStyle = 'white' | 'tinted';
export type SidebarStyle = 'solid' | 'floating';
export type SidebarCollapseMode = 'icons' | 'hidden';
/** Where the ‹ › of a card row live: in its title line, or over the covers while the pointer is on the row. */
export type RailArrows = 'title' | 'hover';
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

export const playbackSidebarWidthRange = { min: 340, max: 520 } as const;
export function normalizePlaybackSidebarWidth(value: unknown): number | null {
  if (typeof value !== 'number' || !Number.isFinite(value)) return null;
  return Math.round(Math.min(playbackSidebarWidthRange.max, Math.max(playbackSidebarWidthRange.min, value)));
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
  railArrows: RailArrows;
  /** Lens instead of acrylic on floating surfaces (`$lib/glass`). Off by default: it costs more GPU. */
  liquidGlass: boolean;
  /** Springs, sliding selections and panels that grow from their button (`$lib/motion`). Off by default. */
  fluidMotion: boolean;
  interfaceScale: InterfaceScale;
  /** Width chosen for the playback panel (340-520); null follows the window. */
  playbackSidebarWidth: number | null;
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
  railArrows: 'title',
  liquidGlass: false,
  fluidMotion: false,
  interfaceScale: 1,
  playbackSidebarWidth: null,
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
    railArrows: raw.railArrows === 'hover' ? 'hover' : 'title',
    liquidGlass: raw.liquidGlass === true,
    fluidMotion: raw.fluidMotion === true,
    interfaceScale: normalizeInterfaceScale(raw.interfaceScale),
    playbackSidebarWidth: normalizePlaybackSidebarWidth(raw.playbackSidebarWidth),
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
    setRailArrows: (railArrows: RailArrows) => update({ railArrows }),
    setLiquidGlass: (liquidGlass: boolean) => update({ liquidGlass }),
    setFluidMotion: (fluidMotion: boolean) => update({ fluidMotion }),
    setInterfaceScale: (interfaceScale: number) => update({ interfaceScale: normalizeInterfaceScale(interfaceScale) }),
    setPlaybackSidebarWidth: (playbackSidebarWidth: number | null) => update({ playbackSidebarWidth }),
    toggleSidebarCollapsed: () => update({ sidebarCollapsed: !current.sidebarCollapsed }),
    toggleSidebarLayout: () => update({ sidebarLayout: current.sidebarLayout === 'list' ? 'grid' : 'list' }),
  };
}

export const appearance = createAppearancePreferences();
