import { writable } from 'svelte/store';

export type LyricsSourceId = 'auto' | 'unison' | 'lyricsplus' | 'lrcred' | 'boidu' | 'lrclib' | 'youtube' | 'netease' | 'qq' | 'kugou';
export type LyricsDisplayMode = 'karaoke' | 'reading';

export const lyricsSources: readonly { id: LyricsSourceId; label: string }[] = [
  { id: 'auto', label: 'auto' },
  { id: 'unison', label: 'Unison' },
  { id: 'lyricsplus', label: 'LyricsPlus' },
  { id: 'lrcred', label: 'Lrc.Red' },
  { id: 'boidu', label: 'Boidu' },
  { id: 'lrclib', label: 'LRCLIB' },
  { id: 'youtube', label: 'YouTube Music' },
  { id: 'netease', label: 'Netease' },
  { id: 'qq', label: 'QQ Music' },
  { id: 'kugou', label: 'Kugou' },
];

export interface LyricsPreferences {
  version: 1;
  defaultSource: LyricsSourceId;
  mode: LyricsDisplayMode;
  wordMotion: boolean;
  showTranslations: boolean;
  showRomanization: boolean;
  fontSize: number;
}

export const lyricsPreferencesKey = 'sideb.lyrics.v1';

export const lyricsPreferencesDefaults = (): LyricsPreferences => ({
  version: 1,
  defaultSource: 'auto',
  mode: 'karaoke',
  wordMotion: true,
  showTranslations: true,
  showRomanization: true,
  fontSize: 36,
});

const validSources = new Set<string>(lyricsSources.map(s => s.id));

export function clampLyricsFontSize(value: unknown): number {
  const num = typeof value === 'number' && Number.isFinite(value) ? value : 36;
  return Math.max(20, Math.min(48, Math.round(num / 2) * 2));
}

export function decodeLyricsPreferences(value: unknown): LyricsPreferences {
  if (!value || typeof value !== 'object' || (value as { version?: unknown }).version !== 1) {
    return lyricsPreferencesDefaults();
  }
  const raw = value as Record<string, unknown>;
  const source = typeof raw.defaultSource === 'string' && validSources.has(raw.defaultSource)
    ? (raw.defaultSource as LyricsSourceId)
    : 'auto';
  return {
    version: 1,
    defaultSource: source,
    mode: raw.mode === 'reading' ? 'reading' : 'karaoke',
    wordMotion: raw.wordMotion !== false,
    showTranslations: raw.showTranslations !== false,
    showRomanization: raw.showRomanization !== false,
    fontSize: clampLyricsFontSize(raw.fontSize),
  };
}

/** Only what "Apariencia de las letras" shows; the preferred source belongs to another group (CFG-15). */
const displayDefaults = () => { const { version: _version, defaultSource: _source, ...display } = lyricsPreferencesDefaults(); return display; };
export function isDefaultLyricsDisplay(preferences: LyricsPreferences): boolean {
  return Object.entries(displayDefaults()).every(([key, value]) => preferences[key as keyof LyricsPreferences] === value);
}

type PreferenceStorage = Pick<Storage, 'getItem' | 'setItem'>;
function browserStorage(): PreferenceStorage | undefined {
  try { return globalThis.localStorage; } catch { return undefined; }
}

export function createLyricsPreferences(storage = browserStorage()) {
  let current = lyricsPreferencesDefaults();
  try {
    current = decodeLyricsPreferences(JSON.parse(storage?.getItem(lyricsPreferencesKey) ?? 'null'));
  } catch { /* Fall back to defaults on malformed storage. */ }

  const store = writable(current);

  function update(patch: Partial<Omit<LyricsPreferences, 'version'>>) {
    current = decodeLyricsPreferences({ ...current, ...patch });
    try { storage?.setItem(lyricsPreferencesKey, JSON.stringify(current)); } catch { /* Ignore blocked storage. */ }
    store.set(current);
  }

  return {
    subscribe: store.subscribe,
    current: () => current,
    setDefaultSource: (defaultSource: LyricsSourceId) => update({ defaultSource }),
    setMode: (mode: LyricsDisplayMode) => update({ mode }),
    setWordMotion: (wordMotion: boolean) => update({ wordMotion }),
    setShowTranslations: (showTranslations: boolean) => update({ showTranslations }),
    setShowRomanization: (showRomanization: boolean) => update({ showRomanization }),
    setFontSize: (fontSize: number) => update({ fontSize }),
    resetDisplay: () => update(displayDefaults()),
    reset: () => update(lyricsPreferencesDefaults()),
  };
}

export const lyricsPreferences = createLyricsPreferences();
