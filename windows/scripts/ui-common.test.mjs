import assert from 'node:assert/strict';import {test} from 'node:test';import {spawnSync} from 'node:child_process';import {fileURLToPath} from 'node:url';import path from 'node:path';import {readFile,readdir} from 'node:fs/promises';
if(!process.execArgv.includes('--conditions=browser')){
 test('shared page pieces: rail arrows, section headings, dialogs, veil and hidden scrollbars',()=>{const {NODE_TEST_CONTEXT,...env}=process.env;const r=spawnSync(process.execPath,['--conditions=browser','--test',fileURLToPath(import.meta.url)],{encoding:'utf8',env});assert.equal(r.status,0,r.stdout+r.stderr)});
}else{
 const {mountedSvelteEnvironment}=await import('./helpers/mount-svelte.mjs');
 const {root,dom,moduleFor,mount,unmount,flushSync,tick}=await mountedSvelteEnvironment('ui-common');
 const settle=async()=>{flushSync();await tick();await new Promise(r=>setTimeout(r,45));flushSync();await tick();};
 const load=async(name,source)=>(await import(await moduleFor(path.join(root,'src/lib/components/common',name),source))).default;
 Object.defineProperty(globalThis,'ResizeObserver',{configurable:true,value:class{observe(){}unobserve(){}disconnect(){}}});
 Object.defineProperty(dom.HTMLElement.prototype,'clientWidth',{configurable:true,get(){return 600}});
 Object.defineProperty(dom.HTMLElement.prototype,'scrollWidth',{configurable:true,get(){return 2000}});
 dom.HTMLElement.prototype.scrollTo=function(options){this.scrollLeft=options.left;this.dispatchEvent(new Event('scroll'));};
 test('‹ › move to the title line or back over the cards with the preference (GEN-06)',async()=>{
  const {appearance}=await import(await moduleFor(path.join(root,'src/lib/appearance/preferences.ts')));
  const Rail=await load('RailHarness.svelte',`<script>import {createRail} from '$lib/horizontal/rail';import SectionHeading from './SectionHeading.svelte';import HorizontalNavigation from './HorizontalNavigation.svelte';const rail=createRail();</script><SectionHeading title="Álbumes" {rail} onMore={()=>globalThis.__more=true}/><div class="row"><HorizontalNavigation label="Álbumes" {rail} stride={176}><div data-horizontal-scroll><button>Tapa</button></div></HorizontalNavigation></div>`);
  const target=document.createElement('div');document.body.append(target);let app;flushSync(()=>app=mount(Rail,{target}));await settle();
  const heading=target.querySelector('header'),arrows=()=>[...heading.querySelectorAll('[data-horizontal-arrow]')],scroller=target.querySelector('[data-horizontal-scroll]');
  assert.equal(arrows().length,2);assert.equal(target.querySelectorAll('.row [data-horizontal-arrow]').length,0,'nothing covers the cards');
  assert.deepEqual(arrows().map(a=>a.getAttribute('aria-disabled')),['true','false']);
  arrows()[1].click();await settle();assert.equal(scroller.scrollLeft,528);assert.equal(arrows()[0].getAttribute('aria-disabled'),'false');
  heading.querySelector('.more').click();assert.equal(globalThis.__more,true);
  appearance.setRailArrows('hover');await settle();
  assert.equal(arrows().length,0);assert.equal(target.querySelectorAll('.row [data-horizontal-arrow]').length,2);
  appearance.setRailArrows('title');await unmount(app);target.remove();
 });
 test('the dialog frame focuses its field, traps Tab, closes with Escape and gives focus back',async()=>{
  const Dialog=await load('DialogHarness.svelte',`<script>import DialogFrame from './DialogFrame.svelte';let busy=$state(false);globalThis.__busy=v=>busy=v;</script><DialogFrame title="Nueva playlist" {busy} onClose={()=>globalThis.__closed=(globalThis.__closed??0)+1}><input data-autofocus/>{#snippet footer()}<button>Crear</button>{/snippet}</DialogFrame>`);
  dom.HTMLElement.prototype.getClientRects=function(){return [{}]};
  const opener=document.createElement('button');document.body.append(opener);opener.focus();
  const target=document.createElement('div');document.body.append(target);let app;flushSync(()=>app=mount(Dialog,{target}));await settle();
  const dialog=target.querySelector('[role=dialog]'),input=target.querySelector('input'),button=target.querySelector('footer button');
  assert.equal(document.activeElement,input);assert.equal(document.getElementById(dialog.getAttribute('aria-labelledby')).textContent,'Nueva playlist');
  const key=(node,init)=>node.dispatchEvent(new KeyboardEvent('keydown',{bubbles:true,cancelable:true,...init}));
  button.focus();key(button,{key:'Tab'});assert.equal(document.activeElement,input);key(input,{key:'Tab',shiftKey:true});assert.equal(document.activeElement,button);
  globalThis.__busy(true);await settle();key(input,{key:'Escape'});assert.equal(globalThis.__closed,undefined,'saving cannot be dismissed');
  globalThis.__busy(false);await settle();key(input,{key:'Escape'});assert.equal(globalThis.__closed,1);
  target.querySelector('.scrim').click();assert.equal(globalThis.__closed,2);
  await unmount(app);target.remove();assert.equal(document.activeElement,opener);opener.remove();
 });
 test('no component brings back a classic Windows scrollbar (GEN-02, GEN-11)',async()=>{
  const files=(await readdir(path.join(root,'src'),{recursive:true})).filter(name=>/\.(svelte|css)$/.test(name));const offenders=[];
  for(const name of files){const source=await readFile(path.join(root,'src',name),'utf8');if(/scrollbar-width:\s*(?:thin|auto)|scrollbar-gutter:\s*stable|::-webkit-scrollbar(?:-thumb|-track)/.test(source))offenders.push(name);}
  assert.deepEqual(offenders,[]);
  assert.match(await readFile(path.join(root,'src/lib/styles/tokens.css'),'utf8'),/\*, \*::before, \*::after \{ scrollbar-width: none; \}/);
 });
}
