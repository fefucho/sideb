<script lang="ts">
  import { getContext } from 'svelte';
  import { language, t } from '$lib/i18n';
  import { providerText } from '$lib/i18n/presentation';
  import type { BrowseCardDto, SongDto } from '$lib/types';
  import { createMenuHandlers } from '$lib/menu/hooks';
  import { targetFromCard } from '$lib/menu/types';
  import { MEDIA_CONTEXT, mediaKey, sourceActive, type MediaService } from '$lib/player/media';
  import { cardArtworkCandidates, nextArtworkUrl } from '$lib/images/artwork';
  import { songFromSearchCard } from '$lib/search/songs';
  import FeaturedTrackTitle from '../FeaturedTrackTitle.svelte';
  import ArtistCredits from '../ArtistCredits.svelte';
  import TrackActivity from '../common/TrackActivity.svelte';
  import Hydrated from '../common/Hydrated.svelte';
  import MoreIcon from '../common/MoreIcon.svelte';
  import MenuIcon from '../menu/MenuIcon.svelte';

  /**
   * The only row of the search surfaces: songs, artists, albums and playlists share the same columns, so covers, titles,
   * durations and «…» line up whatever the type (BUS-01, BUS-03). `quick` 48 px, `top` 58 px (best result of the quick
   * search), `page` 58 px (results page), `hero` the large song of the main result.
   */
  interface Props {
    song?: SongDto | null;
    card?: BrowseCardDto | null;
    density?: 'quick' | 'top' | 'page' | 'hero';
    currentTrackId?: string | null;
    isPlaying?: boolean;
    onPlay?: (song: SongDto) => void;
    onOpen?: (card: BrowseCardDto) => void;
    onOpenArtist?: (id: string) => void;
    onOpenAlbum?: (id: string) => void;
    /** Takes the place of the duration while the pointer or the focus is on the row (BUS-04). */
    onRemove?: () => void;
    removeLabel?: string;
    hideMenu?: boolean;
    inlineDuration?: boolean;
    /** Off where every row is a video and the section title already says so. */
    videoBadge?: boolean;
  }
  let { song = null, card = null, density = 'page', currentTrackId = null, isPlaying = false, onPlay, onOpen, onOpenArtist, onOpenAlbum,
    onRemove, removeLabel, hideMenu = false, inlineDuration = false, videoBadge = true }: Props = $props();
  const media = getContext<MediaService | undefined>(MEDIA_CONTEXT);
  const quick = $derived(density === 'quick' || density === 'top');
  const track = $derived(song ?? songFromSearchCard(card));
  const kind = $derived(track ? 'song' : card?.kind ?? 'other');
  /** Videos carry their view count where songs carry the album; without a link it is provider text, not a name. */
  const album = $derived(track ? track.albumId ? track.album : providerText(track.album, $language) || null : null);
  const title = $derived(track?.title ?? card?.title ?? '');
  const duration = $derived(track?.duration ?? card?.duration ?? null);
  const artSize = $derived(density === 'hero' ? 80 : density === 'quick' ? 32 : 44);
  const candidates = $derived(cardArtworkCandidates(track?.thumbnail ?? card?.thumbnail, artSize, typeof window === 'undefined' ? 1 : window.devicePixelRatio));
  let failed = $state<string[]>([]);
  const image = $derived(nextArtworkUrl(candidates, failed));
  const active = $derived(track ? Boolean(currentTrackId) && currentTrackId === track.videoId
    : Boolean(card && media && kind !== 'artist' && sourceActive(media.state(), card.kind, card.id)));
  const playing = $derived(track ? isPlaying : media?.state().isPlaying ?? false);
  /** Collections open from the row and play from their cover; in the quick search a row does one single thing. */
  const playsFromCover = $derived(!track && !quick && Boolean(media) && ['album', 'playlist', 'mix'].includes(kind));
  const pending = $derived(playsFromCover && media?.pending() === mediaKey(card!));
  const menu = createMenuHandlers()(() => song ? { kind: 'song', song } : card ? targetFromCard(card) : null,
    () => ({ view: quick ? 'search_spotlight' : 'search_results' }));
  function activate() { if (song) onPlay?.(song); else if (card) onOpen?.(card); }
</script>

<!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
<article class="search-row {density}" class:track={Boolean(track)} class:active oncontextmenu={menu.onContextMenu}>
  <Hydrated>{#snippet place()}<span class="art" class:round={kind === 'artist'} aria-hidden="true"></span>{/snippet}
  <button type="button" class="primary" data-search-primary aria-label={$t(track ? 'search.play_card' : 'search.open_card', [title])} onclick={activate} onkeydown={menu.onKeyDown}></button>
  <span class="art" class:round={kind === 'artist'}>
    {#if image}<img src={image} alt="" loading="lazy" decoding="async" onerror={() => failed = [...failed, image]} />{:else}<MenuIcon name={kind === 'artist' ? 'person' : kind === 'playlist' ? 'music-list' : 'disc'} />{/if}
    {#if active}<span class="shade activity"><TrackActivity active {playing} /></span>{/if}
    {#if playsFromCover}<button type="button" class="shade cover-play" class:pending disabled={pending} aria-label={$t(active && playing ? 'home.pause_named' : 'home.play_named', [title])} onclick={() => media?.activate(card!)}>
      {#if pending}<span class="spinner" aria-hidden="true"></span>{:else}<svg viewBox="0 0 24 24" aria-hidden="true"><path d={active && playing ? 'M7 5h4v14H7zm6 0h4v14h-4z' : 'm8 5 11 7-11 7z'} /></svg>{/if}
    </button>
    {:else if track && !active}<span class="shade hint" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="m8 5 11 7-11 7z" /></svg></span>{/if}
  </span>
  <div class="copy">
    <div class="title">{#if track}<FeaturedTrackTitle {track} {onOpenArtist} onPlay={activate} />{:else}{title}{/if}</div>
    <div class="credits"><ArtistCredits track={track ?? undefined} content={track ?? (kind === 'album' ? card ?? undefined : undefined)} artistRuns={track ? track.artistRuns : card?.artistRuns} artists={track ? track.artists : card?.artists ?? card?.subtitle}
      artistId={track ? track.artistId : card?.artistId} {onOpenArtist} {album} albumId={track ? track.albumId : null} {onOpenAlbum} />{#if inlineDuration && duration}<span class="inline-duration"> · {duration}</span>{/if}</div>
  </div>
  {#if track?.isVideo && videoBadge}<span class="badge">{$t('windows.search.video')}</span>{/if}
  {#if (duration && !inlineDuration) || onRemove}<span class="end" class:removable={Boolean(onRemove)}>
    {#if duration && !inlineDuration}<span class="duration">{duration}</span>{/if}
    {#if onRemove}<button type="button" class="remove" aria-label={removeLabel} title={removeLabel} onclick={onRemove}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m7 7 10 10M17 7 7 17" /></svg></button>{/if}
  </span>{/if}
  {#if !hideMenu}<button class="more" type="button" aria-label={$t('common.moreOptionsFor', [title])} onclick={menu.onContextMenu} onkeydown={menu.onKeyDown}><MoreIcon /></button>{/if}
  </Hydrated>
</article>

<style>
  .search-row { --art:44px; --pad:10px; position:relative; isolation:isolate; box-sizing:border-box; display:flex; align-items:center; gap:10px; width:100%; min-width:0; height:58px; padding:0 var(--pad); border-radius:8px; }
  .quick { --art:32px; --pad:8px; height:48px; }
  .top { border-radius:10px; background:rgb(255 255 255 / 6%); }
  .search-row:hover, .search-row:has(:global([data-menu-origin])) { background:rgb(255 255 255 / 5%); }
  .top:hover, .top:has(:global([data-menu-origin])) { background:rgb(255 255 255 / 9%); }
  /* Keyboard focus lights the whole row, wherever the control that holds it is (BUS-10). */
  .search-row:has(> .primary:focus-visible) { background:rgb(255 255 255 / 12%); outline:2px solid transparent; }
  /* The row is the target; its text and cover let the click through except for their own links. A song of the results
     page keeps playing only from its cover or its title. */
  .primary { position:absolute; inset:0; z-index:0; padding:0; border:0; border-radius:inherit; background:none; cursor:pointer; }
  .primary:focus-visible { outline:none; }
  .page.track .primary, .hero .primary { inset:auto; left:var(--pad); top:50%; width:var(--art); height:var(--art); transform:translateY(-50%); }
  .art, .copy, .badge, .duration { position:relative; z-index:1; pointer-events:none; }
  .art { display:grid; grid-template:100% / 100%; flex:none; place-items:center; width:var(--art); height:var(--art); overflow:hidden; border-radius:var(--sideb-track-artwork-radius, 4px); background:rgb(255 255 255 / 8%); color:#b6b6bf; }
  .art.round { border-radius:50%; }
  .art > * { grid-area:1/1; }
  img { width:100%; height:100%; object-fit:cover; }
  .shade { display:grid; place-items:center; width:100%; height:100%; padding:0; border:0; color:#fff; background:rgb(0 0 0 / 50%); }
  .shade svg { width:18px; height:18px; fill:currentColor; }
  .hint, .cover-play { opacity:0; }
  .cover-play { cursor:pointer; pointer-events:auto; }
  .search-row:hover .hint, .search-row:hover .cover-play, .cover-play:focus-visible, .cover-play.pending { opacity:1; }
  .search-row:hover .activity:has(+ .cover-play), .activity:has(+ .cover-play:focus-visible) { opacity:0; }
  .cover-play:hover { background:rgb(0 0 0 / 66%); }
  .spinner { width:14px; height:14px; border:2px solid rgb(255 255 255 / 30%); border-top-color:#fff; border-radius:50%; animation:spin .8s linear infinite; }
  .copy { flex:1; min-width:0; }
  .copy :global(:is(.title-text,.featured-link)) { pointer-events:auto; }
  .title { overflow:hidden; font-size:14px; line-height:19px; font-weight:600; text-overflow:ellipsis; white-space:nowrap; }
  .credits { display:flex; margin-top:1px; overflow:hidden; color:#aaa; font-size:12px; line-height:16px; white-space:nowrap; }
  .page .credits { margin-top:2px; }
  .inline-duration { flex:none; white-space:pre; }
  .badge { flex:none; padding:1px 6px; border-radius:4px; background:rgb(255 255 255 / 8%); color:#b6b6bf; font-size:11px; line-height:16px; }
  .end { position:relative; z-index:1; display:grid; flex:none; align-items:center; justify-items:end; width:40px; pointer-events:none; }
  .end > * { grid-area:1/1; }
  .duration { color:#aaa; font-size:12px; font-variant-numeric:tabular-nums; }
  .more, .remove { display:grid; flex:none; place-items:center; width:28px; height:28px; padding:0; border:0; border-radius:6px; background:none; color:#d4d4da; cursor:pointer; pointer-events:auto; }
  .more { position:relative; z-index:1; } .remove { opacity:0; }
  .remove svg { width:14px; height:14px; fill:none; stroke:currentColor; stroke-width:2; stroke-linecap:round; }
  .more:hover, .remove:hover, .more:global([data-menu-origin]) { background:rgb(255 255 255 / 12%); color:#fff; }
  .search-row:hover .remove, .search-row:focus-within .remove { opacity:1; }
  .search-row:hover .removable .duration, .search-row:focus-within .removable .duration { opacity:0; }
  button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:-2px; }
  /* Main result: the same song, large and wrapping. */
  .hero { --art:80px; --pad:0px; gap:16px; height:auto; min-height:80px; }
  .hero:hover, .hero:has(:global([data-menu-origin])) { background:none; }
  .hero .art { border-radius:10px; } .hero .shade svg { width:28px; height:28px; }
  .hero .title { font-size:24px; line-height:29px; font-weight:500; white-space:normal; } .hero .title :global(.featured-title) { white-space:normal; }
  .hero .credits { margin-top:6px; font-size:13px; line-height:18px; }
  @keyframes spin { to { transform:rotate(360deg); } }
  @media (hover:none) { .remove { opacity:1; } .removable .duration { opacity:0; } }
  @media (prefers-reduced-motion:reduce) { .spinner { animation:none; } }
</style>
