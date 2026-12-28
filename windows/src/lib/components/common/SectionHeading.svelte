<script lang="ts">
  import type { Snippet } from 'svelte';
  import { t } from '$lib/i18n';
  import { appearance } from '$lib/appearance/preferences';
  import type { RailControls } from '$lib/horizontal/rail';

  /** One title line for every shelf: same size, same «Ver todo ›» ending at the page margin, ‹ › of its row (GEN-16). */
  interface Props {
    title: string;
    onMore?: () => void;
    rail?: RailControls;
    /** Extra text next to the title (a count, for example). */
    detail?: string;
    actions?: Snippet;
    id?: string;
  }
  let { title, onMore, rail, detail, actions, id }: Props = $props();
  const idle = { subscribe: (run: (value: { leading: boolean; trailing: boolean; label: string }) => void) => { run({ leading: false, trailing: false, label: '' }); return () => {}; } };
  const sides = $derived(rail ?? idle);
  const arrows = $derived(Boolean(rail) && $appearance.railArrows === 'title' && ($sides.leading || $sides.trailing));
</script>

<header class="section-heading">
  <h2 {id}>{title}</h2>{#if detail}<span class="detail">{detail}</span>{/if}
  <span class="space"></span>
  {@render actions?.()}
  {#if onMore}<button type="button" class="more" aria-label={`${$t('home.see_all')}: ${title}`} onclick={onMore}>{$t('home.see_all')}<svg viewBox="0 0 12 12" aria-hidden="true"><path d="m4.5 2.5 3.5 3.5-3.5 3.5" /></svg></button>{/if}
  {#if arrows}<div class="arrows">
    <button type="button" data-horizontal-arrow="previous" aria-label={$t('windows.carousel.previous', [$sides.label || title])} aria-disabled={!$sides.leading} onclick={() => rail?.move(-1)}><svg viewBox="0 0 20 20" aria-hidden="true"><path d="m12 4-6 6 6 6" /></svg></button>
    <button type="button" data-horizontal-arrow="next" aria-label={$t('windows.carousel.next', [$sides.label || title])} aria-disabled={!$sides.trailing} onclick={() => rail?.move(1)}><svg viewBox="0 0 20 20" aria-hidden="true"><path d="m8 4 6 6-6 6" /></svg></button>
  </div>{/if}
</header>

<style>
  .section-heading { box-sizing:border-box; display:flex; align-items:center; gap:10px; min-width:0; height:var(--section-heading-height); padding-inline:var(--section-heading-inset, 0px); }
  h2 { min-width:0; margin:0; overflow:hidden; font-size:20px; line-height:26px; font-weight:700; text-overflow:ellipsis; white-space:nowrap; }
  .detail { flex:none; color:var(--control-muted); font-size:13px; }
  .space { flex:1; min-width:0; }
  button { flex:none; border:0; background:none; color:var(--control-muted); font:inherit; cursor:pointer; }
  .more { display:inline-flex; align-items:center; gap:3px; height:32px; margin-inline-end:-4px; padding:0 4px; border-radius:8px; font-size:13px; font-weight:600; white-space:nowrap; }
  .more svg { width:12px; height:12px; fill:none; stroke:currentColor; stroke-width:1.6; stroke-linecap:round; stroke-linejoin:round; }
  .arrows { display:flex; flex:none; gap:4px; margin-inline:6px -4px; }
  .arrows button { display:grid; place-items:center; width:30px; height:30px; padding:0; border-radius:50%; background:var(--sideb-surface); }
  .arrows svg { width:16px; height:16px; fill:none; stroke:currentColor; stroke-width:1.9; stroke-linecap:round; stroke-linejoin:round; }
  .section-heading:dir(rtl) svg { transform:scaleX(-1); }
  button:hover { color:#fff; } .arrows button:hover { background:var(--sideb-surface-hover); }
  .arrows button[aria-disabled=true] { opacity:.35; cursor:default; background:var(--sideb-surface); color:var(--control-muted); }
  button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:2px; }
  @media (pointer:coarse) { .arrows button { width:40px; height:40px; } }
  @media (forced-colors:active) { button { color:ButtonText; } .arrows button { border:1px solid ButtonText; } .arrows button[aria-disabled=true] { color:GrayText; border-color:GrayText; opacity:1; } }
</style>
