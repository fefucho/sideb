<script lang="ts" module>
  export type LyricsSourceKind = 'words' | 'synced';
  export interface LyricsSourceEntry { id: string; name: string; kind: LyricsSourceKind; enabled: boolean }
  export interface LyricsSourcesConfig { providers: LyricsSourceEntry[]; preferWords: boolean; customized: boolean }

  /** Default priority order; mirrors the core `lyrics_providers` setting contract. */
  export const LYRICS_SOURCE_DEFAULTS: readonly LyricsSourceEntry[] = [
    { id: 'unison', name: 'Unison', kind: 'words', enabled: true },
    { id: 'lyricsplus', name: 'LyricsPlus', kind: 'words', enabled: true },
    { id: 'lrcred', name: 'Lrc.Red', kind: 'words', enabled: true },
    { id: 'boidu', name: 'Boidu', kind: 'words', enabled: true },
    { id: 'lrclib', name: 'LRCLIB', kind: 'synced', enabled: true },
    { id: 'youtube', name: 'YouTube Music', kind: 'synced', enabled: true },
    { id: 'netease', name: 'Netease', kind: 'synced', enabled: true },
    { id: 'qq', name: 'QQ Music', kind: 'synced', enabled: true },
    { id: 'kugou', name: 'Kugou', kind: 'synced', enabled: true },
  ];

  /** Static key map so the localization checker sees every description key literally. */
  const ABOUT_KEYS: Record<string, string> = {
    unison: 'lyrics.sources.about.unison',
    lyricsplus: 'lyrics.sources.about.lyricsplus',
    lrcred: 'lyrics.sources.about.lrcred',
    boidu: 'lyrics.sources.about.boidu',
    lrclib: 'lyrics.sources.about.lrclib',
    youtube: 'lyrics.sources.about.youtube',
    netease: 'lyrics.sources.about.netease',
    qq: 'lyrics.sources.about.qq',
    kugou: 'lyrics.sources.about.kugou',
  };
  const KIND_KEYS: Record<LyricsSourceKind, string> = { words: 'lyrics.sources.kind.words', synced: 'lyrics.sources.kind.synced' };

  export function defaultLyricsSources(): LyricsSourcesConfig {
    return { providers: LYRICS_SOURCE_DEFAULTS.map(entry => ({ ...entry })), preferWords: true, customized: false };
  }

  /** Canonical `lyrics_providers` value: `"lrclib,-boidu,unison"` (order; `-` disables). */
  export function lyricsProvidersSetting(providers: readonly LyricsSourceEntry[]): string {
    return providers.map(entry => entry.enabled ? entry.id : `-${entry.id}`).join(',');
  }

  /** Keeps known providers once each, in the given order, and appends any missing ones enabled. */
  export function normalizedLyricsSources(providers: readonly Partial<LyricsSourceEntry>[] | undefined): LyricsSourceEntry[] {
    const seen = new Set<string>(); const result: LyricsSourceEntry[] = [];
    for (const entry of providers ?? []) {
      const known = LYRICS_SOURCE_DEFAULTS.find(item => item.id === entry?.id);
      if (!known || seen.has(known.id)) continue;
      seen.add(known.id); result.push({ ...known, enabled: entry.enabled !== false });
    }
    for (const known of LYRICS_SOURCE_DEFAULTS) if (!seen.has(known.id)) result.push({ ...known });
    return result;
  }
</script>
<script lang="ts">
  import { onMount } from 'svelte';
  import { invoke } from '@tauri-apps/api/core';
  import { t } from '$lib/i18n';
  import ResetRow from './ResetRow.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSortRow from './SettingsSortRow.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';

  let config = $state<LyricsSourcesConfig>(defaultLyricsSources());
  let revision = 0;
  const noneEnabled = $derived(!config.providers.some(entry => entry.enabled));

  function apply(next: Partial<LyricsSourcesConfig> | null | undefined) {
    if (!next) return;
    const providers = normalizedLyricsSources(next.providers ?? config.providers);
    config = { providers, preferWords: next.preferWords ?? config.preferWords, customized: next.customized ?? config.customized };
  }

  onMount(() => {
    const started = revision;
    invoke<LyricsSourcesConfig>('get_lyrics_sources_config')
      .then(result => { if (revision === started) apply(result); })
      .catch(() => { /* No Tauri runtime (tests/browser): keep defaults in memory. */ });
  });

  /** Optimistic local update; the backend answer (if any) becomes the source of truth.
   *  Any explicit order is stored (`customized`), like the core's `lyrics_providers` setting. */
  function save(providers: LyricsSourceEntry[], preferWords: boolean, storesOrder = true) {
    const current = ++revision;
    apply({ providers, preferWords, customized: storesOrder || config.customized });
    invoke<LyricsSourcesConfig>('set_lyrics_sources_config', { providers: storesOrder ? lyricsProvidersSetting(config.providers) : null, preferWords: config.preferWords })
      .then(result => { if (revision === current) apply(result); })
      .catch(() => { /* Keep the in-memory state when the backend is unavailable. */ });
  }

  function move(from: number, to: number) {
    const providers = [...config.providers];
    if (from === to || from < 0 || to < 0 || from >= providers.length || to >= providers.length) return;
    const [entry] = providers.splice(from, 1); providers.splice(to, 0, entry);
    save(providers, config.preferWords);
  }

  function toggle(id: string, enabled: boolean) {
    save(config.providers.map(entry => entry.id === id ? { ...entry, enabled } : entry), config.preferWords);
  }

  function reset() {
    const current = ++revision;
    config = { ...defaultLyricsSources(), preferWords: config.preferWords };
    // An empty string clears `lyrics_providers`, returning to the default order.
    invoke<LyricsSourcesConfig>('set_lyrics_sources_config', { providers: '', preferWords: config.preferWords })
      .then(result => { if (revision === current) apply(result); })
      .catch(() => {});
  }

  function rankOf(index: number): string {
    if (!config.providers[index].enabled) return '—';
    return String(config.providers.slice(0, index + 1).filter(entry => entry.enabled).length);
  }
</script>
<SettingsRow settingId="lyrics-prefer-words" title={$t('lyrics.sources.preferWords')} subtitle={$t('lyrics.sources.preferWordsHint')}>
  {#snippet children({ labelId, hintId })}
    <SettingsSwitch id="lyrics-prefer-words" labelledby={labelId} describedby={hintId} checked={config.preferWords} onChange={enabled => save(config.providers, enabled, false)} />
  {/snippet}
</SettingsRow>
<div class="sources" data-flush data-sort-list role="list" aria-label={$t('lyrics.sources.title')}>
  {#each config.providers as entry, index (entry.id)}
    <SettingsSortRow list="lyrics-sources" itemId={entry.id} settingId={`lyrics-source-${entry.id}`} title={entry.name} subtitle={$t(ABOUT_KEYS[entry.id])}
      badge={$t(KIND_KEYS[entry.kind])} badgeStrong={entry.kind === 'words'} rank={rankOf(index)} {index} count={config.providers.length} checked={entry.enabled}
      onMove={move} onToggle={enabled => toggle(entry.id, enabled)} />
  {/each}
</div>
{#if noneEnabled}<p class="note" role="status">{$t('lyrics.sources.noneEnabled')}</p>{/if}
<ResetRow title={$t('windows.settings.lyrics.resetSources')} subtitle={$t('windows.settings.lyrics.resetSources.hint')} disabled={!config.customized} onReset={reset} />
<style>
  .sources { display:flex; flex-direction:column; min-width:0; }
  .sources > :global(:not(:first-child)) { border-top:1px solid rgb(255 255 255 / 6%); }
  .note { margin:0; font-size:12px; line-height:17px; color:#f2b66b; }
</style>
