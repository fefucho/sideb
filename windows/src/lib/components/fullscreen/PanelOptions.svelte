<script lang="ts">
  import type { Snippet } from 'svelte';
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import MoreIcon from '$lib/components/common/MoreIcon.svelte';
  /**
   * The «…» of Letras and Genius: one button, one menu, one place (FUL-09). It never scrolls with the text. By default it
   * sits in the panel's top right corner; the fullscreen player moves it to the tab line with `--panel-options-*`.
   */
  interface Props { label: string; open: boolean; button?: HTMLButtonElement; children: Snippet }
  let { label, open = $bindable(), button = $bindable(), children }: Props = $props();
  let root: HTMLDivElement;
  function close() { open = false; button?.focus(); }
  function outside(event: PointerEvent) { if (open && !event.composedPath().includes(root)) open = false; }
</script>

<svelte:window onpointerdown={outside} />
<div class="options" bind:this={root}>
  <button bind:this={button} class="more" type="button" aria-label={label} title={label} aria-expanded={open} onclick={() => open = !open}><MoreIcon /></button>
  {#if open}
    <div use:liquidGlass={'sheet'} class="menu" role="dialog" tabindex="-1" aria-label={label} onkeydown={event => { if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); close(); } }}>{@render children()}</div>
  {/if}
</div>

<style>
  .options { position:absolute; top:var(--panel-options-top, 4px); right:var(--panel-options-right, var(--panel-inset, 12px)); bottom:8px; z-index:3; pointer-events:none; }
  .options > * { pointer-events:auto; }
  .more { display:grid; place-items:center; width:var(--panel-options-size, 32px); height:var(--panel-options-size, 32px); padding:0; border:0; border-radius:50%; color:rgb(255 255 255 / 75%); background:rgb(255 255 255 / 9%); cursor:pointer; }
  .more:hover, .more[aria-expanded=true] { color:#fff; background:rgb(255 255 255 / 16%); }
  .more:focus-visible { outline:2px solid white; outline-offset:3px; }
  .menu { position:absolute; top:calc(var(--panel-options-size, 32px) + 8px); right:0; display:flex; flex-direction:column; gap:4px; box-sizing:border-box; width:286px; max-height:calc(100% - var(--panel-options-size, 32px) - 8px); overflow:auto; padding:10px; border:1px solid rgb(255 255 255 / 14%); border-radius:12px; color:#fff; background:#29292e; box-shadow:0 8px 28px #0008; font-size:13px; }
  .menu :global(button) { padding:8px 10px; border:0; border-radius:7px; color:inherit; background:transparent; font:inherit; text-align:start; cursor:pointer; }
  .menu :global(button:hover:not(:disabled)) { background:rgb(255 255 255 / 10%); } .menu :global(button[aria-pressed=true]) { background:rgb(255 255 255 / 15%); } .menu :global(button:disabled) { opacity:.4; cursor:default; }
  .menu :global(label) { display:flex; align-items:center; flex-wrap:wrap; gap:6px; padding:6px 10px; }
  .menu :global(select) { max-width:150px; margin-inline-start:auto; padding:5px 8px; border:1px solid rgb(255 255 255 / 18%); border-radius:7px; color:inherit; background:#29292e; font:inherit; }
  .menu :global(input[type=checkbox]) { accent-color:var(--sideb-accent); } .menu :global(input[type=range]) { flex:1 1 70px; min-width:70px; max-width:125px; accent-color:var(--sideb-highlight); } .menu :global(small) { padding:6px 10px; opacity:.65; }
  .menu :global(:is(button,input,select):focus-visible) { outline:2px solid white; outline-offset:-1px; }
  @media (forced-colors:active) { .menu { color:CanvasText; background:Canvas; } }
</style>
