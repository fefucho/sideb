<script lang="ts">
  import { get } from 'svelte/store';
  import { onMount } from 'svelte';
  import { t } from '$lib/i18n';
  import { glassKeys, glassPresets, glassTunerOpen, glassTuning, sameTuning, type GlassPreset } from '$lib/glass/tuning';
  import ControlButton from '../common/ControlButton.svelte';
  import SettingsSlider from './SettingsSlider.svelte';

  /** Floating controls of the Liquid Glass. Not a dialog: the page behind keeps working, so covers can be scrolled under the glass. */
  const presets = Object.keys(glassPresets) as GlassPreset[];
  const preset = $derived(presets.find(name => sameTuning(glassPresets[name], $glassTuning)));
  let panel: HTMLElement;
  let copied = $state<boolean | null>(null);
  let left = $state(0), top = $state(0);
  let grab: { x: number; y: number } | null = null;

  function place(x: number, y: number) {
    left = Math.max(12, Math.min(innerWidth - panel.offsetWidth - 12, x));
    top = Math.max(40, Math.min(innerHeight - panel.offsetHeight - 12, y));
  }
  onMount(() => {
    // Between the top navigation and the playback bar, which are the two things to look at.
    place(innerWidth - panel.offsetWidth - 24, (innerHeight - panel.offsetHeight) / 2);
    panel.focus({ preventScroll: true });
  });
  function close() { glassTunerOpen.set(false); }
  function drag(event: PointerEvent) {
    if (event.button !== 0 || (event.target as Element).closest('button')) return;
    (event.currentTarget as Element).setPointerCapture(event.pointerId);
    grab = { x: event.clientX - left, y: event.clientY - top };
  }
  async function copy() {
    const values = get(glassTuning);
    try {
      await navigator.clipboard.writeText(`Liquid Glass: ${glassKeys.map(key => `${$t(`windows.glass.${key}`)} ${values[key]}`).join(' · ')}`);
      copied = true;
    } catch { copied = false; }
    setTimeout(() => copied = null, 1800);
  }
</script>
<svelte:window onresize={() => place(left, top)} />
<!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
<section bind:this={panel} class="tuner" tabindex="-1" aria-label={$t('windows.glass.title')} style:left={`${left}px`} style:top={`${top}px`}
  onkeydown={event => { if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); close(); } }}>
  <!-- svelte-ignore a11y_no_static_element_interactions -->
  <header onpointerdown={drag} onpointermove={event => { if (grab) place(event.clientX - grab.x, event.clientY - grab.y); }}
    onpointerup={() => grab = null} onpointercancel={() => grab = null}>
    <h2>{$t('windows.glass.title')}</h2>
    <button type="button" class="close" aria-label={$t('home.close')} title={$t('home.close')} onclick={close}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18"/></svg></button>
  </header>
  <div class="presets" role="group" aria-label={$t('windows.glass.presets')}>
    {#each presets as name (name)}<ControlButton id={`glass-preset-${name}`} size="utility" selected={preset === name} aria-pressed={preset === name} onclick={() => glassTuning.set(glassPresets[name])}>{$t(`windows.glass.preset.${name}`)}</ControlButton>{/each}
  </div>
  <div class="controls">
    {#each glassKeys as key (key)}
      <div class="row">
        <span id={`glass-${key}-label`}>{$t(`windows.glass.${key}`)}</span>
        <SettingsSlider id={`glass-${key}`} labelledby={`glass-${key}-label`} min={0} max={100} value={$glassTuning[key]} onChange={value => glassTuning.set({ [key]: value })} />
      </div>
    {/each}
  </div>
  <ControlButton size="utility" onclick={() => void copy()}>{$t(copied === null ? 'windows.glass.copy' : copied ? 'windows.glass.copied' : 'windows.glass.copyFailed')}</ControlButton>
</section>
<style>
  /* Opaque on purpose: it must not change with what is behind while judging the glass. */
  .tuner { position:fixed; z-index:205; box-sizing:border-box; display:flex; flex-direction:column; gap:12px; width:380px; max-width:calc(100vw - 24px); max-height:calc(100vh - 52px); overflow-y:auto; padding:0 16px 16px; border:1px solid rgb(255 255 255 / 12%); border-radius:14px; outline:none; color:#f3f1f2; background:#232328; font:13px/1.35 var(--sideb-font-family); box-shadow:0 16px 44px rgb(0 0 0 / 48%); }
  header { display:flex; align-items:center; justify-content:space-between; gap:12px; margin:0 -16px -4px; padding:10px 10px 6px 16px; cursor:move; touch-action:none; user-select:none; }
  h2 { margin:0; font-size:14px; font-weight:600; }
  .close { display:grid; place-items:center; width:28px; height:28px; padding:0; border:0; border-radius:50%; color:inherit; background:transparent; cursor:pointer; }
  .close:hover { background:rgb(255 255 255 / 10%); }
  .close:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:-2px; }
  .close svg { width:16px; height:16px; fill:none; stroke:currentColor; stroke-width:1.8; stroke-linecap:round; }
  .presets { display:grid; grid-template-columns:repeat(3, 1fr); gap:6px; }
  .controls { display:flex; flex-direction:column; gap:4px; }
  .row { display:flex; align-items:center; justify-content:space-between; gap:12px; min-height:30px; }
  .row > span { min-width:0; white-space:nowrap; color:rgb(255 255 255 / 82%); }
</style>
