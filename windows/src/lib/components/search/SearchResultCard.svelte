<script lang="ts">
  import type { BrowseCardDto } from '$lib/types';
  import MediaCard from '../common/MediaCard.svelte';
  interface Props {card:BrowseCardDto;size:'artist'|'album'|'playlist';onActivate:()=>void}
  let {card,size,onActivate}:Props=$props();
</script>
<div class="result-card"><MediaCard card={{...card,kind:size}} onOpen={onActivate}/></div>
<style>.result-card{width:var(--shelf-card-width);flex:none;}</style>
