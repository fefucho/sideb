<script lang="ts">
  import '$lib/styles/controls.css';
  import { t } from '$lib/i18n';
  import type { TrackOrder } from '$lib/detail/projection';
  import SortMenu from './SortMenu.svelte';
  let { query = $bindable(''), order = $bindable<TrackOrder>('custom'), allowOrder = true, busy = false, savedSort, onSaveSort }:
    { query?: string; order?: TrackOrder; allowOrder?: boolean; busy?: boolean; savedSort?: string | null; onSaveSort?: (sort: string) => void } = $props();
  let editor: HTMLInputElement;
  /** Without room for the field it is a magnifier that opens over the secondary buttons; the same input stays mounted. */
  let focused = $state(false);
  const open = $derived(focused || Boolean(query));
  function reveal() { focused = true; editor.classList.add('shown'); editor.focus(); editor.classList.remove('shown'); }
  function clear() { if (query) { query = ''; reveal(); } else editor.blur(); }
</script>
<div class="track-tools" data-search-open={open || undefined}>
  <div class="filter" class:open role="search">
    <button type="button" class="glass" tabindex={open ? -1 : 0} aria-label={$t('detail.search.songsInCollection')} title={$t('detail.search.songs')} onclick={reveal}><svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="7" cy="7" r="4.3" /><path d="m10.3 10.3 3.2 3.2" /></svg></button>
    <input bind:this={editor} bind:value={query} spellcheck="false" autocomplete="off" placeholder={$t('detail.search.songs')} aria-label={$t('detail.search.songsInCollection')} onfocus={() => focused = true} onblur={() => focused = false} onkeydown={event => { if(event.key === 'Escape') { event.preventDefault(); editor.blur(); } }} />
    <button type="button" class="clear" class:empty={!query} tabindex={query ? 0 : -1} aria-label={$t('detail.search.clear')} onpointerdown={event => event.preventDefault()} onclick={clear}><svg viewBox="0 0 16 16" aria-hidden="true"><path d="m4.5 4.5 7 7m0-7-7 7" /></svg></button>
  </div>
  {#if allowOrder}<SortMenu {order} disabled={busy} {savedSort} onOrder={value => order = value} {onSaveSort} />{/if}
</div>
<style>
  .track-tools { display:flex; flex:1; align-items:center; justify-content:flex-end; gap:8px; min-width:0; }
  .filter { box-sizing:border-box; display:flex; flex:0 1 240px; align-items:center; min-width:40px; height:40px; border:1px solid var(--control-border); border-radius:var(--control-radius); color:var(--control-foreground); background:var(--control-surface); transition:background-color var(--control-transition),border-color var(--control-transition); }
  .filter:hover { background:var(--control-hover); } .filter:focus-within { border-color:color-mix(in srgb,var(--sideb-highlight) 70%,transparent); }
  button { display:grid; flex:none; place-items:center; width:38px; height:38px; padding:0; border:0; border-radius:50%; color:var(--control-muted); background:none; cursor:pointer; }
  svg { width:17px; height:17px; fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; }
  input { flex:1; width:0; min-width:0; height:100%; padding:0; border:0; outline:0; color:inherit; background:none; font:inherit; font-size:14px; text-overflow:ellipsis; } input::placeholder { color:var(--control-muted); opacity:1; }
  .clear { width:28px; height:28px; margin-inline-end:5px; } .clear svg { width:14px; height:14px; } .clear:hover { color:#fff; background:var(--sideb-surface-hover); } .empty { display:none; }
  button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:-2px; }
  @container collection-column (min-width:264px) and (max-width:559px) {
    .filter:not(.open) { flex:none; width:40px; } .filter:not(.open) input:not(:global(.shown)) { visibility:hidden; flex:none; } .filter:not(.open) .glass { color:var(--control-foreground); }
    .filter.open { flex:1; } .open .empty { display:grid; }
  }
</style>
