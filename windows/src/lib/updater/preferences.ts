import { writable } from 'svelte/store';

export interface UpdaterPreferences {
  version: 1;
  autoCheckUpdates: boolean;
}

export const updaterPreferencesKey = 'sideb.updater.v1';

export const updaterPreferencesDefaults = (): UpdaterPreferences => ({
  version: 1,
  autoCheckUpdates: true,
});

export function decodeUpdaterPreferences(value: unknown): UpdaterPreferences {
  if (!value || typeof value !== 'object' || (value as { version?: unknown }).version !== 1) {
    return updaterPreferencesDefaults();
  }
  const raw = value as Record<string, unknown>;
  return {
    version: 1,
    autoCheckUpdates: raw.autoCheckUpdates !== false,
  };
}

type PreferenceStorage = Pick<Storage, 'getItem' | 'setItem'>;
function browserStorage(): PreferenceStorage | undefined {
  try { return globalThis.localStorage; } catch { return undefined; }
}

export function createUpdaterPreferences(storage = browserStorage()) {
  let current = updaterPreferencesDefaults();
  try {
    current = decodeUpdaterPreferences(JSON.parse(storage?.getItem(updaterPreferencesKey) ?? 'null'));
  } catch { /* Fall back to defaults on malformed storage. */ }

  const store = writable(current);

  function setAutoCheckUpdates(autoCheckUpdates: boolean) {
    current = { version: 1, autoCheckUpdates };
    try { storage?.setItem(updaterPreferencesKey, JSON.stringify(current)); } catch { /* Ignore blocked storage. */ }
    store.set(current);
  }

  return {
    subscribe: store.subscribe,
    current: () => current,
    setAutoCheckUpdates,
  };
}

export const updaterPreferences = createUpdaterPreferences();
