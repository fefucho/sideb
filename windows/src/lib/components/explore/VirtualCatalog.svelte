<script lang="ts">
  import {onMount,type Snippet} from 'svelte';
  import type {BrowseCardDto} from '$lib/types';
  import type {RailControls} from '$lib/horizontal/rail';
  import {SHELF_GAP,shelfCards} from '$lib/horizontal/shelf';
  import {titleWidth} from '$lib/horizontal/titleWidth';
  import HorizontalNavigation from '../common/HorizontalNavigation.svelte';
  import Hydrated from '../common/Hydrated.svelte';
  import {t} from '$lib/i18n';
  interface Props {items:BrowseCardDto[];children:Snippet<[BrowseCardDto]>;horizontal?:boolean;active?:boolean;scrollSelector?:string;rowExtra?:number;bleed?:string;rail?:RailControls;label?:string}
  let {items,children,horizontal=false,active=true,scrollSelector='.explore-scroll',rowExtra=78,bleed,rail,label}:Props=$props();
  let host:HTMLDivElement; let width=$state(800);let inner=$state(800);let top=$state(0);let viewport=$state(600);let left=$state(0); let measure=()=>{};
  const gap=SHELF_GAP; const columns=$derived(Math.max(1,Math.floor((width+gap)/178)));
  // A shelf shows whole cards that end at the page margin; a grid spreads them over the row.
  const cellWidth=$derived(horizontal?shelfCards(inner).cardWidth:(width-gap*(columns-1))/columns);
  const stride=$derived(cellWidth+gap);
  const rowHeight=$derived(cellWidth+rowExtra);
  const count=$derived(horizontal?items.length:Math.ceil(items.length/columns));
  const start=$derived(horizontal?Math.max(0,Math.floor(left/stride)-1):Math.max(0,Math.floor(top/rowHeight)-1));
  const end=$derived(Math.min(count,horizontal?Math.ceil((left+width)/stride)+1:Math.ceil((top+viewport)/rowHeight)+1));
  const visible=$derived(items.slice(horizontal?start:start*columns,horizontal?end:end*columns));
  /** Cover, title and one line of credits; the second title line is reserved only when some title needs it. */
  const shelfHeight=$derived(cellWidth+49+(horizontal&&items.some(item=>titleWidth(item.title)>cellWidth-1)?19:0));
  $effect(()=>{items;horizontal;active;if(active){const frame=requestAnimationFrame(()=>measure());return()=>cancelAnimationFrame(frame);}});
  let mounted=$state(false);
  onMount(()=>{mounted=true;});
  $effect(()=>{
    if(!mounted||!active)return;
    // bind:this is cleared before every teardown path has finished. Keep the
    // subscribed node, so removal/aborted mounts cannot leave a resize listener.
    const element=host,root=element.closest<HTMLElement>(scrollSelector);
    const sync=()=>{if(!active||!element.isConnected)return;const rect=element.getBoundingClientRect();const boundary=root?.getBoundingClientRect();width=element.clientWidth||800;
      if(horizontal){const style=getComputedStyle(element);inner=Math.max(0,width-(parseFloat(style.paddingLeft)||0)-(parseFloat(style.paddingRight)||0));}
      top=Math.max(0,(boundary?.top??0)-rect.top);viewport=root?.clientHeight??window.innerHeight;left=element.scrollLeft;};
    measure=sync;sync();root?.addEventListener('scroll',sync,{passive:true});element.addEventListener('scroll',sync,{passive:true});window.addEventListener('resize',sync);
    const observer=new ResizeObserver(sync);observer.observe(element);if(root)observer.observe(root);
    return()=>{measure=()=>{};observer.disconnect();root?.removeEventListener('scroll',sync);element.removeEventListener('scroll',sync);window.removeEventListener('resize',sync);};
  });
</script>
<HorizontalNavigation enabled={horizontal} {active} {bleed} {rail} label={label??$t('explore.section.new_albums_singles')} {stride} center={`${cellWidth/2}px`}>
<div class="viewport" data-horizontal-scroll={horizontal?true:undefined} class:horizontal class:suspended={!active} bind:this={host} inert={!active}>
  <div class="canvas" style:height={`${horizontal?shelfHeight:count*rowHeight}px`} style:width={horizontal?`${Math.max(0,count*stride-gap)}px`:'100%'}>
    {#each visible as item,index (`${item.kind}:${item.id}`)}
      {@const ordinal=(horizontal?start:start*columns)+index}
      <div class="cell" style:width={`${cellWidth}px`} style:left={`${horizontal?ordinal*stride:(ordinal%columns)*(cellWidth+gap)}px`} style:top={`${horizontal?0:Math.floor(ordinal/columns)*rowHeight}px`}>
        <Hydrated>{@render children(item)}</Hydrated>
      </div>
    {/each}
  </div>
</div>
</HorizontalNavigation>
<style>.viewport{width:100%;min-width:0;}.horizontal{overflow-x:auto;overflow-y:hidden;overscroll-behavior-x:contain;padding-block:4px;margin-block:-4px;}.canvas{position:relative;}.cell{position:absolute;}.suspended :global(*){animation-play-state:paused!important;}</style>
