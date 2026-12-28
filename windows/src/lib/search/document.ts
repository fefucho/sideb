import type {SearchPageDto, SearchSectionDto} from '../types';
import {hasVisibleTitle,projectSearchSection, type SearchSectionProjection, type SearchSectionRow} from './provider-rows';
import {CAROUSEL_HEIGHT, GRID_HEIGHT, LOADING_HEIGHT} from './categories';

export type SearchDocumentEntry =
 | {kind:'heading';key:string;section:SearchSectionDto;principal:boolean}
 | {kind:'principal';key:string;section:SearchSectionDto;projection:SearchSectionProjection}
 | {kind:'actions';key:string;section:SearchSectionDto}
 | {kind:'row';key:string;section:SearchSectionDto;row:SearchSectionRow}
 | {kind:'tiles';key:string;section:SearchSectionDto;rows:SearchSectionRow[];columns:number}
 | {kind:'grid';key:string;section:SearchSectionDto;rows:SearchSectionRow[]}
 | {kind:'loading';key:string;section:SearchSectionDto}
 | {kind:'carousel';key:string;section:SearchSectionDto;rows:SearchSectionRow[]};

/** The provider sometimes sends a row without a title; there is nothing to read or open in it (BUS-12). */
const named=(row:SearchSectionRow)=>hasVisibleTitle(row.song?.title??row.card?.title);

const documents=new WeakMap<SearchPageDto,SearchDocumentEntry[]>();
const sectionEntries=new WeakMap<SearchSectionDto,Map<number,SearchDocumentEntry[]>>();
/** Flatten once per provider page. Stable occurrence keys survive append and playback. */
export function projectSearchDocument(page:SearchPageDto|null):SearchDocumentEntry[] {
 if(!page)return [];
 const cached=documents.get(page);if(cached)return cached;
 const entries:SearchDocumentEntry[]=[];
 page.sections.forEach((section,sectionIndex)=>{
  let variants=sectionEntries.get(section);
  if(!variants){variants=new Map();sectionEntries.set(section,variants);}
  let block=variants.get(sectionIndex);
  if(!block){
   block=[];
   const prefix=`section:${sectionIndex}:${section.id}`;
   const projection=projectSearchSection(section);
   const remaining=projection.remaining.filter(named);
   const more=Boolean(section.moreParams||section.moreBrowseId||section.moreQuery);
   // The main result is announced like any other section (BUS-06); its name is the app's, not the provider's.
   if(projection.explicit||section.title.trim()||more)block.push({kind:'heading',key:`${prefix}:heading`,section,principal:projection.explicit});
   if(projection.explicit)block.push({kind:'principal',key:`${prefix}:principal`,section,projection});
   else if(section.actions.length)block.push({kind:'actions',key:`${prefix}:actions`,section});
   if(section.layout==='category-loading')block.push({kind:'loading',key:`${prefix}:loading`,section});
   else if(section.layout==='category-grid'&&remaining.length)block.push({kind:'grid',key:`${prefix}:grid`,section,rows:remaining});
   else if((section.layout==='carousel'||section.layout==='category-carousel')&&remaining.length)block.push({kind:'carousel',key:`${prefix}:carousel`,section,rows:remaining});
   else remaining.forEach(row=>block!.push({kind:'row',key:`${prefix}:${row.itemIndex==null?`song:${row.songIndex}`:`item:${row.itemIndex}`}`,section,row}));
   variants.set(sectionIndex,block);
  }
  entries.push(...block);
 });
 documents.set(page,entries);return entries;
}

/** From this content width a list of albums, artists or playlists becomes rows of covers (BUS-11). */
export const TILES_MIN_WIDTH=900;
const TILE_WIDTH=176,TILE_GAP=18;
export const tileColumns=(width:number)=>width>=TILES_MIN_WIDTH?Math.floor((width+TILE_GAP)/(TILE_WIDTH+TILE_GAP)):0;
const tileRows=new WeakMap<SearchDocumentEntry,Extract<SearchDocumentEntry,{kind:'tiles'}>>();
/** Groups consecutive collection rows into rows of `columns` covers. Each row stays one virtual entry, and an unchanged
 * row keeps its object, so appending results neither remounts nor measures the ones already there. */
export function arrangeSearchTiles(entries:SearchDocumentEntry[],columns:number):SearchDocumentEntry[] {
 if(!columns)return entries;
 const result:SearchDocumentEntry[]=[];
 for(let index=0;index<entries.length;){
  const first=entries[index];
  const rows:SearchSectionRow[]=[];
  for(let next=index;next<entries.length&&rows.length<columns;next++){
   const entry=entries[next];
   if(entry.kind!=='row'||entry.section!==first.section||entry.row.song||!['album','artist','playlist'].includes(entry.row.card?.kind??''))break;
   rows.push(entry.row);
  }
  if(!rows.length){result.push(first);index++;continue;}
  let tiles=tileRows.get(first);
  if(!tiles||tiles.columns!==columns||tiles.rows.length!==rows.length||tiles.rows.some((row,position)=>row!==rows[position])){
   tiles={kind:'tiles',key:`${first.key}:tiles`,section:first.section,rows,columns};
   tileRows.set(first,tiles);
  }
  result.push(tiles);index+=rows.length;
 }
 return result;
}

export function estimateSearchEntryHeight(entry:SearchDocumentEntry,width:number):number {
 switch(entry.kind){
  case 'heading':return 52;
  case 'actions':return 56;
  case 'row':return 58;
  case 'tiles':return (width-TILE_GAP*(entry.columns-1))/entry.columns+49+22;
  case 'carousel':return CAROUSEL_HEIGHT;
  case 'grid':return GRID_HEIGHT;
  case 'loading':return LOADING_HEIGHT;
  case 'principal':{
   const artist=entry.projection.primary?.card?.kind==='artist';
   const related=Math.min(3,entry.projection.related.length)*58+(entry.projection.related.length>3?40:0);
   return 16+Math.max(112,artist&&width>=960?related:0)+(artist&&width>=960?0:related?related+20:0)+16+16;
  }
 }
}

export function searchEntryCanFocus(entry:SearchDocumentEntry,primaryOnly=false):boolean {
 if(primaryOnly&&(entry.kind==='heading'||entry.kind==='actions'))return false;
 if(entry.kind==='loading')return false;
 if(entry.kind==='heading')return Boolean(entry.section.moreParams||entry.section.moreBrowseId||entry.section.moreQuery);
 if(entry.kind==='actions')return entry.section.actions.length>0;
 return true;
}
