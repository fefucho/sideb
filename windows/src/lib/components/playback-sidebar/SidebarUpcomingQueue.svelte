<script lang="ts">
  /**
   * "Up next" block (macOS `SidebarUpcomingQueue`): the next committed queue occurrences that fit (LAT-07). Reading never
   * promotes radio recommendations, extends a source or copies the queue (see `sidebarUpcomingPreview`).
   *
   * Props:
   * - `limit`, `rowHeight`: rows and pitch given by `nowPlayingLayout` for the free height.
   * - `session`, `playback`: the usual FullscreenNowPlaying contract; the list derives from `playback.queue`.
   * - `onSelectQueue(queueIndex)`: play that occurrence (same handler as FullscreenNowPlaying's `onSelectQueue`).
   * - `onOpenQueue()`: "View queue ›" — select the Cola tab of the sidebar.
   * - `line`: short panels, only the next song in one line («Sigue …») instead of the heading and rows (LAT-07).
   */
  import { readable } from 'svelte/store';
  import { t, language } from '$lib/i18n';
  import { emptyJamState } from '$lib/jam/types';
  import { useJamUi } from '$lib/components/jam/context';
  import { formatMs, isJamLive, jamTitle, trackArtists, trackTitle } from '$lib/components/jam/view';
  import type { PlaybackStateDto } from '$lib/types';
  import { cardArtworkCandidates, nextArtworkUrl } from '$lib/images/artwork';
  import { sidebarLayout } from '$lib/player/sidebarLayout';
  import { formatSidebarDuration, sidebarUpcomingPreview } from '$lib/player/sidebarUpcoming';

  interface Props {
    session: number;
    playback: PlaybackStateDto;
    onSelectQueue: (queueIndex: number) => void;
    onOpenQueue?: () => void;
    limit?: number;
    rowHeight?: number;
    line?: boolean;
  }
  let { playback, onSelectQueue, onOpenQueue, limit = 2, rowHeight = sidebarLayout.upcomingRowHeight, line = false }: Props = $props();
  // During a Jam the preview follows the Jam order (its first tracks) and cannot jump to a row.
  const jamUi = useJamUi();
  const jamState = jamUi?.state ?? readable(emptyJamState());
  const jamLive = $derived(isJamLive($jamState));
  const jamRows = $derived(jamLive ? $jamState.queue.slice(0, limit) : []);
  const entries = $derived(jamLive ? [] : sidebarUpcomingPreview(playback.queue, limit));
  let failed = $state<Record<string, string[]>>({});
  const pixelRatio = () => (typeof window === 'undefined' ? 1 : window.devicePixelRatio || 1);
  const coverFor = (entryId: string, thumbnail: string | null) => nextArtworkUrl(cardArtworkCandidates(thumbnail, 40, pixelRatio()), failed[entryId] ?? []);
  const rejectCover = (entryId: string, url: string) => { failed = { ...failed, [entryId]: [...(failed[entryId] ?? []), url] }; };
</script>

{#if line}
  <section class="line" aria-label={$t('playbackSidebar.upNext')} data-jam-upcoming={jamLive ? '' : undefined}>
    {#if jamRows[0]}{@const track = jamRows[0]}
      <div class="line-song jam-row"><span class="line-text"><span class="artist">{$t('windows.playbackSidebar.next')}</span> {trackTitle(track)} <span class="artist">{trackArtists(track)}</span></span></div>
    {:else if entries[0]}{@const { entry, queueIndex } = entries[0]}{@const cover = coverFor(entry.entryId, entry.thumbnail)}
      <button type="button" class="line-song" title={`${entry.title} — ${entry.artists}`} onclick={() => onSelectQueue(queueIndex)}>
        <span class="cover" aria-hidden="true">{#if cover}{#key cover}<img src={cover} alt="" decoding="async" draggable="false" onerror={() => rejectCover(entry.entryId, cover)} />{/key}{/if}</span>
        <span class="line-text"><span class="artist">{$t('windows.playbackSidebar.next')}</span> {entry.title} <span class="artist">{entry.artists}</span></span>
      </button>
    {/if}
    {#if onOpenQueue}<button type="button" class="line-queue" aria-label={$t('playbackSidebar.viewQueue')} title={$t('playbackSidebar.viewQueue')} onclick={onOpenQueue}>
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9 5 7 7-7 7" /></svg>
    </button>{/if}
  </section>
{:else}
<section class="upcoming" aria-label={$t('playbackSidebar.upNext')} data-jam-upcoming={jamLive ? '' : undefined} style:--row={`${rowHeight}px`}>
  <header>
    <h3>{jamLive ? jamTitle($jamState, $language) : $t('playbackSidebar.upNext')}</h3>
    {#if onOpenQueue}
      <button type="button" class="view-queue" onclick={onOpenQueue}>
        {$t('playbackSidebar.viewQueue')}
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9 5 7 7-7 7" /></svg>
      </button>
    {/if}
  </header>
  {#if !entries.length && !jamRows.length}
    <p class="empty">{$t('queue.empty')}</p>
  {/if}
  {#each jamRows as track (track.key)}
    {@const ok = track.status === 'matched' && !!track.matched}
    <div class="row jam-row" class:dim={!ok} data-status={track.status} aria-label={ok ? `${trackTitle(track)}, ${trackArtists(track)}` : `${trackTitle(track)}, ${track.status === 'unavailable' ? $t('jam.queue.unavailable') : $t('jam.queue.resolving')}`}>
      <span class="cover" aria-hidden="true">
        {#if ok && track.matched?.thumbnail}<img src={track.matched.thumbnail} alt="" decoding="async" draggable="false" />
        {:else if !ok && track.status !== 'unavailable'}<span class="spinner"></span>
        {:else if !ok}<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><circle cx="12" cy="12" r="9" /><path d="M12 7v6M12 16.5v.5" /></svg>
        {:else}<svg viewBox="0 0 24 24" fill="currentColor"><path d="M10 5v12.1a4 4 0 1 1-2-3.46V3l12-2v14.1a4 4 0 1 1-2-3.46V4.4z" /></svg>{/if}
      </span>
      <span class="text">
        <span class="name" title={trackTitle(track)}>{trackTitle(track)}</span>
        <span class="artist" class:warn={track.status === 'unavailable'} title={trackArtists(track)}>{ok ? trackArtists(track) : track.status === 'unavailable' ? $t('jam.queue.unavailable') : $t('jam.queue.resolving')}</span>
      </span>
      {#if formatMs(track.durationMs)}<span class="duration">{formatMs(track.durationMs)}</span>{/if}
    </div>
  {/each}
  {#each entries as { entry, queueIndex } (entry.entryId)}
    {@const cover = coverFor(entry.entryId, entry.thumbnail)}
    <button type="button" class="row" onclick={() => onSelectQueue(queueIndex)}>
      <span class="cover" aria-hidden="true">
        {#if cover}
          {#key cover}<img src={cover} alt="" decoding="async" draggable="false" onerror={() => rejectCover(entry.entryId, cover)} />{/key}
        {:else}
          <svg viewBox="0 0 24 24" fill="currentColor"><path d="M10 5v12.1a4 4 0 1 1-2-3.46V3l12-2v14.1a4 4 0 1 1-2-3.46V4.4z" /></svg>
        {/if}
      </span>
      <span class="text">
        <span class="name" title={entry.title}>{entry.title}</span>
        <span class="artist" title={entry.artists}>{entry.artists}</span>
      </span>
      {#if formatSidebarDuration(entry.duration)}<span class="duration">{formatSidebarDuration(entry.duration)}</span>{/if}
    </button>
  {/each}
</section>
{/if}

<style>
  .upcoming { display:flex; flex-direction:column; width:100%; min-width:0; color:#fff; }
  header { display:flex; align-items:center; justify-content:space-between; gap:8px; height:28px; }
  h3 { min-width:0; margin:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; font-size:13px; font-weight:600; }
  .view-queue { display:flex; align-items:center; flex:none; gap:4px; padding:4px 0; border:0; background:transparent; color:rgb(255 255 255 / 70%); font:inherit; font-size:12px; font-weight:500; cursor:pointer; }
  .view-queue svg { width:9px; height:9px; } .view-queue:hover { color:#fff; }
  .line { display:flex; align-items:center; gap:4px; width:calc(100% + 16px); height:36px; margin-inline:-8px; border-radius:8px; color:#fff; }
  .line-song { box-sizing:border-box; display:flex; flex:1; align-items:center; gap:10px; min-width:0; height:36px; padding:0 8px; border:0; border-radius:8px; background:transparent; color:inherit; font:inherit; text-align:left; cursor:pointer; }
  .line-song .cover { width:28px; height:28px; } .line-text { min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; font-size:12.5px; line-height:17px; font-weight:500; }
  .line-text .artist { font-size:inherit; font-weight:400; }
  .line-queue { display:grid; flex:none; place-items:center; width:32px; height:32px; padding:0; border:0; border-radius:8px; background:transparent; color:rgb(255 255 255 / 70%); cursor:pointer; }
  .line-queue svg { width:14px; height:14px; } .line-song:hover:not(.jam-row), .line-queue:hover { background:rgb(255 255 255 / 8%); color:#fff; }
  .empty { display:flex; align-items:center; min-height:36px; margin:0; color:rgb(255 255 255 / 60%); font-size:12px; }
  /* The hover surface runs 14 px past the text column, like the recommended songs below. */
  .row { box-sizing:border-box; display:flex; flex:none; align-items:center; gap:10px; width:calc(100% + 28px); height:var(--row); min-width:0; margin-inline:-14px; padding:0 14px; border:0; border-radius:8px; background:transparent; color:inherit; font:inherit; text-align:left; cursor:pointer; }
  .row:hover { background:rgb(255 255 255 / 8%); }
  .jam-row { cursor:default; } .jam-row:hover { background:transparent; } .jam-row.dim .name { color:rgb(255 255 255 / 45%); } .artist.warn { color:rgb(242 184 107 / 90%); }
  .spinner { width:14px; height:14px; border:2px solid rgb(255 255 255 / 24%); border-top-color:var(--sideb-highlight, #d06c70); border-radius:50%; animation:spin .8s linear infinite; } @keyframes spin { to { transform:rotate(360deg); } }
  .cover { display:grid; place-items:center; flex:none; width:40px; height:40px; overflow:hidden; border-radius:var(--sideb-track-artwork-radius, 4px); background:rgb(255 255 255 / 8%); color:rgb(255 255 255 / 55%); }
  .cover img { display:block; width:100%; height:100%; object-fit:cover; } .cover svg { width:16px; height:16px; }
  .text { display:flex; flex:1 1 auto; flex-direction:column; gap:2px; min-width:0; }
  .name, .artist { overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }
  .name { font-size:13px; line-height:17px; font-weight:500; } .artist { color:rgb(255 255 255 / 62%); font-size:11.5px; line-height:15px; }
  .duration { flex:none; color:rgb(255 255 255 / 60%); font-size:11.5px; font-variant-numeric:tabular-nums; }
  button:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:2px; }
</style>
