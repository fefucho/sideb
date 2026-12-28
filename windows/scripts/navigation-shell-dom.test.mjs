import assert from 'node:assert/strict';
import {test} from 'node:test';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

if(!process.execArgv.includes('--conditions=browser')) {
 test('mounted menus stay clear of their button and the sidebar grid keeps the amount of songs',()=>{
  const {NODE_TEST_CONTEXT,...env}=process.env;
  const result=spawnSync(process.execPath,['--conditions=browser','--test',fileURLToPath(import.meta.url)],{encoding:'utf8',env});
  assert.equal(result.status,0,result.stdout+result.stderr);
 });
} else {
 const {mountedSvelteEnvironment}=await import('./helpers/mount-svelte.mjs');
 const {root,dom,moduleFor,mount,unmount,flushSync,tick}=await mountedSvelteEnvironment('navigation-shell-dom');
 const load=async file=>await import(await moduleFor(path.join(root,file)));
 const ContextMenu=(await load('src/lib/components/menu/ContextMenu.svelte')).default;
 const Sidebar=(await load('src/lib/components/sidebar/Sidebar.svelte')).default;
 const {appearance}=await load('src/lib/appearance/preferences.ts');
 const settle=async()=>{flushSync();await tick();flushSync();await tick();};
 const box=(left,top,width,height)=>()=>({x:left,y:top,left,top,width,height,right:left+width,bottom:top+height,toJSON(){}});
 const items=[{id:'play',label:'Play',action:{id:'play'}},{id:'line',separator:true},{id:'delete',label:'Delete',danger:true,action:{id:'delete-playlist'}}];
 const host=()=>{const node=document.createElement('div');document.body.append(node);return node;};

 test('a menu opens under its button, above it at the bottom of the window, and never on top of it',async()=>{
  Object.defineProperty(window,'innerWidth',{configurable:true,value:960});Object.defineProperty(window,'innerHeight',{configurable:true,value:640});
  const base=dom.HTMLElement.prototype.getBoundingClientRect;
  dom.HTMLElement.prototype.getBoundingClientRect=function(){return this.classList.contains('menu-layer')?box(0,0,230,300)():base.call(this);};
  try{
   for(const [name,rect,expected] of [
    ['room below',box(100,80,28,28),{left:100,top:114}],
    ['bottom of the window',box(100,560,28,28),{left:100,top:254}],
    ['right edge',box(920,80,28,28),{left:718,top:114}],
   ]){
    const node=host(),button=document.createElement('button');button.getBoundingClientRect=rect;node.append(button);let app;
    flushSync(()=>app=mount(ContextMenu,{target:node,props:{items,x:rect().left+5,y:rect().top+5,anchor:button,source:button,onAction(){},onClose(){}}}));await settle();
    const layer=node.querySelector('.menu-layer');
    assert.deepEqual({left:parseFloat(layer.style.left),top:parseFloat(layer.style.top)},expected,name);
    assert.ok(button.hasAttribute('data-menu-origin'),'the owner stays marked while its menu is open');
    await unmount(app);assert.equal(button.hasAttribute('data-menu-origin'),false);node.remove();
   }
   const node=host();let app;flushSync(()=>app=mount(ContextMenu,{target:node,props:{items,x:300,y:200,onAction(){},onClose(){}}}));await settle();
   assert.equal(node.querySelector('.menu-layer').style.left,'300px','a right click opens at the pointer');
   await unmount(app);node.remove();
  }finally{dom.HTMLElement.prototype.getBoundingClientRect=base;}
 });

 test('the grid shows only the amount of songs; a cover that fails falls back to its icon',async()=>{
  const node=host();let app;const noop=()=>{};
  appearance.setSidebarLayout('grid');
  flushSync(()=>app=mount(Sidebar,{target:node,props:{activeDestination:'home',auth:{state:'ready',name:'Demo',handle:null,email:null,thumbnail:null,message:null},playlists:[
   {kind:'playlist',id:'a',title:'Una',subtitle:'Demo • 96 songs',thumbnail:'https://example.test/a.jpg',duration:null},
   {kind:'playlist',id:'b',title:'Otra',subtitle:'Auto playlist',thumbnail:null,duration:null}],
   onHome:noop,onSearch:noop,onToggleSidebar:noop,onLogin:noop,onCancelLogin:noop,onLogout:noop}}));await settle();
  const notes=()=>[...node.querySelectorAll('.item-row small')].map(note=>note.textContent);
  assert.match(notes()[0],/^96 (?:songs|canciones)$/);assert.ok(notes()[1],'without an amount the original text stays');
  const row=node.querySelector('.item-row');
  for(let tries=0;tries<3&&row.querySelector('img');tries++){row.querySelector('img').dispatchEvent(new Event('error'));await settle();}
  assert.equal(row.querySelector('img'),null);assert.ok(row.querySelector('.item-art.placeholder'));
  appearance.setSidebarLayout('list');await settle();assert.match(notes()[0],/^Demo • 96/);
  await unmount(app);node.remove();
 });
}
