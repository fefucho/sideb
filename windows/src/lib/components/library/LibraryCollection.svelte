<script lang="ts">
  import { getContext, setContext } from 'svelte';
  import { t, language } from '$lib/i18n';
  import { providerText } from '$lib/i18n/presentation';
  import { libraryRow } from '$lib/library/row';
  import { MENU_CONTEXT, type MenuMove, type MenuService } from '$lib/menu/types';
  import type { BrowseCardDto } from '$lib/types';
  import MediaCard from '../common/MediaCard.svelte';

  /** Library card or list row with its pin on the item itself: over the cover, or beside «…» in the list (BIB-06, BIB-07). */
  interface Props {
    card: BrowseCardDto; list: boolean; pinned: boolean;
    /** Order of the pinned shelf; it lives in the «…» menu. */
    move?: MenuMove;
    onTogglePin: () => void; onOpen: () => void; onOpenArtist?: (id: string) => void; onOpenAlbum?: (id: string) => void;
  }
  let { card, list, pinned, move, onTogglePin, onOpen, onOpenArtist, onOpenAlbum }: Props = $props();
  const menu = getContext<MenuService | undefined>(MENU_CONTEXT);
  if (menu) setContext<MenuService>(MENU_CONTEXT, { open: (event, target, origin) => menu.open(event, target, move ? { ...origin, move } : origin) });
  const row = $derived(list ? libraryRow(card) : null);
  const shown = $derived(row ? { ...card, subtitle: row.credits } : card);
</script>

<div class="collection-item" class:list class:pinned class:artist={card.kind === 'artist'}>
  <MediaCard card={shown} layout={list ? 'compact' : 'vertical'} summary={row ? providerText(row.detail, $language) || null : null} {onOpen} {onOpenArtist} {onOpenAlbum} />
  <button type="button" class="pin" aria-pressed={pinned} aria-label={$t(pinned ? 'library.unpin' : 'library.pin', [card.title])} title={$t(pinned ? 'library.unpin' : 'library.pin', [card.title])} onclick={onTogglePin}>
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m16 3 5 5-3 1-4 4v4l-2 2-3-5-5-3 2-2h4l4-4zM9 15l-6 6"/></svg>
  </button>
</div>

<style>
  .collection-item { position:relative; min-width:0; }
  /* Same disc as the «…» of the cover, in the opposite corner. */
  .pin { position:absolute; top:8px; left:8px; z-index:1; display:grid; place-items:center; box-sizing:border-box; width:34px; height:34px; padding:0; border:1px solid rgb(255 255 255 / 14%); border-radius:50%; color:#fff; background:rgb(22 22 26 / 82%); cursor:pointer; opacity:0; pointer-events:none; transition:opacity .15s, background-color .15s; }
  .pin svg { width:16px; height:16px; fill:none; stroke:currentColor; stroke-width:1.8; stroke-linecap:round; stroke-linejoin:round; }
  .pin:hover { background:rgb(52 52 58 / 94%); }
  .pinned .pin { color:var(--sideb-highlight); } .pinned .pin svg { fill:currentColor; }
  .pinned .pin, .collection-item:hover .pin, .collection-item:focus-within .pin { opacity:1; pointer-events:auto; }
  .pin:focus-visible { outline:2px solid #fff; outline-offset:-3px; }
  @media (hover:none) { .pin { opacity:1; pointer-events:auto; } }
  @media (prefers-reduced-motion:reduce) { .pin { transition:none; } }

  /* List: 60px rows whose cover stays on the page margin; the highlight reaches 8px past it on both sides. */
  .list { height:60px; margin-inline:-8px; }
  .list :global(.media-card.compact) { box-sizing:border-box; height:60px; gap:12px; padding-inline:8px 84px; }
  .list :global(.compact .copy) { display:grid; flex:1; grid-template-columns:minmax(0,5fr) minmax(0,3fr) minmax(90px,1fr); align-items:center; column-gap:20px; padding:0; }
  .list.artist :global(.compact .copy) { grid-template-columns:minmax(0,1fr) minmax(110px,auto); } .list.artist :global(.compact .metadata-line) { display:none; }
  .list :global(.compact h3) { font-size:14px; }
  .list :global(.compact .metadata-line) { margin:0; } .list :global(.compact .credits) { font-size:13px; }
  .list :global(.compact .summary) { margin:0; font-size:13px; text-align:right; white-space:nowrap; grid-column:-2; }
  .list :global(.compact-menu) { top:15px; right:8px; width:30px; height:30px; background:none; color:#c3c3cb; } .list :global(.compact-menu:hover) { color:#fff; background:var(--sideb-surface-hover); }
  .list .pin { top:15px; right:42px; left:auto; width:30px; height:30px; border:0; border-radius:6px; color:#c3c3cb; background:none; } .list .pin:hover { color:#fff; background:var(--sideb-surface-hover); }
  .list.pinned .pin { color:var(--sideb-highlight); }
  @container library (width < 620px) {
    .list:not(.artist) :global(.compact .copy) { grid-template-columns:minmax(0,1fr) auto; grid-template-rows:auto auto; row-gap:2px; }
    .list :global(.compact .title-row), .list :global(.compact .metadata-line) { grid-column:1; } .list :global(.compact .summary) { grid-row:1 / 3; grid-column:2; }
    .list.artist :global(.compact .summary) { grid-row:1; }
  }
</style>
