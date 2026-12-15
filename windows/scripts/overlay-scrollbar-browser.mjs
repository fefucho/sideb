// Real Svelte pages and Chromium layout (synthetic metadata, no account/audio): page content reaches the window's right
// edge (no classic-scrollbar strip) and the overlay indicator appears while scrolling (FIX-367).
import assert from 'node:assert/strict';
import {writeFile,mkdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {spawn} from 'node:child_process';
import {createServer} from 'vite';
import {svelte} from '@sveltejs/vite-plugin-svelte';
const root=fileURLToPath(new URL('../',import.meta.url)),cache=path.join(root,'.cache/overlay-scrollbar-browser');
await mkdir(cache,{recursive:true});
const fixture=String.raw`<script>
import '$lib/styles/fonts.css';import '$lib/styles/tokens.css';
import {overlayScrollbar} from '$lib/scroll/overlayScrollbar';import {appearance} from '$lib/appearance/preferences';
import Home from '$lib/components/home/HomeView.svelte';
import Explore from '$lib/components/explore/ExploreView.svelte';import Search from '$lib/components/search/SearchView.svelte';
import Library from '$lib/components/library/LibraryView.svelte';import Album from '$lib/components/detail/AlbumDetailView.svelte';
import Artist from '$lib/components/detail/ArtistDetailView.svelte';
import {defaults} from '$lib/home/settings';import {emptyProviderSearchData} from '$lib/search/provider';
let mode=$state('home'),classic=$state(false),tab=$state('all');
const noop=()=>{};
const cover='data:image/svg+xml,'+encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="160" height="160"><rect width="160" height="160" fill="#61419b"/><circle cx="80" cy="80" r="48" fill="#bc8d83"/></svg>');
const card=(i,kind='album')=>({kind,id:kind+'-'+i,title:'Collection '+i,subtitle:'Fixture Artist',artists:'Fixture Artist',artistId:'artist',artistRuns:[{id:'artist',text:'Fixture Artist'}],album:null,albumId:null,thumbnail:cover,duration:'3:20',explicit:false});
const cards=Array.from({length:30},(_,i)=>card(i));
const chips=Array.from({length:12},(_,i)=>({title:'Category '+i,params:'opaque-'+i}));
const carousels=Array.from({length:6},(_,i)=>({title:'Shelf '+i,items:cards,moreBrowseId:null,moreParams:null}));
const settings=defaults();
const homeSections=Array.from({length:8},(_,i)=>({title:'Recommended '+i,format:'largeCards',items:cards}));
const search={...emptyProviderSearchData(),query:'fixture',lastSearchedQuery:'fixture',hasSearched:true,page:{chips:chips.map((c,i)=>({...c,id:String(i),selected:i===0})),correction:null,sections:Array.from({length:6},(_,i)=>({id:'albums'+i,title:'Albums '+i,layout:'carousel',items:cards,songs:[],actions:[],moreParams:null,moreQuery:null,moreBrowseId:null})),continuation:null}};
const artist={channelId:'artist',name:'Fixture Artist',thumbnail:cover,description:null,subscribers:null,monthlyListeners:null,subscribed:false,radioPlaylistId:null,topSongs:[],topSongsId:null,sections:carousels};
const album={browseId:'album',title:'Fixture Album',artist:'Fixture Artist',artistId:'artist',artistRuns:[],subtitle:null,secondSubtitle:null,description:null,thumbnail:cover,items:[],playlistId:null,inLibrary:false,sections:carousels};
window.lab={show:value=>{mode=value},classic:value=>{classic=value},indicator:value=>appearance.setScrollIndicator(value)};
</script>
<div class="app-frame">
{#key classic}
<div class="content-column" use:overlayScrollbar={{enabled:!classic}} class:own-scroller={mode==='explore'||mode==='search'}>
{#if mode==='home'}<Home {chips} sections={homeSections} selectedChipParams={null} isLoading={false} error={null} onSelectChip={noop} onRetry={noop} onOpenAlbum={noop} onPlaySong={noop} onOpenArtist={noop} onOpenPlaylist={noop} hasMore={false} isLoadingMore={false} moreError={null} moreNotice={null} onLoadMore={noop} auth={{state:'ready',name:'Fixture',thumbnail:null}} session="overlay" {settings} kind="albums" albums={cards} playlists={[]} history={[]} onSettings={noop} onKind={noop} interactive={true} libraryError={null} onRetryLibrary={noop} metadata={{}} onVisibleCollections={noop} onCapacity={noop}/>
{:else if mode==='explore'}<Explore active data={{route:'discover',items:cards,sections:[],countries:[],detectedCountry:null,regionMessage:null,isLoading:false,error:null,scrollTop:0}} onNavigate={noop} onRefresh={noop} onOpenCard={noop}/>
{:else if mode==='search'}<Search active data={search} backendReady currentTrackId={null} isPlaying={false} draftQuery="fixture" preview={{query:"fixture",associatedQuery:"fixture",entries:[],results:null,isLoading:false,error:null}} onDraftChange={noop} onPreviewFocus={noop} onPreviewDismiss={noop} onAction={noop} onSelectParams={noop} onLoadMore={noop} onMore={noop} onSubmit={noop} onRetry={noop} onModeChange={noop} onPlaySong={noop} onOpenAlbum={noop} onOpenArtist={noop} onOpenPlaylist={noop}/>
{:else if mode==='library'}<Library active accountKey="overlay" loggedIn {tab} songs={[]} playlists={cards.map(c=>({...c,kind:'playlist'}))} albums={cards} artists={cards.map(c=>({...c,kind:'artist'}))} loading={false} loadingMore={false} error={null} continuation={null} currentTrackId={null} isPlaying={false} likedIds={new Set()} pendingIds={new Set()} onTab={value=>tab=value} onRefresh={noop} onLoadMore={noop} onPlay={noop} onOpenCard={noop} onToggleLike={noop} onToggleSaved={noop} onCreatePlaylist={noop} onLogin={noop}/>
{:else if mode==='album'}<Album {album} isLoading={false} error={null} currentTrackId={null} isPlaying={false} loggedIn={false} onRetry={noop} onPlay={noop} onOpenArtist={noop} onOpenAlbum={noop} onOpenCatalog={noop} onToggleLibrary={async()=>{}}/>
{:else}<Artist {artist} isLoading={false} error={null} currentTrackId={null} isPlaying={false} loggedIn={false} onRetry={noop} onPlay={noop} onStartRadio={async()=>{}} onToggleSubscription={async()=>{}} onOpenArtist={noop} onOpenAlbum={noop} onOpenCatalog={noop}/>{/if}
</div>
{/key}
</div>
<style>:global(body){margin:0;background:#1b1b1e;color:white;font-family:var(--sideb-font-family,Inter,sans-serif)}.app-frame{isolation:isolate;display:flex;height:100vh}.content-column{flex:1;min-width:0;height:100%;overflow-y:auto;overflow-x:hidden}.content-column.own-scroller{overflow:hidden}.content-column :global(.home){min-height:0}</style>`;
await writeFile(path.join(cache,'Fixture.svelte'),fixture);
await writeFile(path.join(cache,'main.js'),"import {mount} from 'svelte';import Fixture from './Fixture.svelte';mount(Fixture,{target:document.getElementById('app')});");
await writeFile(path.join(cache,'index.html'),'<div id="app"></div><script type="module" src="/main.js"></script>');
const server=await createServer({configFile:false,root:cache,publicDir:path.join(root,'static'),plugins:[svelte()],resolve:{alias:{$lib:path.join(root,'src/lib')}},server:{host:'127.0.0.1',port:0,watch:null,fs:{allow:[root]}},logLevel:'error'});
await server.listen();
const browser=spawn(process.env.SIDEB_BROWSER??'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',['--headless=new','--edge-skip-compat-layer-relaunch','--no-first-run','--disable-extensions','--remote-debugging-port=0',`--user-data-dir=${path.join(cache,'browser-'+Date.now())}`,'about:blank'],{windowsHide:true,stdio:['ignore','ignore','pipe']});
let stderr='',ws;browser.stderr.on('data',x=>stderr+=x);
try{
 for(let i=0;i<100&&!stderr.includes('DevTools listening on');i++)await new Promise(r=>setTimeout(r,100));
 const endpoint=stderr.match(/DevTools listening on (ws:\/\/[^\s]+)/)?.[1];assert.ok(endpoint,stderr);
 const pages=await(await fetch(new URL('/json/list',endpoint.replace('ws:','http:')))).json();
 ws=new WebSocket(pages.find(p=>p.type==='page').webSocketDebuggerUrl);await new Promise(r=>ws.addEventListener('open',r,{once:true}));
 let id=0;const pending=new Map(),errors=[],evidence=[];
 ws.addEventListener('message',e=>{const m=JSON.parse(e.data);if(m.id){const p=pending.get(m.id);pending.delete(m.id);m.error?p.reject(m.error):p.resolve(m.result)}else if(m.method==='Runtime.exceptionThrown')errors.push(m.params.exceptionDetails.exception?.description??m.params.exceptionDetails.text)});
 const send=(method,params={})=>new Promise((resolve,reject)=>{const key=++id,timer=setTimeout(()=>reject(Error(method+' timeout')),20000);pending.set(key,{resolve:v=>{clearTimeout(timer);resolve(v)},reject:e=>{clearTimeout(timer);reject(e)}});ws.send(JSON.stringify({id:key,method,params}))});
 const evaluate=async expression=>{const r=await send('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true});assert.ok(!r.exceptionDetails,JSON.stringify(r.exceptionDetails));return r.result.value};
 const settle=(ms=200)=>new Promise(r=>setTimeout(r,ms));
 const shot=async name=>{const s=await send('Page.captureScreenshot',{format:'png'});await writeFile(path.join(cache,name+'.png'),Buffer.from(s.data,'base64'));};
 await send('Runtime.enable');
 await send('Emulation.setDeviceMetricsOverride',{width:1000,height:800,deviceScaleFactor:1,mobile:false});
 await send('Page.navigate',{url:server.resolvedUrls.local[0]});
 for(let i=0;i<300;i++){if(await evaluate('!!window.lab'))break;await settle(100)}
 assert.ok(await evaluate('!!window.lab'),errors.join('\n'));await evaluate('document.fonts.ready');await settle();
 // The page scroller of each mode, and how far its widest horizontal row reaches compared with the window.
 const measure=`(()=>{const column=document.querySelector('.content-column');const own=document.querySelector('.explore-scroll,.results-scroll');const scroller=column.classList.contains('own-scroller')?own:column;
  const rows=[...scroller.querySelectorAll('*')].filter(e=>{const s=getComputedStyle(e);return (s.overflowX==='auto'||s.overflowX==='scroll')&&e.scrollWidth>e.clientWidth+1});
  const reach=Math.max(0,...rows.map(e=>e.getBoundingClientRect().right));
  return {gutter:scroller.offsetWidth-scroller.clientWidth,scrollable:scroller.scrollHeight>scroller.clientHeight+1,rows:rows.length,reach:Math.round(reach),window:innerWidth};})()`;
 for(const mode of ['home','explore','search','library','album','artist']){
  await evaluate(`lab.classic(false);lab.show(${JSON.stringify(mode)})`);await settle(400);
  const after=await evaluate(measure);
  await evaluate(`lab.classic(true)`);await settle(400);
  const before=await evaluate(measure);
  // Explore and Search own their scroller (always overlay); «before» only differs for the content column.
  await shot(mode+'-before-classic');
  await evaluate(`lab.classic(false)`);await settle(400);
  evidence.push({mode,before,after});
  assert.equal(after.gutter,0,mode+': the page scroller still reserves a scrollbar strip');
  if(after.rows)assert.ok(after.reach>=after.window-1,mode+`: rows stop at ${after.reach}px of ${after.window}px`);
  // Default (setting off): scrolling shows no bar at all. With the setting on, the overlay thumb appears at the right
  // edge and fades out afterwards.
  if(after.scrollable){
   const scrollTo=top=>evaluate(`(()=>{const column=document.querySelector('.content-column');const s=column.classList.contains('own-scroller')?document.querySelector('.explore-scroll,.results-scroll'):column;s.scrollTop=${top};})()`);
   await evaluate('lab.indicator(false)');await scrollTo(250);await settle(120);
   assert.equal(await evaluate(`[...document.querySelectorAll('[data-overlay-scrollbar]')].some(e=>e.style.opacity==='1')`),false,mode+': a bar shows although the setting is off');
   await shot(mode+'-scrolling-setting-off');
   await evaluate('lab.indicator(true)');await scrollTo(400);await settle(120);
   const thumb=await evaluate(`(()=>{const t=[...document.querySelectorAll('[data-overlay-scrollbar]')].find(e=>e.style.opacity==='1');if(!t)return null;const r=t.getBoundingClientRect();return {right:Math.round(r.right),width:r.width,height:Math.round(r.height)}})()`);
   assert.ok(thumb,mode+': no overlay thumb while scrolling');
   assert.ok(thumb.right>=after.window-4&&thumb.right<=after.window,mode+': thumb not at the right edge '+JSON.stringify(thumb));
   evidence.at(-1).thumb=thumb;
   await shot(mode+'-scrolling');
   await settle(1200);
   assert.equal(await evaluate(`[...document.querySelectorAll('[data-overlay-scrollbar]')].some(e=>e.style.opacity==='1')`),false,mode+': thumb never fades');
   await evaluate('lab.indicator(false)');
  }
 }
 assert.deepEqual(errors,[]);
 console.log(JSON.stringify(evidence,null,1));
 console.log('screenshots: '+cache);
}finally{ws?.close();browser.kill();await server.close();}
