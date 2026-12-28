import assert from 'node:assert/strict';
import {test} from 'node:test';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

// PLAN-023 W8 (PAR-053) + expanded Settings redesign: Real Svelte components under happy-dom.
if(!process.execArgv.includes('--conditions=browser')){
  test('settings modal: categories, search, preserved & new preferences, keyboard and host services',()=>{
    const {NODE_TEST_CONTEXT,...env}=process.env;
    const run=spawnSync(process.execPath,['--conditions=browser','--test',fileURLToPath(import.meta.url)],{encoding:'utf8',env});
    assert.equal(run.status,0,run.stdout+run.stderr);
    assert.match(run.stdout,/nine categories/);
  });
}else{
  const {mountedSvelteEnvironment}=await import('./helpers/mount-svelte.mjs');
  const {root,dom,moduleFor,mount,unmount,flushSync,tick}=await mountedSvelteEnvironment('settings-modal');
  Object.defineProperty(globalThis,'localStorage',{configurable:true,value:dom.localStorage});
  Object.defineProperty(globalThis,'InputEvent',{configurable:true,value:dom.InputEvent});
  Object.defineProperty(globalThis,'HTMLSelectElement',{configurable:true,value:dom.HTMLSelectElement});
  const at=file=>moduleFor(path.join(root,'src/lib',file));
  const {setLanguage,text,preferenceKey}=await import(await at('i18n/index.ts'));
  const {defaults}=await import(await at('home/settings.ts'));
  const {appearance}=await import(await at('appearance/preferences.ts'));
  const {queuePreferences}=await import(await at('player/queuePreferences.ts'));
  const {lyricsPreferences}=await import(await at('player/lyricsPreferences.ts'));
  const {appPreferences}=await import(await at('settings/appPreferences.ts'));
  const {updaterPreferences}=await import(await at('updater/preferences.ts'));
  const categories=await import(await at('components/settings/settingsCategories.ts'));
  const {default:HomeSettings}=await import(await at('components/home/HomeSettings.svelte'));
  const settle=async()=>{flushSync();await tick();await new Promise(r=>setTimeout(r,0));flushSync();await tick();};
  const click=async node=>{assert.ok(node,'control exists');node.click();await settle();};
  const key=(target,k,init={})=>{const event=new dom.KeyboardEvent('keydown',{key:k,bubbles:true,cancelable:true,...init});target.dispatchEvent(event);return event;};
  const open=(target,id)=>click(target.querySelector(`button.item[data-category="${id}"]`));
  const host=()=>{const node=document.createElement('div');document.body.append(node);return node;};
  const baseProps=(extra={})=>({settings:defaults(),kind:'albums',categories:[],libraryError:null,onChange(){},onKind(){},onRetryLibrary(){},onClose(){},...extra});
  async function withSettings(props,fn,context){
    setLanguage('en');const target=host();let app;
    flushSync(()=>{app=mount(HomeSettings,{target,props,...(context?{context}:{})});});await settle();
    try{await fn(target);}finally{await unmount(app);target.remove();setLanguage('en');}
  }

  test('nine categories keep core identifiers, sections and localized copy',()=>{
    const ids=categories.settingsCategories.map(c=>c.id);
    assert.deepEqual([...ids].sort(),['account','appearance','general','homeFeed','lyrics','playback','shortcuts','storage','visualProviders']);
    assert.equal(new Set(ids).size,9);
    assert.deepEqual(categories.settingsSections,['app','content','account']);
    const section=Object.fromEntries(categories.settingsCategories.map(c=>[c.id,c.section]));
    assert.deepEqual(section,{general:'app',playback:'app',lyrics:'app',appearance:'app',shortcuts:'app',homeFeed:'content',visualProviders:'content',account:'account',storage:'app'});
    for(const language of ['es','en'])for(const c of categories.settingsCategories){
      assert.ok(text(c.titleKey,[],language).length>0&&text(c.subtitleKey,[],language).length>0,`${c.id}/${language}`);
      assert.notEqual(text(c.subtitleKey,[],language),c.subtitleKey);
    }
    assert.deepEqual(categories.settingsSections.map(s=>text(categories.settingsSectionKey(s),[],'es')),['Aplicación','Contenido','Cuenta']);
    assert.deepEqual(categories.settingsSections.map(s=>text(categories.settingsSectionKey(s),[],'en')),['App','Content','Account']);
    const translate=key=>text(key,[],'es');
    assert.deepEqual(categories.matchingCategories('',translate).map(c=>c.id),ids);
    assert.deepEqual(categories.matchingCategories('ATAJOS',translate).map(c=>c.id),['shortcuts'],'case-insensitive title');
    assert.ok(categories.matchingCategories('reproduccion',translate).some(c=>c.id==='playback'),'diacritic-insensitive title');
    assert.ok(categories.matchingCategories('privacidad',translate).some(c=>c.id==='account'),'group match');
    assert.ok(!categories.matchingCategories('barra',translate).some(c=>c.id==='playback'),'section descriptions are not searched: nothing in Playback explains the match');
    assert.deepEqual(categories.matchingSettings('lrclib',translate).map(item=>item.id),['lyrics-source-lrclib'],'a lyrics source leads to its own row');
    assert.deepEqual(categories.highlightParts('Reproducción automática','DUCCION'),['Repro','ducción',' automática'],'highlight ignores case and accents');
    assert.deepEqual(categories.highlightParts('uno dos tres cuatro cinco','cinco',8),['…cuatro ','cinco','']);
    assert.ok(categories.matchingSettings('normalizar',translate).some(item=>item.id==='normalize-volume'),'row-level search finds setting');
    assert.ok(categories.matchingCategories('normalizar',translate).some(c=>c.id==='playback'),'category search includes matching rows');
    assert.deepEqual(categories.matchingCategories('zzzz',translate),[]);
  });

  test('modal exposes dialog semantics, grouped sidebar, one current category and title',async()=>{
    await withSettings(baseProps(),async target=>{
      const dialog=target.querySelector('[role="dialog"]');
      assert.equal(dialog.getAttribute('aria-modal'),'true');assert.equal(dialog.getAttribute('aria-label'),'Settings');
      assert.equal(document.activeElement,target.querySelector('.close'),'initial focus lands on the close button');
      const nav=target.querySelector('nav');assert.ok(nav.getAttribute('aria-label'));
      assert.deepEqual([...nav.querySelectorAll('.section-title')].map(n=>n.textContent),['App','Content'],'a lone «Account» item needs no heading of the same name');
      assert.deepEqual([...nav.querySelectorAll('[role="group"]')].map(n=>n.getAttribute('aria-label')),['App','Content','Account']);
      assert.deepEqual([...nav.querySelectorAll('button.item')].map(n=>n.dataset.category),['general','playback','lyrics','appearance','shortcuts','storage','homeFeed','visualProviders','account']);
      assert.ok([...nav.querySelectorAll('button.item')].every(n=>n.querySelector('svg[aria-hidden="true"]')),'monochrome outline icon per item');
      assert.equal(nav.querySelectorAll('[aria-current="page"]').length,1);
      assert.equal(target.querySelector('h2').textContent,'General');
      for(const [id,title] of [['playback','Playback'],['lyrics','Lyrics'],['appearance','Appearance'],['shortcuts','Keyboard Shortcuts'],['homeFeed','Home Feed'],['visualProviders','Player videos'],['account','Account'],['storage','Storage']]){
        await open(target,id);assert.equal(target.querySelector('h2').textContent,title);
        assert.equal(nav.querySelector('[aria-current="page"]').dataset.category,id);
        assert.equal(target.querySelector('.content').dataset.category,id);
      }
      setLanguage('es');await settle();assert.deepEqual([...nav.querySelectorAll('.section-title')].map(n=>n.textContent),['Aplicación','Contenido']);
    });
  });

  test('sidebar search filters categories, shows matching settings to jump to, reports no results, clears and keeps the open pane',async()=>{
    await withSettings(baseProps(),async target=>{
      const input=target.querySelector('input[type="search"]');
      const type=async value=>{input.value=value;input.dispatchEvent(new dom.Event('input',{bubbles:true}));await settle();};
      const items=()=>[...target.querySelectorAll('nav button.item')].map(n=>n.dataset.category);
      await type('short');assert.deepEqual(items(),['general','shortcuts'],'the open section stays listed above the results');
      assert.equal(target.querySelector('nav [aria-current="page"]').dataset.category,'general');assert.equal(target.querySelector('nav [data-category="shortcuts"] mark').textContent,'Short');
      await type('session');assert.ok(items().includes('account'),'explanations are searchable');
      assert.equal(target.querySelector('[data-setting-match="privacy"] .match-detail mark').textContent,'session','a match in the explanation is shown');
      await type('loudness');
      assert.ok(items().includes('playback'),'row keyword surfaces parent category');
      const matchBtn=target.querySelector('button.match-item[data-setting-match="normalize-volume"]');
      assert.ok(matchBtn,'row-level search match appears in sidebar');
      await click(matchBtn);
      assert.equal(target.querySelector('.content').dataset.category,'playback','clicking a match switches to its category');
      assert.equal(target.querySelector('[data-setting-id="normalize-volume"]').getAttribute('data-highlighted'),'true','target row is highlighted');
      await click(target.querySelector('.clear'));
      await open(target,'general');
      await type('qqqq');assert.deepEqual(items(),['general']);assert.equal(target.querySelector('nav [role="status"]').textContent,'No results');
      assert.equal(target.querySelector('h2').textContent,'General','selected pane stays visible while filtering');
      await click(target.querySelector('.clear'));assert.equal(input.value,'');assert.equal(items().length,9);assert.equal(document.activeElement,input);
    });
    let closed=0;
    await withSettings(baseProps({onClose:()=>closed++}),async target=>{
      const input=target.querySelector('input[type="search"]');input.focus();input.value='abc';input.dispatchEvent(new dom.Event('input',{bubbles:true}));await settle();
      const escape=key(input,'Escape');await settle();assert.equal(escape.defaultPrevented,true);assert.equal(closed,0,'first Escape only clears the query');assert.equal(input.value,'');
      key(input,'Escape');await settle();assert.equal(closed,1);
    });
  });

  test('Escape, scrim click and close button dismiss; Tab is trapped inside the panel',async()=>{
    let closed=0;
    await withSettings(baseProps({onClose:()=>closed++}),async target=>{
      key(document.body,'Escape');await settle();assert.equal(closed,1);
      await click(target.querySelector('.close'));assert.equal(closed,2);
      const scrim=target.querySelector('.scrim'),panel=target.querySelector('.panel');
      panel.dispatchEvent(new dom.MouseEvent('click',{bubbles:true}));await settle();assert.equal(closed,2,'clicks inside never dismiss');
      scrim.dispatchEvent(new dom.MouseEvent('click',{bubbles:true}));await settle();assert.equal(closed,2,'a click without a scrim press is not a dismissal');
      scrim.dispatchEvent(new dom.Event('pointerdown',{bubbles:true}));scrim.dispatchEvent(new dom.MouseEvent('click',{bubbles:true}));await settle();assert.equal(closed,3);
      const focusables=[...panel.querySelectorAll('button:not(:disabled), input:not(:disabled), select:not(:disabled)')];
      focusables.at(-1).focus();const forward=key(focusables.at(-1),'Tab');assert.equal(forward.defaultPrevented,true);assert.equal(document.activeElement,focusables[0]);
      focusables[0].focus();const backward=key(focusables[0],'Tab',{shiftKey:true});assert.equal(backward.defaultPrevented,true);assert.equal(document.activeElement,focusables.at(-1));
      focusables[1].focus();const middle=key(focusables[1],'Tab');assert.equal(middle.defaultPrevented,false,'inner Tab keeps native order');
      const first=target.querySelector('nav button.item');first.focus();key(first,'ArrowDown');assert.equal(document.activeElement.dataset.category,'playback');
      key(document.activeElement,'End');assert.equal(document.activeElement.dataset.category,'account');key(document.activeElement,'Home');assert.equal(document.activeElement.dataset.category,'general');
    });
  });

  test('every preference that Settings offered before plus new controls write to their stores',async()=>{
    const readAppearance=()=>{let snap;appearance.subscribe(v=>{snap=v;})();return snap;};
    queuePreferences.setSelection('advance');appearance.setHomeBackground('artwork');appearance.setAnimatedArtwork(true);
    appearance.setFullscreenBackdrop('artwork');appearance.setInterfaceScale(1);lyricsPreferences.reset();
    updaterPreferences.setAutoCheckUpdates(true);
    await appPreferences.update({normalizeVolume:true,autoplay:true,stickyShuffle:false,preventDuplicates:false,enableHistory:true,playOnStart:false});
    const volume=[];
    await withSettings(baseProps({exponentialVolume:false,onExponentialVolume:v=>volume.push(v)}),async target=>{
      await open(target,'general');const lang=target.querySelector('select[aria-labelledby]');assert.equal(lang.value,'en');
      lang.value='es';lang.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(globalThis.localStorage.getItem(preferenceKey),'es');
      assert.equal(target.querySelector('h2').textContent,'General');assert.equal(target.querySelector('nav .section-title').textContent,'Aplicación','language switches copy without leaving the pane');
      lang.value='en';lang.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();
      const playOnStart=target.querySelector('#play-on-start-toggle');assert.equal(playOnStart.getAttribute('aria-checked'),'false');
      await click(playOnStart);assert.equal(appPreferences.current().playOnStart,true);
      await open(target,'playback');
      const autoplay=target.querySelector('#autoplay-toggle');assert.equal(autoplay.getAttribute('aria-checked'),'true');
      await click(autoplay);assert.equal(appPreferences.current().autoplay,false);
      const sticky=target.querySelector('#sticky-shuffle-toggle');await click(sticky);assert.equal(appPreferences.current().stickyShuffle,true);
      const dedup=target.querySelector('#prevent-duplicates-toggle');await click(dedup);assert.equal(appPreferences.current().preventDuplicates,true);
      const norm=target.querySelector('#normalize-volume-toggle');assert.equal(norm.getAttribute('aria-checked'),'true');
      await click(norm);assert.equal(appPreferences.current().normalizeVolume,false);
      const queue=target.querySelector('#queue-recommendation-selection');assert.equal(queue.value,'advance');
      queue.value='play-only';queue.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(queuePreferences.currentSelection(),'play-only');
      const exp=target.querySelector('#exponential-volume-toggle');assert.equal(exp.getAttribute('role'),'switch');assert.equal(exp.getAttribute('aria-checked'),'false');
      assert.ok(exp.getAttribute('aria-labelledby'),'switch has an accessible name');
      await click(exp);assert.deepEqual(volume,[true]);assert.equal(exp.getAttribute('aria-checked'),'false','controlled: the native result decides');
      await open(target,'lyrics');
      const mode=target.querySelector('#lyrics-mode-picker');assert.equal(mode.value,'karaoke');
      mode.value='reading';mode.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(lyricsPreferences.current().mode,'reading');
      const source=target.querySelector('#lyrics-source-picker');source.value='lrclib';source.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(lyricsPreferences.current().defaultSource,'lrclib');
      const motion=target.querySelector('#lyrics-word-motion-toggle');await click(motion);assert.equal(lyricsPreferences.current().wordMotion,false);
      assert.equal(target.querySelector('#lyrics-boidu-toggle'),null,'Boidu has a single switch: its row in the source list');
      const resetLyrics=()=>[...target.querySelectorAll('.row')].find(r=>r.querySelector('.title').textContent==='Reset lyrics appearance').querySelector('button');
      await click(resetLyrics());assert.deepEqual([lyricsPreferences.current().mode,lyricsPreferences.current().wordMotion,lyricsPreferences.current().defaultSource],['karaoke',true,'lrclib'],'resetting the appearance keeps the chosen source');
      assert.equal(resetLyrics().disabled,true,'nothing left to reset');
      await open(target,'appearance');
      const toggle=target.querySelector('#animated-artwork-toggle');assert.equal(toggle.getAttribute('aria-checked'),'true');
      await click(toggle);assert.equal(toggle.getAttribute('aria-checked'),'false');
      await click(toggle);assert.equal(toggle.getAttribute('aria-checked'),'true');
      assert.ok(target.querySelector('#sidebar-layout-picker')&&target.querySelector('#home-background-picker'));
      const backdrop=target.querySelector('#fullscreen-backdrop-picker');backdrop.value='solid';backdrop.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(readAppearance().fullscreenBackdrop,'solid');
      const scale=target.querySelector('#interface-scale-picker');scale.value='1.1';scale.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(readAppearance().interfaceScale,1.1);
      await open(target,'account');
      const hist=target.querySelector('#enable-history-toggle');assert.equal(hist.getAttribute('aria-checked'),'true');
      await click(hist);assert.equal(appPreferences.current().enableHistory,false);
      await open(target,'storage');
      assert.ok(target.querySelector('#clear-audio-cache-btn')&&target.querySelector('#open-data-folder-btn'));
    });
    await withSettings(baseProps({exponentialVolume:true,volumeModePending:true,onExponentialVolume(){}}),async target=>{
      await open(target,'playback');const exp=target.querySelector('#exponential-volume-toggle');assert.equal(exp.getAttribute('aria-checked'),'true');assert.equal(exp.disabled,true);
    });
    await withSettings(baseProps(),async target=>{await open(target,'playback');assert.equal(target.querySelector('#exponential-volume-toggle'),null,'no exponential toggle without a host callback');});
    queuePreferences.setSelection('advance');appearance.setFullscreenBackdrop('artwork');appearance.setInterfaceScale(1);lyricsPreferences.reset();
    await appPreferences.update({normalizeVolume:true,autoplay:true,stickyShuffle:false,preventDuplicates:false,enableHistory:true,playOnStart:false});
  });

  test('Home feed keeps source/category ordering, visibility, restore and library recovery',async()=>{
    const changes=[],kinds=[];let retried=0;
    const cats=Array.from({length:10},(_,i)=>({key:'c'+i,title:'Shelf '+i}));
    const props=baseProps({categories:cats,libraryError:'x',onChange:s=>changes.push(s),onKind:k=>kinds.push(k),onRetryLibrary:()=>retried++});
    await withSettings(props,async target=>{
      await open(target,'homeFeed');
      assert.equal(target.querySelector('.content').dataset.category,'homeFeed');
      const kind=[...target.querySelectorAll('[aria-pressed]')];assert.deepEqual(kind.map(b=>b.getAttribute('aria-pressed')),['true','false']);
      await click(kind[1]);assert.deepEqual(kinds,['playlists']);
      const first=target.querySelector('.sort-row');
      const name=first.querySelector('.name').textContent;
      const down=first.querySelector('button[aria-label^="Move"][aria-label$="down"]');await click(down);
      assert.equal(changes.at(-1).albumSources[1].source,props.settings.albumSources[0].source,'moving down swaps the first two sources');
      const sw=first.querySelector('[role="switch"]');assert.equal(sw.getAttribute('aria-checked'),String(props.settings.albumSources[0].enabled));
      await click(sw);assert.equal(changes.at(-1).albumSources[0].enabled,!props.settings.albumSources[0].enabled);
      assert.equal(first.querySelector('[role="switch"]').getAttribute('aria-labelledby'),first.querySelector('.name').id);assert.ok(name.length>0);
      assert.equal(first.getAttribute('draggable'),'true');
      key(first.querySelector('.handle'),'ArrowDown');await settle();assert.equal(changes.at(-1).albumSources[1].source,props.settings.albumSources[0].source,'the handle moves its row with the keyboard');
      await click(target.querySelector('[role="alert"] + button, .note-row button'));assert.equal(retried,1);
      const resetSources=[...target.querySelectorAll('.row')].find(r=>r.querySelector('.title').textContent==='Reset sources').querySelector('button');
      assert.equal(resetSources.disabled,true,'reset is off while the sources are the original ones');assert.equal(target.querySelector('#home-show-all').disabled,true,'nothing is hidden');
      const order=target.querySelector('#home-order-picker');assert.equal(order.value,'sideB');assert.deepEqual([...order.options].map(o=>o.value),['sideB','youtube','custom']);
      order.value='youtube';order.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(changes.at(-1).categoryOrderMode,'youtube');
      order.value='custom';order.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();assert.equal(changes.at(-1).categoryOrderMode,'custom');assert.deepEqual(changes.at(-1).categoryOrder,cats.map(c=>c.key));
      assert.ok(target.querySelector('input[type="search"][aria-label="Search shelves"]'),'category filter appears above 8 categories');
    });
    const moved={...defaults(),albumSources:[...defaults().albumSources].reverse(),hiddenCategoryKeys:['c1'],categoryOrderMode:'youtube',categoryOrder:['c3','c0']};
    await withSettings({...props,settings:moved},async target=>{
      await open(target,'homeFeed');
      await click([...target.querySelectorAll('.row')].find(r=>r.querySelector('.title').textContent==='Reset sources').querySelector('button'));assert.deepEqual(changes.at(-1).albumSources,defaults().albumSources);
      await click(target.querySelector('#home-show-all'));assert.deepEqual(changes.at(-1).hiddenCategoryKeys,[]);
      const order=target.querySelector('#home-order-picker');order.value='custom';order.dispatchEvent(new dom.Event('change',{bubbles:true}));await settle();
      assert.deepEqual(changes.at(-1).categoryOrder,['c3','c0'],'going back to the custom order recovers it');
    });
  });

  test('Home feed hides, reorders and filters categories without losing hidden state',async()=>{
    const changes=[];
    const cats=Array.from({length:3},(_,i)=>({key:'c'+i,title:'Shelf '+i}));
    const settings={...defaults(),hiddenCategoryKeys:['c1']};
    await withSettings(baseProps({categories:cats,settings,onChange:s=>changes.push(s)}),async target=>{
      await open(target,'homeFeed');
      assert.equal(target.querySelector('input[type="search"][aria-label="Search shelves"]'),null,'few categories need no filter');
      const rows=()=>[...target.querySelectorAll('.shelf .sort-row')];
      assert.equal(rows().length,3,'virtualized list renders its rows');
      const switches=rows().map(r=>r.querySelector('[role="switch"]'));
      assert.deepEqual(switches.map(s=>s.getAttribute('aria-checked')),['true','false','true']);
      await click(switches[1]);assert.deepEqual(changes.at(-1).hiddenCategoryKeys,[]);
      await click(switches[0]);assert.deepEqual(changes.at(-1).hiddenCategoryKeys,['c1','c0']);
      await click(rows()[2].querySelector('button[aria-label^="Move"][aria-label$="up"]'));
      assert.equal(changes.at(-1).categoryOrderMode,'custom');assert.deepEqual(changes.at(-1).categoryOrder.slice(0,3),['c0','c2','c1']);
    });
  });

  test('Account and Updates use host services; without a host nothing is invented',async()=>{
    const calls=[];
    const snapshot={state:{type:'idle'},currentVersion:'1.4.0',isModalOpen:false};
    const listeners=new Set();
    const updater={subscribe(fn){listeners.add(fn);fn(snapshot);return()=>listeners.delete(fn);},async checkForUpdates(manual){calls.push(['check',manual]);}};
    const state={auth:{state:'ready',name:'Demo',handle:'@demo',email:'d@example.test',thumbnail:null,message:null}};
    const service={get auth(){return state.auth;},updater,login:()=>calls.push('login'),cancelLogin:()=>calls.push('cancel'),logout:()=>calls.push('logout')};
    const context=new Map([[categories.SETTINGS_HOST_CONTEXT,service]]);
    await withSettings(baseProps(),async target=>{
      assert.match(target.textContent,/Installed: Side B 1\.4\.0/);
      const check=[...target.querySelectorAll('button')].find(b=>b.textContent.includes('Check for Updates'));await click(check);assert.deepEqual(calls,[['check',true]]);
      await open(target,'account');assert.match(target.textContent,/Demo/);assert.match(target.textContent,/@demo/);assert.match(target.textContent,/d@example\.test/);
      await click([...target.querySelectorAll('button')].find(b=>b.textContent.trim()==='Sign Out'));assert.equal(calls.at(-1),'logout');
      assert.match(target.textContent,/session stays on this PC, protected by Windows/);
      for(const service of ['Genius','Apple Music','Spotify','GitHub'])assert.ok(target.querySelector('.services').textContent.includes(service),service+' is disclosed');
    },context);
    state.auth={state:'guest',name:null,email:null,thumbnail:null,message:null};
    await withSettings(baseProps(),async target=>{
      await open(target,'account');assert.match(target.textContent,/Guest Mode/);
      await click([...target.querySelectorAll('button')].find(b=>b.textContent.trim().startsWith('Sign In')));assert.equal(calls.at(-1),'login');
    },context);
    snapshot.state={type:'failed',message:'Network down'};
    await withSettings(baseProps(),async target=>{assert.match(target.textContent,/Network down/);},context);
    await withSettings(baseProps(),async target=>{
      assert.doesNotMatch(target.textContent,/Installed:/,'no updater, no update group');
      await open(target,'account');assert.doesNotMatch(target.textContent,/Sign In|Sign Out/);assert.match(target.textContent,/protected by Windows/);
    });
  });

  test('shortcuts category lists only the shortcuts the Windows shell handles, with localized Space',async()=>{
    await withSettings(baseProps(),async target=>{
      await open(target,'shortcuts');
      const rows=[...target.querySelectorAll('.row')].map(r=>[r.querySelector('.title').textContent,[...r.querySelectorAll('kbd')].map(k=>k.textContent).join('+')]);
      assert.deepEqual(rows,[['Play / Pause','Space'],['Quick Search','Ctrl+K'],['New Playlist','Ctrl+N'],['History: Back','Alt+←'],['History: Forward','Alt+→'],['Window Fullscreen','F11'],['Close Window / Dismiss','Esc']]);
      setLanguage('es');await settle();assert.equal(target.querySelector('kbd').textContent,'Espacio');
    });
  });

  test('General keeps its loose options in one card and Settings hosts the shared rows',async()=>{
    await withSettings(baseProps(),async target=>{
      await open(target,'general');const card=target.querySelector('.rows');
      assert.ok(card.querySelector('#search-show-videos')&&card.querySelector('#play-on-start-toggle')&&card.querySelector('[data-setting-id="language"]'),'language, resume and videos share the first card');
      await open(target,'playback');assert.ok(target.querySelector('#sidebar-bottom-content'));
      assert.ok([...target.querySelectorAll('h3')].some(h=>h.textContent==='Sidebar Player'),'sidebar player heading is supplied by Settings');
      await open(target,'appearance');assert.doesNotMatch(target.querySelector('.content').textContent,/MB|cache/i,'clearing caches lives only in Storage');
      await open(target,'visualProviders');assert.ok(target.querySelector('.provider'),'player videos section is hosted');
      assert.equal(target.querySelector('.provider [role="switch"]'),null,'nothing installed in the synthetic environment');
    });
  });

  test('player videos: clear status, a quiet note about the song and uninstall only after confirming',async()=>{
    const calls=[];const w=globalThis.window;const previous=[w.__TAURI_INTERNALS__,w.__TAURI_EVENT_PLUGIN_INTERNALS__];
    let state={installed:true,bundledAvailable:true,provider:{id:'p',name:'Spotify Canvas',version:'0.2.0',webLogin:true},enabled:true,hasCredential:true,authBlocked:false,revision:1,statusKey:'visualProvider.status.unresolved',identitySalt:null};
    w.__TAURI_EVENT_PLUGIN_INTERNALS__={unregisterListener(){}};
    w.__TAURI_INTERNALS__={transformCallback:()=>0,invoke:async cmd=>{calls.push(cmd);if(!/visual_provider/.test(cmd))return null;if(/uninstall/.test(cmd))state={...state,installed:false,provider:null,enabled:false,hasCredential:false,revision:2};return state;}};
    const uninstalls=()=>calls.filter(cmd=>/uninstall/.test(cmd)).length;
    try{
      await withSettings(baseProps(),async target=>{
        await open(target,'visualProviders');await settle();
        assert.equal(target.querySelector('.provider .status').textContent,'On');assert.match(target.querySelector('.provider').textContent,/couldn't find a video for this song/);
        assert.equal(target.querySelector('.advanced-body').hidden,true,'token and folder stay folded');
        await click(target.querySelector('#visual-provider-uninstall'));
        const dialog=target.querySelector('[role="alertdialog"]');assert.ok(dialog);assert.equal(dialog.closest('.panel'),null,'the dialog covers the whole window');assert.match(dialog.textContent,/token is deleted/);
        assert.equal(document.activeElement.textContent.trim(),'Cancel');assert.equal(uninstalls(),0);
        await click(document.activeElement);assert.equal(target.querySelector('[role="alertdialog"]'),null);assert.equal(uninstalls(),0,'cancelling keeps it installed');
        await click(target.querySelector('#visual-provider-uninstall'));await click([...target.querySelectorAll('[role="alertdialog"] button')].at(-1));await settle();
        assert.equal(uninstalls(),1);assert.equal(target.querySelector('[role="alertdialog"]'),null);assert.match(target.querySelector('.provider').textContent,/Not installed/);
      });
    }finally{await new Promise(r=>setTimeout(r,20));[w.__TAURI_INTERNALS__,w.__TAURI_EVENT_PLUGIN_INTERNALS__]=previous;}
  });

  test('lyrics sources: Tauri receives the canonical lyrics_providers string and an empty string to reset',async()=>{
    const calls=[];const w=globalThis.window;const previous=[w.__TAURI_INTERNALS__,w.__TAURI_EVENT_PLUGIN_INTERNALS__];
    w.__TAURI_EVENT_PLUGIN_INTERNALS__={unregisterListener(){}};
    w.__TAURI_INTERNALS__={invoke:async(cmd,args)=>{calls.push([cmd,args]);if(cmd==='get_lyrics_sources_config')throw new Error('unavailable');return null;},transformCallback:()=>0};
    try{
      await withSettings(baseProps(),async target=>{
        await open(target,'lyrics');
        await click(target.querySelector('[aria-label="Move LRCLIB up"]'));
        assert.deepEqual(calls.at(-1),['set_lyrics_sources_config',{providers:'unison,lyricsplus,lrcred,lrclib,boidu,youtube,netease,qq,kugou',preferWords:true}]);
        await click(target.querySelector('[data-sort-id="boidu"] [role="switch"]'));
        assert.equal(calls.at(-1)[1].providers,'unison,lyricsplus,lrcred,lrclib,-boidu,youtube,netease,qq,kugou');
        await click(target.querySelector('#lyrics-prefer-words'));
        assert.deepEqual(calls.at(-1)[1],{providers:null,preferWords:false},'prefer-words leaves the order alone');
        await click([...target.querySelectorAll('.row')].find(r=>r.querySelector('.title').textContent==='Reset sources').querySelector('button'));
        assert.deepEqual(calls.at(-1)[1],{providers:'',preferWords:false});
      });
    }finally{await new Promise(r=>setTimeout(r,20));[w.__TAURI_INTERNALS__,w.__TAURI_EVENT_PLUGIN_INTERNALS__]=previous;}
  });

  test('lyrics sources: ranked list, reorder by buttons and keyboard, toggles, warning and reset without Tauri',async()=>{
    await withSettings(baseProps(),async target=>{
      await open(target,'lyrics');
      assert.ok([...target.querySelectorAll('h3')].some(h=>h.textContent==='Lyrics sources'),'lyrics sources live in Lyrics');
      const ids=()=>[...target.querySelectorAll('.sources .sort-row')].map(n=>n.dataset.sortId);
      const ranks=()=>[...target.querySelectorAll('.sources .rank')].map(n=>n.textContent);
      assert.deepEqual(ids(),['unison','lyricsplus','lrcred','boidu','lrclib','youtube','netease','qq','kugou']);
      assert.deepEqual(ranks(),['1','2','3','4','5','6','7','8','9']);
      assert.match(target.textContent,/Word sync/);assert.match(target.textContent,/Line sync/);
      assert.match(target.textContent,/Free and open, with a huge number of lyrics\./);
      const reset=()=>[...target.querySelectorAll('.row')].find(r=>r.querySelector('.title').textContent==='Reset sources').querySelector('button');
      assert.equal(reset().disabled,true,'reset is idle until the order is customized');
      const preferWords=target.querySelector('#lyrics-prefer-words');assert.equal(preferWords.getAttribute('aria-checked'),'true');
      await click(preferWords);assert.equal(preferWords.getAttribute('aria-checked'),'false');assert.equal(reset().disabled,true,'prefer-words alone does not customize the order');
      await click(target.querySelector('[aria-label="Move LRCLIB up"]'));
      assert.deepEqual(ids().slice(3,5),['lrclib','boidu']);assert.equal(reset().disabled,false);
      const handle=()=>target.querySelector('[data-sort-id="kugou"] .handle');handle().focus();key(handle(),'ArrowUp');await settle();
      assert.deepEqual(ids().slice(-2),['kugou','qq'],'ArrowUp moves the focused row');assert.equal(document.activeElement,handle(),'focus follows the row');
      assert.equal(target.querySelector('[aria-label="Move Unison up"]').disabled,true);
      await click(target.querySelector('[data-sort-id="unison"] [role="switch"]'));
      assert.deepEqual(ranks().slice(0,2),['—','1'],'disabled sources lose their rank');
      for(const node of target.querySelectorAll('.sources [role="switch"][aria-checked="true"]')) await click(node);
      assert.match(target.textContent,/Enable at least one source to fetch lyrics\./);
      await click(reset());
      assert.deepEqual(ids(),['unison','lyricsplus','lrcred','boidu','lrclib','youtube','netease','qq','kugou']);
      assert.deepEqual(ranks(),['1','2','3','4','5','6','7','8','9']);assert.equal(reset().disabled,true);
      assert.doesNotMatch(target.textContent,/Enable at least one source/);
      setLanguage('es');await settle();assert.match(target.textContent,/Fuentes de letras/);assert.match(target.textContent,/Por palabra/);
    });
  });
}
