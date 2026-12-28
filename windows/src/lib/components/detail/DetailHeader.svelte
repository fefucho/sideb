<script lang="ts">
  import ControlButton from '$lib/components/common/ControlButton.svelte';
  import MenuIcon from '$lib/components/menu/MenuIcon.svelte';

  import { t, language, resolveMessage } from '$lib/i18n';
  import type { Snippet } from 'svelte';
  import { collectionFacts } from '$lib/detail/collectionFacts';
  import CollectionHeader from './CollectionHeader.svelte';
  import MoreIcon from '$lib/components/common/MoreIcon.svelte';
  import type { AlbumDetailDto } from "$lib/types";
  import ArtistCredits from "$lib/components/ArtistCredits.svelte";
  import { createMenuHandlers } from "$lib/menu/hooks";
  interface Props {
    tools?:Snippet; /** Songs that pass the header's search. */ matches?: number | null;
    album: AlbumDetailDto; loggedIn: boolean; onPlay: (index: number, shuffle?: boolean) => void;
    onOpenArtist: (id: string) => void; onToggleLibrary: () => Promise<void>;
    onDescription: () => void;
  }
  let { album, loggedIn, onPlay, onOpenArtist, onToggleLibrary, onDescription, tools, matches = null }: Props = $props();
  const createMenu = createMenuHandlers();
  const menu = createMenu(() => ({ kind: 'album', card: { kind: 'album', id: album.browseId, title: album.title, subtitle: album.artist, thumbnail: album.thumbnail, duration: null }, detail: album }), () => ({ view: 'album_detail', currentId: album.browseId }));
  let saving = $state(false);
  let libraryError = $state("");
  const facts = $derived(collectionFacts([album.subtitle, album.secondSubtitle], { loaded: album.items.length, matches }, $language));
  const release = $derived(/^\s*(single|ep)\b/i.exec(album.subtitle ?? '')?.[1].toLowerCase());
  const saveLabel = $derived(!loggedIn ? $t('windows.ui.signInToSave') : album.inLibrary ? $t('windows.detail.saved') : $t('windows.detail.save'));

  async function toggleLibrary() {
    if (!loggedIn || saving) return;
    saving = true; libraryError = "";
    try { await onToggleLibrary(); } catch (error) { libraryError = error instanceof Error ? error.message : $t('settings.libraryError'); }
    finally { saving = false; }
  }
</script>

<CollectionHeader content={album} identity={album.browseId} title={album.title} thumbnail={album.thumbnail} kind={release === 'ep' ? 'EP' : release === 'single' ? $t('metadata.single') : $t('detail.kind.album')} summary={facts.summary} description={album.description} onDescription={onDescription} {tools}>
  {#snippet credit()}{#if album.artistRuns?.length || album.artist}<ArtistCredits artistRuns={album.artistRuns} artists={album.artist} artistId={album.artistId} {onOpenArtist} />{/if}{/snippet}
  {#snippet actions()}
      <ControlButton emphasis="prominent" type="button" class="collapsible-last" aria-label={$t('player.play')} disabled={!album.items.length} onclick={() => onPlay(0)}><MenuIcon name="play" /><span class="label">{$t('player.play')}</span></ControlButton>
      <ControlButton type="button" class="collapsible-late" aria-label={$t('player.shuffle')} title={$t('player.shuffle')} disabled={!album.items.length} onclick={() => onPlay(0, true)}><MenuIcon name="shuffle" /><span class="label">{$t('player.shuffle')}</span></ControlButton>
      {#if album.playlistId}
        <ControlButton type="button" iconOnly disabled={!loggedIn} loading={saving} loadingFeedback="subtle" selected={Boolean(album.inLibrary)} aria-pressed={Boolean(album.inLibrary)} aria-label={saveLabel} title={saveLabel} onclick={toggleLibrary}>
          <MenuIcon name={album.inLibrary ? 'bookmark-fill' : 'bookmark'} />
        </ControlButton>
      {/if}
      <ControlButton type="button" iconOnly aria-label={$t('menu.more_options')} title={$t('menu.more_options')} aria-haspopup="menu" onclick={menu.onContextMenu} onkeydown={menu.onKeyDown}><MoreIcon /></ControlButton>
{/snippet}
</CollectionHeader>
{#if libraryError}<p class="error" role="alert">{resolveMessage(libraryError, $language)}</p>{/if}
<style>.error{margin:5px 32px;color:#ff9d9d;font-size:12px;}</style>
