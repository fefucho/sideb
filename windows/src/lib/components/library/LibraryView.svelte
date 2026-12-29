<script lang="ts">
  import HorizontalNavigation from '../common/HorizontalNavigation.svelte';
  import ControlButton from '$lib/components/common/ControlButton.svelte';
  import ControlFilter from '$lib/components/common/ControlFilter.svelte';
  import ControlSegments from '$lib/components/common/ControlSegments.svelte';
  import ChoiceMenu, { type ChoiceGroup } from '$lib/components/common/ChoiceMenu.svelte';
  import MenuIcon from '../menu/MenuIcon.svelte';

  import { onMount, tick, untrack } from 'svelte';
  import { t, language, resolveMessage } from '$lib/i18n';
  import type { BrowseCardDto } from '$lib/types';
  import type { AccountSongDto as SongDto } from '$lib/account/types';
  import { libraryDefaults, readLibraryPreferences, writeLibraryPreferences, orderedLibraryCards, libraryMatches, libraryKey, libraryNavigation, type LibraryPreferences, type LibrarySection } from '$lib/library/preferences';
  import VirtualCatalog from '../explore/VirtualCatalog.svelte';
  import VirtualStack from '../common/VirtualStack.svelte';
  import PageHeader from '../common/PageHeader.svelte';
  import SectionHeading from '../common/SectionHeading.svelte';
  import LibraryCollection from './LibraryCollection.svelte';
  import { createRail } from '$lib/horizontal/rail';
  import { revealSelected } from '$lib/horizontal/reveal';
  import AccountTrackTable from './AccountTrackTable.svelte';
  import ContinuationLoader from '../detail/ContinuationLoader.svelte';
  interface Props {
    active?: boolean; accountKey?: string; loggedIn: boolean; tab: LibrarySection; songs: SongDto[];
    playlists: BrowseCardDto[]; albums: BrowseCardDto[]; artists: BrowseCardDto[];
    loading: boolean; loadingMore: boolean; error: string | null; continuation: string | null;
    currentTrackId: string | null; isPlaying: boolean; likedIds: Set<string>; pendingIds: Set<string>;
    onTab: (tab: LibrarySection) => void; onRefresh: () => void; onLoadMore: () => Promise<void> | void;
    onPlay: (index: number, tracks?: SongDto[], usesContinuation?: boolean) => void; onOpenCard: (card: BrowseCardDto) => void;
    onOpenArtist?: (id: string) => void; onOpenAlbum?: (id: string) => void;
    onToggleLike: (track: SongDto) => void; onToggleSaved: (track: SongDto) => void;
    onCreatePlaylist: () => void; onLogin: () => void;
    /** «Buscar en YouTube Music» when the library has no match. */
    onSearch?: (query: string) => void;
  }
  let { active = true, accountKey = 'guest', loggedIn, tab: liveTab, songs: liveSongs, playlists: livePlaylists, albums: liveAlbums, artists: liveArtists, loading: liveLoading, loadingMore: liveLoadingMore, error: liveError, continuation: liveContinuation,
    currentTrackId: liveTrack, isPlaying: livePlaying, likedIds: liveLikes, pendingIds: livePending, onTab, onRefresh, onLoadMore, onPlay,
    onOpenCard, onOpenArtist, onOpenAlbum, onToggleLike, onToggleSaved, onCreatePlaylist, onLogin, onSearch }: Props = $props();
  const currentInputs = () => ({tab:liveTab,songs:liveSongs,playlists:livePlaylists,albums:liveAlbums,artists:liveArtists,
    loading:liveLoading,loadingMore:liveLoadingMore,error:liveError,continuation:liveContinuation,
    currentTrackId:liveTrack,isPlaying:livePlaying,likedIds:liveLikes,pendingIds:livePending});
  let rendered = $state(untrack(currentInputs));
  $effect(() => { const next=currentInputs(); if(active)rendered=next; });
  const tab=$derived(rendered.tab),songs=$derived(rendered.songs),playlists=$derived(rendered.playlists),albums=$derived(rendered.albums),artists=$derived(rendered.artists);
  const loading=$derived(rendered.loading),loadingMore=$derived(rendered.loadingMore),error=$derived(rendered.error),continuation=$derived(rendered.continuation);
  const currentTrackId=$derived(rendered.currentTrackId),isPlaying=$derived(rendered.isPlaying),likedIds=$derived(rendered.likedIds),pendingIds=$derived(rendered.pendingIds);
  let root:HTMLElement; let tabRow=$state<HTMLElement>();
  let measured=$state(0), width=$state(0);
  // A covered page measures 0: keep the last real width.
  $effect(()=>{if(measured>0)width=measured;});
  /** Beside the playback sidebar in a small or medium window: grid/list joins the sort menu and the five tabs keep their room. */
  const tight=$derived(width>0&&width<710);
  const rails={pinned:createRail(),playlists:createRail(),albums:createRail(),artists:createRail()};
  /** Cards per shelf in «Todo»; the list stays short because its rows stack. */
  const SHELF_ITEMS=15, LIST_ITEMS=6;
  $effect(()=>{tab;loggedIn;if(!active)return;const frame=requestAnimationFrame(()=>revealSelected(tabRow));return()=>cancelAnimationFrame(frame);});
  const pageScroll = () => root?.closest<HTMLElement>('[data-page-scroll], .content-column');
  $effect(() => { if(!active)cancelSearch(); });
  let prefs = $state<LibraryPreferences>(libraryDefaults());
  let query = $state('');
  let searching = $state(false);
  let searchedPages = $state(0);
  let searchGeneration = 0;
  let mounted = $state(false);
  let activeAccount = '';
  const tabs = $derived([
    {id:'all' as const,label:$t('library.tab.all')}, {id:'songs' as const,label:$t('search.filter.songs')},
    {id:'playlists' as const,label:$t('windows.ui.playlists')}, {id:'albums' as const,label:$t('sidebar.albums')}, {id:'artists' as const,label:$t('search.filter.artists')},
  ]);
  const sections = $derived([
    {id:'playlists' as const,label:$t('windows.ui.playlists'),cards:playlists.map(c=>({...c,kind:'playlist'}))},
    {id:'albums' as const,label:$t('sidebar.albums'),cards:albums.map(c=>({...c,kind:'album'}))},
    {id:'artists' as const,label:$t('search.filter.artists'),cards:artists.map(c=>({...c,kind:'artist'}))},
  ]);
  const effectiveOrder = $derived(prefs.order==='artist'&&tab!=='songs'&&tab!=='albums'?'original':prefs.order);
  const orders = $derived(['original','name',...(tab==='songs'||tab==='albums'?['artist']:[])].map(value=>({value,label:$t(`library.sort.${value}`)})));
  const orderLabel = $derived(orders.find(option=>option.value===effectiveOrder)?.label ?? '');
  const sortGroups = $derived<ChoiceGroup[]>([
    {label:tight&&tab!=='songs'?$t('menu.sort'):undefined,value:effectiveOrder,options:orders,onSelect:order=>{prefs={...prefs,order:order as LibraryPreferences['order']};save();}},
    ...(tight&&tab!=='songs'?[{label:$t('windows.library.viewAs'),value:prefs.layout as string,options:(['grid','list'] as const).map(value=>({value,label:$t(`library.view.${value}`)})),onSelect:(layout:string)=>{prefs={...prefs,layout:layout as LibraryPreferences['layout']};save();}}]:[]),
  ]);
  const cards = $derived(orderedLibraryCards(sections.find(s=>s.id===tab)?.cards ?? [],query,effectiveOrder));
  const allCards = $derived(sections.flatMap(s=>s.cards));
  const pins = $derived(prefs.pins.map(p=>allCards.find(c=>libraryKey(c)===libraryKey(p))??p).filter(c=>libraryMatches(query,c.title,c.subtitle)));
  const visibleSongs = $derived(songs.map((song,index)=>({song,index})).filter(({song})=>libraryMatches(query,song.title,song.artists,song.album))
    .sort((a,b)=>prefs.order==='original'?a.index-b.index:(prefs.order==='artist'?a.song.artists:a.song.title).localeCompare(prefs.order==='artist'?b.song.artists:b.song.title,undefined,{sensitivity:'base',numeric:true})||a.index-b.index));
  function save() { if (activeAccount && activeAccount !== 'guest') writeLibraryPreferences(localStorage,activeAccount,prefs); }
  function selectTab(next:LibrarySection) { cancelSearch(); prefs={...prefs,tab:next}; save(); onTab(next); }
  function togglePin(card:BrowseCardDto) { const key=libraryKey(card); prefs={...prefs,pins:prefs.pins.some(p=>libraryKey(p)===key)?prefs.pins.filter(p=>libraryKey(p)!==key):[...prefs.pins,card].slice(0,50)}; save(); }
  function movePin(card:BrowseCardDto,delta:number) { const list=[...prefs.pins]; const i=list.findIndex(p=>libraryKey(p)===libraryKey(card)); const next=i+delta; if(next<0||next>=list.length)return; [list[i],list[next]]=[list[next],list[i]]; prefs={...prefs,pins:list}; save(); }
  const moveOf=(card:BrowseCardDto)=>{const index=prefs.pins.findIndex(p=>libraryKey(p)===libraryKey(card));return{up:index>0?()=>movePin(card,-1):undefined,down:index>=0&&index<prefs.pins.length-1?()=>movePin(card,1):undefined};};
  function cancelSearch() { searchGeneration++; searching=false; }
  async function searchRest() {
    if(!active||searching||loading||loadingMore)return;
    const generation=++searchGeneration; searching=true; searchedPages=0;
    for(let page=0;page<8;page++) {
      if(!active||generation!==searchGeneration||!continuation||error)break;
      const token=continuation; await onLoadMore(); await tick();
      if(generation!==searchGeneration||error)break;
      searchedPages++; if(continuation===token)break;
    }
    if(generation===searchGeneration)searching=false;
  }
  $effect(()=>{ query; cancelSearch(); searchedPages=0; });
  $effect(()=>{ if(!mounted)return; const next=loggedIn&&accountKey!=='account:'?accountKey:'guest'; if(next===activeAccount)return;
    cancelSearch(); activeAccount=next; prefs=readLibraryPreferences(localStorage,next); query=libraryNavigation.get(next)?.query??'';
    if(active&&loggedIn&&tab!==prefs.tab)onTab(prefs.tab);
    void tick().then(()=>{ const scroll=pageScroll(); if(scroll)scroll.scrollTop=libraryNavigation.get(next)?.scroll??0; });
  });
  onMount(()=>{
    mounted=true;
    const scroll=pageScroll();
    const remember=()=>{if(active&&activeAccount)libraryNavigation.set(activeAccount,{query,scroll:scroll?.scrollTop??0});};
    scroll?.addEventListener('scroll',remember,{passive:true});
    return()=>{ remember(); cancelSearch(); scroll?.removeEventListener('scroll',remember); };
  });
</script>

<main class="library" bind:this={root} bind:clientWidth={measured} inert={!active} aria-busy={loading}>
  <PageHeader title={$t('sidebar.library')} onRefresh={loggedIn?onRefresh:undefined} refreshLabel={$t('library.refresh')}>
    {#snippet actions()}{#if loggedIn}
      <div class="search glass"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/></svg>
        <input type="search" spellcheck="false" bind:value={query} placeholder={$t('library.search.placeholder')} aria-label={$t('library.search.placeholder')} />
        {#if query}<button class="clear" type="button" aria-label={$t('detail.search.clear')} onclick={()=>query=''}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m7 7 10 10M17 7 7 17"/></svg></button>{/if}
      </div>
      <ControlButton class="library-create" aria-label={$t('library.new_playlist')} title={$t('library.new_playlist')} onclick={onCreatePlaylist}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg><span class="create-label">{$t('library.new_playlist')}</span></ControlButton>
    {/if}{/snippet}
    <div class="toolbar">
      <div class="tab-space"><HorizontalNavigation {active} small bleed="var(--page-gutter)" bleedEnd={loggedIn?'0px':'var(--page-gutter)'} label={$t('windows.ui.librarySections')}><nav class="tabs" data-horizontal-scroll bind:this={tabRow} aria-label={$t('windows.ui.librarySections')}>
        {#each tabs as item (item.id)}<ControlFilter type="button" selected={tab===item.id} onclick={()=>selectTab(item.id)}><svg viewBox="0 0 24 24" aria-hidden="true">{#if item.id==='all'}<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>{:else if item.id==='songs'}<path d="M10 17V5l10-2v12M10 8l10-2"/><ellipse cx="6.5" cy="17.5" rx="3.5" ry="2.5"/><ellipse cx="16.5" cy="15.5" rx="3.5" ry="2.5"/>{:else if item.id==='playlists'}<path d="M4 5h15M4 10h15M4 15h8M17 14v7M13.5 17.5h7"/>{:else if item.id==='albums'}<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="2.5"/>{:else if item.id==='artists'}<circle cx="12" cy="7.5" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>{/if}</svg>{item.label}</ControlFilter>{/each}
      </nav></HorizontalNavigation></div>
      {#if loggedIn}<div class="view-tools"><ChoiceMenu class="library-sort" label={$t('library.sort.label')} triggerLabel={`${$t('library.sort.label')}: ${orderLabel}`} groups={sortGroups}><MenuIcon name="sort" /><span class="sort-label">{orderLabel}</span><svg class="chevron" viewBox="0 0 24 24" aria-hidden="true"><path d="m7 10 5 5 5-5"/></svg></ChoiceMenu>
        {#if tab!=='songs'&&!tight}<ControlSegments id="library-layout" appearance="toolbar" label={$t('library.view.grid') + ' / ' + $t('library.view.list')}
          options={[{id:'grid',label:$t('library.view.grid')},{id:'list',label:$t('library.view.list')}]}
          value={prefs.layout} onChange={layout=>{prefs={...prefs,layout};save();}} iconOnly>
          {#snippet icon(layout)}<svg viewBox="0 0 24 24" aria-hidden="true">{#if layout==='grid'}<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>{:else}<path d="M9 6h11M9 12h11M9 18h11M4 6h.01M4 12h.01M4 18h.01"/>{/if}</svg>{/snippet}
        </ControlSegments>{/if}
      </div>{/if}
    </div>
  </PageHeader>
  <div class="divider"></div>
  {#if loggedIn&&tab==='songs'&&query.trim()}
    <div class="coverage" role="status"><span>{$t(continuation?'library.search.loaded':'library.search.complete',[String(songs.length)])} {searchedPages? $t('library.search.progress',[String(searchedPages)]):''}</span>
      {#if searching}<ControlButton emphasis="quiet" size="utility" onclick={cancelSearch}>{$t('library.search.cancel')}</ControlButton>{:else if continuation}<ControlButton emphasis="quiet" size="utility" disabled={loading} loading={loadingMore} onclick={searchRest}>{$t(searchedPages?'library.search.continue':'library.search.rest')}</ControlButton>{/if}
    </div>
  {/if}
  {#if !loggedIn}
    <section class="state"><h2>{$t('library.login_required')}</h2><ControlButton emphasis="prominent" type="button" onclick={onLogin}>{$t('account.sign_in')}</ControlButton></section>
  {:else if tab==='songs'}
    {#if loading&&songs.length===0}<section class="state" role="status"><span class="spinner"></span><p>{$t('windows.ui.loadingSongs')}</p></section>
    {:else if error&&songs.length===0}<section class="state" role="alert"><h2>{$t('library.error.load_songs')}</h2><p>{resolveMessage(error,$language)}</p><ControlButton emphasis="prominent" type="button" onclick={onRefresh}>{$t('sidebar.retry')}</ControlButton></section>
    {:else if visibleSongs.length===0}{#if query.trim()}{@render noMatch(Boolean(continuation))}{:else}<section class="state"><h2>{$t(continuation?'library.search.empty':'library.empty.songs')}</h2>{#if continuation}<p>{$t('library.search.pending')}</p>{/if}</section>{/if}
    {:else}<AccountTrackTable {active} items={visibleSongs.map(item=>item.song)} {currentTrackId} {isPlaying} onPlay={index=>onPlay(index,visibleSongs.map(item=>item.song),!query.trim()&&prefs.order==='original')} {likedIds} {pendingIds} {onToggleLike} {onToggleSaved} {onOpenArtist} {onOpenAlbum} />{/if}
  {:else if loading&&allCards.length===0}<section class="state" role="status"><span class="spinner"></span><p>{$t('common.loading')}</p></section>
  {:else if tab==='all'}
    {#if pins.length}{@render shelf('pinned',$t('library.pinned'),pins)}{/if}
    {#each sections as section (section.id)}{@const matching=orderedLibraryCards(section.cards,query,effectiveOrder)}
      {#if matching.length}{@render shelf(section.id,section.label,matching.slice(0,prefs.layout==='list'?LIST_ITEMS:SHELF_ITEMS),()=>selectTab(section.id))}{/if}
    {/each}
    {#if !allCards.length&&!loading&&!error}<section class="state"><h2>{$t('library.empty.all')}</h2></section>{:else if query&&!pins.length&&!allCards.some(c=>libraryMatches(query,c.title,c.subtitle))}{@render noMatch()}{/if}
  {:else if error&&cards.length===0&&!query}<section class="state" role="alert"><h2>{$t('library.error.load')}</h2><p>{resolveMessage(error,$language)}</p><ControlButton emphasis="prominent" type="button" onclick={onRefresh}>{$t('sidebar.retry')}</ControlButton></section>
  {:else if cards.length===0&&query.trim()}{@render noMatch()}
  {:else if cards.length===0}<section class="state"><h2>{$t(tab==='playlists'?'library.empty.playlists':tab==='artists'?'library.empty.artists':'sidebar.no_saved_albums')}</h2></section>
  {:else}<section class="card-content"><div class="grid">{#if prefs.layout==='grid'}<VirtualCatalog {active} items={cards} rowExtra={100} scrollSelector="[data-page-scroll], .content-column">{#snippet children(card)}{@render collection(card)}{/snippet}</VirtualCatalog>{:else}<VirtualStack {active} items={cards} height={()=>60} key={libraryKey} scrollSelector="[data-page-scroll], .content-column">{#snippet children(card)}{@render collection(card)}{/snippet}</VirtualStack>{/if}</div></section>{/if}
  {#if loggedIn&&error}<div class="inline-error" role="alert">{resolveMessage(error,$language)}<ControlButton onclick={onRefresh}>{$t('sidebar.retry')}</ControlButton></div>{/if}
  {#if loggedIn&&loading&&allCards.length}<div class="updating" role="status">{$t('windows.ui.refreshing')}</div>{/if}
  {#if loggedIn&&tab==='songs'&&!query.trim()}<ContinuationLoader context="library:songs" cursor={continuation} loading={loadingMore} disabled={!active||loading} error={error} {onLoadMore} />{/if}
  <div class="bottom-space" aria-hidden="true"></div>
</main>
{#snippet collection(card:BrowseCardDto,ordered=false)}
  <LibraryCollection {card} list={prefs.layout==='list'} pinned={prefs.pins.some(p=>libraryKey(p)===libraryKey(card))} move={ordered?moveOf(card):undefined}
    onTogglePin={()=>togglePin(card)} onOpen={()=>onOpenCard(card)} {onOpenArtist} {onOpenAlbum} />
{/snippet}
{#snippet shelf(id:keyof typeof rails,label:string,items:BrowseCardDto[],onMore?:()=>void)}
  <section class="collection-section" aria-label={label}><SectionHeading title={label} {onMore} rail={rails[id]} />
    {#if prefs.layout==='list'}<div class="listing">{#each items as card (libraryKey(card))}{@render collection(card,id==='pinned')}{/each}</div>
    {:else}<VirtualCatalog {items} {active} horizontal bleed="var(--page-gutter)" rail={rails[id]} {label} scrollSelector="[data-page-scroll], .content-column">{#snippet children(card)}{@render collection(card,id==='pinned')}{/snippet}</VirtualCatalog>{/if}
  </section>
{/snippet}
{#snippet noMatch(pending=false)}
  <section class="state" role="status"><h2>{$t(`windows.library.noMatch.${tab}`,[query.trim()])}</h2>{#if pending}<p>{$t('library.search.pending')}</p>{/if}
    <div class="state-actions"><ControlButton onclick={()=>query=''}>{$t('detail.search.clear')}</ControlButton>{#if onSearch}<ControlButton emphasis="prominent" onclick={()=>onSearch(query.trim())}>{$t('windows.library.searchYouTube')}</ControlButton>{/if}</div></section>
{/snippet}
<style>
  /* Everything in the header is 40px high; the tabs lose their icons and the tools their text by column width (BIB-01…05). */
  .library { container:library / inline-size; position:relative; box-sizing:border-box; min-width:0; min-height:100%; color:#f7f7f8; background:var(--sideb-background, #1b1b1e); }
  .glass { box-sizing:border-box; border:1px solid var(--control-border); border-radius:var(--control-radius); color:var(--control-foreground); background:var(--control-surface); box-shadow:var(--control-shadow); }
  button { font:inherit; cursor:pointer; }
  svg { width:18px; height:18px; flex:none; fill:none; stroke:currentColor; stroke-width:1.7; stroke-linecap:round; stroke-linejoin:round; }
  .toolbar { display:flex; align-items:center; gap:16px; min-width:0; }
  .tab-space { flex:1; min-width:0; }
  .tabs { display:flex; align-items:center; gap:8px; overflow-x:auto; padding-block:4px; margin-block:-4px; }
  /* The title keeps its full text; the search field is what gives way. */
  .library :global(.page-title h1) { flex-shrink:0; }
  .search { display:flex; flex:0 999 300px; align-items:center; gap:9px; min-width:110px; height:40px; padding:0 8px 0 14px; color:#bfc0c8; }
  .search input { width:100%; min-width:0; padding:0; border:0; outline:0; color:#f3f3f6; background:transparent; font:inherit; font-size:14px; text-overflow:ellipsis; }
  .search input::placeholder { color:#b3b3be; opacity:1; } .search input::-webkit-search-cancel-button { display:none; }
  .search:focus-within { outline:2px solid var(--sideb-highlight); outline-offset:1px; }
  .clear { display:grid; place-items:center; width:26px; height:26px; padding:0; flex:none; border:0; border-radius:50%; color:inherit; background:transparent; } .clear:hover { background:var(--sideb-surface-hover); } .clear svg { width:16px; height:16px; }
  .view-tools { display:flex; flex:none; align-items:center; gap:8px; }
  .library :global(.library-sort) { padding-inline:14px 10px; } .library :global(.library-sort .chevron) { width:15px; height:15px; opacity:.75; }
  @container library (width < 1000px) { .tabs svg { display:none; } }
  /* The sort button only keeps its text while the five tabs still fit beside it. */
  @container library (width < 830px) {
    .tabs { --control-category-padding:14px; }
    .library :global(.library-sort) { width:40px; padding:0; } .sort-label, .library :global(.library-sort .chevron) { display:none; }
  }
  /* The five tabs always show whole: beside the playback sidebar the grid/list switch moves into the sort menu (BIB-02). */
  @container library (width < 710px) { .toolbar { gap:10px; } .tabs { --control-category-padding:11px; gap:6px; } }
  @container library (width < 640px) { .create-label { display:none; } .library :global(.library-create) { width:40px; padding:0; } }
  @container library (width < 540px) { .tabs { --control-category-padding:8px; --control-category-font:13px; gap:4px; } }
  /* Under this the field no longer fits beside the title: it takes its own line, like in Buscar (FIX-431). */
  @container library (width < 460px) { .library :global(.page-title) { flex-wrap:wrap; } .search { order:1; flex:1 0 100%; } }
  .divider { height:1px; margin:0 var(--page-gutter) 8px; background:rgb(255 255 255 / 9%); }
  .state { display:flex; min-height:320px; flex-direction:column; align-items:center; justify-content:center; gap:12px; padding:24px; color:#b9b9c0; text-align:center; }
  .state h2 { margin:0; max-width:32ch; color:#f3f3f5; font-size:17px; overflow-wrap:anywhere; } .state p { max-width:50ch; margin:0; font-size:13px; }
  .state-actions { display:flex; flex-wrap:wrap; justify-content:center; gap:10px; margin-top:6px; }
  .spinner { width:22px; height:22px; border:2px solid #ffffff30; border-top-color:var(--sideb-highlight); border-radius:50%; animation:spin .8s linear infinite; }
  .card-content { position:relative; } .grid { padding:16px var(--page-gutter) 0; }
  .updating { padding:8px var(--page-gutter) 0; color:#aaaab1; font-size:11px; }
  .inline-error { display:flex; align-items:center; gap:10px; margin:8px var(--page-gutter); padding:8px 12px; border-radius:7px; color:#ffd5d5; background:#9d303033; font-size:12px; }
  .bottom-space { height:130px; }
  .coverage { display:flex; gap:12px; align-items:center; min-height:32px; padding:0 var(--page-gutter); font-size:12px; color:#b6b6bf; }
  .collection-section { min-width:0; padding:8px var(--page-gutter) 22px; }
  .listing { padding-top:4px; }
  button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:3px; }
  @keyframes spin { to { transform:rotate(360deg); } }
  @media (prefers-reduced-motion:reduce) { .spinner { animation:none; } }
  @media (forced-colors:active) { .glass { color:ButtonText; background:ButtonFace; border-color:ButtonText; } }
</style>
