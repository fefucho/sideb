<script lang="ts">
  import type { Snippet } from 'svelte';
  export interface SettingsRowIds { labelId: string; hintId: string | undefined }
  interface Props { title: string; subtitle?: string | null; settingId?: string; children?: Snippet<[SettingsRowIds]>; meta?: Snippet }
  let { title, subtitle, settingId, children, meta }: Props = $props();
  const id = $props.id();
  const ids = $derived<SettingsRowIds>({ labelId: `${id}-label`, hintId: subtitle ? `${id}-hint` : undefined });
</script>
<div class="row" class:plain={!subtitle && !meta} data-flush data-setting-id={settingId}>
  <div class="text">
    <span id={ids.labelId} class="title">{title}</span>
    {#if subtitle}<span id={ids.hintId} class="subtitle">{subtitle}</span>{/if}
    {#if meta}{@render meta()}{/if}
  </div>
  {#if children}<div class="control">{@render children(ids)}</div>{/if}
</div>
<style>
  .row {
    display:flex;
    align-items:center;
    gap:18px;
    box-sizing:border-box;
    min-width:0;
    min-height:60px;
    padding:11px 16px;
    transition:background-color 140ms ease, box-shadow 220ms ease;
  }
  .row.plain { min-height:52px; padding-block:9px; }
  .row:hover { background:rgb(255 255 255 / 2%); }
  .row:global([data-highlighted='true']) {
    background:color-mix(in srgb, var(--sideb-accent, #a33d45) 18%, transparent);
    box-shadow:inset 3px 0 0 var(--sideb-highlight, #d06c70);
  }
  .text { display:flex; flex-direction:column; gap:2px; flex:1 1 auto; min-width:0; }
  .title { font-size:13.5px; font-weight:500; line-height:18px; color:#f4f4f7; letter-spacing:-0.006em; }
  .subtitle { font-size:12px; line-height:17px; color:rgb(255 255 255 / 56%); text-wrap:pretty; }
  .control { display:flex; align-items:center; justify-content:flex-end; gap:12px; flex:none; max-width:58%; }
  /* Small windows: rows without an explanation take 44 px (CFG-18). */
  @container settings-detail (max-width:880px) {
    .row { min-height:54px; padding-block:8px; }
    .row.plain { min-height:44px; padding-block:5px; }
  }
</style>
