<script lang="ts">
  import { onMount } from 'svelte';
  import { t, language } from '$lib/i18n';
  import { clearAnimatedArtworkCacheSafely } from '$lib/artwork/animated';
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';

  interface StorageUsageDto {
    audioCacheBytes: number;
    animatedArtworkBytes: number;
    visualProviderBytes: number;
    databaseBytes: number;
    playbackStateBytes: number;
    totalBytes: number;
  }

  const EMPTY_USAGE: StorageUsageDto = {
    audioCacheBytes: 0,
    animatedArtworkBytes: 0,
    visualProviderBytes: 0,
    databaseBytes: 0,
    playbackStateBytes: 0,
    totalBytes: 0,
  };

  let usage = $state<StorageUsageDto | null>(null);
  let loading = $state(false);
  let pendingTarget = $state<'audio' | 'artwork' | 'visual' | 'folder' | null>(null);
  let error = $state(false);

  const hasTauri = () => typeof window !== 'undefined' && '__TAURI_INTERNALS__' in window;

  function formatBytes(bytes: number | null, emptyLabel = false): string {
    if (bytes === null) return '—';
    if (bytes <= 0) return emptyLabel ? $t('windows.settings.storage.empty') : '0 MB';
    if (bytes < 1024) return `${bytes} B`;
    const amount = (value: number, digits: number) => new Intl.NumberFormat($language, { minimumFractionDigits: digits, maximumFractionDigits: digits }).format(value);
    if (bytes < 1024 * 1024) return `${amount(bytes / 1024, 1)} KB`;
    if (bytes < 1024 * 1024 * 1024) return `${amount(bytes / (1024 * 1024), 1)} MB`;
    return `${amount(bytes / (1024 * 1024 * 1024), 2)} GB`;
  }

  const segments = $derived.by(() => {
    if (!usage) return [];
    const dataBytes = usage.databaseBytes + usage.playbackStateBytes;
    const total = Math.max(usage.totalBytes, 1);
    return [
      { id: 'audio', label: $t('windows.settings.storage.audioCache'), bytes: usage.audioCacheBytes, pct: (usage.audioCacheBytes / total) * 100, color: '#d06c70' },
      { id: 'artwork', label: $t('windows.settings.storage.artworkCache'), bytes: usage.animatedArtworkBytes, pct: (usage.animatedArtworkBytes / total) * 100, color: '#d49b54' },
      { id: 'visual', label: $t('windows.settings.storage.visualProviderCache'), bytes: usage.visualProviderBytes, pct: (usage.visualProviderBytes / total) * 100, color: '#7b9be0' },
      // The bar and its legend only name what takes up space.
      { id: 'data', label: $t('windows.settings.storage.database'), bytes: dataBytes, pct: (dataBytes / total) * 100, color: '#7c8294' },
    ].filter(segment => segment.bytes > 0);
  });

  onMount(() => { void refresh(); });

  async function refresh() {
    if (loading) return;
    loading = true;
    error = false;
    try {
      if (!hasTauri()) {
        usage = { ...EMPTY_USAGE };
        return;
      }
      const { invoke } = await import('@tauri-apps/api/core');
      usage = await invoke<StorageUsageDto>('get_storage_usage');
    } catch {
      error = true;
      usage ??= { ...EMPTY_USAGE };
    } finally {
      loading = false;
    }
  }

  async function clearAudioCache() {
    if (pendingTarget) return;
    pendingTarget = 'audio';
    error = false;
    try {
      if (hasTauri()) {
        const { invoke } = await import('@tauri-apps/api/core');
        await invoke<number>('clear_audio_cache');
      }
      await refresh();
    } catch {
      error = true;
    } finally {
      pendingTarget = null;
    }
  }

  async function clearArtworkCache() {
    if (pendingTarget) return;
    pendingTarget = 'artwork';
    error = false;
    try {
      await clearAnimatedArtworkCacheSafely();
      await refresh();
    } catch {
      error = true;
    } finally {
      pendingTarget = null;
    }
  }

  async function clearVisualProviderCache() {
    if (pendingTarget) return;
    pendingTarget = 'visual';
    error = false;
    try {
      if (hasTauri()) {
        const { invoke } = await import('@tauri-apps/api/core');
        await invoke<number>('clear_visual_provider_cache');
      }
      await refresh();
    } catch {
      error = true;
    } finally {
      pendingTarget = null;
    }
  }

  async function openDataFolder() {
    if (pendingTarget) return;
    pendingTarget = 'folder';
    error = false;
    try {
      if (hasTauri()) {
        const { invoke } = await import('@tauri-apps/api/core');
        await invoke('open_data_folder');
      }
    } catch {
      error = true;
    } finally {
      pendingTarget = null;
    }
  }
</script>
<div class="stack">
  <SettingsGroup title={$t('windows.settings.group.storageOverview')}>
    <div class="overview">
      <div class="overview-top">
        <div class="metric">
          <span class="metric-label">{$t('windows.settings.storage.total')}</span>
          <strong class="metric-value">{formatBytes(usage?.totalBytes ?? null)}</strong>
        </div>
        <ControlButton size="utility" loading={loading} onclick={() => void refresh()}>
          {$t('windows.settings.storage.refresh')}
        </ControlButton>
      </div>
      <div class="bar" role="presentation" aria-hidden="true">
        {#each segments as seg (seg.id)}
          <span class="bar-seg" style={`width:${Math.max(seg.pct, 2)}%;background:${seg.color}`}></span>
        {/each}
      </div>
      {#if segments.length}<div class="legend">
        {#each segments as seg (seg.id)}
          <span class="legend-item">
            <span class="dot" style={`background:${seg.color}`}></span>
            <span class="legend-name">{seg.label}</span>
            <span class="legend-size">{formatBytes(seg.bytes)}</span>
          </span>
        {/each}
      </div>{/if}
    </div>
  </SettingsGroup>

  <SettingsGroup title={$t('windows.settings.group.caches')} intro={$t('windows.settings.group.caches.hint')}>
    <SettingsRow settingId="storage-audio" title={$t('windows.settings.storage.audioCache')} subtitle={$t('windows.settings.storage.audioCache.hint')}>
      {#snippet children()}
        <span class="size-tag">{formatBytes(usage?.audioCacheBytes ?? null, true)}</span>
        <ControlButton id="clear-audio-cache-btn" size="utility" disabled={pendingTarget !== null || !usage || usage.audioCacheBytes === 0} onclick={() => void clearAudioCache()}>
          {pendingTarget === 'audio' ? $t('windows.settings.storage.clearing') : $t('windows.settings.storage.clear')}
        </ControlButton>
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="storage-artwork" title={$t('windows.settings.storage.artworkCache')} subtitle={$t('windows.settings.storage.artworkCache.hint')}>
      {#snippet children()}
        <span class="size-tag">{formatBytes(usage?.animatedArtworkBytes ?? null, true)}</span>
        <ControlButton id="clear-artwork-cache-btn" size="utility" disabled={pendingTarget !== null || !usage || usage.animatedArtworkBytes === 0} onclick={() => void clearArtworkCache()}>
          {pendingTarget === 'artwork' ? $t('windows.settings.storage.clearing') : $t('windows.settings.storage.clear')}
        </ControlButton>
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="storage-visual-provider" title={$t('windows.settings.storage.visualProviderCache')} subtitle={$t('windows.settings.storage.visualProviderCache.hint')}>
      {#snippet children()}
        <span class="size-tag">{formatBytes(usage?.visualProviderBytes ?? null, true)}</span>
        <ControlButton id="clear-visual-provider-cache-btn" size="utility" disabled={pendingTarget !== null || !usage || usage.visualProviderBytes === 0} onclick={() => void clearVisualProviderCache()}>
          {pendingTarget === 'visual' ? $t('windows.settings.storage.clearing') : $t('windows.settings.storage.clear')}
        </ControlButton>
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup title={$t('windows.settings.group.localFiles')}>
    <SettingsRow title={$t('windows.settings.storage.database')} subtitle={$t('windows.settings.storage.database.hint')}>
      {#snippet children()}
        <span class="size-tag">{formatBytes(usage?.databaseBytes ?? null, true)}</span>
      {/snippet}
    </SettingsRow>
    <SettingsRow title={$t('windows.settings.storage.playbackState')} subtitle={$t('windows.settings.storage.playbackState.hint')}>
      {#snippet children()}
        <span class="size-tag">{formatBytes(usage?.playbackStateBytes ?? null, true)}</span>
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="storage-folder" title={$t('windows.settings.storage.openFolder')} subtitle={$t('windows.settings.storage.openFolder.hint')}>
      {#snippet children()}
        <ControlButton id="open-data-folder-btn" size="utility" disabled={pendingTarget !== null} onclick={() => void openDataFolder()}>
          {$t('windows.settings.storage.openFolderAction')}
        </ControlButton>
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  {#if error}<p class="error" role="status">{$t('windows.settings.storage.error')}</p>{/if}
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .overview { display:flex; flex-direction:column; gap:14px; }
  .overview-top { display:flex; align-items:center; justify-content:space-between; gap:14px; }
  .metric { display:flex; flex-direction:column; gap:2px; }
  .metric-label { font-size:12px; color:rgb(255 255 255 / 54%); }
  .metric-value { font-size:22px; font-weight:650; line-height:28px; letter-spacing:-0.02em; font-variant-numeric:tabular-nums; color:#f6f6f9; }
  .bar {
    display:flex;
    gap:2px;
    height:8px;
    border-radius:999px;
    overflow:hidden;
    background:rgb(255 255 255 / 7%);
  }
  .bar-seg { height:100%; min-width:4px; border-radius:2px; transition:width 200ms ease; }
  .legend { display:flex; flex-wrap:wrap; gap:10px 18px; }
  .legend-item { display:inline-flex; align-items:center; gap:6px; font-size:12px; color:rgb(255 255 255 / 66%); }
  .dot { width:8px; height:8px; border-radius:50%; flex:none; }
  .legend-size { color:rgb(255 255 255 / 58%); font-variant-numeric:tabular-nums; }
  .size-tag {
    font-size:12px;
    font-weight:500;
    font-variant-numeric:tabular-nums;
    color:rgb(255 255 255 / 58%);
    white-space:nowrap;
  }
  .error { margin:0; font-size:12px; color:#ffb9c0; }
</style>
