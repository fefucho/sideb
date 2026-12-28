import assert from 'node:assert/strict';
import {test} from 'node:test';
import {readFile} from 'node:fs/promises';
import ts from 'typescript';

const transpile=source=>`data:text/javascript;base64,${Buffer.from(ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.ESNext}}).outputText).toString('base64')}`;
const source=await readFile(new URL('../src/lib/scroll/overlayScrollbar.ts',import.meta.url),'utf8');
const stubbed=source.replace(/import \{ appearance \} from '\$lib\/appearance\/preferences';/,'const appearance={subscribe:run=>{run({scrollIndicator:true});return()=>{};}};').replace(/import \{ interfaceZoom \} from '\$lib\/appearance\/zoom';/,'const interfaceZoom=()=>1;');
assert.notEqual(stubbed,source,'the preference import is stubbed');
const {thumbGeometry,dragScrollTop}=await import(transpile(stubbed));
const preferencesSource=(await readFile(new URL('../src/lib/appearance/preferences.ts',import.meta.url),'utf8')).replace("import { writable } from 'svelte/store';",'const writable=value=>({subscribe:run=>{run(value);return()=>{};},set:()=>{}});');
const {appearanceDefaults,decodeAppearance,createAppearancePreferences}=await import(transpile(preferencesSource));
const read=path=>readFile(new URL(`../src/${path}`,import.meta.url),'utf8');

test('the overlay bar is off by default and the setting persists',()=>{
 assert.equal(appearanceDefaults().scrollIndicator,false);
 assert.equal(decodeAppearance({version:1}).scrollIndicator,false,'older saved preferences keep it off');
 assert.equal(decodeAppearance({version:1,scrollIndicator:true}).scrollIndicator,true);
 assert.equal(decodeAppearance({version:1,scrollIndicator:'yes'}).scrollIndicator,false);
 const saved=new Map();const storage={getItem:key=>saved.get(key)??null,setItem:(key,value)=>saved.set(key,value)};
 createAppearancePreferences(storage).setScrollIndicator(true);
 assert.equal(JSON.parse(saved.get('sideb.appearance.v1')).scrollIndicator,true);
 assert.equal(decodeAppearance(JSON.parse(saved.get('sideb.appearance.v1'))).scrollIndicator,true);
});

test('the thumb is proportional to the visible part and travels the whole track',()=>{
 assert.deepEqual(thumbGeometry({scrollTop:0,scrollHeight:2000,clientHeight:500,trackHeight:400}),{scrollable:true,size:100,offset:0});
 assert.deepEqual(thumbGeometry({scrollTop:1500,scrollHeight:2000,clientHeight:500,trackHeight:400}),{scrollable:true,size:100,offset:300});
 assert.equal(thumbGeometry({scrollTop:750,scrollHeight:2000,clientHeight:500,trackHeight:400}).offset,150);
});

test('very long pages keep a grabbable thumb; content that fits shows none',()=>{
 assert.equal(thumbGeometry({scrollTop:0,scrollHeight:100000,clientHeight:500,trackHeight:400}).size,32);
 assert.equal(thumbGeometry({scrollTop:0,scrollHeight:501,clientHeight:500,trackHeight:400}).scrollable,false,'1 px of rounding is not a scroll');
 assert.equal(thumbGeometry({scrollTop:0,scrollHeight:2000,clientHeight:500,trackHeight:0}).scrollable,false);
 assert.equal(thumbGeometry({scrollTop:9999,scrollHeight:2000,clientHeight:500,trackHeight:400}).offset,300,'overscroll is clamped');
});

test('dragging maps thumb pixels to scroll pixels and clamps at both ends',()=>{
 const input={scrollHeight:2000,clientHeight:500,trackHeight:400};
 assert.equal(dragScrollTop(0,150,input),750,'half of the free track is half of the range');
 assert.equal(dragScrollTop(750,-1000,input),0);
 assert.equal(dragScrollTop(750,1000,input),1500);
 assert.equal(dragScrollTop(42,10,{scrollHeight:500,clientHeight:500,trackHeight:400}),42,'nothing to scroll');
});

test('every page scroller hides the classic bar through the overlay indicator',async()=>{
 const page=await read('routes/+page.svelte');
 assert.match(page,/<div class="content-column" use:overlayScrollbar /,'detail pages (album, playlist, artist, history…)');
 assert.match(await read('lib/components/shell/RetainedPage.svelte'),/use:overlayScrollbar=\{\{ enabled: scrollable \}\}/,'Inicio and Biblioteca');
 assert.match(await read('lib/components/explore/ExploreView.svelte'),/class="explore-scroll"[^>]*use:overlayScrollbar/,'Explorar');
 assert.match(await read('lib/components/search/SearchView.svelte'),/class="results-scroll"[^>]*use:overlayScrollbar/,'Búsqueda');
 assert.doesNotMatch(page,/\.content-column\.playback-reserved \{ scrollbar-width/,'the old reserve-only rule is gone');
 assert.match(source,/scrollbarWidth = enabled \? 'none' : ''/,'the classic bar is hidden on every page scroller, setting on or off');
 assert.match(source,/const usable = \(\) => enabled && indicator &&/,'the thumb itself follows the setting');
 assert.match(await read('lib/components/settings/AppearanceSettings.svelte'),/checked=\{\$appearance\.scrollIndicator\} onChange=\{enabled => appearance\.setScrollIndicator\(enabled\)\}/);
});
