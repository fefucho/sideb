<script lang="ts" module>
  const retained = new Map<string,{mosaicOffset:number;collectionAnchor:number;shelfOffsets:Record<string,number>}>();
</script>
<script lang="ts">
  import ControlButton from '$lib/components/common/ControlButton.svelte';
  import ControlFilter from '$lib/components/common/ControlFilter.svelte';
  import HorizontalNavigation from '../common/HorizontalNavigation.svelte';
  import { appearance } from '$lib/appearance/preferences';

  import { t, language, resolveMessage } from '$lib/i18n';
  import { providerLabel } from '$lib/i18n/presentation';
  import { createRail } from '$lib/horizontal/rail';
  import { revealSelected } from '$lib/horizontal/reveal';
  import { canPairFeatured, shelfHeight, shelfRows } from '$lib/home/shelfMetrics';
  import { resetTitleWidths } from '$lib/horizontal/titleWidth';
  import MenuIcon from '../menu/MenuIcon.svelte';
  import SectionHeading from '../common/SectionHeading.svelte';
  import { onMount, untrack } from 'svelte';
  import type { AuthStatusDto, BrowseCardDto, HomeChipDto, HomeItemDto, HomeSectionDto } from '$lib/types';
  import { projectHome, collectionRowLayout } from '$lib/home/featured';
  import { homeGreetingKey } from '$lib/home/greeting';
  import { alignCollectionAnchor, featuredSelectionKey } from '$lib/home/pages';
  import type { CollectionKind, HomeSettings as Settings } from '$lib/home/settings';
  import type { FeaturedMetadata } from '$lib/home/metadata';
  import HomeCollectionRow from './HomeCollectionRow.svelte';
  import HomeMosaic from './HomeMosaic.svelte';
  import HomeShelf from './HomeShelf.svelte';
  import HomeSettings from './HomeSettings.svelte';
  import FeaturedSheet from './FeaturedSheet.svelte';
  import VirtualStack from '../common/VirtualStack.svelte';
  interface Props {
    chips:HomeChipDto[]; sections:HomeSectionDto[]; selectedChipParams:string|null; isLoading:boolean; error:string|null;
    onSelectChip:(params:string|null)=>void; onRetry:()=>void; onOpenAlbum?:(id:string)=>void; onPlaySong?:(item:HomeItemDto)=>void;
    onOpenPlaylist?:(id:string)=>void; onOpenArtist?:(id:string)=>void; onOpenCatalog?:(id:string,params:string|null,title:string)=>void;
    hasMore:boolean; isLoadingMore:boolean; moreError:string|null; moreNotice:string|null; onLoadMore:()=>void;
    auth:AuthStatusDto; session:string; settings:Settings; kind:CollectionKind; albums:BrowseCardDto[]; playlists:BrowseCardDto[];
    history:{items:{albumId:string|null;album:string|null;artists:string;artistId:string|null}[]}[];
    onSettings:(settings:Settings)=>void; onKind:(kind:CollectionKind)=>void; interactive:boolean; libraryError:string|null;
    onRetryLibrary:()=>void; metadata:Record<string,FeaturedMetadata>; onVisibleCollections:(items:HomeItemDto[])=>void; onCapacity?:(capacity:number)=>void;
    exponentialVolume?:boolean; volumeModePending?:boolean; onExponentialVolume?:(enabled:boolean)=>void;
    /** The playback sidebar owns the right edge: the mosaic and the collection row reach it instead of keeping the page inset. */
    sidebarOpen?:boolean;
    /** Configuración; bindable because the account menu opens it from any page (NAV-04). */
    settingsOpen?:boolean;
  }
  let {chips,sections,selectedChipParams,isLoading,error,onSelectChip,onRetry,onOpenAlbum,onPlaySong,onOpenPlaylist,onOpenArtist,onOpenCatalog,
    hasMore,isLoadingMore,moreError,moreNotice,onLoadMore,auth,session,settings,kind,albums,playlists,history,onSettings,onKind,interactive,libraryError,onRetryLibrary,metadata,onVisibleCollections,onCapacity,exponentialVolume=false,volumeModePending=false,onExponentialVolume,sidebarOpen=false,settingsOpen=$bindable(false)}:Props=$props();
  // Keep the last rendered inputs while fullscreen covers Home; publish the latest on reveal.
  const currentInputs=()=>({sections,selectedChipParams,settings,kind,albums,playlists,history,session});
  let rendered=$state(untrack(currentInputs));
  $effect(()=>{const next=currentInputs(),visible=interactive;untrack(()=>{if(visible||next.session!==rendered.session)rendered=next;});});
  let pendingWidth=1000;
  let root:HTMLElement; let width=$state(1000); let greetingKey=$state(homeGreetingKey()); let opener:HTMLElement|null=null;
  let sheetOpen=$state(false); let chipRow=$state<HTMLElement>(); let brokenAvatar=$state<string|null>(null); let fontReady=$state(0);
  const collectionRail=createRail();
  $effect(()=>{selectedChipParams;chips;if(!interactive)return;const frame=requestAnimationFrame(()=>revealSelected(chipRow));return()=>cancelAnimationFrame(frame);});
  let shelfOffsets=$state<Record<string,number>>({});
  let retentionReady=$state(false);
  let mosaicOffset=$state(0); let collectionAnchor=$state(0); let lastCollectionIds:string[]=[]; let lastSongIds=''; let lastSelectionKey=''; let visibleCollections=$state<HomeItemDto[]>([]); let sheetVisible=$state<HomeItemDto[]>([]);
  const row=$derived(collectionRowLayout(width));
  const projection=$derived(projectHome(rendered.sections,rendered.selectedChipParams,rendered.settings,rendered.kind,row.count,rendered.albums,rendered.playlists,rendered.history));
  const pairFeatured=$derived(canPairFeatured(projection.collections.length,projection.shelves[0],width));
  const shelves=$derived(shelfRows(pairFeatured?projection.shelves.slice(1):projection.shelves,width));
  const greeting=$derived($t(greetingKey));
  const name=$derived(auth.name?.trim() ?? '');
  const welcome=$derived(greeting+(name?`, ${name}`:''));
  const selectionKey=$derived(featuredSelectionKey(rendered.session,rendered.selectedChipParams,rendered.kind,rendered.settings));
  const collectionTitle=$derived(kind==='albums'?$t('sidebar.albums'):$t('windows.ui.playlists'));
  $effect(()=>{if(interactive)onCapacity?.(row.count);});
  $effect(()=>{onVisibleCollections(interactive?(sheetOpen?sheetVisible:visibleCollections):[]);});
  $effect(()=>{
    if (!retentionReady || !interactive) return;
    const currentIds=projection.collections.map(item=>`${item.kind}|${item.id}`),songIds=JSON.stringify(projection.songs.map(item=>item.id)),key=selectionKey;
    untrack(()=>{
      if(key!==lastSelectionKey){
        if(lastSelectionKey) retained.set(lastSelectionKey,{mosaicOffset,collectionAnchor,shelfOffsets:{...shelfOffsets}});
        const saved=retained.get(key);
        mosaicOffset=saved?.mosaicOffset??0;collectionAnchor=saved?.collectionAnchor??0;shelfOffsets=saved?.shelfOffsets??{};
        sheetOpen=false;sheetVisible=[];
      } else {
        collectionAnchor=alignCollectionAnchor(collectionAnchor,lastCollectionIds,currentIds);
        if(songIds!==lastSongIds)mosaicOffset=0;
      }
      lastCollectionIds=currentIds;lastSongIds=songIds;lastSelectionKey=key;
    });
  });
  $effect(()=>{if(!interactive){settingsOpen=false;sheetOpen=false;} else width=pendingWidth;});
  $effect(()=>{if(interactive&&retentionReady){retained.delete(selectionKey);retained.set(selectionKey,{mosaicOffset,collectionAnchor,shelfOffsets:{...shelfOffsets}});while(retained.size>12)retained.delete(retained.keys().next().value!);}});
  /** Configuración opens from the account menu, which is gone by then: closing goes back to its button. */
  function closeSettings(){settingsOpen=false;(opener??document.querySelector<HTMLElement>('.topnav .account, .sidebar-host .profile'))?.focus();opener=null;}
  function openCollection(item:HomeItemDto){sheetOpen=false;if(item.kind==='album')onOpenAlbum?.(item.id);else onOpenPlaylist?.(item.id);}
  function openSheetArtist(id:string){sheetOpen=false;onOpenArtist?.(id);}
  function openSheetAlbum(id:string){sheetOpen=false;onOpenAlbum?.(id);}
  // Suspend the clock under fullscreen; reconcile immediately on reveal/activation.
  $effect(()=>{
    if(!interactive)return;
    let timer:ReturnType<typeof setInterval>|undefined;
    const resume=()=>{
      clearInterval(timer);
      if(document.visibilityState!=='visible')return;
      greetingKey=homeGreetingKey();
      timer=setInterval(()=>greetingKey=homeGreetingKey(),60000);
    };
    resume();document.addEventListener('visibilitychange',resume);window.addEventListener('focus',resume);
    return()=>{clearInterval(timer);document.removeEventListener('visibilitychange',resume);window.removeEventListener('focus',resume);};
  });
  onMount(()=>{
    void document.fonts?.ready.then(()=>{resetTitleWidths();fontReady++;});
    const saved=retained.get(selectionKey);if(saved){mosaicOffset=saved.mosaicOffset;collectionAnchor=saved.collectionAnchor;shelfOffsets={...saved.shelfOffsets};}
    lastSelectionKey=selectionKey;lastCollectionIds=projection.collections.map(item=>`${item.kind}|${item.id}`);lastSongIds=JSON.stringify(projection.songs.map(item=>item.id));retentionReady=true;
  });
  $effect(()=>{
    if(!retentionReady||!interactive)return;
    // A covered Home (display:none) measures 0: keep the last real width so the row and its anchor survive.
    const measure=(next:number)=>{if(next<=0)return;pendingWidth=next;if(interactive)width=next;};
    measure(root.getBoundingClientRect().width);
    const observer=new ResizeObserver(([entry])=>measure(entry.contentRect.width));observer.observe(root);
    return()=>observer.disconnect();
  });
</script>
<section class="home" class:sidebar-open={sidebarOpen} bind:this={root} aria-label={$t('sidebar.home')} aria-busy={isLoading}>
  <div class="contents">
  <header class="heading" style:--welcome-length={Math.max(12,welcome.length)}>{#if auth.thumbnail&&auth.thumbnail!==brokenAvatar}<img class="avatar" src={auth.thumbnail} alt="" onerror={()=>brokenAvatar=auth.thumbnail} />{/if}<h1 title={welcome}>{welcome}</h1>
    <ControlButton iconOnly emphasis="quiet" loading={isLoading} loadingFeedback="subtle" aria-label={$t('windows.ui.refreshHome')} title={$t('windows.ui.refreshHome')} onclick={onRetry}><MenuIcon name="refresh" /></ControlButton>
  </header>
  {#if chips.length}<div class="chip-band"><HorizontalNavigation active={interactive} small bleed="var(--page-gutter)" label={$t('windows.ui.homeFilters')}><nav data-horizontal-scroll class="chips" bind:this={chipRow} aria-label={$t('windows.ui.homeFilters')}><ControlFilter type="button" selected={selectedChipParams===null} disabled={isLoading} onclick={()=>onSelectChip(null)}>{$t('app.home.allChip')}</ControlFilter>{#each chips as chip (chip.params)}<ControlFilter type="button" selected={selectedChipParams===chip.params} disabled={isLoading} onclick={()=>onSelectChip(chip.params)}>{providerLabel(chip.title, $language)}</ControlFilter>{/each}</nav></HorizontalNavigation></div>{/if}
  {#if isLoading||error}<div class="status" role={error?'alert':'status'}>{isLoading?$t('home.refresh.updating'):$t('home.error.load') + ': ' + resolveMessage(error, $language)}{#if error}<ControlButton onclick={onRetry}>{$t('sidebar.retry')}</ControlButton>{/if}</div>{/if}
  {#if projection.songs.length||projection.collections.length}
    {#if projection.songs.length}<HomeMosaic songs={projection.songs} active={interactive} {session} offset={mosaicOffset} onScroll={offset=>mosaicOffset=offset} {onPlaySong} {onOpenArtist} {onOpenAlbum} />{/if}
    {#if projection.collections.length}{@const collectionLabel=$t(kind==='albums'?'home.collection.albums':'home.collection.playlists')}{@const firstShelf=pairFeatured?projection.shelves[0]:null}
      <div class:featured-pair={pairFeatured} class:single={projection.collections.length===1}>
        <section class="collections" class:single={!pairFeatured&&projection.collections.length===1} aria-label={collectionLabel}>
          <SectionHeading title={collectionTitle} rail={collectionRail} onMore={()=>{sheetVisible=[];sheetOpen=true;}} />
          <HomeCollectionRow rail={collectionRail} collections={projection.collections} {metadata} label={collectionLabel} active={interactive} {session} panelStyle={$appearance.albumCardStyle} cardWidth={row.cardWidth} count={row.count}
            anchor={collectionAnchor} onAnchor={index=>collectionAnchor=index} onVisible={items=>visibleCollections=items} onOpen={openCollection} {onOpenArtist} {onOpenAlbum} />
        </section>
        {#if firstShelf}<HomeShelf active={interactive} pageWidth={width} section={firstShelf} initialScroll={shelfOffsets[firstShelf.id]??0} onScroll={offset=>shelfOffsets[firstShelf.id]=offset} {onOpenAlbum} {onPlaySong} {onOpenArtist} {onOpenPlaylist} {onOpenCatalog} />{/if}
      </div>
    {/if}
  {/if}
  {#if !projection.collections.length}<p class="empty-featured">{(kind==='albums'?settings.albumSources:settings.playlistSources).some(row=>row.enabled)?$t('windows.ui.noFeaturedCollectionsOfThisTypeAreAvailableYet'):$t('settings.enableSource')}<ControlButton onclick={event=>{opener=event.currentTarget as HTMLElement;settingsOpen=true;}}>{$t('windows.ui.configureSources')}</ControlButton></p>{/if}
  {#if !isLoading&&!error&&!projection.shelves.length&&!projection.songs.length&&!projection.collections.length}<p class="empty">{$t('windows.ui.noRecommendationsVisibleForThisFilterAndSettings')}</p>{/if}
  {#key fontReady}<VirtualStack active={interactive} items={shelves} key={row=>row.id} height={row=>Math.max(...row.sections.map(section=>shelfHeight(section,width)))}>
    {#snippet children(row)}<div class="shelf-row" class:pair={row.sections.length>1}>{#each row.sections as section (section.id)}<HomeShelf active={interactive} pageWidth={width} {section} initialScroll={shelfOffsets[section.id]??0} onScroll={offset=>shelfOffsets[section.id]=offset} {onOpenAlbum} {onPlaySong} {onOpenArtist} {onOpenPlaylist} {onOpenCatalog} />{/each}</div>{/snippet}
  </VirtualStack>{/key}
  <footer class="load-more" aria-live="polite">{#if moreError}<p role="alert">{resolveMessage(moreError, $language)}</p>{:else if moreNotice}<p>{resolveMessage(moreNotice, $language)}</p>{:else if !hasMore&&!isLoading&&sections.length}<p>{$t('app.home.noMore')}</p>{/if}{#if hasMore}<ControlButton disabled={isLoading} loading={isLoadingMore} onclick={onLoadMore}>{moreError?$t('sidebar.retry'):$t('home.load_more')}</ControlButton>{/if}</footer>
  </div>
  {#if settingsOpen&&interactive}<HomeSettings {settings} {kind} categories={projection.categories} {libraryError} onChange={onSettings} {onKind} {onRetryLibrary} onClose={closeSettings} {exponentialVolume} {volumeModePending} {onExponentialVolume} />{/if}
  {#if sheetOpen&&interactive}<FeaturedSheet title={collectionTitle} items={projection.collections} {metadata} onClose={()=>sheetOpen=false} onOpen={openCollection} onOpenArtist={openSheetArtist} onOpenAlbum={openSheetAlbum} onVisible={items=>sheetVisible=items} />{/if}
</section>
<style>
  .home { --featured-trailing:var(--page-gutter); --section-heading-inset:var(--page-gutter); min-width:0; min-height:100%; color:#f7f7f8; }
  .home.sidebar-open { --featured-trailing:0px; }
  .contents { position:relative; z-index:1; container-type:inline-size; container-name:home-content; }
  .heading { display:flex; align-items:center; gap:8px; min-height:48px; padding:var(--page-header-top) var(--page-gutter) var(--page-header-gap); }
  .avatar { flex:none; width:44px; height:44px; margin-right:4px; border-radius:50%; object-fit:cover; }
  /* The greeting shrinks just enough for the name to fit beside the photo and the refresh button (LAT-12). */
  h1 { min-width:0; margin:0; overflow:hidden; font-size:clamp(20px, calc((100cqw - 176px) / var(--welcome-length) / .52), var(--page-title-size)); line-height:1.2; font-weight:700; letter-spacing:-.4px; text-overflow:ellipsis; white-space:nowrap; }
  .chip-band { padding:0 var(--page-gutter) var(--page-header-bottom); }
  .chips { display:flex; gap:var(--control-category-gap); margin-block:-4px; padding-block:4px; overflow-x:auto; }
  .status { margin:0 var(--page-gutter) 12px; display:flex; gap:12px; align-items:center; font-size:13px; color:#ccc; }
  .collections { min-width:0; }
  .collections.single { max-width:calc(656px + 2 * var(--page-gutter)); }
  .featured-pair { display:grid; grid-template-columns:minmax(0,1fr) minmax(0,1fr); gap:32px; padding-inline:var(--page-gutter); }
  .featured-pair.single { grid-template-columns:minmax(0,min(560px, calc(50% - 16px))) minmax(0,1fr); }
  .featured-pair > :global(.shelf) { --page-gutter:0px; --section-heading-inset:0px; }
  /* The scroller keeps 8px on each side so it doesn't cut the focus ring of its cards. */
  .featured-pair > .collections { --page-gutter:8px; --section-heading-inset:8px; --featured-trailing:8px; margin-inline:-8px; }
  .pair { display:grid; grid-template-columns:minmax(0,1fr) minmax(0,1fr); gap:32px; padding-inline:var(--page-gutter); }
  .pair > :global(.shelf) { --page-gutter:0px; --section-heading-inset:0px; }
  .empty-featured,.empty { margin:8px var(--page-gutter) 24px; color:#b9b9c2; font-size:13px; }
  .load-more { display:flex; flex-direction:column; align-items:center; gap:12px; padding:8px var(--page-gutter) 140px; color:#b9b9c2; text-align:center; font-size:13px; } .load-more p { margin:0; }
</style>
