<script lang="ts">
  import ControlSegments from '$lib/components/common/ControlSegments.svelte';

  import { onMount } from 'svelte';
  import { interfaceZoom } from '$lib/appearance/zoom';
  import { fluidMotionActive } from '$lib/motion/fluidMotion';
  import { springDuration, springEase, springs } from '$lib/motion/spring';
  import { t } from '$lib/i18n';
  import GeniusPanel from './GeniusPanel.svelte';
  import TrackInformation from './TrackInformation.svelte';
  import type { GeniusState } from '$lib/genius/types';
  import type { GeniusController } from '$lib/genius/controller';
  import PlayerIcon from "../player/PlayerIcon.svelte";
  import type { PlaybackStateDto, QueueEntryDto, SongDto, BrowseCardDto } from "$lib/types";
  import ArtistCredits from "$lib/components/ArtistCredits.svelte";
  import type { Credit } from '$lib/featured/artists';
  import FeaturedTrackTitle from "$lib/components/FeaturedTrackTitle.svelte";
  import QueuePanel from './QueuePanel.svelte';
  import LyricsPanel from './LyricsPanel.svelte';
  import RecommendedPanel from './RecommendedPanel.svelte';
  import FullscreenBackdrop from './FullscreenBackdrop.svelte';
  import { artworkCandidates, nextArtworkUrl } from '$lib/images/artwork';
  import type { LyricsState } from '$lib/player/lyrics';
  import type { RecommendationsSnapshot } from '$lib/player/recommendations';
  import AnimatedArtwork from './AnimatedArtwork.svelte';
  import { readable } from 'svelte/store';
  import { emptyJamState } from '$lib/jam/types';
  import JamBadge from '$lib/components/jam/JamBadge.svelte';
  import JamQueueList from '$lib/components/jam/JamQueueList.svelte';
  import { useJamUi } from '$lib/components/jam/context';
  import { isJamLive } from '$lib/components/jam/view';
  import JamPanelHost from './JamPanelHost.svelte';
  import LikeIcon from '$lib/components/common/LikeIcon.svelte';
  import MoreIcon from '$lib/components/common/MoreIcon.svelte';

  type Panel = "queue" | "lyrics" | "related" | "jam";
  interface Props {
    session: number;
    pullDistance?:number; pulling?:boolean;
    /** Width of the side player it opened from and goes back to; 0 when it was the bar. */
    panelWidth?:number;
    /** Whether it is still growing over the page it opened from. */
    onGrow?:(growing:boolean)=>void;
    confirmedVolume?:number; volumeFeedback?:boolean; volumeAnnouncement?:string;
    onVolumeSurfaceChange?:()=>void;
    playback: PlaybackStateDto; geniusState:GeniusState;geniusController:GeniusController;onOpenExternal:(url:string)=>void;
    focusQueueEntryId?: string | null;
    onQueueFocusHandled?: (entryId: string) => void;
    onSelectQueue: (index: number) => void;
    onTogglePlayback: () => void;
    onMoveQueue: (entryId: string, beforeEntryId: string | null) => void | PlaybackStateDto | Promise<void | PlaybackStateDto>;
    onRevealQueueWindow?: (startIndex: number, generation: number) => void | Promise<void>;
    lyricsState: LyricsState;
    recommendationsState: RecommendationsSnapshot;
    onSeek: (seconds: number) => void;
    onRetryLyrics: () => void;
    onRefreshRecommendations: () => void;
    onSuspendRecommendations?: () => void;
    onPlayRecommendation: (song: SongDto) => void;
    /** Resolves to true once the song is really in the queue: the row only confirms then. */
    onEnqueueRecommendation: (song: SongDto) => Promise<boolean>;
    onSongContextMenu: (event: MouseEvent, song: SongDto) => void;
    onArtistContextMenu: (event: MouseEvent, artist: BrowseCardDto) => void;
    selectedPanel?: Panel;
    lyricsMode?: 'synced' | 'genius';
    onShowGenius?: () => void;
    onSelectPanel?: (panel: Panel) => void;
    onOpenArtist?: (id: string, title?: string) => void;
    onOpenAlbum?: (id: string) => void;
    onOpenMenu?: (event: MouseEvent | KeyboardEvent) => void;
    onQueueContextMenu?: (event: MouseEvent, entry: QueueEntryDto) => void;
    loggedIn?: boolean;
    liked?: boolean;
    likePending?: boolean;
    onToggleLike?: () => void;
    onRetryRadio?: () => void;
    onRetrySource?: () => void;
    likedIds?: Set<string>;
    pendingIds?: Set<string>;
    likesLoading?: boolean;
    onToggleQueueLike?: (entry: Pick<QueueEntryDto, 'videoId'>) => void;
    onDislikeQueueEntry?: (entry: QueueEntryDto) => void;
    onRecommendationAction?: (entryId: string, placement: 'next' | 'end' | 'now' | 'remove', generation: number) => void | PlaybackStateDto | Promise<void | PlaybackStateDto>;
  }

  let {
    session,panelWidth=0,onGrow,pullDistance=0,pulling=false,confirmedVolume=100,volumeFeedback=false,volumeAnnouncement='',onVolumeSurfaceChange,geniusState,geniusController,onOpenExternal,playback, focusQueueEntryId=null, onQueueFocusHandled, onSelectQueue, onTogglePlayback, selectedPanel, lyricsMode='synced', onShowGenius, onSelectPanel, onOpenArtist, onOpenAlbum,
    onOpenMenu, onQueueContextMenu, loggedIn = false, liked = false, likePending = false,
    onToggleLike, onRetryRadio, onRetrySource, likedIds = new Set<string>(), pendingIds = new Set<string>(), likesLoading = false,
    onToggleQueueLike, onDislikeQueueEntry, onRecommendationAction,
    onMoveQueue, onRevealQueueWindow, lyricsState, recommendationsState, onSeek, onRetryLyrics,
    onRefreshRecommendations, onSuspendRecommendations, onPlayRecommendation, onEnqueueRecommendation,
    onSongContextMenu, onArtistContextMenu,
  }: Props = $props();
  let showInformation=$state(false);
  // «(feat. …)» that does not fit in the title goes to the artist line, as in the player bar and side panel (LAT-06).
  let guests=$state<Credit[]|null>(null);
  let informationButton: HTMLButtonElement;
  function closeInformation() { onVolumeSurfaceChange?.(); showInformation=false; informationButton?.focus({preventScroll:true}); }
  let reduced=$state(false);
  /** Fades in; with fluid motion it grows out of the side player it came from, or of the bar, and goes back into it. */
  function present(node:HTMLElement) {
    if(!$fluidMotionActive)return {duration:reduced?0:160,css:(t:number)=>`opacity:${t}`};
    const box=node.getBoundingClientRect(),zoom=interfaceZoom(node),bar=document.querySelector('.player-bar')?.getBoundingClientRect();
    const [top,right,bottom,left,radius]=panelWidth?[0,0,0,box.width/zoom-panelWidth,0]
      :bar?.width?[(bar.top-box.top)/zoom,(box.right-bar.right)/zoom,(box.bottom-bar.bottom)/zoom,(bar.left-box.left)/zoom,bar.height/2/zoom]:[box.height/zoom,0,0,0,0];
    return {duration:springDuration(springs.panel),easing:springEase(springs.panel),css:(t:number)=>{
      const away=Math.max(0,1-t),side=(value:number)=>`${(Math.max(0,value)*away).toFixed(1)}px`;
      return `clip-path:inset(${side(top)} ${side(right)} ${side(bottom)} ${side(left)} round ${side(radius)});opacity:${Math.min(1,t*4)}`;
    }};
  }
  onMount(()=>{const media=window.matchMedia('(prefers-reduced-motion:reduce)');const sync=()=>reduced=media.matches;sync();media.addEventListener('change',sync);return()=>media.removeEventListener('change',sync);});
  const informationTrackKey=$derived(JSON.stringify([playback.currentTrack?.videoId,playback.generation]));
  $effect(()=>{informationTrackKey;showInformation=false;});
  let localPanel = $state<Panel>("queue");
  let failedArtworkTrackKey = $state<string | null>(null);
  const jamUi = useJamUi();
  const jamState = jamUi?.state ?? readable(emptyJamState());
  const jamLive = $derived(isJamLive($jamState));
  const showJamTab = $derived(Boolean(jamUi && jamLive));
  const requestedPanel = $derived(selectedPanel ?? localPanel);
  const panel = $derived<Panel>(!showJamTab && requestedPanel === 'jam' ? 'queue' : requestedPanel);
  $effect(() => {
    if (!showJamTab && localPanel === 'jam') localPanel = 'queue';
  });
  const currentTrack = $derived(playback.currentTrack);
  const artworkTrackKey = $derived(currentTrack ? `${currentTrack.videoId}\u0000${currentTrack.thumbnail ?? ''}` : '');
  let failedArtworkUrls = $state<string[]>([]);
  const activeFailedArtworkUrls = $derived(failedArtworkTrackKey === artworkTrackKey ? failedArtworkUrls : []);
  const currentArtworkCandidates = $derived(artworkCandidates(currentTrack?.thumbnail));
  const selectedArtworkUrl = $derived(nextArtworkUrl(currentArtworkCandidates, activeFailedArtworkUrls));

  /** Letras before Cola, as in the side player and the bar's shortcuts (CON-09). */
  const panels = $derived<{id:Panel;label:string}[]>([
    { id: "lyrics", label: $t("fullscreen.lyrics") },
    { id: "queue", label: $t("windows.fullscreen.queueTab") },
    { id: "related", label: $t("fullscreen.related") },
    // Offered only while a Jam is live; outside a Jam, Connections in the bar handles joining.
    ...(showJamTab ? [{ id: "jam" as const, label: $t("jam.surface.tab") }] : []),
  ]);

  function selectPanel(value: Panel) {
    localPanel = value;
    onSelectPanel?.(value);
  }

  function trackMenuKey(event: KeyboardEvent) {
    if (currentTrack && onOpenMenu && (event.key === 'ContextMenu' || event.key === 'F10' && event.shiftKey)) {
      event.preventDefault(); event.stopPropagation(); onOpenMenu(event);
    }
  }

  function handleArtworkError(trackKey: string, url: string) {
    if (trackKey !== artworkTrackKey || url !== selectedArtworkUrl) return;
    const previousFailures = failedArtworkTrackKey === trackKey ? failedArtworkUrls : [];
    failedArtworkTrackKey = trackKey;
    failedArtworkUrls = [...new Set([...previousFailures, url])];
  }
</script>

<svelte:head><title>{currentTrack?.title ? `${currentTrack.title} · Side B` : $t('windows.fullscreen.title')}</title></svelte:head>

{#snippet artworkImage(trackKey: string, url: string, title: string)}
  <img src={url} alt={$t('windows.fullscreen.artwork', [title])} onerror={() => handleArtworkError(trackKey, url)} />
{/snippet}

<section id="fullscreen-now-playing" class="fullscreen" class:pulling style:transform={`translateY(${reduced?0:Math.max(0,pullDistance)}px)`} transition:present onintrostart={()=>onGrow?.($fluidMotionActive)} onintroend={()=>onGrow?.(false)} aria-label={$t('windows.fullscreen.region')}>
  <FullscreenBackdrop thumbnail={currentTrack?.thumbnail} trackKey={artworkTrackKey} />

  <div class="pull-surface" data-gesture-pull aria-hidden="true"></div>
  <div class="layout">
    <div class="art-column" class:jam-live={jamLive}>
      <div class="art-block">
        {#if jamLive}
          <!-- Centred ~10 px above the cover, outside it: the cover never moves or resizes when a Jam starts or ends. -->
          <div class="jam-marker" data-volume-excluded data-jam-marker><JamBadge state={$jamState} onTap={() => selectPanel('jam')} /></div>
        {/if}
        <div class="artwork-flip" class:flipped={showInformation}>
          <div class="artwork-front" inert={showInformation} aria-hidden={showInformation} oncontextmenu={(event)=>{if(onOpenMenu&&currentTrack){event.preventDefault();onOpenMenu(event);}}} role="group">
        <button type="button" class="artwork" data-volume-scroll="fullscreen" data-volume-scroll-control class:volume-feedback={volumeFeedback} onkeydown={trackMenuKey} disabled={!currentTrack || playback.isLoading}
          aria-label={`${playback.isPlaying ? $t('player.pause') : $t('player.play')} ${currentTrack?.title ?? 'canción'}`}
          title={playback.isPlaying ? $t('player.pause') : $t('player.play')} onclick={onTogglePlayback}>
          {#if selectedArtworkUrl && currentTrack}
            {#key `${artworkTrackKey}\u0000${selectedArtworkUrl}`}
              {@render artworkImage(artworkTrackKey, selectedArtworkUrl, currentTrack.title)}
            {/key}
          {:else}
            <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M10 5v12.1a4 4 0 1 1-2-3.46V3l12-2v14.1a4 4 0 1 1-2-3.46V4.4z" /></svg>
          {/if}
          <AnimatedArtwork {session} audioDuration={playback.duration} track={currentTrack} isPlaying={playback.isPlaying && !playback.isLoading} flipped={showInformation} />
          <span class="artwork-shade" aria-hidden="true"></span>
          <span class="artwork-percentage" aria-hidden="true">{$t('player.volumePercentage',[Math.round(confirmedVolume)])}</span>
          <span class="artwork-control" aria-hidden="true">
            <svg viewBox="0 0 24 24" fill="currentColor">{#if playback.isPlaying}<path d="M6 4h4v16H6zM14 4h4v16h-4z"/>{:else}<path d="m7 3 15 9-15 9z"/>{/if}</svg>
          </span>
        </button>
          </div>
          <div id="track-information-card" class="information artwork-back" data-volume-excluded inert={!showInformation} aria-hidden={!showInformation}>
            <TrackInformation song={geniusState.resolution?.song??null} title={currentTrack?.title??''} artists={currentTrack?.artists??''} album={currentTrack?.album??''} loading={geniusState.phase==='loading'} onClose={closeInformation} {onShowGenius} {onOpenExternal} />
          </div>
        </div>
        <span class="volume-adjacent" class:visible={volumeFeedback && showInformation} aria-hidden="true">{$t('player.volumePercentage',[Math.round(confirmedVolume)])}</span>
        <div class="track-info" data-volume-excluded role="group" aria-label={$t('windows.ui.currentSong')} oncontextmenu={(event) => { if (onOpenMenu && currentTrack) { event.preventDefault(); onOpenMenu(event); } }}>
          <div class="title-line">
            <h1 data-title-room title={currentTrack?.title ?? $t('player.noPlayback')}>{#if currentTrack}<FeaturedTrackTitle track={currentTrack} {onOpenArtist} prefetch onGuests={value => guests = value} />{:else}{$t('player.noPlayback')}{/if}</h1>
            {#if loggedIn && onToggleLike && currentTrack}
              <button class="like-button" onkeydown={trackMenuKey} type="button" class:liked disabled={likePending || playback.isLoading} aria-pressed={liked} aria-label={$t(liked ? 'detail.track.unlike' : 'detail.track.like')} title={$t(liked ? 'detail.track.unlike' : 'detail.track.like')} onclick={onToggleLike}>
                <LikeIcon filled={liked} size={22} />
              </button>
            {/if}
            <button bind:this={informationButton} class="information-button" onkeydown={trackMenuKey} type="button" disabled={!currentTrack} aria-pressed={showInformation} aria-controls="track-information-card" aria-label={$t(showInformation ? 'fullscreen.backToArtwork' : 'fullscreen.songInformation')} title={$t(showInformation ? 'fullscreen.backToArtwork' : 'fullscreen.songInformation')} onclick={()=>{onVolumeSurfaceChange?.();showInformation=!showInformation;if(showInformation)void geniusController.ensureNow();}}>
              <svg viewBox="1.5 1.5 21 21" aria-hidden="true" fill="none"><circle cx="12" cy="12" r="9.3" stroke="currentColor" stroke-width="1.8" fill={showInformation?'currentColor':'none'}/><path d="M12 10.5v6.2" stroke={showInformation?'#1a1a1f':'currentColor'} stroke-width="1.9" stroke-linecap="round"/><circle cx="12" cy="7.3" r="1.15" fill={showInformation?'#1a1a1f':'currentColor'}/></svg>
            </button>
            {#if onOpenMenu && currentTrack}
              <button class="more-button" type="button" aria-haspopup="menu" aria-label={$t('menu.more_options')} title={$t('menu.more_options')} onclick={onOpenMenu} onkeydown={trackMenuKey}><MoreIcon /></button>
            {/if}
          </div>
          <div class="artist-line">
            <ArtistCredits showContentRating={false} track={currentTrack ?? undefined} {guests} artistRuns={currentTrack?.artistRuns} artists={currentTrack?.artists ?? $t('player.selectTrack')} artistId={currentTrack?.artistId} {onOpenArtist} album={currentTrack?.album} albumId={currentTrack?.albumId} {onOpenAlbum} />
          </div>
        </div>
      </div>
    </div>

    <div class="side-column" data-volume-excluded>
      <div class="panel-toolbar">
        <div class="panel-tabs" class:four={panels.length > 3}>
          <ControlSegments appearance="toolbar" id="fullscreen-tab" panelId="fullscreen-panel" label={$t('windows.fullscreen.panel')}
            options={panels} value={panel} onChange={selectPanel}>
            {#snippet icon(id)}<PlayerIcon name={id === 'jam' ? (jamLive ? 'connections-live' : 'connections') : id} size={14} />{/snippet}
          </ControlSegments>
        </div>
        <!-- One place for the panel's own action (refresh here; the options of Letras and Genius land on it), so the tabs never move. -->
        <span class="panel-action">
          {#if panel === 'related'}
            <button type="button" class="refresh-button" disabled={recommendationsState.loading || !currentTrack} onclick={onRefreshRecommendations} aria-label={$t('windows.ui.getNewRecommendationsForThisTrack')} title={$t('windows.ui.getNewRecommendationsForThisTrack')}>
              <svg class:spinning={recommendationsState.loading} viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 8a8 8 0 1 0 1 8M20 3v5h-5" /></svg>
            </button>
          {/if}
        </span>
      </div>

      <div id="fullscreen-panel" class="panel" role="tabpanel" tabindex="0" aria-labelledby={`fullscreen-tab-${panel}`}>
        <LyricsPanel state={lyricsState} {playback} {session} active={panel==='lyrics'&&lyricsMode!=='genius'} {onSeek} onRetry={onRetryLyrics} />
        {#if panel === "queue" && jamLive}
          <JamQueueList {playback} {onSelectQueue} {onTogglePlayback} {onQueueContextMenu} />
        {:else if panel === "jam"}
          <JamPanelHost />
        {:else if panel === "queue"}
          <QueuePanel {playback} {focusQueueEntryId} {onQueueFocusHandled} {onSelectQueue} {onTogglePlayback} {onOpenArtist} {onOpenAlbum} {onMoveQueue} {onRevealQueueWindow} {onQueueContextMenu} {onRetryRadio} {onRetrySource} {loggedIn} {likedIds} {pendingIds} {likesLoading} onToggleLike={onToggleQueueLike} onDislike={onDislikeQueueEntry} {onRecommendationAction} />
        {:else if panel === "lyrics"}
          {#if lyricsMode==='genius'}
            <GeniusPanel state={geniusState} controller={geniusController} title={currentTrack?.title??''} artists={currentTrack?.artists??''} artwork={selectedArtworkUrl} {onOpenExternal} />
          {/if}
        {:else}
          <RecommendedPanel snapshot={recommendationsState} {currentTrack} isPlaying={playback.isPlaying}
            onRefresh={onRefreshRecommendations} onSuspend={onSuspendRecommendations} onPlaySong={onPlayRecommendation} onEnqueue={onEnqueueRecommendation}
            {loggedIn} {likedIds} {pendingIds} onToggleLike={onToggleQueueLike}
            {onOpenArtist} {onOpenAlbum} {onSongContextMenu} {onArtistContextMenu} />
        {/if}
      </div>
    </div>
  </div>
  <span class="volume-announcement" role="status" aria-live="polite" aria-atomic="true">{volumeAnnouncement}</span>
</section>

<style>
  .fullscreen {transition:transform 180ms ease-out;} .fullscreen.pulling {transition:none;} @media(prefers-reduced-motion:reduce){.fullscreen{transition:none;}}
  .pull-surface { position: absolute; top: 4px; left: calc(var(--sidebar-bleed, 0px) + 20cqw); right: 20cqw; height: 30px; z-index: 1; touch-action: none; }
  .artwork-flip {position:relative;width:100%;aspect-ratio:1;perspective:1200px;filter:drop-shadow(0 10px 22px #0006);}
  .artwork-front,.artwork-back {position:absolute;inset:0;width:100%;height:100%;backface-visibility:hidden;transition:transform .48s ease-in-out,opacity .48s ease-in-out;border-radius:8px;}
  .artwork-front {transform:rotateY(0);opacity:1;}
  .artwork-back {transform:rotateY(-180deg);opacity:0;background:#1a1a1f;overflow:hidden;}
  .flipped .artwork-front {transform:rotateY(180deg);opacity:0;pointer-events:none;}
  .flipped .artwork-back {transform:rotateY(0);opacity:1;}
  @media(prefers-reduced-motion:reduce){.artwork-front,.artwork-back{transition:none;}}

  /* The floating sidebar is glass: the artwork backdrop bleeds under it and only the contents are kept beside it (FIX-426). */
  .fullscreen { position: fixed; inset: 0 0 0 calc(var(--sidebar-width, 0px) - var(--sidebar-bleed, 0px)); padding-left: var(--sidebar-bleed, 0px); z-index: 80; box-sizing: border-box; container-type: inline-size; height: 100dvh; max-height: 100dvh; overflow: hidden; isolation: isolate; color: #fff; background: #1b1b1e; }
  .refresh-button { position: relative; z-index: 2; flex: none; display: grid; place-items: center; box-sizing: border-box; width: 40px; height: 40px; padding: 0; border: 0; border-radius: 50%; color: rgb(255 255 255 / 75%); background: rgb(255 255 255 / 9%); cursor: pointer; }
  .refresh-button:hover:not(:disabled) { color: #fff; background: rgb(255 255 255 / 16%); }.refresh-button svg { width: 16px; height: 16px; }
  .refresh-button:disabled { opacity: .5; cursor: default; }.spinning { animation: spin 1s linear infinite; }
  @keyframes spin { to { transform: rotate(360deg); } } @media (prefers-reduced-motion: reduce) { .spinning { animation: none; } }
  .layout {
    --inset: clamp(24px, 3.5cqw, 48px);
    --column-gap: clamp(24px, 2.8cqw, 40px);
    --available-width: calc(100cqw - var(--inset) * 2 - var(--column-gap));
    --max-art: max(100px, calc(100dvh - 264px));
    /* Preserve the Mac 600/686 panel/artwork balance on taller, wider windows. */
    --panel-cap: max(600px, calc(var(--max-art) * .875));
    --panel-max: max(300px, calc(var(--available-width) * .56));
    --panel-width: min(var(--panel-max), max(min(340px, var(--panel-max)), min(var(--panel-cap), calc(var(--available-width) * .52))));
    /* Once artwork reaches its height limit, its column stops accumulating empty space. */
    --art-column-width: max(100px, min(calc(var(--available-width) - var(--panel-width)), calc(var(--max-art) / .9)));
    box-sizing: border-box;
    display: grid;
    grid-template-columns: var(--art-column-width) var(--panel-width);
    align-items: stretch;
    gap: var(--column-gap);
    width: calc(var(--art-column-width) + var(--panel-width) + var(--column-gap) + var(--inset) * 2);
    max-width: 100%;
    height: 100dvh;
    max-height: 100dvh;
    min-width: 0;
    min-height: 0;
    margin-inline: auto;
    padding: 52px var(--inset) 112px;
    overflow: hidden;
  }
  /* `clip` + margin instead of `hidden`: the cover's box-shadow and drop-shadow reach ~56 px sideways and the cover takes 90 %
     of the column (≈5 % free per side, almost nothing above when height-bound), so `hidden` cut the shadow in a hard
     rectangle around it. Content still clips, the shadow fades out inside the layout's own padding (FIX-366). */
  .art-column { display: grid; place-items: center; min-width: 0; min-height: 0; overflow: clip; overflow-clip-margin: 72px; }
  .art-column.jam-live { overflow: visible; }
  .jam-marker { position: absolute; right: 0; bottom: 100%; left: 0; display: flex; justify-content: center; height: 32px; margin-bottom: 10px; pointer-events: none; }
  .jam-marker :global(.badge) { pointer-events: auto; }
  .art-block { position:relative; container-type:inline-size; width: min(90%, max(100px, calc(100dvh - 264px))); max-width: 100%; min-width: 0; max-height: 100%; }
  .artwork { display:grid; position:relative; container-type:inline-size; place-items:center; width:100%; aspect-ratio:1; max-height:calc(100dvh - 264px); padding:0; border:0; overflow:hidden; border-radius:8px; color:rgb(255 255 255 / 42%); background:rgb(255 255 255 / 8%); box-shadow:0 10px 30px rgb(0 0 0 / 42%); cursor:pointer; }
  .artwork:disabled { cursor:default; }
  .artwork img { display:block; width:100%; height:100%; object-fit:cover; }.artwork > svg { width:22%; max-width:80px; }
  .artwork-shade { position:absolute; inset:0; background:rgb(0 0 0 / 22%); opacity:0; pointer-events:none; transition:opacity 180ms ease-in-out; }
  .artwork-control { position:absolute; inset:0; display:grid; place-items:center; color:rgb(255 255 255 / 92%); opacity:0; pointer-events:none; transition:opacity 180ms ease-in-out; }
  .artwork-control svg { width:max(28px,14cqw); height:max(28px,14cqw); filter:drop-shadow(0 2px 8px rgb(0 0 0 / 50%)); }
  .artwork:is(:hover,:focus-visible):not(:disabled):not(.volume-feedback) .artwork-shade,.artwork:is(:hover,:focus-visible):not(:disabled):not(.volume-feedback) .artwork-control { opacity:1; }
  .artwork-percentage { position:absolute; inset:0; display:grid; place-items:center; font-size:clamp(28px,14cqw,96px); font-weight:600; font-variant-numeric:tabular-nums; color:white; text-shadow:0 2px 8px #0008; pointer-events:none; opacity:0; }
  .artwork.volume-feedback .artwork-shade,.artwork.volume-feedback .artwork-percentage { opacity:1; }
  .artwork.volume-feedback .artwork-control { opacity:0; }
  .volume-adjacent { position:absolute; z-index:2; right:0; bottom:68px; padding:0 6px; line-height:16px; border-radius:4px; background:#1a1a1fe6; color:white; font-size:12px; font-weight:600; font-variant-numeric:tabular-nums; opacity:0; pointer-events:none; }
  .volume-adjacent.visible { opacity:1; }
  .volume-announcement { position:absolute; width:1px; height:1px; padding:0; margin:-1px; overflow:hidden; clip-path:inset(50%); white-space:nowrap; }
  @media (forced-colors:active) { .artwork-percentage,.volume-adjacent { color:CanvasText; background:Canvas; text-shadow:none; } }
  .artwork:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:3px; }
  @media (prefers-reduced-motion:reduce) { .artwork-shade,.artwork-control { transition:none; } }
  .track-info { box-sizing: border-box; display: flex; width: 100%; height: 84px; padding-top:16px; flex-direction: column; justify-content: flex-start; gap: 4px; margin-top: 0; }
  .title-line { display: flex; min-width: 0; align-items: center; gap: 8px; }.title-line h1 { flex: 1; min-width: 0; overflow: hidden; margin: 0; font-size: 28px; font-weight: 700; line-height: 1.2; text-overflow: ellipsis; white-space: nowrap; }
  .artist-line { display: flex; min-width: 0; align-items: center; overflow: hidden; color: rgb(255 255 255 / 78%); font-size: 17.5px; font-weight: 500; line-height: normal; white-space: nowrap;
    --credit-artist-weight: 600;
    --credit-album-size: calc(1em - .5px);
    --credit-album-weight: 500;
    --credit-album-color: rgb(255 255 255 / 60%);
    --credit-separator-size: 13px;
    --credit-separator-weight: 400;
    --credit-separator-color: rgb(255 255 255 / 40%);
  }
  /* Apple action typography follows artwork width: 20→22 at 300→500 logical pixels.
     The enclosing art-block is the query container. SVG viewBoxes center the visible ink,
     including the heart's asymmetric vertical extent, instead of its unused 24px canvas. */
  .like-button, .information-button, .more-button { display: grid; box-sizing: border-box; flex: 0 0 36px; place-items: center; width: 36px; height: 36px; padding: 0; border: 0; border-radius: 50%; color: rgb(255 255 255 / 70%); background: transparent; cursor: pointer; }
  .like-button :global(svg), .information-button svg, .more-button :global(svg) { display:block; width:clamp(20px,calc(20px + (100cqw - 300px) * .01),22px); height:clamp(20px,calc(20px + (100cqw - 300px) * .01),22px); }
  .information-button[aria-pressed=true] {color:white;} .information-button:disabled{opacity:.5;cursor:default;}.like-button:hover, .information-button:hover, .more-button:hover { color: white; background: rgb(255 255 255 / 10%); }.like-button:disabled { opacity: .5; cursor: wait; }
  .side-column { container-type:inline-size; container-name:panel-column; display: flex; min-width: 0; min-height: 0; height: 100%; flex-direction: column; align-items: center; --side-gap: 14px; gap: var(--side-gap); overflow: hidden; }

  .panel-toolbar { display:grid; grid-template-columns:minmax(0,1fr) 40px; align-items:center; gap:8px; width:100%; height:40px; min-width:0; flex:none; }
  .panel-action { position:relative; z-index:2; display:grid; width:40px; height:40px; }
  .panel-tabs { container-type:inline-size; container-name:panel-tabs; display:flex; justify-content:center; min-width:0; }
  /* Not enough room for every name: the selected tab keeps its own and the others stay as icons with a tooltip (FUL-10). */
  @container panel-tabs (max-width:319px) {
    .panel-tabs :global(.sideb-control[data-selected=false]) { width:var(--control-segment-height); padding:0; }
    .panel-tabs :global(.sideb-control[data-selected=false] .sideb-segment-label) { display:none; }
  }
  @container panel-tabs (max-width:409px) {
    .panel-tabs.four :global(.sideb-control[data-selected=false]) { width:var(--control-segment-height); padding:0; }
    .panel-tabs.four :global(.sideb-control[data-selected=false] .sideb-segment-label) { display:none; }
  }
  .panel { box-sizing: border-box; display: flex; width: 100%; min-width: 0; min-height: 0; flex: 1;
    /* Letras and Genius draw their «…» on the toolbar line, left of the close button (FUL-09). Each panel clips its own scroller. */
    --panel-options-top: calc(-40px - var(--side-gap)); --panel-options-right: 0px; --panel-options-size: 40px; }
  button:focus-visible { outline: 2px solid #d06c70; outline-offset: 3px; }

  .title-line h1 {font-size:clamp(21px,calc(21px + (100cqw - 300px) * .035),28px);}
  .artist-line {font-size:clamp(14.5px,calc(14.5px + (100cqw - 300px) * .015),17.5px);}
  @container(max-width:700px){.side-column{--side-gap:10px;}}

</style>
