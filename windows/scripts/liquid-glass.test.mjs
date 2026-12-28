import assert from 'node:assert/strict';
import {test} from 'node:test';
import {mkdir,readFile,writeFile} from 'node:fs/promises';
import ts from 'typescript';
import {Window} from 'happy-dom';

const cache=new URL('../.cache/liquid-glass-test/',import.meta.url);await mkdir(cache,{recursive:true});
async function load(file,rewrite={}) {
 let code=ts.transpileModule(await readFile(new URL(`../src/lib/${file}.ts`,import.meta.url),'utf8'),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.ESNext}}).outputText;
 for(const [from,to] of Object.entries(rewrite)){assert.ok(code.includes(`'${from}'`),from);code=code.replaceAll(`'${from}'`,`'${to}'`);}
 const target=new URL(file.replaceAll('/','-')+'.mjs',cache);await writeFile(target,code);return target.href;
}

const dom=new Window({url:'http://localhost'});
for(const name of ['document','getComputedStyle'])globalThis[name]=name==='document'?dom.document:dom[name].bind(dom);
const saved=new Map();Object.defineProperty(globalThis,'localStorage',{configurable:true,value:{getItem:key=>saved.get(key)??null,setItem:(key,value)=>saved.set(key,value),removeItem:key=>saved.delete(key)}});
globalThis.CSS={supports:()=>true};
globalThis.ImageData=class{constructor(data,width,height){Object.assign(this,{data,width,height});}};
let painted=0;
Object.assign(dom.HTMLCanvasElement.prototype,{getContext(){return {putImageData(){}};},toDataURL(){return `data:map-${++painted}`;}});
const observers=new Set();
globalThis.ResizeObserver=class{constructor(run){this.run=run;}observe(node){this.node=node;observers.add(this);}disconnect(){observers.delete(this);}};
const resize=(node,inlineSize,blockSize)=>{for(const observer of observers)if(observer.node===node)observer.run([{borderBoxSize:[{inlineSize,blockSize}]}]);};
const queries=new Map();
globalThis.matchMedia=query=>{if(!queries.has(query))queries.set(query,{matches:false,listeners:new Set(),addEventListener(_,run){this.listeners.add(run);},removeEventListener(_,run){this.listeners.delete(run);}});return queries.get(query);};
const system=(query,matches)=>{const list=matchMedia(query);list.matches=matches;for(const run of list.listeners)run();};

const lensUrl=await load('glass/lens'),tuningUrl=await load('glass/tuning'),preferencesUrl=await load('appearance/preferences'),mediaUrl=await load('appearance/mediaQuery');
const {bend,displacementScale,glassTone,mapPieces,mapPixels,materialFor,rimLight}=await import(lensUrl);
const {decodeGlassTuning,glassDefaults,glassKeys,glassPresets,glassTuning,materialOf}=await import(tuningUrl);
const usual=shape=>materialOf(shape,glassDefaults);
const {appearance}=await import(preferencesUrl);
const {installLiquidGlass,liquidGlass}=await import(await load('glass/liquidGlass',{'$lib/appearance/mediaQuery':mediaUrl,'$lib/appearance/preferences':preferencesUrl,'./lens':lensUrl,'./tuning':tuningUrl}));

const surfaces=[['capsule',820,74,37],['capsule',500.5,74,37],['capsule',366,42,21],['capsule',76,42,21],['capsule',42,42,21],['capsule',44,44,22],['panel',253,708,10],['panel',60,708,10],['sheet',208,412,9],['sheet',1240,860,14]];

test('the glass is flat in the middle, looks inwards along its edge and always fits the map',()=>{
 for(const [shape,,height] of surfaces){
  const material=materialFor(usual(shape),height),limit=displacementScale(material)/2;
  assert.ok(material.innerHeight<=height/2,'the bend runs out before the middle');
  assert.equal(bend(material,material.innerHeight),0);
  assert.ok(bend(material,0)<-10&&bend(material,2)<-5);
  for(let depth=0;depth<=height/2;depth+=.25)assert.ok(Math.abs(bend(material,depth))<=limit,`${shape} ${height} at ${depth}`);
 }
});

/** Shift stored at a point of the assembled map; later pieces cover earlier ones. */
function sample(pieces,maps,x,y){
 for(let i=pieces.length-1;i>=0;i--){
  const piece=pieces[i];if(x<piece.x||y<piece.y||x>=piece.x+piece.width||y>=piece.y+piece.height)continue;
  const {columns,rows,pixels}=maps[i],column=Math.min(columns-1,Math.floor((x-piece.x)/piece.width*columns)),row=Math.min(rows-1,Math.floor((y-piece.y)/piece.height*rows));
  const at=(row*columns+column)*4;return [pixels[at],pixels[at+1],pixels[at+2]];
 }
 return [128,128,0];
}
test('the stretched pieces draw the same lens as one map painted at full size',()=>{
 for(const [shape,width,height,radius] of surfaces){
  const material=materialFor(usual(shape),height),pieces=mapPieces(width,height,radius,material),maps=pieces.map(piece=>mapPixels(piece.source,radius,material));
  const whole=[{x:0,y:0,width,height}],full=[mapPixels({shapeWidth:width,shapeHeight:height,x:0,y:0,width,height},radius,material)];
  for(let y=.25;y<height;y+=1.5)for(let x=.25;x<width;x+=1.5){
   const a=sample(pieces,maps,x,y),b=sample(whole,full,x,y);
   // The edge is steep: a quarter pixel of rounding is worth a few levels, and a good part of the thin bright line.
   assert.ok(Math.abs(a[0]-b[0])<=14&&Math.abs(a[1]-b[1])<=14&&Math.abs(a[2]-b[2])<=70,`${shape} ${width}×${height} at ${x},${y}: ${a} / ${b}`);
  }
 }
});

test('the rim is a hairline lit from above that fades towards the ends and dies near the outline',()=>{
 const {rim}=usual('capsule'),light=(depth,nx,ny)=>rimLight(depth,nx,ny,rim),top=light(0,0,-1),bottom=light(0,0,1);
 assert.ok(top>.8&&bottom>.4&&bottom<top,'lit above, and less on the opposite edge');
 for(const side of [-1,1])assert.ok(light(0,side,0)<top/3,'the ends stay dark');
 assert.ok(light(1.5,0,-1)<top/3,'a line, not a band');
 assert.ok(rimLight(1.5,0,-1,1.8)>.8,'thicker when asked');
 for(let angle=0;angle<6.3;angle+=.2)for(let depth=0;depth<40;depth+=.5){const value=light(depth,Math.cos(angle),Math.sin(angle));assert.ok(value>=0&&value<=1);if(depth>=9)assert.ok(value<.001);}
});

test('white covers stay dark enough for what is written on the glass',()=>{
 const linear=v=>v<=.03928?v/12.92:((v+.055)/1.055)**2.4;
 for(const material of ['capsule','panel','sheet'].map(usual)){
  let previous=0;for(let l=0;l<=1;l+=.05){const tone=glassTone(material,l);assert.ok(tone>=previous);previous=tone;}
  // Clear glass over plain white is the worst case; glass.css adds a shade around text and icons on top of this.
  const back=glassTone(material,1),text=back+(1-back)*.92;
  assert.ok((linear(text)+.05)/(linear(back)+.05)>=3.4);
 }
});

function surface(){const node=dom.document.createElement('div');node.style.borderTopLeftRadius='21px';dom.document.body.append(node);return node;}
const filters=()=>dom.document.querySelectorAll('filter');

/** Runs the colour part of the real filter over a plain colour, reading it from the DOM. */
function through(filter,color){
 const results={bent:[...color,1]},clip=values=>values.map(v=>Math.min(1,Math.max(0,v)));
 const list=(node,name)=>node.getAttribute(name).trim().split(/\s+/).map(Number);
 for(const node of filter.children){
  const from=results[node.getAttribute('in')],name=node.getAttribute('result');if(!from||!name)continue;
  const kind=node.tagName.toLowerCase();
  if(kind==='fecolormatrix'){const m=list(node,'values');results[name]=clip([0,1,2,3].map(row=>[...from,1].reduce((sum,v,i)=>sum+v*m[row*5+i],0)));}
  if(kind==='fecomponenttransfer')results[name]=[...clip([...node.children].map((channel,i)=>{const t=list(channel,'tableValues'),at=from[i]*(t.length-1),k=Math.min(t.length-2,Math.floor(at));return t[k]+(t[k+1]-t[k])*(at-k);})),1];
  if(kind==='fecomposite'&&results[node.getAttribute('in2')]){const to=results[node.getAttribute('in2')],[k1,k2,k3,k4]=['k1','k2','k3','k4'].map(k=>Number(node.getAttribute(k)));results[name]=clip(from.map((v,i)=>k1*v*to[i]+k2*v+k3*to[i]+k4));}
 }
 return results.body.slice(0,3);
}
test('no cover colour, however pure, leaves the title unreadable, and dark covers keep theirs',()=>{
 const linear=v=>v<=.03928?v/12.92:((v+.055)/1.055)**2.4,light=c=>.2126*linear(c[0])+.7152*linear(c[1])+.0722*linear(c[2]);
 for(const shape of ['capsule','panel','sheet']){
  const node=surface(),action=liquidGlass(node,shape);appearance.setLiquidGlass(true);resize(node,366,42);const filter=filters()[0];
  for(let r=0;r<=1;r+=.25)for(let g=0;g<=1;g+=.25)for(let b=0;b<=1;b+=.25){const back=through(filter,[r,g,b]);assert.ok((linear(.96)+.05)/(light(back)+.05)>=3.2,`${shape} ${[r,g,b]} → ${back}`);}
  const red=through(filter,[.5,.05,.05]);assert.ok(red[0]>(shape==='sheet'?1.4:2.5)*red[1],'a dark red cover still looks red, less under long texts');
  action.destroy();appearance.setLiquidGlass(false);
 }
});
const glass=node=>node.style.getPropertyValue('--liquid-glass');

test('off by default, switched live, and leaves no trace when turned off',()=>{
 const bar=surface(),panel=surface(),solid=surface();
 const actions=[liquidGlass(bar,'capsule'),liquidGlass(panel,'panel'),liquidGlass(solid,null)];
 assert.equal(observers.size+filters().length,0);assert.equal(bar.dataset.liquidGlass,undefined);

 appearance.setLiquidGlass(true);assert.equal(JSON.parse(saved.get('sideb.appearance.v1')).liquidGlass,true);
 resize(bar,366,42);resize(panel,253,708);
 assert.equal(filters().length,2);assert.equal(bar.dataset.liquidGlass,'capsule');assert.equal(panel.dataset.liquidGlass,'panel');
 assert.match(glass(bar),/^blur\([\d.]+px\) url\(#liquid-glass-\d+\)$/);assert.equal(solid.dataset.liquidGlass,undefined);

 const id=filters()[0].id,maps=painted;resize(bar,512,42);
 assert.equal(filters()[0].id,id);assert.equal(filters()[0].getAttribute('width'),'512');assert.equal(painted,maps,'a new width reuses the painted maps');
 resize(bar,0,0);assert.equal(filters()[0].getAttribute('width'),'512','a hidden surface keeps its lens');

 actions[1].update(null);assert.equal(filters().length,1);assert.equal(panel.dataset.liquidGlass,undefined);
 appearance.setLiquidGlass(false);assert.equal(observers.size+filters().length,0);assert.equal(bar.dataset.liquidGlass,undefined);assert.equal(glass(bar),'');
 for(const action of actions)action.destroy();
});

test('the controls repaint the glass in place, are kept, and going back to the default leaves nothing stored',()=>{
 const bar=surface(),panel=surface(),actions=[liquidGlass(bar,'capsule'),liquidGlass(panel,'panel')];appearance.setLiquidGlass(true);resize(bar,366,42);resize(panel,253,708);
 const [first,second]=filters(),state=filter=>filter.outerHTML,before=state(first),side=state(second),blur=glass(bar);
 glassTuning.set({blur:100,color:0,brightness:90});
 assert.equal(filters()[0],first,'same filter, no flash of acrylic');assert.notEqual(state(first),before);assert.notEqual(glass(bar),blur);
 assert.equal(state(second),side,'the sidebar keeps its own body');glassTuning.set({edge:90});assert.notEqual(state(second),side,'and shares the rim');
 assert.equal(JSON.parse(saved.get('sideb.glass.v1')).edge,90);
 glassTuning.set(glassDefaults);assert.equal(state(first),before);assert.equal(glass(bar),blur);assert.equal(saved.get('sideb.glass.v1'),undefined);
 for(const action of actions)action.destroy();appearance.setLiquidGlass(false);
 glassTuning.set({edge:80});assert.equal(filters().length,0,'nothing is painted while the glass is off');glassTuning.set(glassDefaults);
});

test('the window is marked while the glass is on, with the values its plain buttons draw and one lens per size of cover button',()=>{
 const root=dom.document.documentElement,css=name=>root.style.getPropertyValue(name),remove=installLiquidGlass();
 assert.equal(root.dataset.glass,undefined);assert.equal(filters().length+css('--glass-veil').length,0);
 appearance.setLiquidGlass(true);assert.equal(root.dataset.glass,'');
 const lenses=filters().length;assert.ok(lenses>0);
 for(const size of [30,32,34,40])assert.match(css(`--glass-disc-${size}`),/url\(#liquid-glass-\d+\)/);
 assert.equal(Number(css('--glass-veil')),usual('capsule').low);assert.equal(Number(css('--glass-edge')),usual('capsule').shine);
 glassTuning.set({edge:0,veil:100});assert.equal(Number(css('--glass-edge')),0);assert.equal(Number(css('--glass-veil')),.3);assert.equal(filters().length,lenses,'no lens is added when the controls move');glassTuning.set(glassDefaults);
 system('(forced-colors: active)',true);assert.equal(root.dataset.glass,undefined,'high contrast wins');system('(forced-colors: active)',false);assert.equal(root.dataset.glass,'');
 appearance.setLiquidGlass(false);assert.equal(root.dataset.glass,undefined);assert.equal(filters().length,0);
 for(const name of ['--glass-veil','--glass-edge','--glass-line','--glass-shadow','--glass-disc-34'])assert.equal(css(name),'');
 remove();
});

test('every position of the controls gives a lens that can be painted, and odd stored values fall back',()=>{
 for(const key of glassKeys)for(const value of [0,100]){
  const material=materialFor(materialOf('capsule',{...glassDefaults,[key]:value}),42),scale=displacementScale(material);
  assert.ok(Object.values(material).every(Number.isFinite)&&material.high>material.low&&scale>0,`${key} ${value}`);
  for(let depth=0;depth<=21;depth+=.25)assert.ok(Math.abs(bend(material,depth))<=scale/2,`${key} ${value} at ${depth}`);
  let previous=0;for(let l=0;l<=1;l+=.05){const tone=glassTone(material,l);assert.ok(tone>=previous&&tone<=1);previous=tone;}
 }
 for(const preset of Object.values(glassPresets))assert.deepEqual(decodeGlassTuning(preset),preset);
 assert.deepEqual(decodeGlassTuning(null),glassDefaults);assert.deepEqual(decodeGlassTuning({edge:'x',blur:900,bend:-4}),{...glassDefaults,blur:100,bend:0});
});

test('Windows without transparency or in high contrast keeps the plain surface',()=>{
 const node=surface(),action=liquidGlass(node,'capsule');appearance.setLiquidGlass(true);
 for(const query of ['(prefers-reduced-transparency: reduce)','(forced-colors: active)']){
  resize(node,366,42);assert.equal(node.dataset.liquidGlass,'capsule');
  system(query,true);assert.equal(node.dataset.liquidGlass,undefined);assert.equal(filters().length,0);
  system(query,false);
 }
 resize(node,366,42);action.destroy();assert.equal(observers.size+filters().length,0);
 appearance.setLiquidGlass(false);
});
