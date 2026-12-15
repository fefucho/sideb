<script lang="ts">
  import { getContext, onMount } from 'svelte';
  import { t, language, setLanguage } from '$lib/i18n';
  import { appPreferences } from '$lib/settings/appPreferences';
  import { updaterPreferences } from '$lib/updater/preferences';
  import type { UpdaterSnapshot } from '$lib/updater/controller';
  import ControlButton from '../common/ControlButton.svelte';
  import SearchVideoSettings from './SearchVideoSettings.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSelect from './SettingsSelect.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';
  import { SETTINGS_HOST_CONTEXT, type SettingsHost } from './settingsCategories';

  const host = getContext<SettingsHost | undefined>(SETTINGS_HOST_CONTEXT);
  let snapshot = $state<UpdaterSnapshot | null>(null);
  let skippedVersion = $state<string | null>(null);
  let resettingSkipped = $state(false);
  let pendingPlayOnStart = $state(false);

  $effect(() => host?.updater.subscribe(next => { snapshot = next; }));

  onMount(() => {
    void appPreferences.syncFromBackend();
    if (host?.updater && typeof host.updater.getSkippedVersion === 'function') {
      void host.updater.getSkippedVersion().then(version => { skippedVersion = version; });
    }
  });

  const updateState = $derived(snapshot?.state);
  const summary = $derived.by(() => {
    const state = updateState;
    if (!state) return '';
    switch (state.type) {
      case 'checking': return $t('update.checking');
      case 'available': return $t('update.available_title', [state.info.version]);
      case 'downloading': return $t('update.downloading');
      case 'installing': return $t('update.installing');
      case 'failed': return state.message;
      default: return $t('update.latest_detail');
    }
  });

  async function togglePlayOnStart(enabled: boolean) {
    if (pendingPlayOnStart) return;
    pendingPlayOnStart = true;
    try { await appPreferences.update({ playOnStart: enabled }); }
    catch { /* Reverted by store. */ }
    finally { pendingPlayOnStart = false; }
  }

  async function resetSkipped() {
    if (!host?.updater || typeof host.updater.resetSkippedVersion !== 'function' || resettingSkipped) return;
    resettingSkipped = true;
    try {
      await host.updater.resetSkippedVersion();
      skippedVersion = null;
    } finally {
      resettingSkipped = false;
    }
  }

  async function openExternal(url: string) {
    try {
      if (typeof window !== 'undefined' && '__TAURI_INTERNALS__' in window) {
        const { invoke } = await import('@tauri-apps/api/core');
        await invoke('open_external_url', { url });
        return;
      }
      window.open(url, '_blank', 'noopener,noreferrer');
    } catch { /* Ignore shell open errors. */ }
  }
</script>
<div class="stack">
  <SettingsGroup title={$t('windows.settings.group.language')}>
    <SettingsRow settingId="language" title={$t('settings.language')}>
      {#snippet children({ labelId })}
        <SettingsSelect labelledby={labelId} value={$language} options={[{ value: 'es', label: 'Español' }, { value: 'en', label: 'English' }]}
          onChange={value => setLanguage(value === 'en' ? 'en' : 'es')} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup title={$t('windows.settings.group.startup')}>
    <SettingsRow settingId="play-on-start" title={$t('windows.settings.playOnStart')} subtitle={$t('windows.settings.playOnStart.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="play-on-start-toggle" labelledby={labelId} describedby={hintId} checked={$appPreferences.playOnStart} disabled={pendingPlayOnStart} onChange={togglePlayOnStart} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup title={$t('menu.search')}>
    <div class="slot" data-flush><SearchVideoSettings /></div>
  </SettingsGroup>

  {#if host && snapshot}
    <SettingsGroup title={$t('windows.settings.group.updates')}>
      <SettingsRow title={`${$t('update.installed')}: Side B ${snapshot.currentVersion}`} subtitle={summary}>
        {#snippet children()}
          <ControlButton size="utility" loading={updateState?.type === 'checking'} onclick={() => { void host.updater.checkForUpdates(true); }}>{$t('menu.check_updates')}</ControlButton>
        {/snippet}
      </SettingsRow>
      <SettingsRow settingId="auto-updates" title={$t('windows.settings.autoCheckUpdates')} subtitle={$t('windows.settings.autoCheckUpdates.hint')}>
        {#snippet children({ labelId, hintId })}
          <SettingsSwitch id="auto-check-updates-toggle" labelledby={labelId} describedby={hintId} checked={$updaterPreferences.autoCheckUpdates} onChange={enabled => updaterPreferences.setAutoCheckUpdates(enabled)} />
        {/snippet}
      </SettingsRow>
      {#if skippedVersion}
        <SettingsRow title={$t('windows.settings.skippedVersion')} subtitle={$t('windows.settings.skippedVersion.hint', [skippedVersion])}>
          {#snippet children()}
            <ControlButton size="utility" disabled={resettingSkipped} onclick={resetSkipped}>{$t('windows.settings.resetSkipped')}</ControlButton>
          {/snippet}
        </SettingsRow>
      {/if}
    </SettingsGroup>
  {/if}

  <SettingsGroup title={$t('windows.settings.group.about')}>
    <SettingsRow settingId="about-releases" title={$t('windows.settings.about.releases')} subtitle={$t('windows.settings.about.releases.hint')}>
      {#snippet children()}
        <ControlButton size="utility" onclick={() => void openExternal('https://github.com/fefucho/SIDE-B-CLIENT-NATIVE/releases')}>{$t('windows.settings.openLink')}</ControlButton>
      {/snippet}
    </SettingsRow>
    <SettingsRow title={$t('windows.settings.about.issues')} subtitle={$t('windows.settings.about.issues.hint')}>
      {#snippet children()}
        <ControlButton size="utility" onclick={() => void openExternal('https://github.com/fefucho/SIDE-B-CLIENT-NATIVE/issues')}>{$t('windows.settings.openLink')}</ControlButton>
      {/snippet}
    </SettingsRow>
  </SettingsGroup>
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .slot > :global(.row) { padding:13px 16px; }
</style>
