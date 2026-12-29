import assert from 'node:assert/strict';
import {test} from 'node:test';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

if(!process.execArgv.includes('--conditions=browser')) {
  test('mounted TrackList playback identity, selection and keyboard',()=>{
    const {NODE_TEST_CONTEXT,...env}=process.env;
    const result=spawnSync(process.execPath,['--conditions=browser','--test',fileURLToPath(import.meta.url)],{encoding:'utf8',env});
    assert.equal(result.status,0,result.stdout+result.stderr);
  });
} else {
  const {mountedSvelteEnvironment}=await import('./helpers/mount-svelte.mjs');
  const {root,dom,moduleFor,mount,unmount,flushSync,tick}=await mountedSvelteEnvironment('track-list-dom-test');
  const source=`<script>
    import {setContext} from 'svelte';
    import TrackList from '$lib/components/common/TrackList.svelte';
    import {MEDIA_CONTEXT,occurrenceActive} from '$lib/player/media';
    let {items,initial,withMedia=true,onPlay,onToggle}=$props();
    let snapshot=$state(initial);
    if(withMedia)setContext(MEDIA_CONTEXT,{state:()=>snapshot,pending:()=>null,activate:()=>{},toggle:onToggle,rowActive:(song,index,source)=>occurrenceActive(snapshot,song,index,source.kind,source.id)});
    export function update(value){snapshot=value;}
  </script>
  <TrackList {items} source={{kind:'playlist',id:'PL1'}} currentTrackId={snapshot.currentTrack?.videoId??null} isPlaying={snapshot.isPlaying} {onPlay} />`;
  const Fixture=(await import(await moduleFor(path.join(root,'scripts/fixtures/TrackListPlayback.svelte'),source))).default;
  const songs=[{videoId:'same',title:'First',artists:'Artist',setVideoId:'first'},{videoId:'same',title:'Second',artists:'Artist',setVideoId:'second'},{videoId:'next',title:'Next',artists:'Artist'}];
  const entries=songs.map((song,index)=>({...song,entryId:'queue-native-'+index,sourceOccurrenceId:['collection','playlist','PL1',song.setVideoId??'index:'+index,song.videoId].map(encodeURIComponent).join('|')}));
  const state=index=>({currentTrack:entries[index],isPlaying:true,isLoading:false,isShuffle:true,queue:{items:[entries[1],entries[2],entries[0]],currentIndex:[2,0,1][index],source:{kind:'playlist',id:'PL1'},revision:index}});
  async function fixture(withMedia=true) {
    const host=document.createElement('div');document.body.append(host);const played=[],toggled=[];let instance;
    flushSync(()=>instance=mount(Fixture,{target:host,props:{items:songs,initial:state(1),withMedia,onPlay:index=>played.push(index),onToggle:()=>toggled.push(true)},intro:false}));
    const rows=()=>[...host.querySelectorAll('.track-row')];
    return {host,instance,played,toggled,rows,click:(index,options={})=>{rows()[index].dispatchEvent(new dom.MouseEvent('click',{bubbles:true,detail:1,...options}));flushSync();},dispose:async()=>{await unmount(instance);host.remove();}};
  }
  test('only the exact native source occurrence is active; another duplicate plays instead of toggling',async()=>{
    const f=await fixture();assert.deepEqual(f.rows().map(row=>row.classList.contains('active')),[false,true,false]);
    f.click(0);assert.deepEqual(f.played,[0]);assert.equal(f.toggled.length,0);assert.equal(f.host.querySelectorAll('.selected').length,0);
    f.click(1);assert.equal(f.toggled.length,1);
    flushSync(()=>f.instance.update(state(2)));assert.deepEqual(f.rows().map(row=>row.classList.contains('active')),[false,false,true]);
    assert.equal(f.host.querySelectorAll('.selected').length,0);await f.dispose();
  });
  test('modifier selection survives until playback changes and arrow keys focus the actual title control',async()=>{
    const f=await fixture();f.click(0,{ctrlKey:true});assert.equal(f.host.querySelectorAll('.selected').length,1);assert.equal(f.played.length,0);assert.equal(f.toggled.length,0);
    const first=f.rows()[0].querySelector('.title-text');first.focus();first.dispatchEvent(new dom.KeyboardEvent('keydown',{bubbles:true,key:'ArrowDown'}));flushSync();await tick();
    assert.equal(document.activeElement,f.rows()[1].querySelector('.title-text'));
    flushSync(()=>f.instance.update(state(2)));assert.equal(f.host.querySelectorAll('.selected').length,0);await f.dispose();
  });
  test('without a media service the ID fallback still invokes onPlay',async()=>{
    const f=await fixture(false);assert.deepEqual(f.rows().map(row=>row.classList.contains('active')),[true,false,false]);f.click(0);assert.deepEqual(f.played,[0]);await f.dispose();
  });
  const playSource=`<script>
    import TrackList from '$lib/components/common/TrackList.svelte';
    let {items,showPlayCount=false}=$props();
  </script>
  <TrackList {items} source={{kind:'album',id:'MPRE1'}} currentTrackId={null} isPlaying={false} onPlay={()=>{}} detail hideAlbumColumn {showPlayCount} />`;
  const PlayFixture=(await import(await moduleFor(path.join(root,'scripts/fixtures/TrackListPlays.svelte'),playSource))).default;
  async function plays(items,showPlayCount){
    const host=document.createElement('div');document.body.append(host);let instance;
    flushSync(()=>instance=mount(PlayFixture,{target:host,props:{items,showPlayCount},intro:false}));
    return {host,dispose:async()=>{await unmount(instance);host.remove();}};
  }
  const counted=[{videoId:'a',title:'One',artists:'Artist',playCount:'1.2M'},{videoId:'b',title:'Two',artists:'Artist',playCount:'980K'},{videoId:'c',title:'Three',artists:'Artist',playCount:null},{videoId:'d',title:'Four',artists:'Artist',playCount:'not a number'}];
  test('album rows show a labelled, right-aligned play count column between artist and duration with an accessible label',async()=>{
    const f=await plays(counted,true);
    const cells=[...f.host.querySelectorAll('td.plays')];assert.equal(cells.length,4,'the column is present on every row');
    assert.equal(cells[0].querySelector('[aria-hidden="true"]').textContent,'1,2 M');assert.equal(cells[0].querySelector('.sr-only').textContent,'1,2 M reproducciones');
    assert.equal(cells[1].querySelector('[aria-hidden="true"]').textContent,'980 mil');
    assert.equal(cells[2].textContent.trim(),'','a song without data leaves no text');assert.equal(cells[3].textContent.trim(),'','unrecognised provider text is never shown raw');
    const row=f.host.querySelector('tr.track-row');const order=[...row.children].map(td=>td.className.split(' ')[0]);
    assert.ok(order.indexOf('track-cell')<order.indexOf('plays')&&order.indexOf('plays')<order.indexOf('actions'),order.join(','));
    assert.equal(order.includes('duration'),false,'without any duration the column is not drawn (ART-03)');
    assert.equal(f.host.querySelectorAll('col.plays-column').length,1);assert.equal(f.host.querySelector('thead th.plays .sr-only').textContent,'Reproducciones','the column says what it counts (PLA-19)');
    await f.dispose();
  });
  test('without the album flag, or without any count, no column is rendered (playlists keep their layout)',async()=>{
    const off=await plays(counted,false);assert.equal(off.host.querySelectorAll('td.plays').length,0);assert.equal(off.host.querySelectorAll('col.plays-column').length,0);await off.dispose();
    const none=await plays(counted.map(song=>({...song,playCount:null})),true);assert.equal(none.host.querySelectorAll('td.plays').length,0);await none.dispose();
  });
  test('the narrowest page leaves the room of plays and duration to the title; any wider one keeps both',async()=>{
    const own=Object.getOwnPropertyDescriptor(dom.HTMLElement.prototype,'clientWidth');
    for(const [width,columns] of [[355,0],[399,0],[400,1],[640,1]]){
      Object.defineProperty(dom.HTMLElement.prototype,'clientWidth',{configurable:true,get:()=>width});
      const f=await plays(counted.map(song=>({...song,duration:'3:00'})),true);await new Promise(resolve=>setTimeout(resolve,40));await tick();
      assert.deepEqual(['plays','duration'].map(name=>f.host.querySelectorAll(`col.${name}-column`).length),[columns,columns],`${width}px`);
      assert.equal(f.host.querySelectorAll('tr.track-row')[0].children.length,f.host.querySelectorAll('col').length,'every row matches the columns');
      await f.dispose();
    }
    if(own)Object.defineProperty(dom.HTMLElement.prototype,'clientWidth',own);else delete dom.HTMLElement.prototype.clientWidth;
  });
  const ownedSource=`<script>
    import TrackList from '$lib/components/common/TrackList.svelte';
    let {items,canReorder=true,onMenu,onMove}=$props();
  </script>
  <TrackList {items} source={{kind:'playlist',id:'PL1'}} currentTrackId={null} isPlaying={false} onPlay={()=>{}} detail {canReorder} onMoveTrack={onMove} onRemoveTrack={()=>{}} onContextMenu={onMenu} likedIds={new Set(['a'])} onToggleLike={()=>{}} />`;
  const OwnedFixture=(await import(await moduleFor(path.join(root,'scripts/fixtures/TrackListOwned.svelte'),ownedSource))).default;
  test('an owned row keeps only like and «…»; its reorder steps travel with the menu and the columns never move',async()=>{
    const items=['a','b','c'].map(id=>({videoId:id,setVideoId:'set-'+id,title:id,artists:'Artist',duration:'3:00'}));
    const render=async canReorder=>{const host=document.createElement('div');document.body.append(host);const menus=[],moves=[];let instance;
      flushSync(()=>instance=mount(OwnedFixture,{target:host,props:{items,canReorder,onMenu:(event,track,move)=>menus.push([track.videoId,move]),onMove:(...args)=>moves.push(args)},intro:false}));
      return {host,menus,moves,dispose:async()=>{await unmount(instance);host.remove();}};};
    const f=await render(true),row=f.host.querySelectorAll('tr.track-row');
    assert.equal(row[1].querySelectorAll('.actions button').length,2);
    assert.equal(row[0].querySelector('.like .filled')!==null,true);assert.equal(row[1].querySelector('.like .filled'),null,'an unmarked heart is an outline (GEN-09)');
    for(const index of [0,1,2])row[index].querySelector('.track-menu').click();
    assert.deepEqual(f.menus.map(([id,move])=>[id,Boolean(move.up),Boolean(move.down)]),[['a',false,true],['b',true,true],['c',true,false]]);
    f.menus[1][1].up();f.menus[1][1].down();assert.deepEqual(f.moves,[['set-b','set-a'],['set-b',null]]);
    const width=f.host.querySelector('table').getAttribute('style');await f.dispose();
    const filtered=await render(false);assert.equal(filtered.host.querySelector('table').getAttribute('style'),width,'filtering keeps the same column widths (PLA-06)');
    filtered.host.querySelector('.track-menu').click();assert.equal(filtered.menus[0][1],undefined);await filtered.dispose();
  });
  const tailSource=`<script>
    import TrackList from '$lib/components/common/TrackList.svelte';
    let {items,tail,onPlay,onNeedRows}=$props();
  </script>
  <TrackList {items} {tail} source={{kind:'playlist',id:'PL1'}} currentTrackId={null} isPlaying={false} detail {onPlay} {onNeedRows} />`;
  const TailFixture=(await import(await moduleFor(path.join(root,'scripts/fixtures/TrackListTail.svelte'),tailSource))).default;
  test('songs that were never requested are empty places without text; loose pages can be played by position',async()=>{
    const host=document.createElement('div');document.body.append(host);const played=[];let instance;
    const items=['a','b'].map(id=>({videoId:id,title:id,artists:'Artist'})),loose=['x','y'].map(id=>({videoId:id,title:id,artists:'Artist'}));
    flushSync(()=>instance=mount(TailFixture,{target:host,props:{items,tail:[{count:3,row:2,items:null},{count:2,row:5,items:loose},{count:1,row:7,items:null}],onPlay:index=>played.push(index),onNeedRows:()=>{}},intro:false}));
    assert.equal(host.querySelector('table').getAttribute('aria-rowcount'),'8');
    const rows=[...host.querySelectorAll('tbody tr')];
    assert.deepEqual(rows.map(row=>row.classList.contains('placeholder')),[false,false,true,true,true,false,false,true]);
    assert.ok(rows.filter(row=>row.classList.contains('placeholder')).every(row=>row.textContent.trim()===''&&row.getAttribute('aria-hidden')==='true'&&!row.querySelector('button,img')));
    rows[6].dispatchEvent(new dom.MouseEvent('click',{bubbles:true,detail:1}));flushSync();assert.deepEqual(played,[6]);
    rows[6].querySelector('.title-text').dispatchEvent(new dom.KeyboardEvent('keydown',{bubbles:true,key:'ArrowUp'}));flushSync();await tick();
    assert.equal(document.activeElement,host.querySelectorAll('tbody tr')[5].querySelector('.title-text'));
    await unmount(instance);host.remove();
  });
}
