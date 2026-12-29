<script lang="ts">
  import { t, text, language } from '$lib/i18n';
  import { formatPlayCount } from '$lib/detail/playCount';
  import { getContext, onMount, tick } from 'svelte';
  import type { SongDto } from '$lib/types';
  import LikeIcon from './LikeIcon.svelte';
  import { MEDIA_CONTEXT, type MediaService } from '$lib/player/media';
  import { MENU_CONTEXT, type MenuMove, type MenuOrigin, type MenuService } from '$lib/menu/types';
  import ArtistCredits from '$lib/components/ArtistCredits.svelte';
  import FeaturedTrackTitle from '$lib/components/FeaturedTrackTitle.svelte';
  import MoreIcon from './MoreIcon.svelte';
  import TrackArtwork from './TrackArtwork.svelte';
  import TrackActivity from './TrackActivity.svelte';
  import { occurrenceKey, readyRange, selectionFor, trackSegments, visibleTrackRange } from './trackList';
  import { locateTail, type TrackSpan } from '$lib/detail/aheadPages';
  import { ListMotion, REST_DELAY } from '$lib/scroll/listMotion';

  interface Props {
    active?: boolean; items: SongDto[]; source?: { kind: string; id: string }; indexOffset?: number; occurrenceIndices?: number[]; occurrenceKeys?: string[];
    currentTrackId: string | null; isPlaying: boolean; onPlay: (index: number) => void;
    onOpenArtist?: (id: string) => void; onOpenAlbum?: (id: string) => void;
    hideAlbumColumn?: boolean; showAlbumInSubtitle?: boolean; numbered?: boolean; flush?: boolean;
    origin?: MenuOrigin; /** `move` carries the row's reorder steps, which live in the «…» menu instead of in per-row buttons (PLA-11). */
    onContextMenu?: (event: MouseEvent | KeyboardEvent, track: SongDto, move?: MenuMove) => void;
    onRemoveTrack?: (track: SongDto) => void;
    onMoveTrack?: (setVideoId: string, successorSetVideoId: string | null) => void;
    canReorder?: boolean; mutationPending?: boolean; detail?: boolean;
    likedIds?: Set<string>; pendingIds?: Set<string>; onToggleLike?: (track: SongDto) => void;
    /** Album and artist detail: a column with each song's abbreviated play count, when the provider sends it. */
    showPlayCount?: boolean;
    /** Songs the list knows it has after `items`: empty places, or pages read out of order. */
    tail?: TrackSpan<SongDto>[];
    /** The visible rows (first, last) include songs that were never requested. */
    onNeedRows?: (first: number, last: number) => void;
  }
  let { active=true, items, source, indexOffset = 0, currentTrackId, isPlaying, onPlay, onOpenArtist, onOpenAlbum,
    hideAlbumColumn = false, showAlbumInSubtitle = false, numbered = true, flush = false, origin = {},
    onContextMenu, onRemoveTrack, onMoveTrack, canReorder = false, mutationPending = false, occurrenceIndices, occurrenceKeys,
    detail = false, likedIds, pendingIds, onToggleLike, showPlayCount = false, tail = [], onNeedRows }: Props = $props();
  const media = getContext<MediaService | undefined>(MEDIA_CONTEXT);
  const menu = getContext<MenuService | undefined>(MENU_CONTEXT);
  let root: HTMLDivElement;
  let selected = $state(new Set<string>());
  let anchorKey = $state<string | null>(null);
  let focusedKey = $state<string | null>(null);
  let draggingKey = $state<string | null>(null);
  let draggingSetVideoId = $state<string | null>(null);
  let awake = $state(false);
  let range = $state<[number, number]>([0, 40]);
  let visibleRange = $state<[number, number]>([0, 0]);
  let ready = $state<[number, number]>([0, 40]);
  /** Table width, not window width: the playback sidebar takes room the window size does not show (LAT-03). 0 = not measured yet. */
  let tableWidth = $state(0);
  let measure = () => {};
  const keys = $derived(occurrenceKeys ?? items.map(occurrenceKey));
  const rowHeight = $derived(detail ? 58 : 52);
  const count = $derived(items.length + tail.reduce((sum, span) => sum + span.count, 0));
  function trackAt(index: number): SongDto | null {
    if (index < items.length) return items[index];
    const found = locateTail(tail, index - items.length);
    return found?.span.items?.[found.offset] ?? null;
  }
  const keyAt = (index: number) => keys[index] ?? `row:${index}`;
  function sourceIndex(index: number) { return occurrenceIndices?.[index] ?? index + indexOffset; }
  const anchor = $derived(Math.max(0, anchorKey === null ? 0 : keys.indexOf(anchorKey)));
  const focusedIndex = $derived(focusedKey === null ? -1 : focusedKey.startsWith('row:') ? Number(focusedKey.slice(4)) : keys.indexOf(focusedKey));
  const draggingIndex = $derived(draggingKey === null ? -1 : keys.indexOf(draggingKey));
  const fallbackActiveIndex = $derived(items.findIndex(track => track.videoId === currentTrackId));
  function rowActive(index: number) {
    // An explicit occurrence decision takes precedence over the ID-only fallback.
    const track = trackAt(index);
    if (!track) return false;
    return media ? media.rowActive(track, sourceIndex(index), source) : index === fallbackActiveIndex;
  }
  const virtual = $derived(count > 160);
  const segments = $derived(trackSegments(count, virtual ? range : [0, count], [focusedIndex, draggingIndex]));
  /** Too fast to read: the row keeps its place and is drawn when the list slows down. */
  const drawn = (index: number) => !virtual || index >= ready[0] && index < ready[1] || index === focusedIndex || index === draggingIndex;
  const albumFits = $derived(tableWidth === 0 || tableWidth >= 700);
  const hasAlbum = $derived(!hideAlbumColumn && !showAlbumInSubtitle && albumFits && items.some(track => Boolean(track.album)));
  /** From 1100 px of table the artist gets its own column, like Mac; below that it stays under the title (GEN-12). */
  const hasArtist = $derived(hasAlbum && tableWidth >= 1100);
  /** In the narrowest page the title needs the room of the short data more (FIX-431). */
  const dataFits = $derived(tableWidth === 0 || tableWidth >= 400);
  const hasDuration = $derived(dataFits && items.some(track => Boolean(track.duration)));
  const playCounts = $derived(showPlayCount ? items.map(track => formatPlayCount(track.playCount, $language, (key, args, lang) => text(key, args, lang))) : []);
  const hasPlays = $derived(dataFits && playCounts.some(Boolean));
  const columnCount = $derived(3 + [hasArtist, hasAlbum, hasPlays, hasDuration].filter(Boolean).length);
  /** Fixed, so filtering, sorting or an owned playlist never shifts the columns (PLA-06, PLA-17). */
  const actionWidth = $derived(onToggleLike ? 76 : 44);
  const lastEnd = $derived(segments.at(-1)?.[1] ?? 0);
  const entries = $derived(segments.flatMap(([start, end], segmentIndex) => Array.from({ length: end - start }, (_, localIndex) => ({ index: start + localIndex, gap: localIndex === 0 ? start - (segments[segmentIndex - 1]?.[1] ?? 0) : 0 }))));

  function activate(index: number, event: MouseEvent) {
    if (index >= items.length) { selected = new Set(); onPlay(index); return; }
    const selection = selectionFor(keys, selected, index, anchor, event.shiftKey, event.ctrlKey || event.metaKey);
    selected = selection.activate ? new Set() : selection.selected; anchorKey = keys[selection.anchor];
    if (!selection.activate) return;
    const isRowActive = rowActive(index);
    if (isRowActive && media?.state().isLoading) return;
    if (isRowActive && media) media.toggle(); else onPlay(index);
    if (event.detail > 0) root.focus();
  }
  function rowClick(event: MouseEvent, index: number) {
    if ((event.target as HTMLElement).closest('button,a,input,select,[role=button],[role=link]')) return;
    activate(index, event);
  }
  function openMenu(event: MouseEvent | KeyboardEvent, track: SongDto, index: number) {
    event.preventDefault();
    const move: MenuMove | undefined = canReorder && onMoveTrack && track.setVideoId && !mutationPending ? {
      up: index > 0 ? () => reorderBefore(track, index - 1) : undefined,
      down: index < items.length - 1 ? () => reorderBefore(track, index + 2) : undefined,
    } : undefined;
    if (onContextMenu) onContextMenu(event, track, move); else menu?.open(event, { kind: 'song', song: track }, move ? { ...origin, move } : origin);
  }
  const focusable = 'button:not(:disabled),[role=button],[role=link]';
  function reorderBefore(track: SongDto, index: number) {
    if (!canReorder || !track.setVideoId || !onMoveTrack || mutationPending) return;
    const successor = items[index]?.setVideoId ?? null;
    if (successor !== track.setVideoId) onMoveTrack(track.setVideoId, successor);
  }
  function dropOn(event: DragEvent, index: number) {
    if (!draggingSetVideoId) return;
    event.preventDefault();
    const sourceTrack = items.find(track => track.setVideoId === draggingSetVideoId);
    const bounds = (event.currentTarget as HTMLElement).getBoundingClientRect();
    if (sourceTrack) reorderBefore(sourceTrack, event.clientY > bounds.top + bounds.height / 2 ? index + 1 : index);
    draggingSetVideoId = null; draggingKey = null;
  }
  async function keydown(event: KeyboardEvent, index: number) {
    const track = trackAt(index);
    if (!track) return;
    if (event.key === 'Tab' && virtual) {
      const row = event.currentTarget as HTMLTableRowElement;
      const buttons = [...row.querySelectorAll<HTMLElement>(focusable)];
      const boundary = event.shiftKey ? buttons[0] : buttons.at(-1);
      const next = index + (event.shiftKey ? -1 : 1);
      if (event.target === boundary && next >= 0 && next < items.length && !entries.some(entry => entry.index === next)) {
        event.preventDefault();
        const nextKey = keys[next]; focusedKey = nextKey;
        await tick();
        const adjacentButtons = findRow(nextKey)?.querySelectorAll<HTMLElement>(focusable);
        const button = event.shiftKey ? adjacentButtons?.[adjacentButtons.length - 1] : adjacentButtons?.[0];
        button?.focus({ preventScroll: true }); button?.scrollIntoView({ block: 'nearest' });
      }
      return;
    }
    if (event.key === 'ContextMenu' || event.shiftKey && event.key === 'F10') { openMenu(event, track, index); return; }
    if (event.altKey && canReorder && (event.key === 'ArrowUp' || event.key === 'ArrowDown')) {
      event.preventDefault();
      if (event.key === 'ArrowUp' && index > 0) reorderBefore(track, index - 1);
      if (event.key === 'ArrowDown' && index < items.length - 1) reorderBefore(track, index + 2);
      return;
    }
    if (event.ctrlKey || event.metaKey || event.altKey || !['ArrowUp','ArrowDown','Home','End'].includes(event.key)) return;
    event.preventDefault();
    const next = event.key === 'Home' ? 0 : event.key === 'End' ? items.length - 1 : Math.max(0, Math.min(count - 1, index + (event.key === 'ArrowUp' ? -1 : 1)));
    if (!trackAt(next)) return;
    if (event.shiftKey && next < items.length) selected = selectionFor(keys, selected, next, anchor, true, false).selected;
    const nextKey = keyAt(next); focusedKey = nextKey;
    await tick();
    const button = findRow(nextKey)?.querySelector<HTMLElement>('.title-text');
    button?.focus({ preventScroll: true }); button?.scrollIntoView({ block: 'nearest' });
  }
  function findRow(key: string) {
    return [...root.querySelectorAll<HTMLTableRowElement>('[data-occurrence-key]')].find(row => row.dataset.occurrenceKey === key);
  }
  function viewport(node: HTMLDivElement, enabled: boolean) {
    if(!enabled)return {update(next:boolean){if(next){const owner=viewport(node,true);this.destroy=owner.destroy;this.update=owner.update;}},destroy(){}};
    let parent = node.parentElement;
    while (parent && !/(auto|scroll)/.test(getComputedStyle(parent).overflowY)) parent = parent.parentElement;
    const scroller = parent;
    const target = scroller ?? window;
    let frame = 0, rest: ReturnType<typeof setTimeout> | undefined;
    const motion = new ListMotion();
    const update = () => {
      const box = node.getBoundingClientRect();
      const view = scroller?.getBoundingClientRect();
      const top = view?.top ?? 0;
      const height = view?.height ?? window.innerHeight;
      tableWidth = node.clientWidth;
      const relativeTop = Math.max(0, top - box.top);
      const intersection = Math.max(0, Math.min(top + height, box.bottom) - Math.max(top, box.top));
      range = visibleTrackRange(count, relativeTop, height, rowHeight);
      ready = readyRange(range, ready, motion.fast);
      visibleRange = intersection > 0 ? visibleTrackRange(count, relativeTop, intersection, rowHeight, 0) : [0, 0];
      if (onNeedRows && !motion.fast && visibleRange[1] > items.length && Array.from({ length: visibleRange[1] - visibleRange[0] }, (_, offset) => visibleRange[0] + offset).some(index => !trackAt(index))) onNeedRows(...visibleRange);
    };
    const schedule = () => { if (!frame) frame = requestAnimationFrame(() => { frame = 0; update(); }); };
    const scrolled = () => {
      motion.moved(scroller ? scroller.scrollTop : window.scrollY, performance.now());
      clearTimeout(rest); rest = setTimeout(() => { motion.rest(); schedule(); }, REST_DELAY);
      schedule();
    };
    measure = schedule;
    const resize = new ResizeObserver(schedule); resize.observe(node); if (scroller) resize.observe(scroller);
    target.addEventListener('scroll', scrolled, { passive: true }); window.addEventListener('resize', schedule); update();
    const destroy = () => { cancelAnimationFrame(frame); clearTimeout(rest); resize.disconnect(); target.removeEventListener('scroll', scrolled); window.removeEventListener('resize', schedule); measure = () => {}; };
    return { update(next:boolean) { if(!next) { destroy(); const suspended=viewport(node,false); this.destroy=suspended.destroy; this.update=suspended.update; } }, destroy };
  }
  $effect(() => { items; tail; rowHeight; if(active)measure(); });
  $effect(() => { currentTrackId; selected = new Set(); });
  let mounted=$state(false);
  onMount(() => { mounted=true; });
  $effect(() => {
    if(!mounted||!active){awake=false;return;}
    const sync = () => awake = !document.hidden && document.hasFocus(); sync();
    document.addEventListener('visibilitychange', sync); window.addEventListener('focus', sync); window.addEventListener('blur', sync);
    return () => { document.removeEventListener('visibilitychange', sync); window.removeEventListener('focus', sync); window.removeEventListener('blur', sync); };
  });
</script>

<!-- The region retains focus after pointer playback; Space is handled by the app shortcut. -->
<!-- svelte-ignore a11y_no_noninteractive_tabindex -->
<div bind:this={root} use:viewport={active} class="table-scroll" class:flush class:detail style={`--row-height:${rowHeight}px`} tabindex="0" role="region" aria-label={$t('search.filter.songs')}
  onfocusin={event => focusedKey = (event.target as HTMLElement).closest<HTMLElement>('[data-occurrence-key]')?.dataset.occurrenceKey ?? null}
  onfocusout={event => { if (!(event.relatedTarget instanceof Node) || !root.contains(event.relatedTarget)) focusedKey = null; }}>
  <table aria-label={$t('search.filter.songs')} aria-rowcount={count} class:with-album={hasAlbum} class:with-artist={hasArtist} class:reorderable={canReorder} style={`--track-actions-width:${actionWidth}px`}>
    <colgroup><col class="index-column" /><col />{#if hasArtist}<col class="artist-column" />{/if}{#if hasAlbum}<col class="album-column" />{/if}{#if hasPlays}<col class="plays-column" />{/if}{#if hasDuration}<col class="duration-column" />{/if}<col class="actions-column" /></colgroup>
    {#if detail}<thead><tr><th class="index"></th><th class="track-cell">{$t('windows.ui.songArtist')}</th>{#if hasArtist}<th class="artist-cell">{$t('windows.track.artist')}</th>{/if}{#if hasAlbum}<th class="album-cell">{$t('metadata.album')}</th>{/if}
      {#if hasPlays}<th class="plays" title={$t('windows.track.plays')}><svg viewBox="0 0 20 20" aria-hidden="true"><path d="M7 5.5v9l7-4.5z" /></svg><span class="sr-only">{$t('windows.track.plays')}</span></th>{/if}
      {#if hasDuration}<th class="duration" title={$t('detail.track.duration')}><svg viewBox="0 0 20 20" aria-hidden="true"><circle cx="10" cy="10" r="6.5" /><path d="M10 6.2V10l2.6 1.7" /></svg><span class="sr-only">{$t('detail.track.duration')}</span></th>{/if}<th class="actions"></th></tr></thead>{/if}
    <tbody>
      {#each entries as entry (keyAt(entry.index))}
          {@const index = entry.index}
          {@const track = drawn(index) ? trackAt(index) : null}
          {#if entry.gap > 0}<tr class="spacer" aria-hidden="true"><td colspan={columnCount} style={`height:${entry.gap * rowHeight}px`}></td></tr>{/if}
          {#if !track}
          <tr class="placeholder" data-index={index} aria-rowindex={index + 1} aria-hidden="true"><td class="index"></td><td class="track-cell" colspan={columnCount - 1}><div class="track-content"><i style={`width:${detail ? 44 : 40}px;height:${detail ? 44 : 40}px`}></i></div></td></tr>
          {:else}
          {@const active = rowActive(index)}
          {@const movable = canReorder && Boolean(track.setVideoId) && !mutationPending}
          <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
          <tr class="track-row" class:active class:selected={selected.has(keyAt(index))} class:dragging={draggingSetVideoId !== null && draggingSetVideoId === track.setVideoId}
            data-index={index} data-occurrence-key={keyAt(index)} aria-rowindex={index + 1} onclick={event => rowClick(event, index)} onkeydown={event => keydown(event, index)}
            oncontextmenu={event => openMenu(event, track, index)} draggable={movable}
            ondragstart={event => { if ((event.target as HTMLElement).closest('[role=link]') || !canReorder || !track.setVideoId || mutationPending) { event.preventDefault(); return; } draggingKey = keyAt(index); draggingSetVideoId = track.setVideoId; event.dataTransfer?.setData('text/plain', track.setVideoId); if (event.dataTransfer) event.dataTransfer.effectAllowed = 'move'; }}
            ondragend={() => { draggingKey = null; draggingSetVideoId = null; }}
            ondragover={event => { if (draggingSetVideoId) { event.preventDefault(); if (event.dataTransfer) event.dataTransfer.dropEffect = 'move'; } }} ondrop={event => dropOn(event, index)}>
            <td class="index" class:movable><span class="position"><TrackActivity {active} playing={isPlaying} number={numbered ? index + 1 : undefined} awake={awake && index >= visibleRange[0] && index < visibleRange[1]} /></span>
              {#if movable}<svg class="grip" viewBox="0 0 20 20" aria-hidden="true"><title>{$t('windows.track.drag')}</title><path d="M7.5 5.5h.01M12.5 5.5h.01M7.5 10h.01M12.5 10h.01M7.5 14.5h.01M12.5 14.5h.01" /></svg>{/if}</td>
            <td class="track-cell"><div class="track-content">
              <TrackArtwork title={track.title} thumbnail={track.thumbnail} size={detail ? 44 : 40} {active} playing={isPlaying} pending={Boolean(active && media?.state().isLoading)} onPlay={event => activate(index, event)} />
              <div class="song-meta"><div class="song-title"><FeaturedTrackTitle {track} {onOpenArtist} onPlay={event => activate(index, event)} /></div>
                {#if !hasArtist}<div class="artist-line"><ArtistCredits {track} artistRuns={track.artistRuns} artists={track.artists} artistId={track.artistId} {onOpenArtist} album={showAlbumInSubtitle ? track.album : null} albumId={track.albumId} {onOpenAlbum} /></div>{/if}
              </div>
            </div></td>
            {#if hasArtist}<td class="artist-cell"><ArtistCredits {track} artistRuns={track.artistRuns} artists={track.artists} artistId={track.artistId} {onOpenArtist} /></td>{/if}
            {#if hasAlbum}<td class="album-cell">{#if track.albumId && onOpenAlbum}<button class="metadata-link" type="button" onclick={() => onOpenAlbum?.(track.albumId!)} title={track.album ?? ''}>{track.album}</button>{:else}<span title={track.album ?? ''}>{track.album}</span>{/if}</td>{/if}
            {#if hasPlays}<td class="plays">{#if playCounts[index]}<span aria-hidden="true" title={$t('detail.track.playsAX', [playCounts[index]])}>{playCounts[index]}</span><span class="sr-only">{$t('detail.track.playsAX', [playCounts[index]])}</span>{/if}</td>{/if}
            {#if hasDuration}<td class="duration">{track.duration ?? ''}</td>{/if}
            <td class="actions"><div class="action-group">
              {#if onToggleLike}{@const liked = likedIds?.has(track.videoId) ?? false}<button class="action-button like" class:liked type="button" disabled={pendingIds?.has(track.videoId)} aria-pressed={liked} aria-label={$t('windows.track.like', [track.title])} title={liked ? $t('windows.ui.removeLike') : $t('detail.track.like')} onclick={() => onToggleLike?.(track)}><LikeIcon filled={liked} size={16} /></button>{/if}
              <button class="action-button track-menu" type="button" aria-label={$t('common.moreOptionsFor', [track.title])} title={$t('menu.more_options')} onclick={event => openMenu(event, track, index)}><MoreIcon /></button>
            </div></td>
          </tr>
          {/if}
      {/each}
      {#if lastEnd < count}<tr class="spacer" aria-hidden="true"><td colspan={columnCount} style={`height:${(count - lastEnd) * rowHeight}px`}></td></tr>{/if}
    </tbody>
  </table>
</div>

<style>
  /* Columnas fijas para los datos cortos; título, artista y álbum se reparten el resto (5 : 3 : 3). */
  .index-column { width:38px; } .artist-column,.album-column { width:27%; } .with-album:not(.with-artist) .album-column { width:34%; }
  .plays-column { width:84px; } .duration-column { width:56px; } .actions-column { width:var(--track-actions-width); }
  .table-scroll { min-width:0; max-width:100%; padding:0 20px 0 16px; outline:none; } .table-scroll.flush { padding-inline:0; }
  .table-scroll:focus-visible { box-shadow:inset 0 0 0 2px var(--sideb-highlight); border-radius:7px; }
  table { width:100%; table-layout:fixed; border-collapse:separate; border-spacing:0; color:#aaaab1; font-size:12px; }
  td { box-sizing:border-box; height:52px; vertical-align:middle; border-block:1px solid transparent; }
  /* Cada título de columna usa el mismo relleno que sus datos, así quedan en línea (PLA-08). */
  th { box-sizing:border-box; height:32px; font-weight:500; font-size:12px; text-align:left; color:#aaaab1; }
  th svg { display:inline-block; width:16px; height:16px; fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; vertical-align:middle; }
  td,th { padding:0; } .index { padding-left:8px; } .track-cell { padding-inline:8px; } th.track-cell { padding-left:64px; }
  .artist-cell,.album-cell { padding-inline:12px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; } .plays { padding-right:16px; text-align:right; } .duration { padding-right:8px; text-align:right; } .actions { padding-left:8px; padding-right:8px; }
  .detail td { height:58px; } .detail .track-content { height:56px; } .detail :global(.play-control) { width:32px; height:32px; }
  .track-row:hover td { background:#ffffff08; } .track-row.active td { background:rgb(255 255 255 / 6.5%); border-block-color:rgb(255 255 255 / 9%); } .track-row.selected td { background:#ffffff0b; } .track-row.selected.active td { background:rgb(255 255 255 / 6.5%); }
  .track-row td:first-child { border-radius:7px 0 0 7px; border-left:1px solid transparent; } .track-row td:last-child { border-radius:0 7px 7px 0; border-right:1px solid transparent; }
  .track-row.active td:first-child,.track-row.active td:last-child { border-inline-color:rgb(255 255 255 / 9%); } .dragging { opacity:.42; }
  .index.movable { position:relative; cursor:grab; } .grip { position:absolute; top:50%; left:8px; width:20px; height:20px; transform:translateY(-50%); fill:none; stroke:#c3c3cb; stroke-width:2.2; stroke-linecap:round; opacity:0; pointer-events:none; }
  .track-row:hover .movable .grip { opacity:1; } .track-row:hover .movable .position { opacity:0; }
  .track-content { display:flex; align-items:center; gap:12px; min-width:0; height:50px; } .song-meta { display:flex; flex-direction:column; gap:3px; min-width:0; flex:1; }
  .song-title { min-width:0; color:#f2f2f4; font-size:14px; font-weight:500; } .artist-line { min-width:0; overflow:hidden; white-space:nowrap; font-size:12px; color:#a6a6ad; } .artist-cell { font-size:13px; }
  .metadata-link { display:block; max-width:100%; overflow:hidden; padding:0; border:0; background:none; color:#aaaab1; font:inherit; text-align:left; text-overflow:ellipsis; white-space:nowrap; cursor:pointer; } .metadata-link:hover { color:white; }
  .album-cell,.artist-cell { font-size:12.5px; } .duration,.plays { font-size:12.5px; white-space:nowrap; font-variant-numeric:tabular-nums; } .plays { color:#a6a6ad; }
  .sr-only { position:absolute; width:1px; height:1px; overflow:hidden; clip-path:inset(50%); white-space:nowrap; }
  .action-group { display:flex; align-items:center; justify-content:flex-end; gap:4px; }
  .action-button { display:grid; place-items:center; flex:none; width:28px; height:28px; padding:0; border:0; border-radius:6px; background:transparent; color:#aaaab1; cursor:pointer; opacity:0; }
  .track-row:hover .action-button,.track-row:focus-within .action-button,.action-button.liked { opacity:1; } .action-button:hover:not(:disabled) { background:var(--sideb-surface-hover); color:white; } .action-button:disabled { cursor:wait; color:#777; }
  .placeholder i { display:block; flex:none; border-radius:4px; background:#ffffff0f; }
  button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:1px; opacity:1; } .spacer td { padding:0; border:0; }
</style>
