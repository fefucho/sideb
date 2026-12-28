<script lang="ts">
 import {t} from '$lib/i18n';
 import type {BrowseCardDto,SearchSuggestionEntryDto,SongDto} from '$lib/types';
 import type {SearchPreviewData} from '$lib/search/provider-preview';
 import {suggestionAllowed} from '$lib/search/suggestions';
 import {searchPreferences} from '$lib/search/searchPreferences';
 import {categoryTitleKey} from '$lib/search/categories';
 import {isLocalEntry,localKeyOf,quickPresentation} from '$lib/search/quickPresentation';
 import SearchRow from './SearchRow.svelte';
 import MenuIcon from '../menu/MenuIcon.svelte';
 import SidebarIcon from '../sidebar/SidebarIcon.svelte';
 interface Props {preview:SearchPreviewData;variant?:'spotlight'|'dropdown';onSelectCard:(card:BrowseCardDto)=>void;onPlaySong:(song:SongDto)=>void;onQuery?:(query:string)=>void;onRemoveSuggestion?:(token:string)=>void;
  /** Recents kept by Side B (opened artists/albums/playlists and played songs), already shaped as suggestion entries. */
  local?:SearchSuggestionEntryDto[];canUndoRecents?:boolean;onRemoveLocal?:(key:string)=>void;onClearRecents?:()=>void;onUndoRecents?:()=>void}
 let {preview,onSelectCard,onPlaySong,onQuery,onRemoveSuggestion,local=[],canUndoRecents=false,onRemoveLocal,onClearRecents,onUndoRecents}:Props=$props();
 const text=$derived(preview.query.trim());
 const settled=$derived(preview.associatedQuery===text);
 // The provider's entries only count once they belong to what is typed; local recents are shown at once.
 const remote=$derived(settled?(preview.entries??[]).filter(entry=>suggestionAllowed(entry,$searchPreferences)):[]);
 const presentation=$derived(quickPresentation({draft:preview.query,local:$searchPreferences?local:local.filter(entry=>suggestionAllowed(entry,false)),remote,
  page:preview.pageQuery===text?preview.page??null:null,showVideos:$searchPreferences,
  titles:{recents:$t('search.quick.recents'),queries:$t('search.quick.queries'),top:$t('search.quick.top'),category:category=>$t(categoryTitleKey[category])}}));
 function open(kind:string,id:string){onSelectCard({kind,id,title:'',subtitle:null,thumbnail:null,duration:null});}
 function queryText(entry:SearchSuggestionEntryDto){return entry.query??entry.runs.map(run=>run.text).join('');}
 function remove(entry:SearchSuggestionEntryDto){const key=localKeyOf(entry);if(key!==null)onRemoveLocal?.(key);else if(entry.feedbackToken)onRemoveSuggestion?.(entry.feedbackToken);}
 const removable=(entry:SearchSuggestionEntryDto)=>(isLocalEntry(entry)&&Boolean(onRemoveLocal))||(Boolean(entry.feedbackToken)&&Boolean(onRemoveSuggestion));
</script>
{#if preview.isLoading&&!presentation.entries.length}<div class="state" role="status">{$t('search.loading.quick')}</div>{/if}
{#if preview.error}<div class="state" role="status">{preview.error}</div>{/if}
<div class="quick">
{#each presentation.sections as section (section.id)}
 <section class="group" class:top={section.style==='top'} aria-label={section.title??undefined}>
  {#if section.title}<header><h4>{section.title}</h4>{#if section.style==='recents'}{#if canUndoRecents}<button type="button" class="action" onclick={()=>onUndoRecents?.()}>{$t('common.undo')}</button>{:else if local.length}<button type="button" class="action" title={$t('search.recents.clear')} onclick={()=>onClearRecents?.()}>{$t('search.quick.clear')}</button>{/if}{/if}</header>{/if}
  {#each section.entries as entry,index (`${entry.id}:${index}`)}
   {@const removeLabel=$t(isLocalEntry(entry)?'search.recents.remove':'search.provider.remove_history')}
   {@const onRemove=removable(entry)?()=>remove(entry):undefined}
   {#if entry.song||entry.card}<SearchRow density={section.style==='top'?'top':'quick'} videoBadge={section.title!==$t(categoryTitleKey.videos)} song={entry.song} card={entry.card} onPlay={onPlaySong} onOpen={onSelectCard} onOpenArtist={id=>open('artist',id)} onOpenAlbum={id=>open('album',id)} {onRemove} {removeLabel}/>
   {:else}<div class="query"><button type="button" class="query-suggestion" data-search-primary onclick={()=>onQuery?.(queryText(entry))}><span class="query-icon">{#if entry.kind==='history'||section.style==='recents'}<MenuIcon name="clock"/>{:else}<SidebarIcon name="search"/>{/if}</span><span class="query-text">{#if entry.runs.length}{#each entry.runs as run}{#if run.bold}<strong>{run.text}</strong>{:else}{run.text}{/if}{/each}{:else}{entry.query}{/if}</span></button>
    {#if onRemove}<button type="button" class="remove" aria-label={removeLabel} title={removeLabel} onclick={onRemove}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="m7 7 10 10M17 7 7 17"/></svg></button>{/if}</div>{/if}
  {/each}
 </section>
{/each}
</div>
{#if !preview.isLoading&&!preview.error&&settled&&text&&!presentation.entries.length}<div class="state">{$t('search.empty.quick')}</div>{/if}
<style>
 .quick{display:flex;flex-direction:column;gap:10px}
 .group{display:flex;flex-direction:column}
 .group header{display:flex;align-items:center;justify-content:space-between;min-height:28px;padding-inline:8px}
 .group h4{margin:0;color:#b6b6bf;font-size:11px;font-weight:600;letter-spacing:.05em;text-transform:uppercase}
 .action{min-height:24px;margin-inline-end:-6px;padding:2px 6px;border:0;border-radius:6px;background:transparent;color:var(--sideb-highlight);font:inherit;font-size:12px;font-weight:600;cursor:pointer}
 .action:hover{background:#ffffff14}
 .action:focus-visible,.remove:focus-visible{outline:2px solid var(--sideb-highlight);outline-offset:-2px}
 /* Text searches use the same columns as the media rows: 32 px icon, 10 px gap (BUS-07). */
 .query{position:relative;border-radius:8px}
 .query:hover{background:#ffffff0d}
 .query:has(.query-suggestion:focus-visible){background:#ffffff1f;outline:2px solid transparent}
 .query-suggestion{display:flex;align-items:center;gap:10px;box-sizing:border-box;width:100%;height:40px;padding:0 8px;border:0;border-radius:8px;outline:none;color:inherit;background:transparent;text-align:left;font:inherit;font-size:14px;cursor:pointer}
 .query:has(.remove) .query-suggestion{padding-right:46px}
 .query-icon{display:grid;place-items:center;flex:none;width:32px;color:#aaa}.query-icon :global(svg){width:16px;height:16px}
 .query-text{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
 .remove{position:absolute;right:8px;top:6px;display:grid;place-items:center;width:28px;height:28px;padding:0;border:0;border-radius:6px;background:transparent;color:#d4d4da;cursor:pointer;opacity:0}
 .remove svg{width:14px;height:14px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round}
 .query:hover .remove,.query:focus-within .remove{opacity:1}
 .remove:hover{background:#ffffff1f;color:#fff}
 .state{padding:18px 8px;color:#bbb;font-size:13px}
 @media(hover:none){.remove{opacity:1}}
</style>
