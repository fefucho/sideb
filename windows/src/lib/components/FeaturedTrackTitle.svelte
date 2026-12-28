<script lang="ts">
  import {getContext,onDestroy} from 'svelte';

  import {FEATURED_ARTIST_CONTEXT,featuredClauses,type Credit,type FeaturedArtistService,type FeaturedTrack} from '$lib/featured/artists';
  import FeaturedArtistLink from './FeaturedArtistLink.svelte';
  import { t } from '$lib/i18n';
  import { contentRating } from '$lib/contentRating';
  import {titleMotion,type TitleMotionOptions} from '$lib/player/title-motion';
  import {featuredClause,titleRoom,type TitleRoomOptions} from '$lib/player/featured-title';
  /** `playing`: a paused song keeps its title still. `onGuests`: when the whole title does not fit in its `[data-title-room]`,
      «(feat. …)» leaves it and its guests are handed over for the artist line; null while they stay in the title (LAT-06). */
  let {track,onOpenArtist,onPlay,prefetch=false,scrollTitle=false,playing=true,onGuests}: {track:FeaturedTrack;onOpenArtist?:(id:string)=>void;onPlay?:(event:MouseEvent)=>void;prefetch?:boolean;scrollTitle?:boolean;playing?:boolean;onGuests?:(guests:Credit[]|null)=>void}=$props();
  let fits=$state(true);
  function room(node:HTMLElement,options:TitleRoomOptions&{enabled:boolean}){return options.enabled?titleRoom(node,options):{};}
  let interactionPaused=$state(false);
  function motion(node:HTMLElement,options:TitleMotionOptions){if(options.enabled)return titleMotion(node,options);return {};}
  const service=getContext<FeaturedArtistService|undefined>(FEATURED_ARTIST_CONTEXT);
  let credits=$state<Credit[]>([]),snapshot=$state(''),hovered=$state(false);
  const trackKey=()=>JSON.stringify([track.videoId,track.title,track.artists,track.artistRuns,track.artistId,track.album,service?.scopeRevision]);
  const current=$derived(snapshot===trackKey()?credits:featuredClauses(track.title));
  const clause=$derived(onGuests?featuredClause(track.title,current):null);
  const moved=$derived(fits?null:clause);
  $effect(()=>{onGuests?.(moved?.credits??null);});
  const parts=$derived.by(()=>{const result:{text:string;credit?:Credit}[]=[];let start=0;
    if(moved){start=moved.end;const head=track.title.slice(0,moved.start);if(head)result.push({text:head});}
    for(const credit of current){if(credit.start<start||moved&&credit.start<moved.end)continue;if(credit.start>start)result.push({text:track.title.slice(start,credit.start)});result.push({text:track.title.slice(credit.start,credit.end),credit});start=credit.end;}if(start<track.title.length)result.push({text:track.title.slice(start)});return result;});
  let resolving='';let lookup:AbortController|undefined;
  onDestroy(()=>lookup?.abort());
  async function load(){const key=trackKey();if(resolving===key||snapshot===key||!service)return;resolving=key;lookup?.abort();const operation=new AbortController();lookup=operation;const result=await service.title(track,operation.signal);if(trackKey()===key&&!hovered&&!operation.signal.aborted){credits=result;snapshot=key;}if(resolving===key)resolving='';}
  // Un clic real mantiene el contrato de `onPlay` (recibe un MouseEvent) y las teclas no llegan al atajo global de Espacio.
  function press(event:KeyboardEvent){if(event.key!=='Enter'&&event.key!==' ')return;event.preventDefault();event.stopPropagation();if(!event.repeat)(event.currentTarget as HTMLElement).click();}
  $effect(()=>{trackKey();lookup?.abort();resolving='';if(prefetch)void load();});
</script>
<!-- svelte-ignore a11y_no_static_element_interactions -->
<span class="featured-title" class:scroll-title={scrollTitle} use:motion={{enabled:scrollTitle,key:JSON.stringify([track.videoId,track.title,parts]),paused:interactionPaused,playing}} use:room={{enabled:!!onGuests,text:track.title,onFits:value=>fits=value}} title={`${track.title} · ${$t(contentRating(track)==='explicit'?'home.explicit_content':contentRating(track)==='clean'?'content.clean':'content.unknown')}`} onmouseenter={()=>{void load();hovered=true;}} onmouseleave={()=>{hovered=false;void load();}} onfocusin={()=>void load()}>
  <span class="title-parts">{#each parts as part,index (index)}{#if part.credit}<FeaturedArtistLink {track} name={part.text} id={part.credit.id} titleStart={part.credit.start} provenance={part.credit.provenance} {onOpenArtist} portal={scrollTitle} onInteractionChange={scrollTitle?value=>interactionPaused=value:undefined}/>{:else if onPlay}<span class="title-text song-title" role="button" tabindex="0" onclick={onPlay} onkeydown={press}>{part.text}</span>{:else}<span>{part.text}</span>{/if}{/each}</span>
</span>
<style>
/* Una sola línea de texto con enlaces en línea: un único «…» al final del espacio real. */
.featured-title{display:block;max-width:100%;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:inherit;font:inherit}.title-text{cursor:pointer;pointer-events:auto}.title-text:focus-visible{outline:2px solid var(--sideb-highlight,#d06c70);outline-offset:1px;border-radius:2px}
/* While the text overflows it fades 16px before the edge where it goes on; moving, it leaves through a fade in the left padding. */
.scroll-title{width:auto;max-width:none;margin-left:calc(-1*var(--title-lead,0px));padding-left:var(--title-lead,0px);overflow:clip;text-overflow:clip}
.scroll-title:global([data-title-overflow]){-webkit-mask-image:linear-gradient(to right,transparent,#000 var(--title-lead,0px),#000 calc(100% - 16px),transparent);mask-image:linear-gradient(to right,transparent,#000 var(--title-lead,0px),#000 calc(100% - 16px),transparent)}
.scroll-title .title-parts{display:block;min-width:max-content;white-space:pre}@media(prefers-reduced-motion:reduce){.scroll-title{overflow:hidden}.scroll-title .title-parts{min-width:0;overflow:hidden;text-overflow:ellipsis}}</style>
