import assert from 'node:assert/strict';
import {test} from 'node:test';
import {mkdir,readFile,writeFile} from 'node:fs/promises';
import ts from 'typescript';
import {Window} from 'happy-dom';

const cache=new URL('../.cache/fluid-motion-test/',import.meta.url);await mkdir(cache,{recursive:true});
async function load(file,rewrite={}) {
 let code=ts.transpileModule(await readFile(new URL(`../src/lib/${file}.ts`,import.meta.url),'utf8'),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.ESNext}}).outputText;
 for(const [from,to] of Object.entries(rewrite)){assert.ok(code.includes(`'${from}'`),from);code=code.replaceAll(`'${from}'`,`'${to}'`);}
 const target=new URL(file.replaceAll('/','-')+'.mjs',cache);await writeFile(target,code);return target.href;
}
const dom=new Window({url:'http://localhost'});
Object.assign(globalThis,{window:dom,document:dom.document,Element:dom.Element,getComputedStyle:dom.getComputedStyle.bind(dom)});
const saved=new Map();Object.defineProperty(globalThis,'localStorage',{configurable:true,value:{getItem:key=>saved.get(key)??null,setItem:(key,value)=>saved.set(key,value)}});
const queries=new Map();
globalThis.matchMedia=query=>{if(!queries.has(query))queries.set(query,{matches:false,listeners:new Set(),addEventListener(_,run){this.listeners.add(run);},removeEventListener(_,run){this.listeners.delete(run);}});return queries.get(query);};
const reduced=matches=>{const list=matchMedia('(prefers-reduced-motion: reduce)');list.matches=matches;for(const run of list.listeners)run();};
let animations=[];
dom.HTMLElement.prototype.animate=function(frames,options){const animation={node:this,frames,options,cancel(){this.cancelled=true;},finished:new Promise(done=>{this.__finish=done;})};animations.push(animation);return animation;};
const wait=ms=>new Promise(done=>setTimeout(done,ms));

const springUrl=await load('motion/spring'),preferencesUrl=await load('appearance/preferences'),mediaUrl=await load('appearance/mediaQuery'),zoomUrl=await load('appearance/zoom');
const {springs,springEase,springDuration,springLinear,selectionSide,navigationEase}=await import(springUrl);
const {appearance}=await import(preferencesUrl);
const {installFluidMotion}=await import(await load('motion/fluidMotion',{'$lib/appearance/mediaQuery':mediaUrl,'$lib/appearance/preferences':preferencesUrl,'$lib/appearance/zoom':zoomUrl,'./spring':springUrl}));
const {captureShell}=await import(await load('motion/navigation',{'$lib/appearance/zoom':zoomUrl,'./spring':springUrl}));
const {fluidBarSurface,panelReveal,SIDEBAR}=await import(await load('player/playbackPresentation',{'./sidebarLayout':await load('player/sidebarLayout')}));

test('springs start still, end on the target and only the light ones go past it',()=>{
 for(const [name,spring] of Object.entries(springs)){
  const ease=springEase(spring);assert.equal(ease(0),0);assert.equal(ease(1),1);assert.ok(Math.abs(ease(.999)-1)<.004,`${name} has settled by the end`);
  assert.ok(springDuration(spring)>200&&springDuration(spring)<900);
  let peak=0;for(let t=0;t<=1;t+=.005)peak=Math.max(peak,ease(t));
  if(name==='press')assert.ok(peak>1.15,'a press bounces in sight');
  if(name==='panel')assert.ok(peak<1.005,'a panel does not swing');
  assert.match(springLinear(spring),/^linear\(0, [\d., ]+, 1\)$/);
 }
 assert.equal(navigationEase.at(0),0);assert.equal(navigationEase.at(1),1);
});

test('the selection knows which side it moves to',()=>{
 const side=selectionSide();assert.deepEqual([side(0),side(2),side(1),side(1),side(2)],['right','right','left','right','right']);
});

const html=markup=>{const host=dom.document.createElement('div');host.innerHTML=markup;dom.document.body.append(host);return host;};
const pointer=(type,target)=>{const event=new dom.Event(type,{bubbles:true,cancelable:true});Object.assign(event,{button:0,clientX:10,clientY:5});target.dispatchEvent(event);};
const active=()=>dom.document.documentElement.dataset.fluidMotion!==undefined;

test('off by default, follows the preference live, and Windows without animations wins',()=>{
 const stop=installFluidMotion();assert.equal(active(),false);
 appearance.setFluidMotion(true);assert.equal(active(),true);assert.equal(JSON.parse(saved.get('sideb.appearance.v1')).fluidMotion,true);
 assert.match(dom.document.documentElement.style.getPropertyValue('--spring-panel'),/^\d+ms linear\(/);
 reduced(true);assert.equal(active(),false);assert.equal(dom.document.documentElement.style.getPropertyValue('--spring-panel'),'');
 reduced(false);assert.equal(active(),true);
 appearance.setFluidMotion(false);assert.equal(active(),false);
 const host=html('<button>x</button>');animations=[];pointer('pointerdown',host.firstChild);assert.equal(animations.length,0,'nothing listens while it is off');
 stop();host.remove();
});

test('a press sinks the control, grows and lights the surface under it, and springs back even after a quick click',async()=>{
 const stop=installFluidMotion();appearance.setFluidMotion(true);
 const host=html('<div data-floating><button id="a">x</button><button id="b" disabled>y</button><span id="c">z</span></div><button id="d" data-floating>w</button>');
 const surface=host.querySelector('div'),button=host.querySelector('#a');
 for(const node of [surface,button,host.querySelector('#d')])Object.defineProperty(node,'offsetWidth',{value:40});
 for(const id of ['#b','#c']){animations=[];pointer('pointerdown',host.querySelector(id));assert.equal(animations.length,0,`${id} does not answer`);}
 animations=[];pointer('pointerdown',button);
 assert.deepEqual(animations.map(item=>item.node===button?'button':'surface'),['button','surface']);
 assert.ok(+animations[0].frames.scale[1]<1&&+animations[1].frames.scale[1]>1);assert.ok(+animations[1].frames['--press-light'][1]>0);
 assert.equal(surface.style.getPropertyValue('--press-x'),'10px');
 pointer('pointerup',button);assert.equal(animations.length,2,'the quick click is held so it can be seen');
 await wait(160);assert.equal(animations.length,4);assert.ok(animations[0].cancelled&&animations[1].cancelled);
 assert.equal(animations[2].frames.scale[1],'1');assert.match(animations[2].options.easing,/^linear\(/);
 animations=[];pointer('pointerdown',host.querySelector('#d'));assert.equal(animations.length,1,'a round button is its own surface');assert.ok(+animations[0].frames.scale[1]>1);
 pointer('pointercancel',host);await wait(160);assert.equal(animations.length,2);
 stop();appearance.setFluidMotion(false);host.remove();
});

test('the shell travels from where it was and a hidden sidebar leaves as a copy that removes itself',async()=>{
 const host=html('<div class="frame"><div class="sidebar-host"><aside><button>Inicio</button></aside></div><div class="content-column"></div><footer class="player-bar"></footer></div>'),frame=host.firstChild;
 const boxes=new Map();const place=(node,left,width)=>{boxes.set(node,{left,top:0,width,height:100});node.getBoundingClientRect=()=>boxes.get(node);};
 const aside=frame.querySelector('aside'),page=frame.querySelector('.content-column'),bar=frame.querySelector('.player-bar');
 place(aside,0,253);place(page,253,747);place(bar,400,400);
 animations=[];const play=captureShell(frame);
 place(aside,0,0);place(page,0,1000);place(bar,200,600);
 const nav=dom.document.createElement('nav');nav.className='topnav';nav.innerHTML='<button data-floating></button>';frame.append(nav);place(nav.firstChild,32,42);
 play();
 const of=node=>animations.find(item=>item.node===node);
 assert.equal(of(page).frames.translate[0],'253px 0');assert.equal(of(bar).frames.translate[0],'100px 0','the bar is centred: its middle is what moves');
 assert.ok(of(nav.firstChild).frames.opacity,'the navigation that appears comes in');
 const copies=frame.querySelectorAll('aside');assert.equal(copies.length,2);assert.equal(copies[1].getAttribute('aria-hidden'),'true');
 copies[1].__finish();await wait(0);await wait(0);assert.equal(frame.querySelectorAll('aside').length,1);
 animations=[];captureShell(frame)();assert.equal(animations.length,0,'nothing moved, nothing animates');
 host.remove();
});

test('the side player grows from its round button and the bar leaves towards it',()=>{
 const width=380,height=720,{button,margin,bottom}=SIDEBAR.bar;
 assert.equal(panelReveal(0,width,height),`inset(${(height-bottom-button).toFixed(1)}px ${margin.toFixed(1)}px ${bottom.toFixed(1)}px ${(width-margin-button).toFixed(1)}px round 22.0px)`);
 assert.equal(panelReveal(1,width,height),'none');assert.equal(panelReveal(Number.NaN,width,height),panelReveal(0,width,height));
 const top=value=>+/inset\(([\d.]+)/.exec(panelReveal(value,width,height))[1];
 for(let p=.05;p<1;p+=.05)assert.ok(top(p)<top(p-.05));
 assert.deepEqual(fluidBarSurface(0),{opacity:1,x:0,y:0,scale:1});assert.equal(fluidBarSurface(.5).opacity,0);assert.ok(fluidBarSurface(1).x>0);
});
