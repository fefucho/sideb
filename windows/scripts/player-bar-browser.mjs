// Real Svelte and Edge layout. Synthetic metadata, no user account or playback.
import assert from 'node:assert/strict';
import {writeFile,mkdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {spawn} from 'node:child_process';
import {createServer} from 'vite';
import {svelte} from '@sveltejs/vite-plugin-svelte';
const root=fileURLToPath(new URL('../',import.meta.url)),cache=path.join(root,'.cache/player-bar-browser');
await mkdir(cache,{recursive:true});
await writeFile(path.join(cache,'Fixture.svelte'),String.raw`<script>
import '$lib/styles/fonts.css';import '$lib/styles/tokens.css';import PlayerBar from '$lib/components/player/PlayerBar.svelte';import {setContext} from 'svelte';import {FEATURED_ARTIST_CONTEXT,featuredClauses} from '$lib/featured/artists';import {writable} from 'svelte/store';import {emptyJamState} from '$lib/jam/types';import {provideJamUi} from '$lib/components/jam/context';
provideJamUi({state:writable(emptyJamState()),actions:new Proxy({},{get:()=>async()=>{}}),searchSongs:async()=>[]});
let width=$state(820),liked=$state(false);const calls=[];const long='Very long music title with many words to test full scrolling and another long phrase and one more (Extended Version)';
let playback=$state({currentTrack:{videoId:'fixture',title:long,artists:'Fixture Artist',artistId:'artist',album:'Fixture Album',albumId:'album',thumbnail:null,contentRating:'explicit'},isPlaying:true,isLoading:false,isEnded:false,isShuffle:false,isRepeat:false,position:30,duration:240,volume:70,error:null,generation:1,queue:{items:[],currentIndex:null}});
setContext(FEATURED_ARTIST_CONTEXT,{scopeRevision:1,title:async track=>featuredClauses(track.title).map(c=>({...c,id:'guest'})),open:async(track,name,open)=>open('guest'),search:()=>{},candidates:async()=>[],choose:()=>{},clearChoice:()=>{}});
window.lab={liked:v=>liked=v,metadata:v=>playback={...playback,currentTrack:{...playback.currentTrack,...v}},width:v=>width=v,patch:v=>playback={...playback,...v},title:v=>playback={...playback,currentTrack:{...playback.currentTrack,title:v}},long:()=>playback={...playback,currentTrack:{...playback.currentTrack,title:long}},calls};
</script><main style:width={width+'px'}><PlayerBar {playback} {liked} loggedIn fullscreenOpen={false} onTogglePlayback={()=>calls.push('play')} onRetryPlayback={()=>calls.push('retry')} onPrevious={()=>calls.push('previous')} onNext={()=>calls.push('next')} onSeek={v=>calls.push(['seek',v])} onVolumeChange={v=>calls.push(['volume',v])} onSetShuffle={async()=>calls.push('shuffle')} onSetRepeat={async()=>calls.push('repeat')} onToggleFullscreen={()=>calls.push('fullscreen')} onToggleLike={()=>{liked=!liked;calls.push('like')}} onDislike={()=>{liked=false;calls.push('dislike')}} onOpenArtist={id=>calls.push(id)} onOpenAlbum={id=>calls.push(id)} onOpenMenu={()=>calls.push('menu')} onSelectPanel={id=>calls.push(id)}/></main><style>:global(body){margin:0;background:#19191c;color:white;font-family:var(--sideb-font-family,Inter,sans-serif)}main{position:absolute;top:180px;left:20px;max-width:calc(100vw - 40px)}</style>`);
await writeFile(path.join(cache,'main.js'),"import {mount} from 'svelte';import Fixture from './Fixture.svelte';mount(Fixture,{target:document.getElementById('app')});");
await writeFile(path.join(cache,'index.html'),'<div id="app"></div><script type="module" src="/main.js"></script>');
// The fixture is immutable once served. Its root also contains retained Edge
// profiles: watching those databases stalls CDP navigation as they change.
const server=await createServer({configFile:false,root:cache,publicDir:path.join(root,'static'),plugins:[svelte()],optimizeDeps:{entries:[path.join(cache,'index.html')]},resolve:{alias:{$lib:path.join(root,'src/lib')}},server:{watch:null,host:'127.0.0.1',port:0,fs:{allow:[root]}},logLevel:'error'});
await server.listen();
const browser=spawn(process.env.SIDEB_BROWSER??'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',['--headless=new','--edge-skip-compat-layer-relaunch','--no-first-run','--disable-extensions','--remote-debugging-port=0',`--user-data-dir=${path.join(cache,'browser-'+Date.now())}`,'about:blank'],{windowsHide:true,stdio:['ignore','ignore','pipe']});
let stderr='',ws;browser.stderr.on('data',x=>stderr+=x);
try{
 for(let i=0;i<100&&!stderr.includes('DevTools listening on');i++)await new Promise(r=>setTimeout(r,100));
 const endpoint=stderr.match(/DevTools listening on (ws:\/\/[^\s]+)/)?.[1];assert.ok(endpoint,stderr);
 const pages=await(await fetch(new URL('/json/list',endpoint.replace('ws:','http:')))).json();
 ws=new WebSocket(pages.find(p=>p.type==='page').webSocketDebuggerUrl);await new Promise(r=>ws.addEventListener('open',r,{once:true}));
 let id=0;const pending=new Map(),errors=[],evidence=[];
 ws.addEventListener('message',event=>{const m=JSON.parse(event.data);if(m.id){const p=pending.get(m.id);pending.delete(m.id);m.error?p.reject(m.error):p.resolve(m.result)}else if(m.method==='Runtime.exceptionThrown')errors.push(m.params.exceptionDetails.exception?.description??m.params.exceptionDetails.text)});
 const send=(method,params={})=>new Promise((resolve,reject)=>{const key=++id,timer=setTimeout(()=>reject(Error(method+' timeout')),20000);pending.set(key,{resolve:value=>{clearTimeout(timer);resolve(value)},reject:error=>{clearTimeout(timer);reject(error)}});ws.send(JSON.stringify({id:key,method,params}))});
 const evaluate=async expression=>{const r=await send('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true});assert.ok(!r.exceptionDetails,JSON.stringify(r.exceptionDetails));return r.result.value};
 const settle=()=>new Promise(resolve=>setTimeout(resolve,150));
 // Geometry/motion assertions run with an explicit preference, independent of the runner OS.
 await send('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'no-preference'}]});
 await send('Emulation.setFocusEmulationEnabled',{enabled:true});
 await send('Runtime.enable');await send('Page.navigate',{url:server.resolvedUrls.local[0]});
 for(let i=0;i<300;i++){if(await evaluate('!!window.lab'))break;await settle()}
 assert.ok(await evaluate('!!window.lab'),errors.join('\n'));await evaluate('document.fonts.ready');assert.equal(await evaluate('matchMedia("(prefers-reduced-motion: reduce)").matches'),false);
 assert.equal(await evaluate('document.querySelector(".album-separator").textContent'),'\u2022');
 const sleep=ms=>new Promise(r=>setTimeout(r,ms));
 const geom=()=>evaluate(`(()=>{const box=s=>{const r=document.querySelector(s).getBoundingClientRect();return {x:r.x,y:r.y,width:r.width,height:r.height,right:r.right,bottom:r.bottom}};return {bar:box('.player-bar'),metadata:box('.metadata'),title:box('.title'),artist:box('.artist-line'),like:box('.like-toggle'),more:box('.more-toggle'),seek:box('.seek'),lyrics:box('.panel-shortcut'),parts:box('.title-parts'),viewport:box('.featured-title'),reduced:matchMedia('(prefers-reduced-motion: reduce)').matches,focused:document.hasFocus(),hidden:document.hidden,animations:document.querySelector('.title-parts').getAnimations().map(a=>({time:a.currentTime,state:a.playState}))}})()`);
 const move=async(x,y)=>send('Input.dispatchMouseEvent',{type:'mouseMoved',x,y});
 for(const dpr of [1,1.25,1.5,2]){
  await send('Emulation.setDeviceMetricsOverride',{width:1000,height:600,deviceScaleFactor:dpr,mobile:false});
  for(const width of [430,520,620,700,760,820]){
   await evaluate(`lab.width(${width})`);await settle();const g=await geom();
   assert.equal(g.bar.width,width);assert.equal(g.bar.height,74);
   assert.equal(g.like.width,28);assert.equal(g.like.height,28);assert.equal(g.seek.height,5,'progress track is 5 px at rest');
   assert.ok(g.metadata.width>=120,`${width}: the song keeps 120 px (${g.metadata.width})`);
   assert.ok(g.like.x>=g.title.right-0.01,'heart sits after the title');assert.ok(Math.abs(g.like.right-5-g.metadata.right)<0.01,'a long title is clipped and the heart stays visible at the end');
   // Every secondary button: one box, one gap, one glyph size and tone (BAR-05).
   const cluster=await evaluate(`(()=>{const shown=[...document.querySelectorAll('.end-controls > button, .end-controls > .volume > .volume-toggle')].filter(b=>b.offsetWidth);return {boxes:shown.map(b=>{const r=b.getBoundingClientRect();return [r.width,r.height]}),gaps:shown.slice(1).map((b,i)=>b.getBoundingClientRect().left-shown[i].getBoundingClientRect().right),tones:[...new Set(shown.map(b=>getComputedStyle(b).color))],names:shown.map(b=>b.className.split(' ')[0]+(b.className.includes('genius')?'-genius':'')),modes:[...document.querySelectorAll('.mode-toggle')].filter(b=>b.offsetWidth).length,art:document.querySelector('.artwork').offsetWidth,album:document.querySelector('.album-name').offsetWidth>0,right:shown.at(-1).getBoundingClientRect().right}})()`);
   assert.ok(cluster.boxes.every(([w,h])=>w===32&&h===32),JSON.stringify(cluster));assert.ok(cluster.gaps.every(gap=>Math.abs(gap-4)<0.01),JSON.stringify(cluster.gaps));assert.equal(cluster.tones.length,1);
   assert.deepEqual(cluster.names,['more-toggle',...(width>500?['panel-shortcut']:[]),...(width>640?['panel-shortcut-genius']:[]),'connections-button','volume-toggle','fullscreen-toggle']);
   assert.equal(cluster.modes,width>640?2:0,'shuffle and repeat give way to the song');assert.equal(cluster.album,width>640);assert.equal(cluster.art>0,width>500);
   assert.ok(cluster.right<=g.bar.right-14,'nothing leaves the bar');
   evidence.push({dpr,width,...g});
  }
 }
 await evaluate('lab.width(820)');await settle();await move(5,5);await settle();
 const rest=await geom();assert.ok(Math.abs(rest.parts.x-rest.title.x)<1,'at rest the title starts where the artist line starts');assert.equal(rest.animations.length,1);
 assert.equal(await evaluate('document.querySelector(".title-parts").getAnimations()[0].effect.getTiming().iterations'),1,'one pass per song');
 await evaluate(`window.savedAnimation=document.querySelector('.title-parts').getAnimations()[0];lab.patch({position:99});document.querySelector('.like-toggle').click()`);await settle();
 assert.equal(await evaluate('savedAnimation===document.querySelector(".title-parts").getAnimations()[0]'),true,'progress and Like keep animation identity');
 await move(rest.title.x+20,rest.title.y+6);await sleep(1500);const travelling=await geom();assert.ok(travelling.parts.x<rest.parts.x-5,'hover starts the pass without the 4 s wait');
 await move(5,5);await evaluate(`(()=>{const a=document.querySelector('.title-parts').getAnimations()[0];a.currentTime=a.effect.getTiming().duration-1500})()`);await settle();const end=await geom();
 assert.ok(end.parts.right<=end.viewport.right-15,'the end of the title is clear of the 16 px fade');
 await sleep(1700);const done=await geom();assert.equal(done.animations.length,0,'the pass ends');assert.ok(Math.abs(done.parts.x-rest.parts.x)<1,'and leaves the title at its start');
 await move(rest.title.x+20,rest.title.y+6);await settle();assert.equal((await geom()).animations.length,1,'hover runs another');await move(5,5);
 await evaluate('lab.patch({isPlaying:false})');await sleep(600);const still=await geom();assert.equal(still.animations.length,0,'paused playback: still');assert.ok(Math.abs(still.parts.x-rest.parts.x)<1);await evaluate('lab.patch({isPlaying:true})');
 // «(feat. …)» stays while the title fits and moves to the artist line when it does not (LAT-06).
 const guests=()=>evaluate(`({title:document.querySelector('.title-parts').textContent,artist:document.querySelector('.artist-line').textContent.trim(),links:document.querySelectorAll('.title-credit').length})`);
 await evaluate('lab.title("Fits (feat. Guest Artist)")');await settle();let credit=await guests();assert.equal(credit.title,'Fits (feat. Guest Artist)');assert.ok(!credit.artist.includes('Guest Artist'));
 await evaluate('lab.title("A title that needs the room of its guests (feat. Guest Artist)")');await settle();credit=await guests();assert.equal(credit.title,'A title that needs the room of its guests');assert.ok(credit.artist.includes('Fixture Artist feat. Guest Artist'),JSON.stringify(credit));assert.equal(credit.links,1,'the guest is one link, wherever it is');
 await evaluate('document.querySelector(".title-credit").click()');await settle();assert.equal(await evaluate('lab.calls.at(-1)'),'guest');
 await evaluate('document.querySelector(".title-credit").dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true}))');await settle();assert.ok(await evaluate('Boolean(document.querySelector(".match-menu"))'));await evaluate('document.querySelector(".match-menu button:last-child").click()');
 await evaluate('lab.long()');await settle();assert.equal((await geom()).animations[0].state,'running');
 await evaluate('document.querySelector("main").style.transform="translateY(1000px)"');await sleep(200);assert.equal((await geom()).animations[0].state,'paused','offscreen intersection pauses the title');await evaluate('document.querySelector("main").style.transform="none"');await sleep(200);
 await evaluate('window.dispatchEvent(new Event("blur"))');await settle();assert.equal((await geom()).animations[0].state,'paused');await evaluate('window.dispatchEvent(new Event("focus"))');await settle();assert.equal((await geom()).animations[0].state,'running');
 const widthBefore=(await geom()).metadata.width;await evaluate('document.querySelector(".volume-toggle").click()');await sleep(300);assert.equal((await geom()).metadata.width,widthBefore);
 // Volume opens over the bar: it covers neither the bar nor its buttons, and it says how loud (BAR-02).
 const volume=await evaluate(`(()=>{const r=s=>document.querySelector(s).getBoundingClientRect(),p=r('.volume-popover'),b=r('.player-bar'),v=r('.volume-toggle');return {gap:b.top-p.bottom,center:p.left+p.width/2-(v.left+v.width/2),value:document.querySelector('.volume-value').textContent,background:getComputedStyle(document.querySelector('.volume-popover')).backgroundColor}})()`);
 assert.ok(Math.abs(volume.gap-10)<1.5&&Math.abs(volume.center)<1,JSON.stringify(volume));assert.equal(volume.value,'70 %');assert.equal(volume.background,'rgb(41, 41, 47)');
 await send('Input.dispatchKeyEvent',{type:'keyDown',key:'Escape',code:'Escape'});await settle();assert.equal(await evaluate('document.querySelector(".volume").classList.contains("open")'),false);
 await evaluate('lab.title("Short")');await settle();assert.equal((await geom()).animations.length,0,'short title stays still');
 const shortGeometry=await geom();const natural=await evaluate(`(()=>{const title=document.querySelector('.title-parts').getBoundingClientRect(),heart=document.querySelector('.like-icon').getBoundingClientRect();return {heartGap:heart.left-title.right,more:document.querySelector('.more-toggle').getBoundingClientRect().left}})()`);
 assert.ok(natural.heartGap>4&&natural.heartGap<10,'a short title keeps the heart right after its text: '+JSON.stringify(natural));
 assert.equal(await evaluate('getComputedStyle(document.querySelector(".artwork")).borderRadius'),'4px','bottom cover uses queue artwork radius');
 await evaluate('lab.metadata({title:"A somewhat longer short title",artists:"X",album:"Y"});lab.patch({position:130})');await settle();
 assert.equal(await evaluate('document.querySelector(".more-toggle").getBoundingClientRect().left'),natural.more,'metadata and playback ticks never shift the buttons');

 // Like: small heart, hidden without hover when not liked, always visible/filled/accent when liked; dislike lives in the "..." menu only.
 const heart=()=>evaluate(`(()=>{const b=document.querySelector('.like-toggle'),c=getComputedStyle(b);return {opacity:c.opacity,pointer:c.pointerEvents,color:c.color,pressed:b.getAttribute('aria-pressed'),fill:getComputedStyle(b.querySelector('svg')).fill,tone:getComputedStyle(b.querySelector('svg')).color,label:b.getAttribute('aria-label')}})()`);
 assert.equal(await evaluate('document.querySelectorAll(".dislike-toggle,.secondary-actions").length'),0,'no dedicated dislike button');
 assert.equal(await evaluate('document.querySelectorAll(".panel-shortcut").length'),2,'only Lyrics and Genius remain: Queue is reached from the expand control');
 await evaluate('lab.liked(false)');await move(5,5);await settle();let unliked=await heart();assert.equal(unliked.opacity,'0','unliked heart is hidden without hover');assert.equal(unliked.pressed,'false');assert.equal(unliked.fill,'none');
 const barBox=(await geom()).bar;await move(barBox.x+barBox.width/2,barBox.y+barBox.height/2);await sleep(300);unliked=await heart();assert.equal(unliked.opacity,'1','hover over the bar reveals the outline heart');assert.equal(unliked.pointer,'auto');
 await evaluate('document.querySelector(".like-toggle").click()');await settle();await move(5,5);await sleep(300);const likedState=await heart();assert.equal(likedState.pressed,'true');assert.equal(likedState.opacity,'1','a liked heart stays visible without hover');assert.equal(likedState.fill,'rgb(208, 108, 112)');assert.equal(likedState.tone,'rgb(208, 108, 112)','accent colour');
 assert.equal(await evaluate('lab.calls.at(-1)'),'like');
 // Progress: elapsed accent, no visible thumb, 7 px on hover, remaining time on the right.
 await evaluate('lab.patch({position:30,duration:240})');await settle();assert.equal(await evaluate('document.querySelector(".time-end").textContent.trim()'),'-3:30');assert.equal(await evaluate('document.querySelector(".time-end").getAttribute("aria-label")'),'Tiempo restante 3:30');
 const seek=(await geom()).seek;await move(seek.x+seek.width/2,seek.y+seek.height/2);await sleep(300);assert.equal((await geom()).seek.height,7,'track grows on hover');await move(5,5);await sleep(300);
 assert.equal(await evaluate('getComputedStyle(document.querySelector(".seek")).borderTopLeftRadius'),'999px');assert.equal(await evaluate('getComputedStyle(document.querySelector(".seek"),"::-webkit-slider-thumb").backgroundColor'),'rgba(0, 0, 0, 0)','no visible thumb');
 await evaluate('lab.patch({duration:0,position:0})');await settle();assert.equal(await evaluate('document.querySelector(".time-end").textContent.trim()'),'','unknown length: nothing, never dashes');
 // Paused at launch: the queue entry already knows the length (BAR-04).
 await evaluate('lab.patch({queue:{items:[{entryId:"e",videoId:"fixture",duration:277}],currentIndex:0}})');await settle();assert.equal(await evaluate('document.querySelector(".time-end").textContent.trim()'),'-4:37');assert.equal(await evaluate('document.querySelector(".seek").disabled'),false,'the progress moves before the audio loads');await evaluate('lab.patch({seekPending:138.5})');await settle();assert.equal(await evaluate('document.querySelector(".seek").value'),'138.5','the requested point stays while it loads');await evaluate('lab.patch({seekPending:null,position:130,duration:240})');await settle();

 await evaluate('lab.long()');await settle();await send('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'reduce'}]});await settle();assert.equal((await geom()).animations.length,0);
 assert.deepEqual(errors,[]);await writeFile(path.join(cache,'results.json'),JSON.stringify({synthetic:true,host:process.platform,evidence,rest,end,done,volume,shortGeometry,natural,errors},null,2));
 const shot=await send('Page.captureScreenshot',{format:'png'});await writeFile(path.join(cache,'player-bar.png'),Buffer.from(shot.data,'base64'));
 await send('Emulation.setEmulatedMedia',{features:[]});await send('Emulation.setDeviceMetricsOverride',{width:1000,height:600,deviceScaleFactor:1,mobile:false});await evaluate('document.activeElement?.blur();lab.width(820);lab.title("Canción para escuchar con calma 🎵")');await settle();const initialShot=await send('Page.captureScreenshot',{format:'png',clip:{x:12,y:172,width:836,height:90,scale:1}});await writeFile(path.join(cache,'player-bar-820.png'),Buffer.from(initialShot.data,'base64'));
 console.log(JSON.stringify({ok:true,layoutCases:evidence.length,errors}));
}finally{ws?.close();browser.kill();await server.close()}
