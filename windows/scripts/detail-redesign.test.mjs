import assert from 'node:assert/strict';
import {test} from 'node:test';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

if(!process.execArgv.includes('--conditions=browser')) {
  test('collection facts, releases by year and the playlist creator',()=>{
    const {NODE_TEST_CONTEXT,...env}=process.env;
    const result=spawnSync(process.execPath,['--conditions=browser','--test',fileURLToPath(import.meta.url)],{encoding:'utf8',env});
    assert.equal(result.status,0,result.stdout+result.stderr);
  });
} else {
  const {mountedSvelteEnvironment}=await import('./helpers/mount-svelte.mjs');
  const {root,dom,moduleFor,mount,unmount,flushSync,tick}=await mountedSvelteEnvironment('detail-redesign');
  const lib=async file=>import(await moduleFor(path.join(root,'src/lib',file)));
  const {collectionFacts}=await lib('detail/collectionFacts.ts');
  const {orderReleases,releaseRows,releaseColumns,releaseYear}=await lib('detail/releases.ts');
  const {playlistProblem,totalDuration,draftCovers,draftGradient,uniqueSongs}=await lib('detail/playlistDraft.ts');
  const {setLanguage}=await lib('i18n/index.ts');setLanguage('es');
  const Creator=(await lib('components/detail/PlaylistCreatorDialog.svelte')).default;
  const song=(id,extra={})=>({videoId:id,title:`Canción ${id}`,artists:'Artista',thumbnail:null,duration:'3:00',...extra});
  const card=(title,subtitle)=>({kind:'album',id:title,title,subtitle});

  test('the header says the song count once and keeps the credit apart',()=>{
    assert.deepEqual(collectionFacts(['138 views • 96 tracks • 7 hours, 1 minute'],{loaded:96},'es'),{credit:null,summary:'96 canciones · 7 h 1 min · 138 vistas'});
    assert.match(collectionFacts(['96 tracks'],{loaded:96,matches:5},'es').summary,/^5 de 96 canciones$/);
    assert.match(collectionFacts(['100 songs'],{loaded:98},'es').summary,/98 de 100/);
    assert.equal(collectionFacts(['Made for someone • 12 songs'],{loaded:12},'en').credit,'Made for someone');
  });
  test('releases order by year with undated ones last and never lose or repeat one',()=>{
    const cards=[card('b','Album • 2014'),card('sin','Album'),card('a','Album • 2023'),card('c','Single • 2014')];
    assert.equal(releaseYear(card('1999','Album')),null);
    assert.deepEqual(orderReleases(cards,'newest').map(item=>item.card.id),['a','b','c','sin']);
    assert.deepEqual(orderReleases(cards,'oldest').map(item=>item.card.id),['b','c','a','sin']);
    const rows=releaseRows(orderReleases(cards,'newest'),2,true);
    assert.deepEqual(rows.map(row=>row.map(cell=>[cell.card.id,cell.label,cell.again])),[[['a',true,false],['b',true,false]],[['c',false,true],['sin',true,false]]]);
    for(const width of [300,600,1400,2000]){const {columns,cell}=releaseColumns(width);assert.ok(columns>=2);assert.ok(columns*cell+(columns-1)*18<=width+.01);}
  });
  test('the draft follows the limits of the commands, which count bytes',()=>{
    const draft={name:'Mía',description:'',privacy:'PRIVATE'};
    assert.equal(playlistProblem(draft),null);
    for(const change of [{name:' '},{name:'a<b'},{name:'á'.repeat(76)},{description:'á'.repeat(2501)},{privacy:'OTHER'}])assert.ok(playlistProblem({...draft,...change}),JSON.stringify(change).slice(0,40));
    assert.equal(totalDuration([{duration:'59:30'},{duration:'12:30'},{duration:null}]),'1 h 12 min');assert.equal(totalDuration([{duration:'2:00:00'}]),'2 h');assert.equal(totalDuration([]),null);
    assert.equal(draftCovers(['a','b','c'].map(thumbnail=>({thumbnail}))).length,1);assert.equal(draftCovers(['a','b','c','d','e'].map(thumbnail=>({thumbnail}))).length,4);
    assert.equal(draftGradient('Verano'),draftGradient(' verano '));
    assert.deepEqual(uniqueSongs([song('a'),song('a'),song('b',{isUpload:true}),song('c')]).map(item=>item.videoId),['a','c']);
  });

  function creator(props={}) {
    const host=document.createElement('div');document.body.append(host);const calls=[];
    const instance=mount(Creator,{target:host,props:{sources:[{id:'playing',songs:[song('a'),song('b')]}],onSearch:async()=>[],onCreate:async()=>[],onDone:()=>calls.push('done'),onClose:()=>calls.push('close'),...props},intro:false});flushSync();
    const find=text=>[...host.querySelectorAll('footer button')].find(button=>button.textContent.includes(text));
    const settle=async()=>{for(let i=0;i<6;i++){await tick();await Promise.resolve();}flushSync();};
    return {host,calls,find,settle,type(selector,value){const input=host.querySelector(selector);input.value=value;input.dispatchEvent(new dom.Event('input',{bubbles:true}));flushSync();},
      submit(){host.querySelector('form').dispatchEvent(new dom.Event('submit',{bubbles:true,cancelable:true}));},dispose:async()=>{await unmount(instance);host.remove();}};
  }
  test('Crear waits for a name; chosen songs show in the preview and can be removed',async()=>{
    const f=creator();
    assert.equal(f.find('Crear').disabled,true);
    f.type('input[data-autofocus]','Noche');assert.equal(f.find('Crear').disabled,false);assert.equal(f.host.querySelector('.identity h3').textContent,'Noche');
    f.host.querySelectorAll('.pick')[1].click();flushSync();
    assert.equal(f.host.querySelectorAll('.songs.chosen li').length,1);assert.match(f.host.querySelector('.identity p').textContent,/3 min/);
    f.host.querySelector('.songs.chosen .round').click();flushSync();assert.equal(f.host.querySelectorAll('.songs.chosen').length,0);
    await f.dispose();
  });
  test('songs that fail are named and only those are retried',async()=>{
    const batches=[];const f=creator({song:song('z'),onCreate:async(details,songs)=>{batches.push(songs.map(item=>item.videoId));return batches.length===1?[songs[1]]:[];}});
    f.type('input[data-autofocus]','Noche');f.host.querySelector('.pick').click();flushSync();
    f.submit();await f.settle();
    assert.deepEqual(batches,[['z','a']]);assert.match(f.host.querySelector('.missing').textContent,/Canción a/);assert.deepEqual(f.calls,[]);
    f.find('Reintentar').click();await f.settle();
    assert.deepEqual(batches[1],['a']);assert.deepEqual(f.calls,['done']);
    await f.dispose();
  });
  test('a rejected creation keeps everything written, and Escape does not discard a draft',async()=>{
    const f=creator({onCreate:async()=>{throw new Error('sin conexión');}});
    f.type('input[data-autofocus]','Noche');f.submit();await f.settle();
    assert.match(f.host.querySelector('[role=alert]').textContent,/sin conexión/);assert.equal(f.host.querySelector('input[data-autofocus]').value,'Noche');
    f.host.querySelector('input[data-autofocus]').dispatchEvent(new dom.KeyboardEvent('keydown',{key:'Escape',bubbles:true}));assert.deepEqual(f.calls,[]);
    f.find('Cancelar').click();assert.deepEqual(f.calls,['close']);
    await f.dispose();
  });
}
