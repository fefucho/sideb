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
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';

  let config = $state<LyricsSourcesConfig>(defaultLyricsSources());
  let dragSource: number | null = $state(null);
  let dropTarget: number | null = $state(null);
  let list: HTMLElement | undefined = $state();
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

  function move(from: number, to: number, focus = false) {
    const providers = [...config.providers];
    if (from === to || from < 0 || to < 0 || from >= providers.length || to >= providers.length) return;
    const [entry] = providers.splice(from, 1); providers.splice(to, 0, entry);
    save(providers, config.preferWords);
    if (focus) queueMicrotask(() => list?.querySelector<HTMLElement>(`[data-source="${entry.id}"]`)?.focus());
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

  function onRowKey(event: KeyboardEvent, index: number) {
    if (event.target !== event.currentTarget || event.altKey || event.ctrlKey || event.metaKey) return;
    if (event.key === 'ArrowUp' && index > 0) { event.preventDefault(); move(index, index - 1, true); }
    else if (event.key === 'ArrowDown' && index < config.providers.length - 1) { event.preventDefault(); move(index, index + 1, true); }
  }

  function drop(event: DragEvent, to: number) {
    event.preventDefault();
    if (dragSource !== null) move(dragSource, to);
    dragSource = null; dropTarget = null;
  }

  function rankOf(index: number): string {
    if (!config.providers[index].enabled) return '—';
    return String(config.providers.slice(0, index + 1).filter(entry => entry.enabled).length);
  }
</script>
<SettingsRow title={$t('lyrics.sources.preferWords')} subtitle={$t('lyrics.sources.preferWordsHint')}>
  {#snippet children({ labelId, hintId })}
    <SettingsSwitch id="lyrics-prefer-words" labelledby={labelId} describedby={hintId} checked={config.preferWords} onChange={enabled => save(config.providers, enabled, false)} />
  {/snippet}
</SettingsRow>
<div class="sources" data-flush bind:this={list} role="list" aria-label={$t('lyrics.sources.title')}>
  {#each config.providers as entry, index (entry.id)}
    {@const aboutId = `lyrics-source-${entry.id}-about`}
    <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
    <div class="source" role="listitem" tabindex="0" data-source={entry.id} class:disabled={!entry.enabled} class:dragging={dragSource === index} class:target={dropTarget === index && dragSource !== index}
      aria-labelledby={`lyrics-source-${entry.id}`} aria-describedby={aboutId}
      draggable="true" onkeydown={event => onRowKey(event, index)}
      ondragstart={event => { dragSource = index; event.dataTransfer?.setData('text/plain', entry.id); if (event.dataTransfer) event.dataTransfer.effectAllowed = 'move'; }}
      ondragend={() => { dragSource = null; dropTarget = null; }}
      ondragover={event => { if (dragSource !== null) { event.preventDefault(); dropTarget = index; } }}
      ondrop={event => drop(event, index)}>
      <span class="handle" aria-hidden="true"><svg viewBox="0 0 12 12"><path d="M2 3.5h8M2 6h8M2 8.5h8" /></svg></span>
      <span class="rank" aria-hidden="true">{rankOf(index)}</span>
      <div class="text">
        <div class="heading">
          <span class="name" id={`lyrics-source-${entry.id}`}>{entry.name}</span>
          <span class="kind" data-kind={entry.kind}>{$t(KIND_KEYS[entry.kind])}</span>
        </div>
        <span class="about" id={aboutId}>{$t(ABOUT_KEYS[entry.id])}</span>
      </div>
      <button type="button" class="step" aria-label={$t('lyrics.sources.moveUp', [entry.name])} title={$t('lyrics.sources.moveUp', [entry.name])} disabled={index === 0} onclick={() => move(index, index - 1)}><svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 7.5 6 4l3.5 3.5" /></svg></button>
      <button type="button" class="step" aria-label={$t('lyrics.sources.moveDown', [entry.name])} title={$t('lyrics.sources.moveDown', [entry.name])} disabled={index >= config.providers.length - 1} onclick={() => move(index, index + 1)}><svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 4.5 6 8l3.5-3.5" /></svg></button>
      <SettingsSwitch labelledby={`lyrics-source-${entry.id}`} describedby={aboutId} checked={entry.enabled} onChange={enabled => toggle(entry.id, enabled)} />
    </div>
  {/each}
</div>
{#if noneEnabled}<p class="note" role="status">{$t('lyrics.sources.noneEnabled')}</p>{/if}
<div class="actions"><ControlButton size="utility" disabled={!config.customized} onclick={reset}>{$t('lyrics.sources.reset')}</ControlButton></div>
<style>
  .sources { display:flex; flex-direction:column; min-width:0; }
  .source { display:flex; align-items:center; gap:8px; min-width:0; padding:9px 14px; border-top:1px solid rgb(255 255 255 / 8%); cursor:grab; transition:background-color 120ms ease-out, opacity 120ms ease-out; }
  .source:first-child { border-top:0; }
  .source:hover { background:rgb(255 255 255 / 3%); }
  .source:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-2px; }
  .source.dragging { opacity:.45; }
  .source.target { box-shadow:inset 0 2px 0 var(--sideb-highlight, #d06c70); }
  .handle { display:inline-flex; align-items:center; justify-content:center; flex:none; width:16px; color:var(--control-muted, #c3c3cb); opacity:.7; }
  .rank { display:inline-flex; align-items:center; justify-content:center; flex:none; box-sizing:border-box; min-width:22px; height:20px; padding:0 6px; border-radius:999px; background:rgb(255 255 255 / 10%); font-size:11px; font-weight:600; font-variant-numeric:tabular-nums; color:var(--control-foreground, #f3f3f6); }
  .disabled .rank { background:rgb(255 255 255 / 5%); color:var(--control-muted, #c3c3cb); }
  .text { display:flex; flex-direction:column; gap:2px; flex:1 1 auto; min-width:0; }
  .heading { display:flex; align-items:center; gap:6px; min-width:0; }
  .name { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; font-size:13px; line-height:18px; color:var(--control-foreground, #f3f3f6); }
  .disabled .name, .disabled .about { opacity:.55; }
  .kind { flex:none; padding:1px 6px; border-radius:4px; font-size:10px; font-weight:600; line-height:14px; background:rgb(255 255 255 / 9%); color:var(--control-muted, #c3c3cb); }
  .kind[data-kind='words'] { background:color-mix(in srgb, var(--sideb-accent, #a33d45) 35%, transparent); color:#fff; }
  .about { font-size:11.5px; line-height:16px; color:var(--control-muted, #c3c3cb); }
  button { border:0; color:inherit; font:inherit; cursor:pointer; }
  .step { display:inline-flex; align-items:center; justify-content:center; flex:none; width:24px; height:24px; padding:0; border-radius:6px; background:transparent; color:var(--control-muted, #c3c3cb); }
  .step:hover:not(:disabled) { background:rgb(255 255 255 / 10%); color:#fff; }
  .step:disabled { opacity:.3; cursor:default; }
  .step:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:1px; }
  svg { width:12px; height:12px; fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; }
  .note { margin:0; font-size:12px; line-height:17px; color:#f2b66b; }
  .actions { display:flex; justify-content:flex-end; gap:8px; }
  @media (prefers-reduced-motion:reduce) { .source { transition:none; } }
</style>
