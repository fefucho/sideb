<script lang="ts">
  import {onDestroy,untrack} from 'svelte';
  import RecommendedViewport from './RecommendedViewport.svelte';
  import RecommendedSongRow from './RecommendedSongRow.svelte';
  import {recommendedShelves,recommendedLayout,recommendedBlocks,recommendedBlockHeight,REC_COLUMN_GAP,type RecommendedShelf,type RecommendedColumn,type RecommendedOccurrence} from '$lib/player/recommended-viewport';
  import { t , language, resolveMessage } from '$lib/i18n';
  import MediaCard from "../common/MediaCard.svelte";
  import SectionHeading from '../common/SectionHeading.svelte';
  import {createRail,type RailControls} from '$lib/horizontal/rail';
  import type { BrowseCardDto, PlaybackTrackDto, SongDto } from '$lib/types';
  import {recommendationIdentity} from '$lib/player/recommendations';
  import type { RecommendationsSnapshot } from '$lib/player/recommendations';

  interface Props {
    snapshot: RecommendationsSnapshot;
    currentTrack: PlaybackTrackDto | null;
    isPlaying: boolean;
    onRefresh: () => void;
    onSuspend?: () => void;
    onPlaySong: (song: SongDto) => void;
    onEnqueue?: (song: SongDto) => Promise<boolean>;
    loggedIn?: boolean;
    likedIds?: Set<string>;
    pendingIds?: Set<string>;
    onToggleLike?: (song: SongDto) => void;
    onOpenAlbum?: (id: string) => void;
    onOpenArtist?: (id: string) => void;
    onSongContextMenu?: (event: MouseEvent, song: SongDto) => void;
    onArtistContextMenu?: (event: MouseEvent, artist: BrowseCardDto) => void;
  }
  let { snapshot, currentTrack, isPlaying, onRefresh, onSuspend, onPlaySong, onEnqueue, loggedIn = false, likedIds, pendingIds, onToggleLike, onOpenAlbum, onOpenArtist,
    onSongContextMenu, onArtistContextMenu }: Props = $props();
  const currentData=$derived(snapshot.data?.loadedVideoId===currentTrack?.videoId&&(!snapshot.data?.requestIdentity||snapshot.data.requestIdentity===recommendationIdentity(currentTrack))?snapshot.data:null);
  const shelves=$derived(currentData?recommendedShelves(currentData):[]);
  const contextKey=$derived(currentData?.contextKey??JSON.stringify([currentTrack?.videoId,currentTrack?.artistId,currentTrack?.albumId]));
  const hasData=$derived(shelves.length>0);
  let offsets=new Map<string,number>(),verticalOffset=$state(0),lastContext='';
  $effect(()=>{const key=contextKey;untrack(()=>{if(lastContext!==key){lastContext=key;offsets.clear();verticalOffset=0;}});});
  let root=$state<HTMLElement>(),width=$state(0);
  $effect(()=>{
    const element=root;if(!element)return;
    // The margin comes from --panel-inset, so what counts is the width left inside it.
    const read=()=>{const style=getComputedStyle(element);width=element.clientWidth-(parseFloat(style.getPropertyValue('--rec-inset'))||0)*2;};
    const observer=new ResizeObserver(read);observer.observe(element);untrack(read);
    return()=>observer.disconnect();
  });
  const layout=$derived(recommendedLayout(width));
  const blocks=$derived(recommendedBlocks(shelves,layout.columns===1));
  const columnWidth=()=>layout.columnWidth,artistWidth=(_column:RecommendedColumn)=>86;
  const rails:Record<RecommendedShelf['kind'],RailControls>={artist:createRail(),album:createRail(),similar:createRail(),relatedArtists:createRail()};
  function title(shelf:RecommendedShelf){return shelf.kind==='artist'?$t(shelf.name?'fullscreen.moreByArtist':'fullscreen.moreByThisArtist',shelf.name?[shelf.name]:[]):shelf.kind==='album'?$t(shelf.name?'fullscreen.fromAlbum':'fullscreen.fromSameAlbum',shelf.name?[shelf.name]:[]):$t(shelf.kind==='similar'?'fullscreen.similarSongs':'fullscreen.fansAlsoLike');}
  onDestroy(()=>onSuspend?.());
</script>

{#snippet songRow(occurrence: RecommendedOccurrence)}<RecommendedSongRow song={occurrence.song} index={occurrence.index} currentTrackId={currentTrack?.videoId??null} {isPlaying} {onPlaySong} {onEnqueue}
  liked={likedIds?.has(occurrence.song.videoId)} likePending={pendingIds?.has(occurrence.song.videoId)} onToggleLike={loggedIn?onToggleLike:undefined} {onOpenArtist} {onOpenAlbum} {onSongContextMenu}/>{/snippet}

<!-- «Actualizar» lives on the tab line of the fullscreen player: a second heading here only repeated the tab (FUL-12). -->
<section class="recommendations" bind:this={root} aria-label={$t('fullscreen.recommendations')} aria-busy={snapshot.loading}>
  {#if snapshot.error}
    <div class="error" role="alert"><span>{resolveMessage(snapshot.error, $language)}</span><button type="button" disabled={snapshot.loading} onclick={onRefresh}>{$t('sidebar.retry')}</button></div>
  {/if}
  {#if snapshot.loading && !currentData}
    <div class="skeleton" role="status" aria-label={$t('windows.ui.loadingRecommendations')} style:--columns={layout.columns}>
      {#each [0, 1] as section}
        <div class="skeleton-shelf"><span class="skeleton-heading"></span><div class="skeleton-columns">
          {#each Array.from({length:layout.columns}) as _}<div class="song-column">{#each [0, 1, 2] as row}<div class="skeleton-row"><span class="skeleton-art"></span><span class="skeleton-lines"><i></i><i></i></span></div>{/each}</div>{/each}
        </div></div>
      {/each}
    </div>
  {:else if hasData}
    <div class="shelves">
      {#if width>0}<RecommendedViewport items={blocks} size={recommendedBlockHeight} axis="y" tail={32} {contextKey} initialOffset={verticalOffset} onOffset={offset=>verticalOffset=offset} label={$t('fullscreen.recommendations')}>
        {#snippet children(block)}
          {@const shelf=block.shelf}
          <section class="shelf" aria-label={title(shelf)} data-rec-shelf={shelf.kind}>
            {#if block.heading}<SectionHeading title={title(shelf)} rail={block.column?undefined:rails[shelf.kind]}>{#snippet actions()}
              {#if shelf.browseId&&((shelf.kind==='artist'&&onOpenArtist)||(shelf.kind==='album'&&onOpenAlbum))}<button type="button" class="browse-link" onclick={()=>shelf.kind==='artist'?onOpenArtist?.(shelf.browseId!):onOpenAlbum?.(shelf.browseId!)}>{$t(shelf.kind==='artist'?'menu.view_artist':'menu.view_album')}<svg viewBox="0 0 12 12" aria-hidden="true"><path d="m4.500 2.500 3.500 3.500-3.500 3.500"/></svg></button>{/if}
            {/snippet}</SectionHeading>{/if}
            {#if block.column}<div class="song-column" data-rec-column={block.column.key}>{#each block.column.songs as occurrence (occurrence.index)}{@render songRow(occurrence)}{/each}</div>
            {:else}<div class="shelf-content" class:artists={shelf.kind==='relatedArtists'}>
              <RecommendedViewport items={shelf.columns} size={shelf.kind==='relatedArtists'?artistWidth:columnWidth} axis="x" gap={shelf.kind==='relatedArtists'?16:REC_COLUMN_GAP} rail={rails[shelf.kind]} bleed="var(--rec-inset)" contextKey={`${contextKey}:${shelf.kind}`} initialOffset={offsets.get(shelf.kind)??0} onOffset={offset=>offsets.set(shelf.kind,offset)} label={title(shelf)} arrowCenter={shelf.kind==='relatedArtists'?'38px':'84px'}>
                {#snippet children(column,columnIndex)}
                  {#if column.artist}{@const artist=column.artist}<article class="artist-card" oncontextmenu={event=>{if(!event.defaultPrevented)onArtistContextMenu?.(event,artist);}}><MediaCard card={{...artist,kind:'artist'}} onOpen={()=>onOpenArtist?.(artist.id)}/></article>
                  {:else}<div class="song-column" data-rec-column={columnIndex}>{#each column.songs as occurrence (occurrence.index)}{@render songRow(occurrence)}{/each}</div>{/if}
                {/snippet}
              </RecommendedViewport>
            </div>{/if}
          </section>
        {/snippet}
      </RecommendedViewport>{/if}
    </div>
  {:else}
    <div class="empty"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" aria-hidden="true"><path d="M3 5h10M3 10h10M3 15h8M18 17V4l5-2v5l-5 2"/><ellipse cx="15" cy="18" rx="3" ry="2"/></svg><p>{currentTrack ? $t('fullscreen.noRecommendations') : $t('windows.ui.selectASongToSeeRecommendations')}</p>{#if currentTrack && !snapshot.error}<button type="button" onclick={onRefresh}>{$t('sidebar.retry')}</button>{/if}</div>
  {/if}
</section>

<style>
  .recommendations { --rec-inset:var(--panel-inset, 12px); --section-heading-height:28px; flex:1; width:100%; min-width:0; min-height:0; height:100%; display:flex; flex-direction:column; gap:10px; color:rgb(255 255 255 / 92%); }
  button { font:inherit; color:inherit; border:0; cursor:pointer; } button:disabled { opacity:.45; cursor:default; } button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:2px; border-radius:6px; }
  .shelves { min-height:0; min-width:0; flex:1; overflow:hidden; }
  .shelf { box-sizing:border-box; height:100%; padding-inline:var(--rec-inset); }
  .shelf :global(.section-heading) { margin-bottom:8px; } .shelf :global(.section-heading h2) { font-size:16px; line-height:22px; }
  .browse-link { display:inline-flex; flex:none; align-items:center; gap:3px; height:28px; margin-inline-end:-4px; padding:0 4px; border-radius:8px; background:transparent; color:var(--control-muted); font-size:12.5px; font-weight:600; white-space:nowrap; }
  .browse-link:hover { color:#fff; } .browse-link svg { width:12px; height:12px; fill:none; stroke:currentColor; stroke-width:1.6; stroke-linecap:round; stroke-linejoin:round; }
  .shelf-content { min-width:0; height:168px; } .shelf-content.artists { height:118px; }
  .song-column { container:rec-column / inline-size; display:flex; min-width:0; flex-direction:column; gap:6px; }
  .artist-card { display:flex; flex:none; flex-direction:column; align-items:center; gap:7px; width:86px; height:118px; padding:0; text-align:center; background:transparent; }
  .artist-card :global(.art) { width:76px; height:76px; margin-inline:auto; } .artist-card :global(h3) { font-size:11.5px; line-height:14px; font-weight:500; }
  .artist-card :global(.copy) { padding-top:7px; } .artist-card :global(.credits), .artist-card :global(p) { display:none; }
  .error { display:flex; align-items:center; gap:8px; padding:0 var(--rec-inset); color:rgb(255 255 255 / 70%); font-size:12px; }
  .error button, .empty button { padding:0; background:transparent; color:rgb(255 255 255 / 88%); font-size:12px; font-weight:600; } .error button:hover, .empty button:hover { color:#fff; }
  .empty { flex:1; min-height:0; display:flex; flex-direction:column; align-items:center; justify-content:center; gap:12px; text-align:center; color:rgb(255 255 255 / 60%); font-size:14px; } .empty svg { width:36px; height:36px; color:rgb(255 255 255 / 25%); } .empty p { margin:0; }
  .skeleton { min-height:0; overflow:hidden; padding-inline:var(--rec-inset); } .skeleton-shelf+.skeleton-shelf { margin-top:26px; }
  .skeleton-heading { display:block; width:140px; height:16px; margin:6px 0 14px; border-radius:4px; background:rgb(255 255 255 / 12%); }
  .skeleton-columns { display:grid; grid-template-columns:repeat(var(--columns), minmax(0,1fr)); gap:22px; } .skeleton-row { display:flex; align-items:center; gap:10px; height:52px; } .skeleton-art { width:44px; height:44px; border-radius:2px; background:rgb(255 255 255 / 10%); }
  .skeleton-lines { display:flex; flex-direction:column; gap:6px; } .skeleton-lines i { width:120px; height:11px; border-radius:3px; background:rgb(255 255 255 / 12%); } .skeleton-lines i+i { width:80px; height:9px; background:rgb(255 255 255 / 8%); }
</style>
