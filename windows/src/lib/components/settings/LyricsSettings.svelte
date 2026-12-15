<script lang="ts">
  import { onMount } from 'svelte';
  import { t } from '$lib/i18n';
  import { lyricsPreferences, lyricsSources, type LyricsSourceId } from '$lib/player/lyricsPreferences';
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSelect from './SettingsSelect.svelte';
  import SettingsSlider from './SettingsSlider.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';

  let boiduEnabled = $state<boolean | null>(null);
  let boiduPending = $state(false);

  const sourceOptions = $derived(
    lyricsSources.map(entry => ({
      value: entry.id,
      label: entry.id === 'auto' ? $t('lyrics.source.auto') : entry.label,
    }))
  );

  const modeOptions = $derived([
    { value: 'karaoke', label: $t('lyrics.experimental.mode.karaoke') },
    { value: 'reading', label: $t('lyrics.experimental.mode.reading') },
  ]);

  onMount(() => {
    if (typeof window === 'undefined' || !('__TAURI_INTERNALS__' in window)) {
      boiduEnabled = true;
      return;
    }
    void import('@tauri-apps/api/core')
      .then(({ invoke }) => invoke<boolean>('get_lyrics_boidu_enabled'))
      .then(enabled => { boiduEnabled = enabled; })
      .catch(() => { boiduEnabled = true; });
  });

  async function toggleBoidu(enabled: boolean) {
    if (boiduPending) return;
    const previous = boiduEnabled;
    boiduEnabled = enabled;
    if (typeof window === 'undefined' || !('__TAURI_INTERNALS__' in window)) return;
    boiduPending = true;
    try {
      const { invoke } = await import('@tauri-apps/api/core');
      boiduEnabled = await invoke<boolean>('set_lyrics_boidu_enabled', { enabled });
    } catch {
      boiduEnabled = previous;
    } finally {
      boiduPending = false;
    }
  }
</script>
<div class="stack">
  <SettingsGroup title={$t('windows.settings.group.lyricsDisplay')}>
    <SettingsRow settingId="lyrics-mode" title={$t('windows.settings.lyrics.mode')} subtitle={$t('windows.settings.lyrics.mode.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="lyrics-mode-picker" labelledby={labelId} describedby={hintId} value={$lyricsPreferences.mode} options={modeOptions}
          onChange={value => lyricsPreferences.setMode(value === 'reading' ? 'reading' : 'karaoke')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="lyrics-size" title={$t('windows.settings.lyrics.fontSize')} subtitle={$t('windows.settings.lyrics.fontSize.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSlider id="lyrics-font-size-slider" labelledby={labelId} describedby={hintId} min={20} max={48} step={2} unit="px"
          value={$lyricsPreferences.fontSize} onChange={value => lyricsPreferences.setFontSize(value)} />
      {/snippet}
    </SettingsRow>
    <div class="preview" aria-hidden="true">
      <p class="sample" style={`font-size:${Math.round($lyricsPreferences.fontSize * 0.62)}px`} class:reading={$lyricsPreferences.mode === 'reading'}>
        {$t('windows.settings.lyrics.previewSample')}
      </p>
    </div>
    <SettingsRow settingId="lyrics-motion" title={$t('windows.settings.lyrics.wordMotion')} subtitle={$t('windows.settings.lyrics.wordMotion.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="lyrics-word-motion-toggle" labelledby={labelId} describedby={hintId} checked={$lyricsPreferences.wordMotion}
          onChange={enabled => lyricsPreferences.setWordMotion(enabled)} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="lyrics-translations" title={$t('windows.settings.lyrics.translations')} subtitle={$t('windows.settings.lyrics.translations.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="lyrics-translations-toggle" labelledby={labelId} describedby={hintId} checked={$lyricsPreferences.showTranslations}
          onChange={enabled => lyricsPreferences.setShowTranslations(enabled)} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="lyrics-romanization" title={$t('windows.settings.lyrics.romanization')} subtitle={$t('windows.settings.lyrics.romanization.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="lyrics-romanization-toggle" labelledby={labelId} describedby={hintId} checked={$lyricsPreferences.showRomanization}
          onChange={enabled => lyricsPreferences.setShowRomanization(enabled)} />
      {/snippet}
    </SettingsRow>
    <div class="actions">
      <ControlButton size="utility" onclick={() => lyricsPreferences.reset()}>{$t('windows.settings.lyrics.resetDefaults')}</ControlButton>
    </div>
  </SettingsGroup>

  <SettingsGroup title={$t('windows.settings.group.lyricsProviders')}>
    <SettingsRow settingId="lyrics-source" title={$t('windows.settings.lyrics.defaultSource')} subtitle={$t('windows.settings.lyrics.defaultSource.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="lyrics-source-picker" labelledby={labelId} describedby={hintId} value={$lyricsPreferences.defaultSource} options={sourceOptions}
          onChange={value => lyricsPreferences.setDefaultSource(value as LyricsSourceId)} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="lyrics-boidu" title={$t('windows.settings.lyrics.boidu')} subtitle={$t('windows.settings.lyrics.boidu.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="lyrics-boidu-toggle" labelledby={labelId} describedby={hintId} checked={boiduEnabled !== false} disabled={boiduEnabled === null || boiduPending}
          onChange={enabled => void toggleBoidu(enabled)} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .preview {
    background:linear-gradient(135deg, rgb(163 61 69 / 11%), rgb(20 20 25 / 72%));
    display:flex;
    align-items:center;
    min-height:62px;
  }
  .sample {
    margin:0;
    font-weight:700;
    line-height:1.25;
    letter-spacing:-0.015em;
    color:#f5f5f8;
    transition:font-size 120ms ease;
  }
  .sample.reading { font-weight:500; letter-spacing:0; }
  .actions { display:flex; justify-content:flex-end; }
</style>
