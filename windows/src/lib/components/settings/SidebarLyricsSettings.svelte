<script lang="ts">
  /**
   * "Panel inferior del reproductor" (macOS Settings -> Reproductor lateral): choose what the side player shows under
   * its transport controls, the upcoming queue or a live lyrics sample.
   */
  import { t } from '$lib/i18n';
  import { resolveSidebarBottomContent, sidebarBottomContents, sidebarPreferences } from '$lib/player/sidebarPreferences';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSelect from './SettingsSelect.svelte';

  const options = $derived(
    sidebarBottomContents.map(option => ({
      value: option,
      label: $t(`settings.sidebarBottomContent.${option}`),
    }))
  );
</script>

<SettingsRow settingId="sidebar-bottom" title={$t('settings.sidebarBottomContent.label')} subtitle={$t('settings.sidebarBottomContent.hint')}>
  {#snippet children({ labelId, hintId })}
    <SettingsSelect
      id="sidebar-bottom-content"
      labelledby={labelId}
      describedby={hintId}
      value={$sidebarPreferences}
      {options}
      onChange={value => sidebarPreferences.setBottomContent(resolveSidebarBottomContent(value))}
    />
  {/snippet}
</SettingsRow>
