<script lang="ts" module>
  /** Kept while the app is open, so going back from an album finds the page as it was left. */
  let rememberedOrder: ReleaseOrder = 'newest';
</script>
<script lang="ts">
  import { onMount } from 'svelte';
  import { t, language, resolveMessage } from '$lib/i18n';
  import { providerHeading } from '$lib/i18n/presentation';
  import { orderReleases, releaseColumns, releaseKind, releaseRows, releaseYear, RELEASE_GAP, type ReleaseCell, type ReleaseOrder } from '$lib/detail/releases';
  import ControlButton from '../common/ControlButton.svelte';
  import ControlSegments from '../common/ControlSegments.svelte';
  import MediaCard from '../common/MediaCard.svelte';
  import PageHeader from '../common/PageHeader.svelte';
  import VirtualStack from '../common/VirtualStack.svelte';
  import type { BrowseCardDto } from '$lib/types';

  interface Props {
    title: string;
    /** Only when the page was opened from an artist: heads the title and enables the year order (ART-04). */
    artist?: { id: string; name: string } | null;
    items: BrowseCardDto[];
    isLoading: boolean;
    error: string | null;
    onRetry: () => void;
    onOpenAlbum: (id: string) => void;
    onOpenArtist: (id: string) => void;
    onOpenPlaylist?: (id: string) => void;
    onPlaySong?: (item: BrowseCardDto) => void;
  }
  let { title, artist = null, items, isLoading, error, onRetry, onOpenAlbum, onOpenArtist, onPlaySong, onOpenPlaylist }: Props = $props();

  let order = $state<ReleaseOrder>(rememberedOrder);
  let host = $state<HTMLDivElement>();
  let width = $state(1000);
  const heading = $derived(providerHeading(title, $language));
  /** Years only mean something for one artist's releases, and when the provider actually sends them. */
  const dated = $derived(Boolean(artist) && items.length > 1 && items.filter(item => releaseYear(item)).length * 2 >= items.length);
  const byYear = $derived(dated && order !== 'name');
  const grid = $derived(releaseColumns(width));
  const mixed = $derived(new Set(items.map(releaseKind).filter(Boolean)).size > 1);
  const releases = $derived(dated ? orderReleases(items, order) : items.map(card => ({ card, year: null })));
  const rows = $derived(releaseRows(releases, grid.columns, byYear).map((cells, index) => ({ cells, index })));
  const labelHeight = $derived(byYear ? 44 : 0);
  /** Cover, two title lines, the line below and the air before the next row. */
  const rowHeight = $derived(Math.ceil(grid.cell) + labelHeight + 72 + 22);
  const orders: { id: ReleaseOrder; label: string }[] = $derived([{ id: 'newest', label: $t('windows.releases.newest') }, { id: 'oldest', label: $t('windows.releases.oldest') }, { id: 'name', label: $t('windows.releases.name') }]);

  onMount(() => {
    const measure = () => { if (host?.clientWidth) width = host.clientWidth; };
    const observer = new ResizeObserver(measure);
    if (host) observer.observe(host);
    measure();
    return () => observer.disconnect();
  });
  function sort(value: ReleaseOrder) { order = rememberedOrder = value; }
  /** Under its year only the kind is worth repeating, and only in lists that mix them. */
  function shown(cell: ReleaseCell): BrowseCardDto {
    if (!dated) return cell.card;
    const kind = mixed ? releaseKind(cell.card) : '';
    return { ...cell.card, subtitle: (byYear ? [kind] : [kind, cell.year]).filter(Boolean).join(' • ') || null };
  }
  /** The line of a year reaches the last cover of that year in the row. */
  const joined = (cells: ReleaseCell[], index: number) => Boolean(cells[index + 1]) && cells[index + 1].year === cells[index].year;
  function activate(item: BrowseCardDto) {
    if (item.kind === 'album') onOpenAlbum(item.id);
    else if (item.kind === 'artist') onOpenArtist(item.id);
    else if (['song', 'video'].includes(item.kind)) onPlaySong?.(item);
    else if (item.kind === 'playlist' || item.kind === 'mix') onOpenPlaylist?.(item.id);
  }
</script>

<svelte:head><title>{artist ? `${artist.name}: ${heading}` : heading} · Side B</title></svelte:head>

<main class="catalog-page" class:of-artist={artist}>
  {#if artist}<div class="owner"><button type="button" title={$t('windows.releases.artist', [artist.name])} onclick={() => onOpenArtist(artist.id)}>{artist.name}</button></div>{/if}
  <PageHeader title={heading}>
    {#snippet actions()}{#if dated}<ControlSegments id="release-order" label={$t('windows.releases.order')} appearance="toolbar" options={orders} value={order} onChange={sort} />{/if}{/snippet}
  </PageHeader>
  <div class="content"><div bind:this={host}>
    {#if items.length}
      <VirtualStack items={rows} height={() => rowHeight} key={row => String(row.index)}>
        {#snippet children(row)}
          <div class="row" class:dated={byYear} style:grid-template-columns={`repeat(${grid.columns}, minmax(0, 1fr))`} style:column-gap={`${RELEASE_GAP}px`}>
            {#each row.cells as cell, index (`${cell.card.kind}:${cell.card.id}:${index}`)}
              <div class="cell">
                {#if byYear}<div class="year" class:joined={joined(row.cells, index)}>
                  {#if cell.label}<h2>{cell.year ?? $t('windows.releases.noYear')}</h2>{:else if cell.again}<span aria-hidden="true">{cell.year ?? $t('windows.releases.noYear')}</span>{/if}
                </div>{/if}
                <MediaCard card={shown(cell)} onOpen={() => activate(cell.card)} onPlay={() => onPlaySong?.(cell.card)} {onOpenArtist} {onOpenAlbum} />
              </div>
            {/each}
          </div>
        {/snippet}
      </VirtualStack>
    {/if}
    {#if isLoading}
      <div class="state" class:more={items.length > 0} role="status"><span class="spinner" aria-hidden="true"></span><p>{$t('windows.ui.loadingCatalog')}</p></div>
    {:else if error}
      <div class="state" class:more={items.length > 0} role="alert"><h2>{$t('detail.artistCatalog.loadFailed')}</h2><p>{resolveMessage(error, $language)}</p><ControlButton emphasis="prominent" onclick={onRetry}>{$t('sidebar.retry')}</ControlButton></div>
    {:else if !items.length}
      <div class="state"><h2>{$t('detail.artistCatalog.empty')}</h2></div>
    {/if}
  </div></div>
</main>

<style>
  .catalog-page { min-height:100%; padding-bottom:120px; color:#f5f5f6; }
  .owner { padding:22px var(--page-gutter) 0; }
  .owner button { max-width:100%; padding:0; border:0; border-radius:4px; overflow:hidden; color:#c3c3cb; background:none; font:inherit; font-size:15px; line-height:20px; font-weight:600; text-overflow:ellipsis; white-space:nowrap; cursor:pointer; }
  .owner button:hover { color:#fff; text-decoration:underline; } .owner button:focus-visible { outline:2px solid var(--sideb-highlight); outline-offset:3px; }
  .of-artist { --page-header-top:0px; }
  .content { padding-inline:var(--page-gutter); }
  .row { display:grid; align-items:start; } .cell { min-width:0; }
  /* Years follow one another on the same row, each with its line over its own covers. */
  .year { position:relative; display:flex; align-items:center; box-sizing:border-box; height:44px; padding-bottom:6px; }
  .year::after { content:''; flex:1; height:1px; background:rgb(255 255 255 / 14%); }
  .year.joined::after { margin-inline-end:-18px; }
  .year h2, .year span { flex:none; margin:0; padding-inline-end:12px; font-size:20px; line-height:26px; font-weight:700; font-variant-numeric:tabular-nums; }
  .year span { color:#8f8f98; font-weight:600; }
  .state { display:flex; min-height:240px; flex-direction:column; align-items:center; justify-content:center; gap:12px; color:#b6b6be; text-align:center; } .state.more { min-height:90px; }
  .state h2 { margin:0; color:#f1f1f3; font-size:18px; } .state p { max-width:640px; margin:0; font-size:13px; }
  .spinner { width:20px; height:20px; border:2px solid rgb(255 255 255 / 22%); border-top-color:var(--sideb-highlight); border-radius:50%; animation:spin .8s linear infinite; }
  @keyframes spin { to { transform:rotate(360deg); } }
  @media (prefers-reduced-motion:reduce) { .spinner { animation:none; } }
</style>
