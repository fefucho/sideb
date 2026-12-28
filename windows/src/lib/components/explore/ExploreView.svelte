<script lang="ts">
  import ControlButton from '$lib/components/common/ControlButton.svelte';
  import ChoiceMenu from '../common/ChoiceMenu.svelte';
  import PageHeader from '../common/PageHeader.svelte';
  import SectionHeading from '../common/SectionHeading.svelte';
  import {createRail} from '$lib/horizontal/rail';
  import {revealSelected} from '$lib/horizontal/reveal';
  import ControlFilter from '$lib/components/common/ControlFilter.svelte';

  import {tick,untrack} from 'svelte';
  import {overlayScrollbar} from '$lib/scroll/overlayScrollbar';
  import type {BrowseCardDto} from '$lib/types';
  import type {ExploreData} from '$lib/explore/controller';
  import {tabs,genres,moods,selectedTab,countryName,type ExploreRoute,type ExploreCategory} from '$lib/explore/catalog';
  import {t,language} from '$lib/i18n';
  import VirtualCatalog from './VirtualCatalog.svelte';
  import HorizontalNavigation from '../common/HorizontalNavigation.svelte';
  import MediaCard from '../common/MediaCard.svelte';
  interface Props {data:ExploreData;onNavigate:(route:ExploreRoute)=>void;onRefresh:()=>void;onOpenCard:(card:BrowseCardDto)=>void;onScrollTop?:(offset:number)=>void;currentTrackId?:string|null;isPlaying?:boolean;active?:boolean}
  let {data:liveData,onNavigate,onRefresh,onOpenCard,onScrollTop,active=true}:Props=$props();
  let rendered=$state(untrack(()=>liveData));
  $effect(()=>{const next=liveData;if(active)rendered=next;});
  const data=$derived(rendered);
  let scroll:HTMLDivElement; let tabRow=$state<HTMLElement>();
  const releasesRail=createRail();
  let lastSnapshot:ExploreData|null=null, savedOffset=0, wasActive=false;
  $effect.pre(()=>{if(wasActive&&!active&&scroll)savedOffset=scroll.scrollTop;wasActive=active;});
  $effect(()=>{
    if(!active)return;
    const snapshot=data,offset=lastSnapshot===snapshot?savedOffset:snapshot.scrollTop;
    lastSnapshot=snapshot;
    void tick().then(()=>{if(active&&scroll&&data===snapshot)scroll.scrollTop=offset;});
  });
  const tab=$derived(selectedTab(data.route));
  const title=$derived(data.route.startsWith('category:')?$t(`explore.category.${data.route.slice(9)}.title`):data.route.startsWith('country:')?$t('explore.route.chart_country',[countryName(data.route.slice(8),$language)]):$t(`explore.route.${data.route}`));
  $effect(()=>{tab;if(!active)return;const frame=requestAnimationFrame(()=>revealSelected(tabRow));return()=>cancelAnimationFrame(frame);});
  const regions=$derived([{value:'charts',label:$t('explore.region.global_and_yours')},{value:'country:ZZ',label:$t('explore.region.global')},
    ...data.countries.filter(c=>c.code!=='ZZ').map(c=>({value:`country:${c.code}`,label:countryName(c.code,$language)}))]);
  const regionLabel=$derived(regions.find(region=>region.value===data.route)?.label??title);
  function open(card:BrowseCardDto){if(active)onOpenCard(card);}
</script>
{#snippet categories(items:ExploreCategory[])}
  <div class="categories">{#each items as item (item.id)}<button type="button" style={`--hue:${item.hue*360}`} onclick={()=>onNavigate(`category:${item.id}`)}><strong>{$t(`explore.category.${item.id}.title`)}</strong><span>{$t(`explore.category.${item.id}.subtitle`)}</span></button>{/each}</div>
{/snippet}
{#snippet cards(items:BrowseCardDto[],horizontal=false)}
  <VirtualCatalog {items} {horizontal} {active} bleed="var(--page-gutter)" rowExtra={100} rail={horizontal?releasesRail:undefined} label={$t('explore.section.new_albums_singles')}>
    {#snippet children(card)}<MediaCard {card} onOpen={()=>open(card)} onPlay={()=>open(card)} onOpenArtist={id=>open({kind:'artist',id,title:'',subtitle:null,thumbnail:null,duration:null})} onOpenAlbum={id=>open({kind:'album',id,title:'',subtitle:null,thumbnail:null,duration:null})}/>{/snippet}
  </VirtualCatalog>
{/snippet}
<div class="explore-page" inert={!active}>
  <div class="explore-scroll" bind:this={scroll} use:overlayScrollbar onscroll={()=>{if(active)onScrollTop?.(scroll.scrollTop);}}>
    <PageHeader title={data.route==='discover'?$t('navigation.explore'):title} {onRefresh} refreshing={data.isLoading} refreshLabel={$t('explore.refresh')}>
      <HorizontalNavigation {active} small bleed="var(--page-gutter)" label={$t('explore.eyebrow')}><nav class="explore-tabs" data-horizontal-scroll bind:this={tabRow} aria-label={$t('explore.eyebrow')}>{#each tabs as item (item)}<ControlFilter selected={tab===item} onclick={()=>onNavigate(item)}>{$t(`explore.route.${item}`)}</ControlFilter>{/each}</nav></HorizontalNavigation>
    </PageHeader>
    <div class="body">
    {#if tab==='charts'}
      <div class="region"><span>{$t('explore.region.selector')}</span><ChoiceMenu label={$t('explore.region.selector')} triggerLabel={`${$t('explore.region.selector')}: ${regionLabel}`} groups={[{value:data.route,options:regions,onSelect:value=>onNavigate(value as ExploreRoute)}]}>{regionLabel}<svg class="chevron" viewBox="0 0 24 24" aria-hidden="true"><path d="m7 10 5 5 5-5"/></svg></ChoiceMenu></div>
      {#if data.detectedCountry}<p class="hint">{$t('explore.region.detected',[countryName(data.detectedCountry,$language)])}</p>{/if}
      {#if data.regionMessage}<p class="hint" role="status">{$t(data.regionMessage,[countryName(data.detectedCountry??'ZZ',$language)])}</p>{/if}
    {/if}
    {#if data.error}<div class="state" role="alert"><p>{$t(data.error)}</p><ControlButton onclick={onRefresh}>{$t('explore.retry')}</ControlButton></div>{/if}
    {#if data.isLoading}<p class="hint" role="status" aria-busy="true">{$t('explore.refresh_music')}…</p>{/if}
    {#if data.route==='discover'}
      <section><SectionHeading title={$t('explore.section.new_albums_singles')} rail={releasesRail} onMore={()=>onNavigate('releases')} />{@render cards(data.items.slice(0,18),true)}</section>
      <section><SectionHeading title={$t('explore.section.for_every_moment')} onMore={()=>onNavigate('moods')} />{@render categories(moods.slice(0,4))}</section>
      <section><SectionHeading title={$t('explore.section.explore_genres')} onMore={()=>onNavigate('genres')} />{@render categories(genres.slice(0,8))}</section>
    {:else if data.route==='genres'}{@render categories(genres)}
    {:else if data.route==='moods'}{@render categories(moods)}
    {:else if tab==='charts'}
      {#each data.sections as section (section.code)}<section class="grid"><SectionHeading title={countryName(section.code,$language)} />{#if section.error}<p role="status">{$t(section.error)} <ControlButton onclick={onRefresh}>{$t('explore.retry')}</ControlButton></p>{:else}{@render cards(section.items)}{/if}</section>{/each}
      {#if !data.isLoading&&!data.error&&!data.sections.some(s=>s.items.length)}<div class="state">{$t('explore.charts.empty_title')}</div>{/if}
    {:else}<section><SectionHeading title={$t(data.route==='releases'?'explore.section.new_albums_singles':'explore.section.playlists_to_explore')} />{@render cards(data.items)}{#if !data.isLoading&&!data.error&&!data.items.length}<div class="state">{$t('explore.empty.description')}</div>{/if}</section>{/if}
    </div>
  </div>
</div>
<style>
  .explore-page{height:100%;min-height:0;min-width:0;color:var(--text-primary,#f7f7f8);container:explore / inline-size;}
  .explore-scroll{height:100%;min-height:0;min-width:0;overflow:auto;box-sizing:border-box;padding:var(--titlebar-height, 0px) 0 140px;scroll-padding-top:var(--titlebar-height, 0px);}
  .body{min-width:0;padding:0 var(--page-gutter);}
  .explore-tabs{display:flex;align-items:center;gap:var(--control-category-gap);margin-block:-4px;padding-block:4px;overflow-x:auto;}
  .hint{margin:0 0 12px;color:var(--text-secondary,#aaa);font-size:13px;}
  section{min-width:0;margin-bottom:28px;} section.grid{margin-bottom:0;}
  /* Four per row at every size, taller as the page grows; the record in the corner replaces the empty block of colour (INI-03). */
  .categories{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px;padding-top:4px;}
  .categories button{position:relative;isolation:isolate;display:flex;flex-direction:column;justify-content:flex-end;gap:4px;box-sizing:border-box;min-width:0;height:clamp(112px, 11cqw, 190px);padding:16px;overflow:hidden;border:1px solid #ffffff12;border-radius:14px;color:inherit;background:linear-gradient(125deg,hsl(var(--hue) 40% 29%),hsl(var(--hue) 28% 14%));font:inherit;text-align:left;cursor:pointer;}
  .categories button::after{content:"";position:absolute;z-index:-1;top:0;right:0;height:125%;aspect-ratio:1;border-radius:50%;transform:translate(30%,-38%);
    background:radial-gradient(circle,hsl(var(--hue) 28% 13%) 0 4%,hsl(var(--hue) 50% 55%) 4.6% 17%,transparent 17.6%),repeating-radial-gradient(circle,hsl(var(--hue) 30% 9% / 55%) 0 5px,hsl(var(--hue) 30% 20% / 55%) 5.5px 6.5px);opacity:.75;transition:transform .35s cubic-bezier(.2,.8,.2,1);}
  .categories button:hover{filter:brightness(1.12);} .categories button:hover::after{transform:translate(24%,-32%) rotate(40deg);}
  button:focus-visible{outline:2px solid var(--sideb-highlight);outline-offset:2px;}
  .categories strong,.categories span{max-width:100%;overflow-wrap:anywhere;}
  .categories strong{font-size:16px;line-height:20px;text-shadow:0 1px 3px #0006;}
  .categories span{color:#ffffffb8;font-size:12px;line-height:16px;text-shadow:0 1px 3px #0006;}
  .state{text-align:center;padding:30px;color:var(--text-secondary,#bbb);}
  .region{display:flex;flex-wrap:wrap;gap:10px;align-items:center;margin:0 0 16px;font-size:14px;}
  .chevron{width:15px;height:15px;fill:none;stroke:currentColor;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round;opacity:.75;}
  @container explore (width >= 1500px){.categories strong{font-size:19px;line-height:24px;}.categories span{font-size:13px;}.categories button{padding:20px;}}
  @container explore (width < 720px){.categories button{padding:12px;}.categories strong{font-size:14px;line-height:18px;}}
  @container explore (width < 600px){.categories{grid-template-columns:repeat(2,minmax(0,1fr));}}
  @media (prefers-reduced-motion:reduce){.categories button::after{transition:none;}}
  @media (forced-colors:active){.categories button::after{display:none;}}
</style>
