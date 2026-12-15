<script lang="ts">
  import { t } from '$lib/i18n';
  import { searchPreferences } from '$lib/search/searchPreferences';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';
</script>

<!-- Installation preference; the owner section (GeneralSettings) supplies the surrounding group/heading. -->
<SettingsRow settingId="search-videos" title={$t('settings.search.showVideos')} subtitle={$t('settings.search.showVideos.hint')}>
  {#snippet children({ labelId, hintId })}
    <SettingsSwitch
      id="search-show-videos"
      labelledby={labelId}
      describedby={hintId}
      checked={$searchPreferences}
      onChange={enabled => searchPreferences.setShowVideos(enabled)}
    />
  {/snippet}
</SettingsRow>
