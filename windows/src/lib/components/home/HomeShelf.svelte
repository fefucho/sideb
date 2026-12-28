<script lang="ts">
  import { t, language } from '$lib/i18n';
  import { providerHeading } from '$lib/i18n/presentation';
  import { onMount } from 'svelte';
  import type { HomeItemDto } from '$lib/types';
  import type { HomeSectionPresentation } from '$lib/home/presentation';
  import { SHELF, shelfBody, shelfItemWidth } from '$lib/home/shelfMetrics';
  import { createRail } from '$lib/horizontal/rail';
  import SectionHeading from '../common/SectionHeading.svelte';
  import HomeCard from './HomeCard.svelte';
  import HorizontalNavigation from '../common/HorizontalNavigation.svelte';
  import CompactSongCard from './CompactSongCard.svelte';
  interface Props {active?:boolean;/** Width of Inicio, shared with the declared height of the row. */pageWidth:number;section:HomeSectionPresentation;onOpenAlbum?: (id:string)=>void;onOpenPlaylist?:(id:string)=>void;onOpenArtist?:(id:string)=>void;onPlaySong?:(item:HomeItemDto)=>void;onOpenCatalog?:(id:string,params:string|null,title:string)=>void;initialScroll?:number;onScroll?:(offset:number)=>void}
  let {active=true,pageWidth,section,onOpenAlbum,onOpenPlaylist,onOpenArtist,onPlaySong,onOpenCatalog,initialScroll=0,onScroll}:Props=$props();
  let track:HTMLDivElement;let kept=0;let width=$state(1000);let left=$state(0);const rail=createRail();
  const compact=$derived(section.style==='compactSong');const rows=$derived(compact?SHELF.songRows:1);const title=$derived(providerHeading(section.title,$language));
  const itemWidth=$derived(shelfItemWidth(section,pageWidth));const stride=$derived(itemWidth+SHELF.gap);const body=$derived(shelfBody(section,pageWidth));
  const columns=$derived(Math.ceil(section.items.length/rows));
  const start=$derived(Math.max(0,Math.floor(left/stride)-1));const end=$derived(Math.min(columns,Math.ceil((left+width)/stride)+1));
  const visible=$derived(section.items.slice(start*rows,end*rows));
  function sync(){if(!track||!active)return;width=track.clientWidth;left=track.scrollLeft;kept=left;onScroll?.(left);}
  // A retained (display:none) page resets its scrollers; put this one back where the user left it.
  $effect(()=>{if(active){const frame=requestAnimationFrame(()=>{if(track&&Math.abs(track.scrollLeft-kept)>1)track.scrollLeft=kept;sync();});return()=>cancelAnimationFrame(frame);}});
  let mounted=$state(false);
  onMount(()=>{track.scrollLeft=initialScroll;kept=initialScroll;mounted=true;});
  $effect(()=>{if(!mounted||!active)return;sync();const observer=new ResizeObserver(sync);observer.observe(track);return()=>observer.disconnect();});
</script>
<section class="shelf" aria-label={title}>
  <SectionHeading {title} {rail} onMore={section.moreBrowseId&&!section.moreBrowseId.startsWith('FE')&&onOpenCatalog?()=>onOpenCatalog(section.moreBrowseId!,section.moreParams,section.title):undefined} />
  <HorizontalNavigation {active} {rail} label={title} {stride} revision={section.id} center={`${(compact?body:itemWidth)/2+4}px`}>
  <!-- Keyboard scrolling is available independently of individual cards. -->
  <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
  <div class="track" data-horizontal-scroll bind:this={track} onscroll={sync} style:height={`${body+8}px`} role="region" aria-label={title} tabindex="0">
    <div class="track-space" style={`width:${Math.max(0,columns*stride-SHELF.gap)}px`}>
      <div class="window" class:compact style={`left:${start*stride}px;--item-width:${itemWidth}px`}>
      {#each visible as item (item.id)}{#if compact}<CompactSongCard item={item.record} {onPlaySong} {onOpenArtist} {onOpenAlbum}/>{:else}<HomeCard item={item.record} {onOpenAlbum} {onOpenArtist} {onOpenPlaylist} {onPlaySong}/>{/if}{/each}
      </div>
    </div>
  </div>
  </HorizontalNavigation>
</section>
<style>
  .shelf{--section-heading-inset:var(--page-gutter);width:100%;min-width:0;}
  /* 4px of vertical room keeps focus rings from being clipped by the scroller. */
  .track{box-sizing:border-box;width:100%;margin-block:-4px;padding:4px var(--page-gutter);overflow-x:auto;overflow-y:hidden;}
  .track-space{position:relative;height:100%;}.window{position:absolute;top:0;display:flex;gap:16px;}.window.compact{display:grid;grid-auto-flow:column;grid-template-rows:repeat(4,56px);grid-auto-columns:var(--item-width);column-gap:16px;row-gap:1px;}
  .track:focus-visible{outline:2px solid var(--sideb-highlight);outline-offset:-2px;}
</style>
