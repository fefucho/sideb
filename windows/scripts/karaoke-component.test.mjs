import assert from 'node:assert/strict';
import {test} from 'node:test';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {mountedSvelteEnvironment} from './helpers/mount-svelte.mjs';
if(!process.execArgv.includes('--conditions=browser')) {
 test('mounted lyrics fallback, manual blur and source lifecycle',()=>{const {NODE_TEST_CONTEXT,...env}=process.env;const result=spawnSync(process.execPath,['--conditions=browser','--test',fileURLToPath(import.meta.url)],{encoding:'utf8',env});assert.equal(result.status,0,result.stdout+result.stderr);});
}else{
 const {root,dom,moduleFor,mount,unmount,flushSync}=await mountedSvelteEnvironment('karaoke-component');
 // Deterministic intervals exercise ownership of the active ink; actual glyph
 // shaping is verified separately by the opt-in Chromium raster regression.
 dom.Range.prototype.getClientRects=function(){const width=(this.endOffset-this.startOffset)*8;return width>0?[{left:this.startOffset*8,top:0,width,height:20,right:this.endOffset*8,bottom:20}]:[];};
 dom.matchMedia=()=>({matches:false,addEventListener(){},removeEventListener(){}});
 const pending=[],offsetCalls=[];const nativeCallbacks=new Map();let callbackId=0;
 dom.__TAURI_EVENT_PLUGIN_INTERNALS__={unregisterListener(){}};
 dom.__TAURI_INTERNALS__={transformCallback:callback=>{nativeCallbacks.set(++callbackId,callback);return callbackId;},invoke:(command,args)=>command==='plugin:event|listen'?Promise.resolve(1):command==='plugin:event|unlisten'?Promise.resolve():command==='set_lyrics_offset'?(offsetCalls.push(args),Promise.resolve()):command==='get_animated_artwork_runtime_state'?Promise.resolve({visible:true,minimized:false,cloaked:false,powerSaver:false,memoryPressure:false}):new Promise((resolve,reject)=>pending.push({command,args,resolve,reject}))};
 // No native shaping geometry exists in happy-dom. This test verifies mounted
 // state/interaction, not glyph placement or GPU/WebView2 frame presentation.
 const {KaraokeClock}=await import(await moduleFor(path.join(root,'src/lib/player/karaoke-clock.ts')));
 const observations=[],slowModes=[];const observe=KaraokeClock.prototype.observe,setSlow=KaraokeClock.prototype.setSlow;
 KaraokeClock.prototype.observe=function(...args){observations.push(args);return observe.apply(this,args);};
 KaraokeClock.prototype.setSlow=function(slow){slowModes.push(slow);return setSlow.call(this,slow);};
 const Panel=(await import(await moduleFor(path.join(root,'src/lib/components/fullscreen/LyricsPanel.svelte')))).default;
 const component=path.join(root,'src/lib/components/fullscreen/LyricsPanel.svelte');
 const lyric=(text,timeMs)=>({text,timeMs,endTimeMs:timeMs+500,words:[]});
 const classic={status:'ready',trackKey:JSON.stringify(['a',1,JSON.stringify([1,'one'])]),lyrics:{provider:'LRCLIB',isSynced:true,lines:[lyric('Original phrase',3418),lyric('Later phrase',12000)]},error:null};
 const playback={isPlaying:false,isLoading:false,position:4,duration:20,generation:1,queue:{items:[{entryId:'one'}],currentIndex:0},currentTrack:{videoId:'a',title:'Song',artists:'Artist',duration:20}};
 globalThis.__lyricProps={state:classic,playback,session:1,active:true,onSeek:s=>globalThis.__lyricSeek=s,onRetry:()=>{}};
 const source=`<script>import Panel from '${component}';let values=$state(globalThis.__lyricProps);globalThis.__setLyricProps=next=>Object.assign(values,next);</script><Panel {...values}/>`;
 const Harness=(await import(await moduleFor(path.join(root,'src/lib/components/fullscreen/LyricsHarness.svelte'),source.replace(component,'./LyricsPanel.svelte')))).default;
 const settle=async()=>{await new Promise(r=>setTimeout(r,5));flushSync();};
 test('fallback and late rich arrival share size/mode/manual; user scroll alone strips contextual blur until Volver',async()=>{
  const app=mount(Harness,{target:document.body});flushSync();await settle();assert.equal(pending.length,1);assert.match(document.body.textContent,/Original phrase/);
  const button=label=>[...document.querySelectorAll('button')].find(b=>b.textContent===label);
  document.querySelector('.more').click();flushSync();
  const size=document.querySelector('input[type=range]');size.value='42';size.dispatchEvent(new dom.Event('input',{bubbles:true}));flushSync();assert.match(document.querySelector('section').getAttribute('style'),/--size:\s*42px/);
  assert.ok(button('Letras originales'),'Original remains available while rich lyrics are loading');
  button('Letras originales').click();flushSync();await settle();assert.ok(button('Usar nuevas letras'));
  button('Usar nuevas letras').click();flushSync();await settle();
  const currentRequest=pending.at(-1);
  const scroll=document.querySelector('.lyrics-scroll');scroll.dispatchEvent(new dom.WheelEvent('wheel',{deltaY:100,bubbles:true}));flushSync();assert.ok(document.querySelector('section').classList.contains('manual'));
  currentRequest.resolve({provider:'TTML',isSynced:true,instrumental:false,lines:[{...lyric('New phrase',3418),translation:'Frase traducida',words:[{text:'New',startMs:3418,endMs:3600},{text:'phrase',startMs:3600,endMs:3918}]},lyric('New later',12000)]});await settle();assert.match(document.body.textContent,/New phrase/);assert.ok(document.querySelector('section').classList.contains('manual'));assert.match(document.querySelector('section').getAttribute('style'),/--size:\s*42px/);
  globalThis.__setLyricProps({playback:{...playback,position:3.418}});flushSync();await settle();assert.equal(document.querySelectorAll('.effects .word-effect').length,1,'the exact word start owns one animated fragment at zero fill');assert.equal(document.querySelectorAll('.word-effect .word-highlight').length,2,'base and lit ink move together');assert.equal(document.querySelectorAll('defs [id$="-stationary"] rect[fill="black"][opacity="1"]').length,1,'active ink is removed from the stationary phrase');
  globalThis.__setLyricProps({playback:{...playback,position:13}});flushSync();await settle();assert.ok(document.querySelector('section').classList.contains('manual'));
  document.querySelector('.follow').click();flushSync();assert.ok(!document.querySelector('section').classList.contains('manual'));
  globalThis.__setLyricProps({playback:{...playback,isPlaying:true,position:13}});flushSync();await settle();assert.equal(observations.at(-1)[1],true);
  const signal=[...nativeCallbacks.values()][0];assert.equal(typeof signal,'function');
  signal({payload:{visible:true,minimized:true,cloaked:false,powerSaver:true,memoryPressure:false}});flushSync();await settle();assert.equal(observations.at(-1)[1],false);assert.equal(slowModes.at(-1),true);
  signal({payload:{visible:true,minimized:false,cloaked:false,powerSaver:false,memoryPressure:false}});flushSync();await settle();assert.equal(observations.at(-1)[1],true);assert.equal(slowModes.at(-1),false);
  globalThis.__setLyricProps({playback:{...playback,position:13}});flushSync();await settle();
  const controls=document.querySelectorAll('.menu input[type=checkbox]');assert.equal(controls.length,2);controls[0].click();controls[1].click();flushSync();assert.equal(document.querySelector('.translation'),null);
  button('Lectura').click();flushSync();assert.ok(document.querySelector('section').classList.contains('reading'));
  const timing=document.querySelector('input[min="-5000"]');timing.value='100';timing.dispatchEvent(new dom.Event('input',{bubbles:true}));flushSync();document.querySelector('button.line').click();flushSync();assert.equal(globalThis.__lyricSeek,3.318);
  button('Letras originales').click();flushSync();await settle();assert.match(document.body.textContent,/Original phrase/);assert.ok(document.querySelector('section').classList.contains('reading'));assert.match(document.querySelector('section').getAttribute('style'),/--size:\s*42px/);
  document.querySelector('button.line').click();flushSync();assert.equal(globalThis.__lyricSeek,3.418);
  const more=document.querySelector('.more');document.querySelector('.menu').dispatchEvent(new dom.KeyboardEvent('keydown',{key:'Escape',bubbles:true}));flushSync();assert.equal(document.querySelector('.menu'),null);assert.equal(document.activeElement,more);
  globalThis.__setLyricProps({session:2});flushSync();await settle();assert.doesNotMatch(document.body.textContent,/Original phrase|New phrase/,'same video/generation/entry in another account must not render old classic or rich lyrics');
  const count=pending.length;globalThis.__setLyricProps({active:false});flushSync();await settle();assert.equal(pending.length,count);assert.equal(document.querySelector('section').hidden,true);assert.equal(document.querySelector('.lyrics-scroll'),null);
  await unmount(app);await settle();
 });
 test('duet sides, turn labels, romanization, persisted offset, nine providers and manual search',async()=>{
  assert.deepEqual(offsetCalls,[{videoId:'a',offsetMs:100}],'a pending offset is written for the track it belonged to when the track changes');offsetCalls.length=0;
  const duetPlayback={...playback,position:0,queue:{items:[{entryId:'two'}],currentIndex:0},currentTrack:{videoId:'b',title:'Duet',artists:'Pair',duration:20}};
  globalThis.__lyricProps={state:{status:'idle',trackKey:null,lyrics:null,error:null},playback:duetPlayback,session:3,active:true,onSeek:()=>{},onRetry:()=>{}};
  const app=mount(Harness,{target:document.body});flushSync();await settle();
  const first=pending.at(-1);assert.equal(first.command,'get_karaoke_lyrics');assert.equal(first.args.searched,false);assert.equal(first.args.title,'Duet');
  first.resolve({provider:'TTML',isSynced:true,instrumental:false,offsetMs:500,singers:{v1:'Ana',v2:'Beto'},lines:[
   {...lyric('Hola',1000),agent:'v1',romanized:'ho-la'},{...lyric('Adios',3000),agent:'v2',groupId:'g'},{...lyric('ooh',3100),role:'background',groupId:'g'},{...lyric('Otra vez',6000),agent:'v2'}]});
  await settle();
  assert.ok(document.querySelector('.lines').classList.contains('duet'));
  assert.deepEqual([0,1,2,3].map(i=>document.querySelector(`[data-line="${i}"]`).classList.contains('far')),[false,true,true,true],'v2 trails; its backing vocal inherits the side');
  assert.deepEqual([...document.querySelectorAll('.singer-label')].map(n=>n.textContent),['Ana','Beto'],'labels only at the start of each turn');
  assert.equal(document.querySelector('[data-line="0"] .singer-label').nextElementSibling.classList.contains('line'),true,'label sits above its line');
  assert.equal(document.querySelector('.romanized').textContent,'ho-la');
  document.querySelector('.more').click();flushSync();
  assert.match(document.querySelector('.menu').textContent,/\+0\.5 s/,'persisted offset restores on load');
  assert.equal(offsetCalls.length,0,'restoring the persisted offset does not write it back');
  assert.deepEqual([...document.querySelectorAll('.menu select option')].map(o=>o.value),['auto','unison','lyricsplus','lrcred','boidu','lrclib','youtube','netease','qq','kugou']);
  document.querySelector('.romanization-toggle').click();flushSync();assert.equal(document.querySelector('.romanized'),null);
  const timing=document.querySelector('input[min="-5000"]');
  for(const value of ['600','700','800']){timing.value=value;timing.dispatchEvent(new dom.Event('input',{bubbles:true}));flushSync();}
  assert.equal(offsetCalls.length,0,'offset writes are debounced');
  await new Promise(r=>setTimeout(r,320));assert.deepEqual(offsetCalls,[{videoId:'b',offsetMs:800}]);
  document.querySelector('.menu .search-toggle').click();flushSync();
  const [title,artist]=document.querySelectorAll('.menu .search input[type=text]');assert.equal(title.value,'Duet');assert.equal(artist.value,'Pair');
  title.value='Other';title.dispatchEvent(new dom.Event('input',{bubbles:true}));flushSync();
  document.querySelector('.menu .search form').dispatchEvent(new dom.Event('submit',{bubbles:true,cancelable:true}));flushSync();await settle();
  const searched=pending.at(-1);assert.deepEqual({title:searched.args.title,artists:searched.args.artists,album:searched.args.album,searched:searched.args.searched},{title:'Other',artists:'Pair',album:null,searched:true});
  searched.resolve(null);await settle();
  assert.equal(document.querySelector('.lines'),null,'no stale lyrics after an empty manual search');
  assert.ok(document.querySelector('.message .search'),'search stays reachable from the empty state');
  document.querySelector('.message .search-reset').click();flushSync();await settle();
  assert.equal(pending.at(-1).args.searched,false);assert.equal(pending.at(-1).args.title,'Duet');
  await unmount(app);await settle();
 });
}
