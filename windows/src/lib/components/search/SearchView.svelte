<script lang="ts">
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import ControlButton from '$lib/components/common/ControlButton.svelte';
  import {untrack} from 'svelte';
  import {overlayScrollbar} from '$lib/scroll/overlayScrollbar';
  import {songFromSearchCard} from '$lib/search/songs';
  import SearchFilterChips from './SearchFilterChips.svelte';
  import HorizontalNavigation from '../common/HorizontalNavigation.svelte';
  import SearchViewport from './SearchViewport.svelte';
  import {arrangeSearchTiles, tileColumns, projectSearchDocument, estimateSearchEntryHeight, searchEntryCanFocus} from '$lib/search/document';
  import {isUnrelatedPage,withoutTopResult} from '$lib/search/relevance';
  import {filterSearchPage} from '$lib/search/videoPreferences';
  import {searchPreferences,categoryViewPreference} from '$lib/search/searchPreferences';
  import {categoryPage,categoryTitleKey,emptyCategoryInput} from '$lib/search/categories';
  import SearchCategoryGrid from './SearchCategoryGrid.svelte';

  import {t,language} from '$lib/i18n';
  import {providerHeading,providerLabel} from '$lib/i18n/presentation';
  import {createRail,type RailControls} from '$lib/horizontal/rail';

  import type { AlbumCardDto, BrowseCardDto, SongDto } from '$lib/types';
  import type { SearchMode, SearchPartialError } from '$lib/search/controller';
  import type {ProviderSearchData as SearchData} from '$lib/search/provider';
  import type {SearchActionDto,SearchSectionDto} from '$lib/types';
  import type { SearchPreviewData } from '$lib/search/preview';
  import QuickResults from './QuickResults.svelte';
  import MediaCard from '../common/MediaCard.svelte';
  import SearchRow from './SearchRow.svelte';
  import SectionHeading from '../common/SectionHeading.svelte';
  import SearchResultCard from './SearchResultCard.svelte';
  import SearchPrincipal from './SearchPrincipal.svelte';

  interface Props {
    data: SearchData;
    active?: boolean;
    contentScrollElement?: HTMLElement | null;
    onSelectParams:(params:string|null)=>void;
    onLoadMore:()=>void;
    onMore:(section:SearchSectionDto)=>void;
    onAction:(action:SearchActionDto,section:SearchSectionDto)=>void;
    onRemoveSuggestion?:(token:string)=>void;
    backendReady: boolean;
    currentTrackId: string | null;
    isPlaying: boolean;
    draftQuery: string;
    preview: SearchPreviewData;
    onSearchOriginal?: () => void;
    onSubmit: (query: string, mode: SearchMode) => void;
    onRetry: (query: string, mode: SearchMode) => void;
    onRetrySection?: (block: SearchPartialError)=>void;
    onModeChange: (mode: SearchMode) => void;
    onPlayPreviewSong?: (song: SongDto) => void;
    onPlaySong: (song: SongDto) => void;
    onOpenAlbum: (album: AlbumCardDto) => void;
    onOpenArtist?: (id: string) => void;
    onOpenPlaylist?: (id: string) => void;
    /** Called with the card an artist/album/playlist was opened from, so Side B can keep it in its recents. */
    onOpenedCard?: (card: BrowseCardDto) => void;
    onDraftChange: (query: string) => void;
    onPreviewFocus: () => void;
    onPreviewDismiss: () => void;
  }

  let {
    active=true,contentScrollElement=$bindable(),onAction,onSelectParams,onLoadMore,onMore,onRemoveSuggestion,data, backendReady, currentTrackId, isPlaying, draftQuery, preview,
    onSearchOriginal, onSubmit, onRetry, onRetrySection, onModeChange, onPlaySong, onPlayPreviewSong, onOpenAlbum, onOpenArtist,
    onOpenPlaylist, onOpenedCard, onDraftChange, onPreviewFocus, onPreviewDismiss,
  }: Props = $props();

  // Retained pages keep their rendered snapshot and geometry while hidden.
  let displayData=$state(untrack(()=>data));
  $effect(()=>{if(active)displayData=data;else dismissSearch();});
  let visiblePlayback=$state(untrack(()=>({currentTrackId,isPlaying})));
  $effect(()=>{if(active)visiblePlayback={currentTrackId,isPlaying};});
  // The video preference projects the provider page only when the page or the preference changes
  // (cached per DTO object); a hidden page keeps its last projection until it is shown again.
  let visibleShowVideos=$state(untrack(()=>$searchPreferences));
  $effect(()=>{if(active)visibleShowVideos=$searchPreferences;});
  // Results by category (PLAN-027 W4): only the general search; a chip or «show all» page is already one category.
  let visibleCategoryView=$state(untrack(()=>$categoryViewPreference));
  $effect(()=>{if(active)visibleCategoryView=$categoryViewPreference;});
  const categoryMode=$derived(visibleCategoryView&&displayData.params==null&&displayData.page!=null);
  const rawPage=$derived(filterSearchPage(displayData.page,visibleShowVideos));
  const unrelated=$derived(isUnrelatedPage(rawPage,displayData.lastSearchedQuery));
  const sourcePage=$derived(unrelated&&displayData.page?withoutTopResult(displayData.page):displayData.page);
  const basePage=$derived(categoryMode?categoryPage(sourcePage!,displayData.categories??emptyCategoryInput(),category=>$t(categoryTitleKey[category])):sourcePage);
  const displayPage=$derived(filterSearchPage(basePage,visibleShowVideos));
  let resultsWidth=$state(0);
  // A hidden page measures 0: it keeps the last arrangement until it is shown again.
  let columns=$state(0);
  $effect(()=>{if(resultsWidth>0)columns=tileColumns(resultsWidth);});
  const entries=$derived(arrangeSearchTiles(projectSearchDocument(displayPage),columns));
  // The title line and its row of cards are separate virtual entries; they meet through the section (GEN-06).
  const rails=new WeakMap<SearchSectionDto,RailControls>();
  const onlyVideos=(section:SearchSectionDto)=>section.songs.length>0&&section.songs.every(song=>song.isVideo);
  function railFor(section:SearchSectionDto){let rail=rails.get(section);if(!rail)rails.set(section,rail=createRail());return rail;}
  const documentKey=$derived(`${displayData.lastSearchedQuery}:${displayData.params??''}:${categoryMode}`);
  let expandedSections=$state<Record<string,boolean>>({});
  $effect(()=>{documentKey;visibleShowVideos;expandedSections={};});
  let composing=false;
  // The title leaves with the content; only the field and the filters stay (BUS-05).
  let barHeight=$state(0);
  let scrolled=$state(0);
  const TITLE_HEIGHT=72; // --page-header-top + the title: where the bar reaches the top
  let searchInput: HTMLInputElement;
  let searchForm: HTMLFormElement;
  let searchFocused = $state(false);
  const showPreview = $derived(searchFocused);

  function submit(event: SubmitEvent) {
    event.preventDefault();
    if(composing)return;
    const query = draftQuery.trim();
    if (!backendReady || !query) return;
    onPreviewDismiss();
    searchFocused = false;
    searchInput.blur();
    onSubmit(query, data.mode);
  }

  function focusSearch() {
    searchFocused = true;
    onPreviewFocus();
  }

  function dismissSearch() {
    searchFocused = false;
    onPreviewDismiss();
  }

  function onSearchFocusout(event: FocusEvent) {
    const next = event.relatedTarget;
    if (next instanceof Node && searchForm?.contains(next)) return;
    dismissSearch();
  }

  function onWindowKeydown(event: KeyboardEvent) {
    if (!active || event.isComposing || !searchFocused || event.defaultPrevented || document.querySelector('[role="menu"]')) return;
    if (showPreview && (event.key==='ArrowDown'||event.key==='ArrowUp')) {
      const rows=[...searchForm.querySelectorAll<HTMLElement>('.preview-content button[data-search-primary]:not(:disabled)')].filter(element=>element.offsetParent!==null);
      const index=rows.indexOf(document.activeElement as HTMLElement);
      const next=event.key==='ArrowDown'?Math.min(index+1,rows.length-1):index<=0?-1:index-1;
      event.preventDefault();if(next<0)searchInput.focus();else rows[next]?.focus();return;
    }
    if (event.key === 'Escape') {
      event.preventDefault();
      dismissSearch();
      searchInput.blur();
    }
  }

  function onWindowMouseDown(event: MouseEvent) {
    if (!active||!searchFocused||!(event.target instanceof Node))return;
    // Capture outside clicks without cancelling their navigation or activation.
    if(!searchForm?.contains(event.target))dismissSearch();
  }

  function asSong(card: BrowseCardDto): SongDto | null {
    // Paired occurrences already use their exact song DTO. An unpaired card must
    // never steal another occurrence's setVideoId/library tokens through an ID scan.
    return songFromSearchCard(card);
  }

  function openCard(card: BrowseCardDto) {
    onOpenedCard?.(card);
    if (card.kind === 'artist') onOpenArtist?.(card.id);
    else if (card.kind === 'album') onOpenAlbum({ id: card.id, title: card.title, subtitle: card.subtitle, thumbnail: card.thumbnail });
    else if (card.kind === 'playlist') onOpenPlaylist?.(card.id);
    else { const song=asSong(card); if(song)onPlaySong(song); }
  }

  function openAlbumForSong(song: SongDto, id: string) {
    onOpenAlbum({ id, title: song.album ?? '', subtitle: song.artists, thumbnail: song.thumbnail });
  }

  function playFromPreview(song: SongDto) {
    dismissSearch();
    searchInput.blur();
    (onPlayPreviewSong??onPlaySong)(song);
  }

  function selectFromPreview(card: BrowseCardDto) {
    dismissSearch();
    searchInput.blur();
    openCard(card);
  }

  function retry(mode = data.mode) {
    const query = data.lastSearchedQuery || data.query.trim();
    if(onRetrySection && (mode==='songs'||mode==='videos'||mode==='albums'||mode==='artists'||mode==='playlists'))onRetrySection(mode==='songs'||mode==='videos'?mode:'categories');
    else if (query) onRetry(query, mode);
  }

</script>

<svelte:window onkeydown={onWindowKeydown} onpointerdowncapture={onWindowMouseDown} />

<div class="search-page">
  <div class="results-scroll" bind:this={contentScrollElement} use:overlayScrollbar onscroll={event=>{if(active)scrolled=event.currentTarget.scrollTop;}} style:scroll-padding-top={`${barHeight}px`} aria-busy={displayData.isLoading}>
    <h1 style:opacity={Math.max(0,1-scrolled/48)}>{$t('search.title')}</h1>
    <header class="search-header" class:pinned={scrolled>TITLE_HEIGHT-8} bind:offsetHeight={barHeight}>
      <form bind:this={searchForm} class="search-form" role="search" onsubmit={submit}>
        <div class="search-field" role="group" aria-label={$t('search.title')} onfocusout={onSearchFocusout}>
          <svg class="search-icon" viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="11" cy="11" r="7.5"></circle><path d="m16.5 16.5 4 4"></path></svg>
          <input
            bind:this={searchInput}
            type="search"
            aria-label={$t('search.placeholder')}
            placeholder={$t('search.placeholder')}
            value={draftQuery}
            disabled={!backendReady}
            oncompositionstart={()=>composing=true}
            oncompositionend={()=>composing=false}
            oninput={(event) => onDraftChange(event.currentTarget.value)}
            onfocus={focusSearch}
          />
          {#if preview.isLoading}<span class="input-spinner" aria-label={$t('search.loading.quick')}></span>{:else if draftQuery}<button class="clear-button" type="button" aria-label={$t('detail.search.clear')} onclick={() => { onDraftChange(''); focusSearch(); searchInput.focus(); }}><svg viewBox="0 0 20 20" aria-hidden="true"><circle cx="10" cy="10" r="7.25"></circle><path d="m7.5 7.5 5 5m0-5-5 5"></path></svg></button>{/if}
          {#if showPreview}
            <div use:liquidGlass={'sheet'} class="preview-popover" role="region" aria-label={$t('search.suggestions.title')}>
              <div class="preview-content" use:overlayScrollbar><QuickResults {onRemoveSuggestion} preview={preview} variant="dropdown" onSelectCard={selectFromPreview} onPlaySong={playFromPreview} onQuery={query=>{dismissSearch();onSubmit(query,data.mode);}} /></div>
              <div class="preview-footer"><span>{$t('search.submit.full_results')}</span><svg viewBox="0 0 18 18" aria-hidden="true"><path d="M4 4v6h9m-3-3 3 3-3 3"/></svg></div>
            </div>
          {/if}
        </div>
      </form>

      <SearchFilterChips chips={displayData.page?.chips??[]} disabled={!backendReady||displayData.isLoading} {active} onSelect={onSelectParams}/>
    </header>
    <div class="results" bind:clientWidth={resultsWidth} aria-live="polite">
    {#if displayData.page?.correction}{@const correction=displayData.page.correction}<div class="correction" role="status"><span>{$t(correction.applied?'search.correction.showing':'search.correction.suggested',[correction.query])}</span>{#if correction.applied}<button type="button" onclick={()=>correction.originalParams?onSelectParams(correction.originalParams):onSearchOriginal?.()}>{$t('search.correction.original')}</button>{:else}<button type="button" onclick={()=>correction.params?onSelectParams(correction.params):onSubmit(correction.query,'all')}>{$t('search.correction.search')}</button>{/if}</div>{/if}
    {#if unrelated&&!displayData.isLoading}<div class="correction" role="status">{$t('windows.search.noMatches',[displayData.lastSearchedQuery])}</div>{/if}
    {#if displayData.isLoading}<div class="state" role="status"><span class="spinner"></span>{$t('search.loading.catalog')}</div>{/if}
    {#if displayData.error}<div class="partial-error" role="alert">{displayData.error}<ControlButton type="button" onclick={()=>displayData.page?.continuation?onLoadMore():retry()}>{$t('common.retry')}</ControlButton></div>{/if}
    <SearchViewport items={entries} estimate={estimateSearchEntryHeight} canFocus={searchEntryCanFocus} scrollElement={contentScrollElement} inset={barHeight} {active} {documentKey} styleKey={$t('search.provider.related')}>
      {#snippet children(entry)}
        {#if entry.kind==='heading'}
          <div class="heading"><SectionHeading title={entry.principal?$t('search.category.top_result'):providerHeading(entry.section.title,$language)} rail={railFor(entry.section)}
            onMore={entry.section.moreParams||entry.section.moreBrowseId||entry.section.moreQuery?()=>onMore(entry.section):undefined}/></div>
        {:else if entry.kind==='principal'&&entry.projection.primary}
          <section class="principal-container"><SearchPrincipal primary={entry.projection.primary} related={entry.projection.related} remaining={[]} section={entry.section} expanded={expandedSections[entry.key]??false} onExpandedChange={value=>expandedSections={...expandedSections,[entry.key]:value}} currentTrackId={visiblePlayback.currentTrackId} isPlaying={visiblePlayback.isPlaying} {onAction} {onPlaySong} {onOpenArtist} {onOpenAlbum} {onOpenPlaylist} {openCard} {openAlbumForSong}/></section>
        {:else if entry.kind==='actions'}
          <div class="search-actions">{#each entry.section.actions as action,index (`${action.title}:${index}`)}<ControlButton type="button" onclick={()=>onAction(action,entry.section)}>{providerLabel(action.title,$language)}</ControlButton>{/each}</div>
        {:else if entry.kind==='carousel'}
          <HorizontalNavigation {active} rail={railFor(entry.section)} bleed="var(--page-gutter)" label={providerHeading(entry.section.title,$language) || $t('search.title')} revision={documentKey} center="calc(var(--shelf-card-width) / 2 + 2px)">
          <div class="card-shelf" data-horizontal-scroll>{#each entry.rows as row,itemIndex (`${row.itemIndex??'song'}:${row.songIndex??itemIndex}`)}
            {#if row.song}{@const song=row.song}<SearchRow {song} currentTrackId={visiblePlayback.currentTrackId} isPlaying={visiblePlayback.isPlaying} onPlay={onPlaySong} {onOpenArtist} onOpenAlbum={id=>openAlbumForSong(song,id)}/>
            {:else if row.card}{@const card=row.card}<SearchResultCard {card} size={card.kind==='artist'?'artist':card.kind==='playlist'?'playlist':'album'} onActivate={()=>openCard(card)}/>{/if}
          {/each}</div>
          </HorizontalNavigation>
        {:else if entry.kind==='loading'}
          <div class="state" role="status"><span class="spinner"></span></div>
        {:else if entry.kind==='grid'}
          <SearchCategoryGrid rows={entry.rows} label={providerHeading(entry.section.title,$language)} videoBadge={!onlyVideos(entry.section)} currentTrackId={visiblePlayback.currentTrackId} isPlaying={visiblePlayback.isPlaying} {onPlaySong} {onOpenArtist} {openAlbumForSong}/>
        {:else if entry.kind==='tiles'}
          <div class="tiles" data-tiles style:--tile-columns={entry.columns}>{#each entry.rows as row (row.itemIndex)}{@const card=row.card!}<MediaCard {card} onOpen={()=>openCard(card)} {onOpenArtist}/>{/each}</div>
        {:else if entry.kind==='row'}{@const row=entry.row}
          <div class="row">
          {#if row.song}{@const song=row.song}<SearchRow {song} videoBadge={!onlyVideos(entry.section)} currentTrackId={visiblePlayback.currentTrackId} isPlaying={visiblePlayback.isPlaying} onPlay={onPlaySong} {onOpenArtist} onOpenAlbum={id=>openAlbumForSong(song,id)}/>
          {:else if row.card}{@const card=row.card}<SearchRow {card} onOpen={openCard} {onOpenArtist}/>{/if}
          </div>
        {/if}
      {/snippet}
    </SearchViewport>
    {#if displayData.page?.continuation&&!categoryMode}<ControlButton class="load-more" type="button" disabled={displayData.loadingMore} onclick={onLoadMore}>{$t(displayData.loadingMore?'common.loading':'search.provider.load_more')}</ControlButton>{/if}
    {#if !displayData.isLoading&&!displayData.error&&!displayPage?.sections.length}<div class="state empty-state"><strong>{$t(displayData.hasSearched?'search.empty.query':'search.empty.prompt_title',[displayData.lastSearchedQuery])}</strong></div>{/if}
    </div>
  </div>
</div>

<style>
  .search-page { display:flex; width:100%; min-height:0; height:100%; flex:1; flex-direction:column; margin:0; color:#f2f2f4; }
  /* One scroller for the whole page: the title goes up with the results and the bar with the field and the filters stays
     pinned under the window buttons (PAR-066, BUS-05). */
  .results-scroll { box-sizing:border-box; min-height:0; flex:1; overflow:auto; overflow-anchor:none; padding:0 var(--page-gutter) 120px; }
  /* The space over the title is its margin, not padding of the scroller: a sticky bar stops at the padding and would let
     the results show above it. */
  h1 { position:relative; z-index:31; margin:calc(var(--titlebar-height, 0px) + var(--page-header-top)) 0 0; height:48px; font-size:var(--page-title-size); font-weight:700; line-height:1.2; letter-spacing:-.4px; pointer-events:none; }
  .search-header { position:sticky; z-index:30; top:0; display:flex; flex-direction:column; gap:10px; min-width:0; margin:calc(-1 * var(--titlebar-height, 0px)) calc(-1 * var(--page-gutter)) 0; padding:calc(var(--titlebar-height, 0px) + var(--page-header-gap)) var(--page-gutter) 10px; pointer-events:none; }
  .search-header > :global(*) { pointer-events:auto; }
  .search-header::before { content:''; position:absolute; z-index:-1; inset:0; border-bottom:1px solid rgb(255 255 255 / 7%); background:rgb(27 27 30 / 94%); backdrop-filter:blur(18px) saturate(1.2); opacity:0; pointer-events:none; }
  .search-header.pinned::before { opacity:1; }
  @media (prefers-reduced-motion: no-preference) { .search-header::before { transition:opacity .14s ease-out; } }
  .search-form { position:relative; z-index:31; width:100%; margin:0; }
  .search-field { position:relative; display:flex; width:100%; align-items:center; }
  .search-field input { box-sizing:border-box; width:100%; height:40px; padding:9px 40px; border:1px solid rgb(255 255 255 / 9%); border-radius:999px; outline:none; background:rgb(255 255 255 / 7%); color:#fff; font:inherit; font-size:14px; line-height:20px; }
  .search-field input::-webkit-search-cancel-button { display:none; }
  .search-field input:focus { border-color:rgb(255 255 255 / 24%); background:rgb(255 255 255 / 9%); }
  .search-field input::placeholder { color:rgb(255 255 255 / 48%); }
  .search-icon { position:absolute; left:14px; color:rgb(255 255 255 / 70%); pointer-events:none; }
  .clear-button { position:absolute; right:10px; display:grid; width:24px; height:24px; place-items:center; padding:0; border:0; border-radius:50%; background:transparent; color:rgb(255 255 255 / 60%); cursor:pointer; }
  .clear-button svg { width:16px; height:16px; fill:none; stroke:currentColor; stroke-width:1.5; }
  .input-spinner { position:absolute; right:14px; width:14px; height:14px; border:1.5px solid rgb(255 255 255 / 20%); border-top-color:rgb(255 255 255 / 76%); border-radius:50%; animation:spin .75s linear infinite; }
  .clear-button:hover { color:#fff; background:rgb(255 255 255 / 9%); }
  .preview-popover { position:absolute; z-index:40; top:42px; left:50%; box-sizing:border-box; display:flex; width:100%; max-height:min(340px, calc(100vh - 150px)); flex-direction:column; transform:translateX(-50%); padding:8px; border:1px solid rgb(255 255 255 / 10%); border-radius:14px; background:rgb(39 39 44 / 97%); box-shadow:0 16px 48px rgb(0 0 0 / 48%); }
  .preview-content { box-sizing:border-box; width:100%; min-height:0; flex:1; overflow-y:auto; border-radius:8px; }
  .preview-footer { box-sizing:border-box; display:flex; width:100%; flex:none; align-items:center; gap:8px; padding:8px 10px 2px; border-top:1px solid rgb(255 255 255 / 8%); color:rgb(255 255 255 / 48%); font-size:11.5px; }
  .preview-footer svg { width:14px; height:14px; margin-left:auto; fill:none; stroke:currentColor; stroke-width:1.5; stroke-linecap:round; stroke-linejoin:round; }
  .search-actions{display:flex;align-items:center;flex-wrap:wrap;gap:8px;padding:8px 0;}
  .principal-container { container-type:inline-size; padding-bottom:12px; }
  .heading { padding-top:8px; }
  /* The rows' hover surface has its own padding; the covers stay under the page title (BUS-03). */
  .row { margin-inline:-10px; }
  .tiles { display:grid; grid-template-columns:repeat(var(--tile-columns),minmax(0,1fr)); gap:var(--shelf-gap); padding:2px 0 22px; }
  .results :global(.load-more) { margin-top:12px; }

  .correction{display:flex;flex-wrap:wrap;gap:8px 16px;margin-bottom:16px;color:#b6b6bf;font-size:13px;}
  .correction button{padding:0;border:0;background:transparent;color:#eee;font:inherit;cursor:pointer;}
  .correction button:hover{filter:brightness(1.2);}
  .card-shelf { display:flex; gap:var(--shelf-gap); overflow-x:auto; padding-block:2px 10px; }
  .state { display:flex; min-height:220px; flex-direction:column; align-items:center; justify-content:center; gap:10px; color:rgb(255 255 255 / 62%); text-align:center; }
  .state strong { color:rgb(255 255 255 / 86%); font-size:15px; font-weight:600; }
  .state span { font-size:12px; }

  .spinner { width:26px; height:26px; border:2px solid rgb(255 255 255 / 12%); border-top-color:#d06c70; border-radius:50%; animation:spin .75s linear infinite; }
  @keyframes spin { to { transform:rotate(360deg); } }
  .partial-error { display:flex; flex-wrap:wrap; align-items:center; gap:8px 12px; margin:0 0 16px; padding:9px 12px; border:1px solid rgb(211 103 110 / 38%); border-radius:8px; background:rgb(120 45 50 / 16%); color:#e6babc; font-size:12px; }

  button:focus-visible { outline:2px solid var(--sideb-highlight, #d06c70); outline-offset:2px; }

</style>
