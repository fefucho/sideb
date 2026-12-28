<script lang="ts">
  import ExplicitBadge from './common/ExplicitBadge.svelte';
  import { contentRating, type ContentMetadata } from '$lib/contentRating';
  import FeaturedArtistLink from './FeaturedArtistLink.svelte';
  import { normalizeArtist, type Credit, type FeaturedTrack } from '$lib/featured/artists';
  import type { HomeArtistRunDto } from '$lib/types';
  import { language } from '$lib/i18n';
  import { providerText } from '$lib/i18n/presentation';
  import { titleMotion, type TitleMotionOptions } from '$lib/player/title-motion';

  interface Props {
    track?: FeaturedTrack;
    content?: ContentMetadata;
    artistRuns?: HomeArtistRunDto[] | null;
    artists?: string | null;
    artistId?: string | null;
    onOpenArtist?: (id: string) => void;
    album?: string | null;
    albumId?: string | null;
    onOpenAlbum?: (id: string) => void;
    wrap?: boolean;
    showContentRating?: boolean;
    /** Opt-in marquee for an overflowing artist • album line (shared `titleMotion` action; links stay interactive). */
    scroll?: boolean;
    /** Paused playback keeps the `scroll` line still. */
    playing?: boolean;
    /** Guests of a «(feat. …)» that did not fit in the title; the ones already credited are not repeated. */
    guests?: Credit[] | null;
  }

  let {
    track,
    content,
    artistRuns: suppliedRuns,
    artists = null,
    artistId = null,
    onOpenArtist,
    album = null,
    albumId = null,
    onOpenAlbum,
    wrap = false,
    showContentRating = true,
    scroll = false,
    playing = true,
    guests = null,
  }: Props = $props();

  const runs = $derived(
    suppliedRuns?.length
      ? suppliedRuns.filter((run) => {
          const text = run.text.trim();
          // InnerTube also supplies punctuation runs between linked artist names.
          return text && (run.id || !/^(?:[,&;/·•]+|and|y)$/i.test(text));
        })
      : artists?.trim()
        ? [{ text: artists.trim(), id: artistId }]
        : []
  );
  const extra = $derived.by(() => {
    const credited = normalizeArtist(runs.map(run => run.text).join(' '));
    return (guests ?? []).filter(guest => !credited.includes(normalizeArtist(guest.name)));
  });
  const albumText = $derived(album?.trim() ?? '');
  let interactionPaused = $state(false);
  /** «Made for » + «Nombre»: el proveedor parte una frase en fragmentos; sólo se separan con coma los nombres sueltos (BIB-10). */
  const separator = (index: number) => !runs[index - 1].id && /\s$/.test(runs[index - 1].text) ? '' : ', ';
  const label = (run: HomeArtistRunDto) => run.id ? run.text : providerText(run.text, $language);
  const fullText = $derived([runs.map((run, index) => (index ? separator(index) : '') + label(run)).join('') + (extra.length ? ` feat. ${extra.map(guest => guest.name).join(', ')}` : ''), albumText].filter(Boolean).join(' • '));
  function press(event: KeyboardEvent) {
    if (event.key !== 'Enter' && event.key !== ' ') return;
    event.preventDefault(); event.stopPropagation(); (event.currentTarget as HTMLElement).click();
  }
  function motion(node: HTMLElement, options: TitleMotionOptions) { return titleMotion(node, options); }
</script>

{#snippet creditParts()}
  {#each runs as run, index (`${run.text}:${run.id ?? ''}:${index}`)}{#if index > 0}<span class="artist-separator" aria-hidden="true">{separator(index)}</span>{/if}{#if track && onOpenArtist}<FeaturedArtistLink {track} name={run.text} id={run.id} {onOpenArtist} portal={scroll} onInteractionChange={scroll ? (value) => interactionPaused = value : undefined} />{:else if run.id && onOpenArtist}<span class="credit-link artist-name" role="link" tabindex="0" title={run.text} onclick={() => onOpenArtist?.(run.id!)} onkeydown={press}>{run.text}</span>{:else}<span class="artist-name">{label(run)}</span>{/if}{/each}{#if track}{#each extra as guest, index (guest.start)}<span class="artist-separator">{index ? ', ' : ' feat. '}</span><FeaturedArtistLink {track} name={guest.name} id={guest.id} titleStart={guest.start} provenance={guest.provenance} {onOpenArtist} portal={scroll} onInteractionChange={scroll ? (value) => interactionPaused = value : undefined} />{/each}{/if}{#if runs.length && albumText}<span class="album-separator" aria-hidden="true">•</span>{/if}{#if albumText}{#if albumId && onOpenAlbum}<span class="credit-link album-name" role="link" tabindex="0" title={albumText} onclick={() => onOpenAlbum?.(albumId!)} onkeydown={press}>{albumText}</span>{:else}<span class="album-name">{albumText}</span>{/if}{/if}
{/snippet}

{#if runs.length || albumText || (showContentRating && contentRating(content ?? track) !== 'unknown')}
  <span class="artist-credits" class:wrap class:scroll title={scroll ? undefined : fullText}>
    {#if showContentRating}<ExplicitBadge item={content ?? track} />{/if}
    {#if runs.length || albumText}
      {#if scroll}
        <span class="credit-viewport" use:motion={{ enabled: true, selector: '.credit-content', key: JSON.stringify([runs, extra, albumText]), paused: interactionPaused, playing }}><span class="credit-content">{@render creditParts()}</span></span>
      {:else}<span class="credit-content">{@render creditParts()}</span>{/if}
    {/if}
  </span>
{/if}

<style>
  /* Los créditos son una sola línea de texto con enlaces en línea: se corta una única vez, al final (GEN-07). */
  .artist-credits { display: inline-flex; min-width: 0; max-width: 100%; align-items: center; gap: 4px; overflow: hidden; color: inherit; font: inherit; line-height: inherit; white-space: nowrap; vertical-align: baseline; }
  .credit-content { display: block; flex: 0 1 auto; min-width: 0; max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .artist-credits.wrap { flex-wrap: wrap; overflow: visible; white-space: normal; }
  .artist-credits.wrap .credit-content { overflow: visible; white-space: normal; }
  .artist-separator { white-space: pre; }
  .artist-credits.wrap .artist-separator { white-space: pre-wrap; }
  .credit-link { color: inherit; cursor: pointer; pointer-events: auto; }
  /* Optional presentation tokens keep other callers unchanged. */
  .artist-name { font-weight: var(--credit-artist-weight, inherit); }
  .album-name { font-size: var(--credit-album-size, inherit); font-weight: var(--credit-album-weight, inherit); color: var(--credit-album-color, inherit); }
  .album-separator { margin-inline: 7px; font-size: var(--credit-separator-size, 1.05em); font-weight: var(--credit-separator-weight, 650); color: var(--credit-separator-color, currentColor); }
  /* Marquee mode: only the artist • album text moves; the rating badge stays put. Reduce Motion restores ellipsis. */
  .artist-credits.scroll { overflow:visible; }
  .credit-viewport { display:block; flex:0 1 auto; min-width:0; margin-left:-6px; padding-left:6px; overflow:clip; }
  .credit-viewport:global([data-title-overflow]) { -webkit-mask-image:linear-gradient(to right, transparent, #000 6px, #000 calc(100% - 16px), transparent); mask-image:linear-gradient(to right, transparent, #000 6px, #000 calc(100% - 16px), transparent); }
  .scroll .credit-content { width:max-content; max-width:none; overflow:visible; text-overflow:clip; }
  @media (prefers-reduced-motion: reduce) {
    .credit-viewport { overflow:hidden; }
    .scroll .credit-content { width:auto; max-width:100%; overflow:hidden; text-overflow:ellipsis; }
  }
  .credit-link:hover { color: #fff; }
  .credit-link:focus-visible { outline: 2px solid var(--sideb-highlight, #d06c70); outline-offset: 2px; border-radius: 2px; }
</style>
