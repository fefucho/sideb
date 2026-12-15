<script lang="ts">
  import type { Snippet } from 'svelte';
  export interface SettingsRowIds { labelId: string; hintId: string | undefined }
  interface Props { title: string; subtitle?: string | null; settingId?: string; children?: Snippet<[SettingsRowIds]> }
  let { title, subtitle, settingId, children }: Props = $props();
  const id = $props.id();
  const ids = $derived<SettingsRowIds>({ labelId: `${id}-label`, hintId: subtitle ? `${id}-hint` : undefined });
</script>
<div class="row" data-setting-id={settingId}>
  <div class="text">
    <span id={ids.labelId} class="title">{title}</span>
    {#if subtitle}<span id={ids.hintId} class="subtitle">{subtitle}</span>{/if}
  </div>
  {#if children}<div class="control">{@render children(ids)}</div>{/if}
</div>
<style>
  .row {
    display:flex;
    align-items:center;
    gap:18px;
    min-width:0;
    min-height:28px;
    transition:background-color 140ms ease, box-shadow 220ms ease;
  }
  .row:hover { background:rgb(255 255 255 / 2%); }
  .row:global([data-highlighted='true']) {
    background:color-mix(in srgb, var(--sideb-accent, #a33d45) 18%, transparent);
    box-shadow:inset 3px 0 0 var(--sideb-highlight, #d06c70);
  }
  .text { display:flex; flex-direction:column; gap:3px; flex:1 1 auto; min-width:0; }
  .title { font-size:13.5px; font-weight:500; line-height:18px; color:#f4f4f7; letter-spacing:-0.006em; }
  .subtitle { font-size:12px; line-height:17px; color:rgb(255 255 255 / 54%); }
  .control { display:flex; align-items:center; gap:8px; flex:none; max-width:58%; }
</style>
