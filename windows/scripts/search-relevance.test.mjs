import assert from 'node:assert/strict';
import {test} from 'node:test';
import {readFile} from 'node:fs/promises';
import ts from 'typescript';
const source=await readFile(new URL('../src/lib/search/relevance.ts',import.meta.url),'utf8');
const {isUnrelatedPage,withoutTopResult}=await import('data:text/javascript;base64,'+Buffer.from(ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.ESNext}}).outputText).toString('base64'));

const card=(title,artists='',kind='song')=>({kind,id:title,title,subtitle:null,artists,album:null,thumbnail:null,duration:null});
const page=(top,rest=[],extra={})=>({chips:[],correction:null,continuation:null,...extra,sections:[
 {id:'top',title:'',layout:'top',items:[top],songs:[],actions:[{title:'Play',videoId:'x'}],primaryItemIndex:0,relatedItemIndices:[]},
 {id:'rest',title:'',layout:'list',items:rest,songs:[],actions:[]}]});

test('only text that resembles nothing on the page loses its top result (BUS-12)',()=>{
 const noise=page(card('Wwwm8LBGyeXp9l6Dkjqv+mPL2bTiL5fI','FIREES'),[card('//zzxxxY// マ [yabujin / digicore]','_Lyra04'),card('Djadja (Remix)','Aya Nakamura'),card('Gzshzi','xCxYxDxGx'),card('Sign of the Times','Harry Styles')]);
 assert.equal(isUnrelatedPage(noise,'qzxwvkjq zzxq'),true);
 assert.equal(isUnrelatedPage(noise,'harry'),false,'one matching row is enough');
 for(const [query,title,artists] of [
  ['jay-z','JAY-Z',''],['JAY Z 4:44','4:44','JAŸ-Z'],['bjonce','Halo','Beyoncé'],['metalica','Metallica',''],['dua','Levitating','Dua Lipa'],['badbunny','Bad Bunny',''],
  ['radiohead2024','Creep','Radiohead'],['tpab','To Pimp a Butterfly','Kendrick Lamar'],['ye','Kanye West',''],['nadie sabe lo que','NADIE SABE','Bad Bunny'],['el mató','La síntesis O\'Konor','Él Mató a un Policía Motorizado']])
  assert.equal(isUnrelatedPage(page(card(title,artists)),query),false,query);
});

test('other alphabets, corrected searches and pages without a top result are left as they come',()=>{
 assert.equal(isUnrelatedPage(page(card('紅蓮華','LiSA'),[card('残酷な天使のテーゼ','高橋洋子')]),'shingeki no kyojin'),false);
 assert.equal(isUnrelatedPage(page(card('First Love','Hikaru Utada')),'宇多田ヒカル'),false);
 assert.equal(isUnrelatedPage(page(card('Levitating','Dua Lipa'),[],{correction:{query:'dua lipa',applied:true}}),'zzxq'),false);
 const list=page(card('Levitating','Dua Lipa'));list.sections.shift();
 assert.equal(isUnrelatedPage(list,'zzxq'),false);assert.equal(isUnrelatedPage(null,'zzxq'),false);assert.equal(isUnrelatedPage(page(card('Levitating')),'  '),false);
});

test('without a top result the same rows are an ordinary list, once per page object',()=>{
 const original=page(card('A'),[card('B')]),plain=withoutTopResult(original);
 assert.deepEqual(plain.sections.map(section=>[section.layout,section.items.length,section.primaryItemIndex??null]),[['list',1,null],['list',1,null]]);
 assert.deepEqual(plain.sections[0].actions,[]);assert.equal(plain.sections[1],original.sections[1]);
 assert.equal(withoutTopResult(original),plain);assert.equal(original.sections[0].layout,'top');
});
