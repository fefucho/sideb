import { writable } from 'svelte/store';

export interface AppPreferences {
  normalizeVolume: boolean;
  autoplay: boolean;
  stickyShuffle: boolean;
  preventDuplicates: boolean;
  enableHistory: boolean;
  playOnStart: boolean;
}

export type AppPreferencesPatch = Partial<AppPreferences>;

export const appPreferencesDefaults = (): AppPreferences => ({
  normalizeVolume: true,
  autoplay: true,
  stickyShuffle: false,
  preventDuplicates: false,
  enableHistory: true,
  playOnStart: false,
});

const storageKey = 'sideb.appPreferences.v1';

export function decodeAppPreferences(value: unknown): AppPreferences {
  const defaults = appPreferencesDefaults();
  if (!value || typeof value !== 'object') return defaults;
  const raw = value as Record<string, unknown>;
  return {
    normalizeVolume: raw.normalizeVolume !== false,
    autoplay: raw.autoplay !== false,
    stickyShuffle: raw.stickyShuffle === true,
    preventDuplicates: raw.preventDuplicates === true,
    enableHistory: raw.enableHistory !== false,
    playOnStart: raw.playOnStart === true,
  };
}

type PreferenceStorage = Pick<Storage, 'getItem' | 'setItem'>;
function browserStorage(): PreferenceStorage | undefined {
  try { return globalThis.localStorage; } catch { return undefined; }
}

export type AppPreferencesRpc = <T>(command: string, args?: Record<string, unknown>) => Promise<T>;

async function defaultRpc<T>(command: string, args?: Record<string, unknown>): Promise<T> {
  const { invoke } = await import('@tauri-apps/api/core');
  return invoke<T>(command, args);
}

function hasTauriRuntime(): boolean {
  return typeof window !== 'undefined' && '__TAURI_INTERNALS__' in window;
}

export function createAppPreferences(storage = browserStorage(), rpc: AppPreferencesRpc = defaultRpc) {
  let current = appPreferencesDefaults();
  try {
    current = decodeAppPreferences(JSON.parse(storage?.getItem(storageKey) ?? 'null'));
  } catch { /* Fall back to defaults on malformed storage. */ }

  const store = writable(current);

  function persistLocal(next: AppPreferences) {
    current = next;
    try { storage?.setItem(storageKey, JSON.stringify(current)); } catch { /* Ignore blocked storage. */ }
    store.set(current);
  }

  async function syncFromBackend(): Promise<AppPreferences> {
    if (!hasTauriRuntime()) return current;
    try {
      const remote = await rpc<AppPreferences>('get_app_preferences');
      persistLocal(decodeAppPreferences(remote));
    } catch { /* Keep local snapshot when IPC is unavailable (tests/browser). */ }
    return current;
  }

  async function update(patch: AppPreferencesPatch): Promise<AppPreferences> {
    const previous = current;
    const optimistic = decodeAppPreferences({ ...current, ...patch });
    persistLocal(optimistic);
    if (!hasTauriRuntime()) return current;
    try {
      const confirmed = await rpc<AppPreferences>('update_app_preferences', { patch });
      persistLocal(decodeAppPreferences(confirmed));
      return current;
    } catch {
      persistLocal(previous);
      throw new Error('APP_PREFERENCES_UPDATE_FAILED');
    }
  }

  return {
    subscribe: store.subscribe,
    current: () => current,
    syncFromBackend,
    update,
  };
}

export const appPreferences = createAppPreferences();
