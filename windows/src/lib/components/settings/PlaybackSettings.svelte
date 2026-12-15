<script lang="ts">
  import { onMount } from 'svelte';
  import { t } from '$lib/i18n';
  import { queuePreferences } from '$lib/player/queuePreferences';
  import { appPreferences, type AppPreferencesPatch } from '$lib/settings/appPreferences';
  import SidebarLyricsSettings from './SidebarLyricsSettings.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSelect from './SettingsSelect.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';

  interface Props { exponentialVolume: boolean; volumeModePending: boolean; onExponentialVolume?: (enabled: boolean) => void }
  let { exponentialVolume, volumeModePending, onExponentialVolume }: Props = $props();
  let pendingKey = $state<string | null>(null);

  onMount(() => { void appPreferences.syncFromBackend(); });

  async function updatePref(key: string, patch: AppPreferencesPatch) {
    if (pendingKey === key) return;
    pendingKey = key;
    try { await appPreferences.update(patch); }
    catch { /* Reverted by store. */ }
    finally { pendingKey = null; }
  }
</script>
<div class="stack">
  <SettingsGroup title={$t('windows.settings.group.playbackBehavior')}>
    <SettingsRow settingId="autoplay" title={$t('windows.settings.autoplay')} subtitle={$t('windows.settings.autoplay.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="autoplay-toggle" labelledby={labelId} describedby={hintId} checked={$appPreferences.autoplay} disabled={pendingKey === 'autoplay'}
          onChange={enabled => void updatePref('autoplay', { autoplay: enabled })} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="sticky-shuffle" title={$t('windows.settings.stickyShuffle')} subtitle={$t('windows.settings.stickyShuffle.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="sticky-shuffle-toggle" labelledby={labelId} describedby={hintId} checked={$appPreferences.stickyShuffle} disabled={pendingKey === 'stickyShuffle'}
          onChange={enabled => void updatePref('stickyShuffle', { stickyShuffle: enabled })} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="prevent-duplicates" title={$t('windows.settings.preventDuplicates')} subtitle={$t('windows.settings.preventDuplicates.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="prevent-duplicates-toggle" labelledby={labelId} describedby={hintId} checked={$appPreferences.preventDuplicates} disabled={pendingKey === 'preventDuplicates'}
          onChange={enabled => void updatePref('preventDuplicates', { preventDuplicates: enabled })} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup title={$t('queue.settings.title')} footer={$t('queue.selection.hint')}>
    <SettingsRow settingId="queue-selection" title={$t('queue.selection.label')}>
      {#snippet children({ labelId })}
        <SettingsSelect id="queue-recommendation-selection" labelledby={labelId} value={$queuePreferences}
          options={[{ value: 'advance', label: $t('queue.selection.advance') }, { value: 'play-only', label: $t('queue.selection.playOnly') }]}
          onChange={value => queuePreferences.setSelection(value)} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup title={$t('windows.settings.audio')} footer={onExponentialVolume ? $t('windows.settings.exponentialVolumeHint') : undefined}>
    <SettingsRow settingId="normalize-volume" title={$t('windows.settings.normalizeVolume')} subtitle={$t('windows.settings.normalizeVolume.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="normalize-volume-toggle" labelledby={labelId} describedby={hintId} checked={$appPreferences.normalizeVolume} disabled={pendingKey === 'normalizeVolume'}
          onChange={enabled => void updatePref('normalizeVolume', { normalizeVolume: enabled })} />
      {/snippet}
    </SettingsRow>
    {#if onExponentialVolume}
      <SettingsRow settingId="exponential-volume" title={$t('windows.settings.exponentialVolume')}>
        {#snippet children({ labelId })}
          <SettingsSwitch id="exponential-volume-toggle" labelledby={labelId} checked={exponentialVolume} disabled={volumeModePending} onChange={enabled => onExponentialVolume?.(enabled)} />
        {/snippet}
      </SettingsRow>
    {/if}
  </SettingsGroup>

  <SettingsGroup title={$t('settings.sidebarBottomContent.cardTitle')}>
    <div class="slot" data-flush><SidebarLyricsSettings /></div>
  </SettingsGroup>
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .slot > :global(.row) { padding:13px 16px; }
</style>
