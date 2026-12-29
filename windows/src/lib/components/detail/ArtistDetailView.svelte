<script lang="ts">
  import VirtualStack from '../common/VirtualStack.svelte';
  import ArtistShelf from './ArtistShelf.svelte';
  import { artistShelves, artistShelfKey, artistShelfHeight } from '$lib/detail/artistShelf';
  import ControlButton from '$lib/components/common/ControlButton.svelte';
  import MenuIcon from '$lib/components/menu/MenuIcon.svelte';

  import { t , language, resolveMessage } from '$lib/i18n';
  import MoreIcon from '$lib/components/common/MoreIcon.svelte';
  import TrackTable from "./TrackTable.svelte";
  import type { ArtistDetailDto, BrowseCardDto } from "$lib/types";
  import ClampedText from './ClampedText.svelte';
  import SectionHeading from '../common/SectionHeading.svelte';
  import { providerText } from '$lib/i18n/presentation';
  import { createMenuHandlers } from "$lib/menu/hooks";

  interface Props {
    artist: ArtistDetailDto | null;
    isLoading: boolean;
    error: string | null;
    currentTrackId: string | null;
    isPlaying: boolean;
    loggedIn: boolean;
    onRetry: () => void;
    onPlay: (index: number, shuffle?: boolean) => void;
    onStartRadio: () => Promise<void>;
    onToggleSubscription: () => Promise<void>;
    onOpenAlbum: (id: string) => void;
    onOpenPlaylist?: (id: string) => void;
    onPlaySong?: (item: BrowseCardDto) => void;
    onOpenArtist: (id: string) => void;
    onOpenCatalog: (id: string, params: string | null, title: string, artist: { id: string; name: string }) => void;
    /** The page draws the full biography in a dialog above everything (PLA-03). */
    onOpenDescription?: (title: string, description: string) => void;
  }

  let {
    artist,
    isLoading,
    error,
    currentTrackId,
    isPlaying,
    loggedIn,
    onRetry,
    onPlay,
    onStartRadio,
    onToggleSubscription,
    onOpenAlbum, onOpenPlaylist, onPlaySong,
    onOpenArtist,
    onOpenCatalog, onOpenDescription,
  }: Props = $props();

  let radioPending = $state(false);
  let subscriptionPending = $state(false);
  let actionError = $state<string | null>(null);
  let avatarFailed = $state(false);
  const createMenu = createMenuHandlers();

  const visibleTopSongs = $derived(artist?.topSongs.slice(0, 5) ?? []);
  // Only the shelves near the viewport are mounted (VirtualStack); each one windows its own cards.
  // Horizontal offsets survive shelf recycling and reset when the section list changes.
  const shelves = $derived(artistShelves(artist?.sections ?? [], (artist as any)?.id ?? artist?.channelId).map((section, index) => ({ section, key: artistShelfKey(section, index) })));
  const shelfSignature = $derived(shelves.map(shelf => shelf.key).join('\u0000'));
  const shelfOffsets = new Map<string, number>();
  let offsetSignature = '';
  $effect.pre(() => { if (shelfSignature !== offsetSignature) { offsetSignature = shelfSignature; shelfOffsets.clear(); } });

  async function startRadio() {
    if (!artist?.radioPlaylistId || radioPending) return;
    actionError = null;
    radioPending = true;
    try {
      await onStartRadio();
    } catch (cause) {
      actionError = errorMessage(cause, $t('windows.ui.couldnTStartTheMix'));
    } finally {
      radioPending = false;
    }
  }

  async function toggleSubscription() {
    if (!loggedIn || !artist || subscriptionPending) return;
    actionError = null;
    subscriptionPending = true;
    try {
      await onToggleSubscription();
    } catch (cause) {
      actionError = errorMessage(cause, $t('windows.ui.couldnTUpdateTheSubscription'));
    } finally {
      subscriptionPending = false;
    }
  }

  function errorMessage(cause: unknown, fallback: string): string {
    return cause instanceof Error && cause.message ? cause.message : fallback;
  }



  function openCard(card: BrowseCardDto) {
    if (card.kind === "album") onOpenAlbum(card.id);
    if (card.kind === "artist") onOpenArtist(card.id);
    if (card.kind === "playlist" || card.kind === "mix") onOpenPlaylist?.(card.id);
    if (["song", "video"].includes(card.kind)) onPlaySong?.(card);
  }
</script>

<svelte:head>
  <title>{artist?.name ?? $t('menu.sort_artist')} · Side B</title>
</svelte:head>

<div class="artist-page">
  {#if isLoading}
    <div class="artist-content" aria-busy="true" aria-label={$t('windows.ui.loadingArtist')}>
      <div class="skeleton-header">
        <div class="skeleton-avatar"></div>
        <div class="skeleton-lines"><span></span><span></span><span></span></div>
      </div>
      <div class="loading"><span class="spinner"></span><span>{$t('windows.ui.loadingArtist')}</span></div>
    </div>
  {:else if error}
    <div class="state-card" role="alert">
      <span class="state-icon">⚠</span>
      <h2>{$t('detail.artist.loadFailed')}</h2>
      <p>{resolveMessage(error, $language)}</p>
      <ControlButton emphasis="prominent" type="button" onclick={onRetry}>{$t('sidebar.retry')}</ControlButton>
    </div>
  {:else if artist}
    {@const artistCard = { kind: 'artist', id: artist.channelId, title: artist.name, subtitle: artist.subscribers, thumbnail: artist.thumbnail, duration: null }}
    {@const artistMenu = createMenu(() => ({ kind: 'artist', card: artistCard, detail: artist }), { view: 'artist_detail', currentId: artist.channelId })}
    <div class="artist-content">
      <header class="artist-header" role="group" oncontextmenu={artistMenu.onContextMenu}>
        {#if artist.thumbnail && !avatarFailed}
          <img class="avatar" src={artist.thumbnail} alt="" onerror={() => avatarFailed = true} />
        {:else}
          <div class="avatar avatar-fallback" aria-hidden="true">♬</div>
        {/if}

        <div class="artist-info">
          <div class="eyebrow">{$t('detail.kind.artist')}</div>
          <h1>{artist.name}</h1>
          {#if artist.subscribers || artist.monthlyListeners}
            <div class="stats">
              {#if artist.subscribers}<span>{providerText(artist.subscribers, $language)}</span>{/if}
              {#if artist.subscribers && artist.monthlyListeners}<span aria-hidden="true">·</span>{/if}
              {#if artist.monthlyListeners}<span>{providerText(artist.monthlyListeners, $language)}</span>{/if}
            </div>
          {/if}
          {#if artist.description}
            <ClampedText text={artist.description} label={$t('windows.ui.readFullBiography')} onOpen={() => onOpenDescription?.(artist!.name, artist!.description!)} />
          {/if}
          <div class="actions">
            {#if artist.radioPlaylistId}
              <ControlButton class="worded" emphasis="prominent" type="button" onclick={startRadio} loading={radioPending}>
                <MenuIcon name="radio" />{$t('detail.artist.startMix')}
              </ControlButton>
            {/if}
            {#if artist.topSongs.length > 0}
              <ControlButton class="collapsible" type="button" aria-label={$t('player.shuffle')} title={$t('player.shuffle')} onclick={() => onPlay(0, true)}><MenuIcon name="shuffle" /><span class="label">{$t('player.shuffle')}</span></ControlButton>
            {/if}
            {#if loggedIn}
              <ControlButton class="worded" type="button" onclick={toggleSubscription} loading={subscriptionPending} loadingFeedback="subtle" selected={Boolean(artist.subscribed)} aria-pressed={Boolean(artist.subscribed)}>
                <MenuIcon name={artist.subscribed ? 'bell' : 'person'} />{artist.subscribed ? $t('detail.artist.subscribed') : $t('detail.artist.subscribe')}
              </ControlButton>
            {/if}
            <ControlButton iconOnly type="button" aria-label={$t('menu.more_options')} title={$t('menu.more_options')} aria-haspopup="menu" onclick={artistMenu.onContextMenu} onkeydown={artistMenu.onKeyDown}><MoreIcon /></ControlButton>
          </div>
          {#if actionError}<p class="action-error" role="alert">{resolveMessage(actionError, $language)}</p>{/if}
        </div>
      </header>

      <div class="divider"></div>

      {#if visibleTopSongs.length > 0}
        <section class="top-songs" aria-labelledby="top-songs-title">
          <SectionHeading id="top-songs-title" title={$t('detail.artist.topSongs')} onMore={artist.topSongsId && onOpenPlaylist ? () => onOpenPlaylist?.(artist!.topSongsId!) : undefined} />
          <TrackTable items={visibleTopSongs} {currentTrackId} {isPlaying} onPlay={index=>onPlay(index)} {onOpenArtist} {onOpenAlbum} source={{kind:'artist',id:artist.channelId}} flush showPlayCount />
        </section>
      {/if}

      {#if shelves.length > 0}
        <div class="shelves">
          <VirtualStack items={shelves} height={artistShelfHeight} key={shelf => shelf.key}>
            {#snippet children(shelf)}
              {@const section = shelf.section}
              <ArtistShelf {section} revision={artist.channelId} offset={shelfOffsets.get(shelf.key) ?? 0}
                onOffset={value => shelfOffsets.set(shelf.key, value)}
                onMore={() => onOpenCatalog(section.moreBrowseId!, section.moreParams, section.title, { id: artist!.channelId, name: artist!.name })}
                onOpen={openCard} onPlay={card => onPlaySong?.(card)} {onOpenArtist} {onOpenAlbum} />
            {/snippet}
          </VirtualStack>
        </div>
      {/if}
    </div>
  {:else}
    <div class="state-card">
      <h2>{$t('windows.ui.noArtistDataAvailable')}</h2>
    </div>
  {/if}
</div>




<style>
  .artist-page { min-height:100%; padding:14px 0 120px; color:var(--text-primary, #f5f5f6); }
  .artist-content { container:artist-page / inline-size; display:flex; flex-direction:column; gap:24px; padding:28px var(--page-gutter) 0; }
  /* Photo and gap shrink with the page, so the four buttons keep one line from the smallest window (ART-01). */
  .artist-header { --photo:clamp(124px,24cqi,184px); display:flex; align-items:center; gap:clamp(18px,3.4cqi,30px); }
  .avatar { flex:none; width:var(--photo); height:var(--photo); border-radius:50%; object-fit:cover; box-shadow:0 8px 24px rgb(0 0 0 / 35%); }
  .avatar-fallback { display:grid; place-items:center; color:#fff; font-size:64px; background:linear-gradient(135deg, rgb(163 61 69 / 55%), #1f1013); }
  .artist-info { container:artist-column / inline-size; display:flex; flex:1; flex-direction:column; align-items:flex-start; min-width:0; gap:6px; }
  .eyebrow { color:#aaaab1; font-size:12px; line-height:16px; font-weight:700; letter-spacing:.12em; }
  h1 { max-width:100%; margin:0; font-size:clamp(26px,7cqi,40px); line-height:1.14; letter-spacing:-.4px; font-weight:700; overflow-wrap:anywhere; }
  .stats { display:flex; flex-wrap:wrap; gap:0 6px; color:#b6b6be; font-size:14px; line-height:19px; }
  .actions { display:flex; align-items:center; gap:8px; margin-top:10px; }
  .action-error { margin:0; color:#f08a90; font-size:12px; }
  .divider { height:1px; background:rgb(255 255 255 / 12%); }
  .top-songs { display:flex; flex-direction:column; gap:6px; }
  .shelves { margin-inline:calc(-1 * var(--page-gutter)); margin-bottom:-24px; }
  .loading, .state-card { display:flex; min-height:220px; flex-direction:column; align-items:center; justify-content:center; gap:12px; color:var(--text-secondary, #aaaab0); text-align:center; }
  .state-card { margin:0 var(--page-gutter); padding:30px; } .state-card h2 { margin:0; color:var(--text-primary, #eee); font-size:20px; font-weight:700; } .state-card p { max-width:650px; margin:0; font-size:13px; } .state-icon { font-size:32px; }
  .spinner { width:18px; height:18px; border:2px solid rgb(255 255 255 / 22%); border-top-color:var(--sideb-highlight, #d06c70); border-radius:50%; animation:spin .8s linear infinite; }
  .skeleton-header { display:flex; align-items:center; gap:28px; } .skeleton-avatar { width:180px; height:180px; flex:0 0 180px; border-radius:50%; background:rgb(255 255 255 / 8%); }
  .skeleton-lines { display:flex; flex-direction:column; gap:12px; } .skeleton-lines span { width:260px; height:18px; border-radius:4px; background:rgb(255 255 255 / 7%); } .skeleton-lines span:first-child { width:60px; height:12px; } .skeleton-lines span:last-child { width:160px; height:14px; }
  @keyframes spin { to { transform:rotate(360deg); } }
  @container artist-column (max-width:455px) { .actions { --control-action-padding:13px; } .actions > :global(.collapsible) { width:40px; padding:0; } .actions > :global(.collapsible .label) { display:none; } }
  @container artist-column (max-width:350px) { .actions { --control-action-padding:12px; gap:6px; --control-action-font:13px; }
    /* Too narrow for icon and words: the words stay. */
    .actions > :global(.worded svg), .stats [aria-hidden] { display:none; } }
  @container artist-column (max-width:290px) { .actions { --control-action-padding:10px; gap:4px; } }
  /* Small windows with both side columns open: two and two, still beside the photo (FIX-431). */
  @container artist-column (max-width:271px) { .actions { --control-action-padding:12px; flex-wrap:wrap; max-width:200px; gap:8px; } }
  @container artist-page (max-width:360px) { .artist-header { --photo:100px; align-items:flex-start; gap:14px; } }
  @media (prefers-reduced-motion:reduce) { .spinner { animation:none; } }
</style>
