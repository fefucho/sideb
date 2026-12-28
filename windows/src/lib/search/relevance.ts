import type {SearchPageDto,SearchSectionDto} from '../types';

/** YouTube Music always announces a «top result», even for text that matches nothing. This decides when that claim is
 * false: only when no word of the query appears, not even misspelt, in any title or artist of the whole page (BUS-12). */
const words=(text:string)=>text.normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean);
const LATIN=/\p{Script=Latin}/u,OTHER=/(?!\p{Script=Latin})\p{L}/u;
const latinOnly=(text:string)=>!OTHER.test(text);

/** Edits between two words (a swapped pair counts once), stopping at `limit`. */
function within(a:string,b:string,limit:number):boolean {
 if(Math.abs(a.length-b.length)>limit)return false;
 let before:number[]=[],previous=Array.from({length:b.length+1},(_,index)=>index);
 for(let i=1;i<=a.length;i++){
  const row=[i];
  for(let j=1;j<=b.length;j++){
   const same=a[i-1]===b[j-1];
   row[j]=Math.min(previous[j]+1,row[j-1]+1,previous[j-1]+(same?0:1));
   if(i>1&&j>1&&a[i-1]===b[j-2]&&a[i-2]===b[j-1])row[j]=Math.min(row[j],before[j-2]+1);
  }
  before=previous;previous=row;
 }
 return previous[b.length]<=limit;
}
function matches(token:string,text:string):boolean {
 const own=words(text);
 if(own.join('').includes(token))return true;
 if(token.length>=2&&own.map(word=>word[0]).join('').startsWith(token))return true;
 const limit=token.length>=6?2:token.length>=4?1:0;
 return own.some(word=>(word.length>=4&&token.includes(word))||(limit>0&&within(token,word,limit)));
}

interface PageRow {title:string;text:string[]}
const pageRows=(page:SearchPageDto):PageRow[]=>page.sections.flatMap(section=>[
 ...section.items.map(card=>({title:card.title,text:[card.title,card.artists??'',card.album??'',card.subtitle??'']})),
 ...section.songs.map(song=>({title:song.title,text:[song.title,song.artists??'',song.album??'']})),
]);

/** True when the page has a declared top result and nothing on it resembles the query. */
export function isUnrelatedPage(page:SearchPageDto|null,query:string):boolean {
 // A corrected search already says which text the results belong to.
 if(!page||page.correction||!page.sections.some(section=>section.layout==='top'))return false;
 const tokens=words(query),rows=pageRows(page);
 if(!tokens.length||!rows.length)return false;
 if(rows.some(row=>row.text.some(text=>text&&tokens.some(token=>matches(token,text)))))return false;
 // «Shingeki no kyojin» answers in Japanese and «宇多田» in Latin letters: different alphabets can't be compared.
 const latin=latinOnly(query);
 const comparable=rows.filter(row=>latin?LATIN.test(row.title):OTHER.test(row.title)).length;
 return comparable*2>rows.length;
}

const plain=new WeakMap<SearchPageDto,SearchPageDto>();
const plainSection=(section:SearchSectionDto):SearchSectionDto=>section.layout==='top'
 ?{...section,layout:'list',title:'',primaryItemIndex:null,relatedItemIndices:[],actions:[]}:section;
/** The same rows without a top result: they are listed, not recommended. */
export function withoutTopResult(page:SearchPageDto):SearchPageDto {
 let result=plain.get(page);
 if(!result)plain.set(page,result={...page,sections:page.sections.map(plainSection)});
 return result;
}
