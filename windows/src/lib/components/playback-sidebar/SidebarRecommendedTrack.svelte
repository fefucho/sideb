<script lang="ts">
  /*
   * PLAN-023 W5 - one recommended song row of the sidebar feed (macOS: NativeQueueTrackCellView
   * with setSidebarRecommendationAppearance). Internal to SidebarRecommendations.
   *
   * Actions are ordered dislike - like - "+" (FIX-297). "+" is always
   * visible and adds to the END of the native queue through `onAddToQueue`; it never
   * edits queue state itself. The row click is a button under the content (z-index -1), so the
   * glass surface above can never swallow it (FIX-292).
   */
  import { t } from '$lib/i18n';
  import { createMenuHandlers } from '$lib/menu/hooks';
  import type { SongDto } from '$lib/types';
  import TrackArtwork from '../common/TrackArtwork.svelte';
  import Hydrated from '../common/Hydrated.svelte';
  import FeaturedTrackTitle from '../FeaturedTrackTitle.svelte';
  import LikeIcon from '../common/LikeIcon.svelte';
  import DislikeIcon from '../common/DislikeIcon.svelte';
  import ArtistCredits from '../ArtistCredits.svelte';

  interface Props {
    id: string;
    index: number;
    song: SongDto;
    current: boolean;
    playing: boolean;
    loggedIn: boolean;
    liked: boolean;
    likePending: boolean;
    onActivate: (song: SongDto) => void;
    onAddToQueue: (song: SongDto) => void;
    onToggleLike?: (song: SongDto) => void;
    onDislike?: (song: SongDto) => void;
    onOpenArtist?: (id: string) => void;
    onOpenAlbum?: (id: string) => void;
    onSongContextMenu?: (event: MouseEvent, song: SongDto) => void;
  }
  let { id, index, song, current, playing, loggedIn, liked, likePending, onActivate, onAddToQueue, onToggleLike, onDislike, onOpenArtist, onOpenAlbum, onSongContextMenu }: Props = $props();
  const menu = createMenuHandlers()(() => ({ kind: 'song', song }), () => ({ view: 'recommendations' }));
  const activate = () => onActivate(song);
  function context(event: MouseEvent) { if (onSongContextMenu) onSongContextMenu(event, song); else menu.onContextMenu(event); }
  const stop = (event: Event) => event.stopPropagation();
</script>

<article class="sb-rec-track" class:current data-sidebar-row={id} data-sidebar-track={index} oncontextmenu={context}>
  <Hydrated>{#snippet place()}<span class="place" aria-hidden="true"></span>{/snippet}
  <button type="button" class="primary" aria-label={`${current && playing ? $t('player.pause') : $t('player.play')} ${song.title}`} aria-current={current ? 'true' : undefined} onclick={activate} onkeydown={menu.onKeyDown}></button>
  <TrackArtwork title={song.title} thumbnail={song.thumbnail} active={current} {playing} size={40} showPlayOverlay={false} onPlay={activate} />
  <div class="copy">
    <div class="title"><FeaturedTrackTitle track={song} {onOpenArtist} onPlay={activate} /></div>
    <div class="credits"><ArtistCredits track={song} artistRuns={song.artistRuns} artists={song.artists} artistId={song.artistId} {onOpenArtist} album={song.album} albumId={song.albumId} {onOpenAlbum} /></div>
  </div>
  <div class="actions">
    {#if loggedIn && onDislike}
      <button type="button" class="action dislike" data-sidebar-action="dislike" aria-label={$t('windows.sidebar.recommendationDislike', [song.title])} title={$t('windows.sidebar.recommendationDislike', [song.title])} onclick={event => { stop(event); onDislike?.(song); }}>
        <DislikeIcon />
      </button>
    {/if}
    <span class="duration">{song.duration ?? ''}</span>
    {#if loggedIn && onToggleLike}
      <button type="button" class="action like" class:liked data-sidebar-action="like" aria-pressed={liked} disabled={likePending} aria-label={liked ? $t('windows.queue.unlike', [song.title]) : $t('windows.queue.like', [song.title])} title={likePending ? $t('windows.ui.updatingLike') : liked ? $t('windows.ui.removeLike') : $t('detail.track.like')} onclick={event => { stop(event); onToggleLike?.(song); }}>
        <LikeIcon filled={liked} size={15} />
      </button>
    {/if}
    <button type="button" class="action add" data-sidebar-action="add" aria-label={$t('windows.queue.addEnd', [song.title])} title={$t('menu.add_to_queue')} onclick={event => { stop(event); onAddToQueue(song); }}>
      <svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 5v14M5 12h14" /></svg>
    </button>
  </div>
  </Hydrated>
</article>

<style>
  .sb-rec-track { position: relative; isolation: isolate; box-sizing: border-box; display: flex; align-items: center; gap: 10px; height: 54px; padding: 7px 14px 7px 14px; margin-inline: 6px; border-radius: 8px; min-width: 0; color: #fff; }
  .sb-rec-track:hover, .sb-rec-track:focus-within { background: rgb(255 255 255 / 8%); }
  .sb-rec-track.current { background: rgb(255 255 255 / 11%); }
  .primary { position: absolute; inset: 0; z-index: -1; width: 100%; padding: 0; border: 0; border-radius: 8px; background: transparent; cursor: pointer; }
  .primary:focus-visible { outline: 2px solid var(--sideb-highlight, #d06c70); outline-offset: -2px; }
  .copy { min-width: 0; flex: 1; pointer-events: none; }
  .place { width: 40px; height: 40px; border-radius: var(--sideb-track-artwork-radius, 4px); background: rgb(255 255 255 / 6%); }
  .copy :global(button), .copy :global(a) { pointer-events: auto; }
  .title { overflow: hidden; white-space: nowrap; font-size: 13px; line-height: 17px; font-weight: 500; color: rgb(255 255 255 / 95%); }
  .credits { margin-top: 1px; overflow: hidden; white-space: nowrap; font-size: 11.5px; line-height: 15px; color: rgb(255 255 255 / 62%); }
  .credits :global(.artist-credits) { color: rgb(255 255 255 / 62%); }
  .actions { flex: none; display: flex; align-items: center; gap: 2px; }
  .action { display: grid; place-items: center; width: 28px; height: 28px; padding: 0; border: 0; border-radius: 50%; background: transparent; color: rgb(255 255 255 / 78%); cursor: pointer; }
  .action > svg { width: 16px; height: 16px; }
  .action :global(.dislike-icon) { width: 15px; height: 15px; }
  .action:hover { color: #fff; background: rgb(255 255 255 / 12%); }
  .action:disabled { cursor: wait; opacity: .45; }
  .action:focus-visible { outline: 2px solid var(--sideb-highlight, #d06c70); outline-offset: 1px; }
  /* Dislike and like stay out of the way until the row is interacted with; a liked heart stays visible. */
  .sb-rec-track:not(:hover, :focus-within) :is(.dislike, .like:not(.liked)) { display: none; }
  /* "+" is the quick way to the queue: always there, next to the duration (LAT-07). */
  .add { margin-right: -6px; }
  .duration { margin-inline: 2px; color: rgb(255 255 255 / 48%); font-size: 11.5px; font-variant-numeric: tabular-nums; white-space: nowrap; pointer-events: none; }
  @media (prefers-reduced-motion: no-preference) { .action { transition: background .12s; } }
</style>
