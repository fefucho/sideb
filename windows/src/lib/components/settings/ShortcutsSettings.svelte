<script lang="ts">
  import { t } from '$lib/i18n';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  /** Only shortcuts the Windows shell actually handles (+page keydown, playback-shortcut, UpdateModal/dialog Escape). */
  const playback = $derived([{ label: $t('windows.settings.shortcut.playPause'), keys: [$t('windows.settings.key.space')], settingId: 'shortcuts-list' }]);
  const navigation = $derived([
    { label: $t('windows.settings.shortcut.search'), keys: ['Ctrl', 'K'], settingId: undefined },
    { label: $t('windows.settings.shortcut.newPlaylist'), keys: ['Ctrl', 'N'], settingId: undefined },
    { label: $t('windows.settings.shortcut.back'), keys: ['Alt', '←'], settingId: undefined },
    { label: $t('windows.settings.shortcut.forward'), keys: ['Alt', '→'], settingId: undefined },
    { label: $t('windows.settings.shortcut.windowFullscreen'), keys: ['F11'], settingId: undefined },
    { label: $t('windows.settings.shortcut.dismiss'), keys: ['Esc'], settingId: undefined },
  ]);
</script>
<div class="stack">
  {#each [{ title: $t('settings.category.playback'), rows: playback }, { title: $t('windows.settings.group.navigation'), rows: navigation }] as group (group.title)}
    <SettingsGroup title={group.title}>
      {#each group.rows as row (row.label)}
        <SettingsRow settingId={row.settingId} title={row.label}>
          {#snippet children()}
            <span class="keys">{#each row.keys as key, index (index)}<kbd>{key}</kbd>{/each}</span>
          {/snippet}
        </SettingsRow>
      {/each}
    </SettingsGroup>
  {/each}
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
  .keys { display:inline-flex; align-items:center; gap:5px; }
  kbd {
    box-sizing:border-box;
    min-width:26px;
    height:24px;
    padding:0 8px;
    display:inline-flex;
    align-items:center;
    justify-content:center;
    border-radius:6px;
    border:1px solid rgb(255 255 255 / 13%);
    background:linear-gradient(180deg, rgb(255 255 255 / 8%), rgb(255 255 255 / 4%));
    box-shadow:0 1px 0 rgb(0 0 0 / 55%), inset 0 1px 0 rgb(255 255 255 / 6%);
    color:#e4e4eb;
    font-family:inherit;
    font-size:11.5px;
    font-weight:600;
    letter-spacing:0.01em;
  }
</style>
