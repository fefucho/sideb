<script lang="ts">
  import { t } from '$lib/i18n';
  import { isDefaultLyricsDisplay, lyricsPreferences, lyricsSources, type LyricsSourceId } from '$lib/player/lyricsPreferences';
  import LyricsSourcesSettings from './LyricsSourcesSettings.svelte';
  import ResetRow from './ResetRow.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSelect from './SettingsSelect.svelte';
  import SettingsSlider from './SettingsSlider.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';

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
      <span class="caption">{$t('windows.settings.lyrics.previewCaption')}</span>
      <p class="sample" style={`font-size:${$lyricsPreferences.fontSize}px`} class:reading={$lyricsPreferences.mode === 'reading'}>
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
    <ResetRow title={$t('windows.settings.lyrics.resetDisplay')} subtitle={$t('windows.settings.lyrics.resetDisplay.hint')} disabled={isDefaultLyricsDisplay($lyricsPreferences)} onReset={() => lyricsPreferences.resetDisplay()} />
  </SettingsGroup>

  <SettingsGroup settingId="lyrics-sources" title={$t('lyrics.sources.title')} intro={$t('lyrics.sources.hint')}>
    <SettingsRow settingId="lyrics-source" title={$t('windows.settings.lyrics.defaultSource')} subtitle={$t('windows.settings.lyrics.defaultSource.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="lyrics-source-picker" labelledby={labelId} describedby={hintId} value={$lyricsPreferences.defaultSource} options={sourceOptions}
          onChange={value => lyricsPreferences.setDefaultSource(value as LyricsSourceId)} />
      {/snippet}
    </SettingsRow>
    <LyricsSourcesSettings />
  </SettingsGroup>
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  /* Real size: the box always keeps room for two lines at the largest size, so the rows below never jump. */
  .preview {
    display:flex;
    flex-direction:column;
    justify-content:center;
    gap:6px;
    box-sizing:border-box;
    min-height:158px;
    background:linear-gradient(135deg, rgb(163 61 69 / 14%), rgb(20 20 25 / 72%));
  }
  .caption { font-size:11px; line-height:15px; color:rgb(255 255 255 / 56%); }
  .sample {
    margin:0;
    font-weight:700;
    line-height:1.25;
    letter-spacing:-.18px;
    color:#f5f5f8;
    text-wrap:balance;
  }
  .sample.reading { color:rgb(255 255 255 / 82%); }
</style>
