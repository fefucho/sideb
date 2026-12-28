<script lang="ts">
  import { t } from '$lib/i18n';
  import { appearance, interfaceScaleOptions } from '$lib/appearance/preferences';
  import { liquidGlassActive } from '$lib/glass/liquidGlass';
  import { glassTunerOpen } from '$lib/glass/tuning';
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsGroup from './SettingsGroup.svelte';
  import SettingsRow from './SettingsRow.svelte';
  import SettingsSelect from './SettingsSelect.svelte';
  import SettingsSwitch from './SettingsSwitch.svelte';

  const scaleOptions = interfaceScaleOptions.map(scale => ({
    value: String(scale),
    label: `${Math.round(scale * 100)}%`,
  }));
</script>
<div class="stack">
  <SettingsGroup title={$t('windows.settings.group.layout')}>
    <SettingsRow settingId="sidebar-layout" title={$t('settings.sidebarLayout')}>
      {#snippet children({ labelId })}
        <SettingsSelect id="sidebar-layout-picker" labelledby={labelId} value={$appearance.sidebarLayout}
          options={[{ value: 'list', label: $t('sidebar.layout.list') }, { value: 'grid', label: $t('sidebar.layout.grid') }]}
          onChange={value => appearance.setSidebarLayout(value === 'grid' ? 'grid' : 'list')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="sidebar-style" title={$t('windows.settings.sidebarStyle')} subtitle={$t('windows.settings.sidebarStyle.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="sidebar-style-picker" labelledby={labelId} describedby={hintId} value={$appearance.sidebarStyle}
          options={[{ value: 'solid', label: $t('windows.settings.sidebarStyle.solid') }, { value: 'floating', label: $t('windows.settings.sidebarStyle.floating') }]}
          onChange={value => appearance.setSidebarStyle(value === 'floating' ? 'floating' : 'solid')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="sidebar-collapse" title={$t('windows.settings.sidebarCollapse')} subtitle={$t('windows.settings.sidebarCollapse.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="sidebar-collapse-picker" labelledby={labelId} describedby={hintId} value={$appearance.sidebarCollapseMode}
          options={[{ value: 'icons', label: $t('windows.settings.sidebarCollapse.icons') }, { value: 'hidden', label: $t('windows.settings.sidebarCollapse.hidden') }]}
          onChange={value => appearance.setSidebarCollapseMode(value === 'hidden' ? 'hidden' : 'icons')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="interface-scale" title={$t('windows.settings.interfaceScale')} subtitle={$t('windows.settings.interfaceScale.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="interface-scale-picker" labelledby={labelId} describedby={hintId} value={String($appearance.interfaceScale)} options={scaleOptions}
          onChange={value => appearance.setInterfaceScale(Number(value))} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="rail-arrows" title={$t('windows.settings.railArrows')} subtitle={$t('windows.settings.railArrows.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="rail-arrows-picker" labelledby={labelId} describedby={hintId} value={$appearance.railArrows}
          options={[{ value: 'title', label: $t('windows.settings.railArrows.title') }, { value: 'hover', label: $t('windows.settings.railArrows.hover') }]}
          onChange={value => appearance.setRailArrows(value === 'hover' ? 'hover' : 'title')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="scroll-indicator" title={$t('windows.settings.scrollIndicator')} subtitle={$t('windows.settings.scrollIndicator.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="scroll-indicator-toggle" labelledby={labelId} describedby={hintId} checked={$appearance.scrollIndicator} onChange={enabled => appearance.setScrollIndicator(enabled)} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup title={$t('windows.settings.group.effects')}>
    <SettingsRow settingId="liquid-glass" title={$t('windows.settings.liquidGlass')} subtitle={$t('windows.settings.liquidGlass.hint')}>
      {#snippet children({ labelId, hintId })}
        {#if $liquidGlassActive}<ControlButton id="liquid-glass-tune" size="utility" onclick={() => glassTunerOpen.set(true)}>{$t('windows.glass.tune')}</ControlButton>{/if}
        <SettingsSwitch id="liquid-glass-toggle" labelledby={labelId} describedby={hintId} checked={$appearance.liquidGlass} onChange={enabled => appearance.setLiquidGlass(enabled)} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="fluid-motion" title={$t('windows.settings.fluidMotion')} subtitle={$t('windows.settings.fluidMotion.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="fluid-motion-toggle" labelledby={labelId} describedby={hintId} checked={$appearance.fluidMotion} onChange={enabled => appearance.setFluidMotion(enabled)} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>

  <SettingsGroup title={$t('windows.settings.group.backgrounds')}>
    <SettingsRow settingId="home-background" title={$t('settings.homeBackground')} subtitle={$t('settings.homeBackground.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="home-background-picker" labelledby={labelId} describedby={hintId} value={$appearance.homeBackground}
          options={[{ value: 'artwork', label: $t('settings.homeBackground.ambient') }, { value: 'solid', label: $t('settings.homeBackground.solid') }]}
          onChange={value => appearance.setHomeBackground(value === 'solid' ? 'solid' : 'artwork')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="fullscreen-backdrop" title={$t('windows.settings.fullscreenBackdrop')} subtitle={$t('windows.settings.fullscreenBackdrop.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="fullscreen-backdrop-picker" labelledby={labelId} describedby={hintId} value={$appearance.fullscreenBackdrop}
          options={[{ value: 'artwork', label: $t('settings.homeBackground.ambient') }, { value: 'solid', label: $t('settings.homeBackground.solid') }]}
          onChange={value => appearance.setFullscreenBackdrop(value === 'solid' ? 'solid' : 'artwork')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="album-card-style" title={$t('windows.settings.albumCardStyle')} subtitle={$t('windows.settings.albumCardStyle.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSelect id="album-card-style-picker" labelledby={labelId} describedby={hintId} value={$appearance.albumCardStyle}
          options={[{ value: 'tinted', label: $t('windows.settings.albumCardStyle.tinted') }, { value: 'white', label: $t('windows.settings.albumCardStyle.white') }]}
          onChange={value => appearance.setAlbumCardStyle(value === 'white' ? 'white' : 'tinted')} />
      {/snippet}
    </SettingsRow>
    <SettingsRow settingId="animated-artwork" title={$t('settings.animatedArtwork')} subtitle={$t('settings.animatedArtwork.hint')}>
      {#snippet children({ labelId, hintId })}
        <SettingsSwitch id="animated-artwork-toggle" labelledby={labelId} describedby={hintId} checked={$appearance.animatedArtwork} onChange={enabled => appearance.setAnimatedArtwork(enabled)} />
      {/snippet}
    </SettingsRow>
  </SettingsGroup>
</div>
<style>
  .stack { display:flex; flex-direction:column; gap:22px; min-width:0; }
</style>
