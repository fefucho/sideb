<script lang="ts">
 import {t} from '$lib/i18n';
 import type {SearchSectionDto,SongDto,BrowseCardDto,AlbumCardDto} from '$lib/types';
 import type {SearchSectionRow} from '$lib/search/provider-rows';
 import ControlButton from '$lib/components/common/ControlButton.svelte';
 import SearchRow from './SearchRow.svelte';
 import SearchResultCard from './SearchResultCard.svelte';
 interface Props {rows:SearchSectionRow[];section:SearchSectionDto;currentTrackId:string|null;isPlaying:boolean;onPlaySong:(song:SongDto)=>void;onOpenArtist?:(id:string)=>void;onOpenAlbum:(album:AlbumCardDto)=>void;onOpenPlaylist?:(id:string)=>void;openCard:(card:BrowseCardDto)=>void;openAlbumForSong:(song:SongDto,id:string)=>void;expanded?:boolean;onExpandedChange?:(value:boolean)=>void}
 let {rows,section,currentTrackId,isPlaying,onPlaySong,onOpenArtist,onOpenAlbum,onOpenPlaylist,openCard,openAlbumForSong,expanded=$bindable(false),onExpandedChange}:Props=$props();
 const visible=$derived(expanded?rows:rows.slice(0,3));
 function activate(card:BrowseCardDto){if(card.kind==='artist')onOpenArtist?.(card.id);else if(card.kind==='album')onOpenAlbum({id:card.id,title:card.title,subtitle:card.subtitle,thumbnail:card.thumbnail});else if(card.kind==='playlist')onOpenPlaylist?.(card.id);else openCard(card);}
</script>
{#if rows.length}<aside class="related" aria-label={$t('search.provider.related')}>
 <h3>{$t('search.provider.related')}</h3>
 <div class="related-list">
 {#each visible as row,index (`${row.itemIndex??'song'}:${index}`)}
  {#if row.song}{@const song=row.song}<SearchRow {song} {currentTrackId} {isPlaying} onPlay={onPlaySong} {onOpenArtist} onOpenAlbum={id=>openAlbumForSong(song,id)}/>
  {:else if row.card}{@const card=row.card}{#if section.layout==='carousel'}<SearchResultCard {card} size={card.kind==='artist'?'artist':card.kind==='playlist'?'playlist':'album'} onActivate={()=>activate(card)}/>{:else}<SearchRow {card} onOpen={()=>activate(card)} {onOpenArtist}/>{/if}{/if}
 {/each}
 </div>
 {#if rows.length>3}<ControlButton emphasis="quiet" size="utility" type="button" onclick={()=>{expanded=!expanded;onExpandedChange?.(expanded);}}>{$t(expanded?'search.provider.hide_related':'search.provider.show_related',[rows.length])}</ControlButton>{/if}
</aside>{/if}
<style>
 .related{min-width:0;display:flex;flex-direction:column;align-items:flex-start;gap:4px}.related h3{margin:0;color:#b6b6bf;font-size:13px;line-height:18px;font-weight:600}
 /* The rows' hover surface has its own padding; the covers stay under the title. */
 .related-list{display:flex;box-sizing:border-box;width:calc(100% + 20px);min-width:0;flex-direction:column;margin-inline:-10px}
</style>
