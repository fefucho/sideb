<script lang="ts">
 import {getContext,onDestroy} from 'svelte';
 import {t} from '$lib/i18n';
 import type {SongDto} from '$lib/types';
 import {MEDIA_CONTEXT,type MediaService} from '$lib/player/media';
 import {createMenuHandlers} from '$lib/menu/hooks';
 import MediaArtwork from '../common/MediaArtwork.svelte';
 import Hydrated from '../common/Hydrated.svelte';
 import LikeIcon from '../common/LikeIcon.svelte';
 import FeaturedTrackTitle from '../FeaturedTrackTitle.svelte';
 import ArtistCredits from '../ArtistCredits.svelte';
 interface Props {song:SongDto;index:number;currentTrackId:string|null;isPlaying:boolean;onPlaySong:(song:SongDto)=>void;onEnqueue?:(song:SongDto)=>Promise<boolean>;liked?:boolean;likePending?:boolean;onToggleLike?:(song:SongDto)=>void;onOpenArtist?:(id:string)=>void;onOpenAlbum?:(id:string)=>void;onSongContextMenu?:(event:MouseEvent,song:SongDto)=>void}
 let {song,index,currentTrackId,isPlaying,onPlaySong,onEnqueue,liked=false,likePending=false,onToggleLike,onOpenArtist,onOpenAlbum,onSongContextMenu}:Props=$props();
 const media=getContext<MediaService|undefined>(MEDIA_CONTEXT);
 const menu=createMenuHandlers()(()=>({kind:'song',song}),()=>({view:'recommendations'}));
 const active=$derived(currentTrackId===song.videoId);
 function activate(){if(active&&media)media.toggle();else onPlaySong(song);}
 function context(event:MouseEvent){if(onSongContextMenu)onSongContextMenu(event,song);else menu.onContextMenu(event);}
 // The check only appears when the native queue accepted the song, and stays long enough to be noticed.
 let queued=$state<'idle'|'adding'|'added'>('idle'),timer:ReturnType<typeof setTimeout>|undefined,alive=true;
 onDestroy(()=>{alive=false;clearTimeout(timer);});
 async function enqueue(){
  if(queued==='adding'||!onEnqueue)return;
  clearTimeout(timer);queued='adding';
  const added=await onEnqueue(song).catch(()=>false);
  if(!alive)return;
  queued=added?'added':'idle';
  if(added)timer=setTimeout(()=>queued='idle',1800);
 }
</script>
<article class="recommended-song media-card" class:active data-rec-song={index} oncontextmenu={context}>
 <Hydrated>{#snippet place()}<div class="art place" aria-hidden="true"></div>{/snippet}
 <button type="button" class="primary" aria-label={$t(active&&isPlaying?'home.pause_named':'home.play_named',[song.title])} onclick={activate} onkeydown={menu.onKeyDown}></button>
 <div class="art"><MediaArtwork thumbnail={song.thumbnail} title={song.title} {active} playing={active&&isPlaying} song onPlay={activate}/></div>
 <div class="copy"><div class="title"><FeaturedTrackTitle track={song} {onOpenArtist} onPlay={activate}/></div><div class="credits"><ArtistCredits track={song} artistRuns={song.artistRuns} artists={song.artists} artistId={song.artistId} {onOpenArtist} album={song.album} albumId={song.albumId} {onOpenAlbum}/></div></div>
 <div class="actions">
  {#if onToggleLike}<button type="button" class="action like" class:liked aria-pressed={liked} disabled={likePending} aria-label={$t(liked?'windows.queue.unlike':'windows.queue.like',[song.title])} title={$t(liked?'detail.track.unlike':'detail.track.like')} onclick={()=>onToggleLike?.(song)}><LikeIcon filled={liked} size={15}/></button>{/if}
  {#if onEnqueue}<button type="button" class="action enqueue" class:added={queued==='added'} aria-busy={queued==='adding'} aria-label={$t(queued==='added'?'windows.recommended.enqueued':'windows.recommended.enqueue',[song.title])} title={$t('windows.menu.addToQueue')} onclick={enqueue}>
   {#if queued==='added'}<svg viewBox="0 0 20 20" aria-hidden="true"><path d="m4.500 10.500 3.700 3.700 7.300-8"/></svg>{:else}<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M3 5.500h14M3 10h7M3 14.500h7M15 9.500v7M11.500 13h7"/></svg>{/if}
  </button>{/if}
 </div>
 <span class="sr-only" aria-live="polite">{queued==='added'?$t('windows.recommended.enqueued',[song.title]):''}</span>
 </Hydrated>
</article>
<style>
 .recommended-song{position:relative;isolation:isolate;box-sizing:border-box;display:flex;align-items:center;gap:10px;height:52px;margin-inline:-6px;padding:4px 2px 4px 6px;border:0;border-radius:8px;min-width:0}
 .recommended-song:hover{background:#ffffff14}
 .recommended-song.active{background:var(--sideb-active-row-background,#ffffff12);box-shadow:inset 0 0 0 1px var(--sideb-active-row-border,#ffffff18)}
 .primary{position:absolute;inset:0;z-index:-1;width:100%;border:0;border-radius:8px;background:transparent;cursor:pointer}
 .primary:focus-visible{outline:2px solid var(--sideb-highlight);outline-offset:-2px}
 .art{width:44px;height:44px;flex:none}.art.place{border-radius:var(--sideb-track-artwork-radius, 4px);background:rgb(255 255 255 / 6%)}.art :global(.artwork){border-radius:var(--sideb-track-artwork-radius, 4px)}
 /* The cover is too small for a disc: an even veil over all of it carries the ▶ and nothing else sits on top (FUL-01). */
 .art :global(.song .play){inset:0;width:100%;height:100%;transform:none;border:0;border-radius:0;background:rgb(0 0 0 / 50%)}
 .art :global(.play svg){width:20px;height:20px;filter:drop-shadow(0 1px 3px rgb(0 0 0 / 55%))}
 .copy{min-width:0;flex:1;pointer-events:none}
 .title{font-size:13px;line-height:17px;font-weight:500;color:#fffffff2;overflow:hidden;white-space:nowrap}
 .credits{margin-top:1px;font-size:11.5px;line-height:15px;color:#ffffff94;overflow:hidden;white-space:nowrap}
 .actions{display:flex;flex:none;align-items:center}
 .action{display:grid;place-items:center;width:30px;height:32px;padding:0;border:0;border-radius:8px;color:rgb(255 255 255 / 62%);background:transparent;cursor:pointer;transition:opacity .12s,color .12s}
 .action svg{width:17px;height:17px;fill:none;stroke:currentColor;stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}
 .action:hover:not(:disabled){color:#fff;background:rgb(255 255 255 / 10%)}.action:disabled{cursor:wait;opacity:.45}
 .action:focus-visible{outline:2px solid var(--sideb-highlight);outline-offset:-2px}
 /* An unliked heart takes no room: with the mouse it appears over the end of the text, which fades under it. */
 .like:not(.liked){position:absolute;right:32px;opacity:0}.recommended-song:hover .like,.recommended-song:focus-within .like{opacity:1}
 .recommended-song:has(.like:not(.liked)):is(:hover,:focus-within) .copy{mask-image:linear-gradient(to left,transparent 28px,#000 52px)}
 /* Narrow columns (three in a wide panel, FUL-03) give the whole width to the text: both buttons float over its end. */
 @container rec-column (max-width:270px){
  @media(hover:hover){
   .enqueue:not(.added,[aria-busy=true]){position:absolute;right:2px;opacity:0}.like.liked~.enqueue:not(.added,[aria-busy=true]){right:32px}
   .recommended-song:is(:hover,:focus-within) .enqueue{opacity:1}
   .recommended-song:is(:hover,:focus-within) .copy{mask-image:linear-gradient(to left,transparent 22px,#000 46px)}
   .recommended-song:has(.like:not(.liked)):is(:hover,:focus-within) .copy{mask-image:linear-gradient(to left,transparent 52px,#000 76px)}
  }
 }
 .enqueue.added,.enqueue.added:hover{color:var(--sideb-highlight)}.enqueue.added svg{stroke-width:2.2;animation:confirm .22s ease-out}
 @keyframes confirm{from{transform:scale(.5);opacity:0}}
 .sr-only{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
 @media(hover:none){.like:not(.liked){position:static;opacity:1}.recommended-song:has(.like) .copy{mask-image:none!important}}
 @media(prefers-reduced-motion:reduce){.action{transition:none}.enqueue.added svg{animation:none}}
</style>
