<script lang="ts">
  import { t } from '$lib/i18n';
  import { onMount, untrack } from 'svelte';
  import type { HomeItemDto } from '$lib/types';
  import { mosaicGrid, mosaicLayout, mosaicSeed, MOSAIC_GAP as GAP } from '$lib/home/mosaic';
  import HorizontalNavigation from '../common/HorizontalNavigation.svelte';
  import MediaCard from '../common/MediaCard.svelte';
  import SectionHeading from '../common/SectionHeading.svelte';
  import { createRail } from '$lib/horizontal/rail';
  import { interfaceZoom } from '$lib/appearance/zoom';
  const MARGIN = 2, rail = createRail();
  interface Props {
    songs: HomeItemDto[]; active?: boolean; session: string; offset?: number; onScroll?: (offset: number) => void;
    onPlaySong?: (item: HomeItemDto) => void; onOpenArtist?: (id: string) => void; onOpenAlbum?: (id: string) => void;
  }
  let { songs, active = true, session, offset = 0, onScroll, onPlaySong, onOpenArtist, onOpenAlbum }: Props = $props();
  let track = $state<HTMLDivElement>();
  let width = $state(1000), left = $state(0), mounted = $state(false);
  // Filas y lado de celda según el alto de la ventana: la primera pantalla termina arriba de la barra.
  let rows = $state<2 | 3>(3), cell = $state(144);
  const stride = $derived(cell + GAP), height = $derived(rows * stride - GAP);
  function fit() { if (!track) return; const next = mosaicGrid(window.innerHeight / interfaceZoom(), Number.parseFloat(getComputedStyle(track).getPropertyValue('--titlebar-height')) || 32); rows = next.rows; cell = next.cell; }
  // La disposición sólo depende de la lista de IDs: la misma lista dibuja siempre lo mismo.
  const key = $derived(songs.map(song => song.id).join('\u001f'));
  const layout = $derived.by(() => { key; const ids = untrack(() => songs.map(song => song.id)); return mosaicLayout(ids.length, mosaicSeed(ids), rows); });
  const start = $derived(Math.max(0, Math.floor(left / stride) - MARGIN)), end = $derived(Math.ceil((left + width) / stride) + MARGIN);
  const visible = $derived(layout.cells.filter(item => item.column + item.columns > start && item.column < end));
  function sync() { if (!track || !active) return; width = track.clientWidth; left = track.scrollLeft; onScroll?.(left); }
  $effect(() => { if (active) { const frame = requestAnimationFrame(sync); return () => cancelAnimationFrame(frame); } });
  onMount(() => { fit(); track!.scrollLeft = offset; lastOffset = offset; lastKey = key; mounted = true; });
  $effect(() => { if (!mounted || !active) return; fit(); sync(); const observer = new ResizeObserver(() => { fit(); sync(); }); observer.observe(track!); window.addEventListener('resize', fit); return () => { observer.disconnect(); window.removeEventListener('resize', fit); }; });
  // El padre manda la posición; una lista nueva sin posición nueva vuelve al inicio.
  let lastOffset = 0, lastKey = '';
  $effect(() => {
    const nextKey = key, wanted = offset;
    untrack(() => {
      if (!mounted || !track) return;
      const target = nextKey !== lastKey && wanted === lastOffset ? 0 : wanted;
      lastKey = nextKey; lastOffset = wanted;
      if (Math.abs(track.scrollLeft - target) > 1) { track.scrollLeft = target; sync(); }
    });
  });
</script>
<section class="mosaic" aria-label={$t('provider.heading.speed-dial')}>
  <SectionHeading title={$t('provider.heading.speed-dial')} {rail} />
  <div class="rail">
    <HorizontalNavigation {active} {rail} label={$t('provider.heading.speed-dial')} {stride} revision={`${key}|${rows}|${cell}`} center={`${height / 2 + 8}px`}>
      <!-- Keyboard scrolling is available independently of individual cards. -->
      <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
      <div class="track" data-horizontal-scroll bind:this={track} onscroll={sync} style:height={`${height + 40}px`} role="region" aria-label={$t('provider.heading.speed-dial')} tabindex="0">
        <div class="space" style={`width:${Math.max(0, layout.columns * stride - GAP)}px;height:${height}px`}>
          {#each visible as place (songs[place.index].id)}{@const item = songs[place.index]}
            <div class="cell" style={`left:${place.column * stride}px;top:${place.row * stride}px;width:${place.columns * stride - GAP}px;height:${place.rows * stride - GAP}px`}>
              <MediaCard card={item} layout="mosaic" size={place.size} coverSession={session} onPlay={() => onPlaySong?.(item)} {onOpenArtist} {onOpenAlbum} />
            </div>
          {/each}
        </div>
      </div>
    </HorizontalNavigation>
  </div>
</section>
<style>
  .mosaic { --section-heading-inset:var(--page-gutter); width:100%; padding:0 0 32px; }
  /* Margen negativo: el padding vertical da sitio a la elevación y las sombras sin cambiar la separación visual. */
  .rail { display:flow-root; margin:-8px 0 -32px; }
  .track { box-sizing:border-box; width:100%; padding:8px var(--featured-trailing,var(--page-gutter)) 32px var(--page-gutter); overflow-x:auto; overflow-y:hidden; scrollbar-width:none; }
  .track::-webkit-scrollbar { display:none; width:0; height:0; }
  .track:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:-2px; }
  .space { position:relative; }
  .cell { position:absolute; }
</style>
