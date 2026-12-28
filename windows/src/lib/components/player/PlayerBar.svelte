<script lang="ts">
  import { t , language, resolveMessage } from '$lib/i18n';
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import LikeIcon from '$lib/components/common/LikeIcon.svelte';
  import MoreIcon from '$lib/components/common/MoreIcon.svelte';
  import { tick, type Snippet } from "svelte";
  import PlayerIcon from "./PlayerIcon.svelte";
  import ConnectionsButton from "$lib/components/jam/ConnectionsButton.svelte";
  import type { PlaybackStateDto } from "$lib/types";
  import type { Credit } from "$lib/featured/artists";
  import ArtistCredits from "$lib/components/ArtistCredits.svelte";
  import FeaturedTrackTitle from "$lib/components/FeaturedTrackTitle.svelte";
  type Panel = "queue" | "lyrics" | "genius" | "related";

  interface Props {
    playback: PlaybackStateDto;
    onTogglePlayback: () => void;
    onRetryPlayback: () => void;
    onPrevious: () => void;
    onNext: () => void;
    onSeek: (seconds: number) => void;
    onVolumeChange: (volume: number) => void;
    onVolumeSurfaceChange?: () => void;
    onSetMuted?: (muted: boolean) => void;
    onSetShuffle: (enabled: boolean) => Promise<void>;
    onSetRepeat: (enabled: boolean) => Promise<void>;
    fullscreenOpen: boolean;
    onToggleFullscreen: () => void;
    loggedIn?: boolean;
    liked?: boolean;
    likePending?: boolean;
    onToggleLike?: () => void;
    likeError?: string | null;
    selectedPanel?: Panel;
    lyricsMode?: 'synced' | 'genius';
    onSelectPanel?: (panel: Panel) => void;
    onOpenArtist?: (id: string) => void;
    onOpenAlbum?: (id: string) => void;
    /** The bar's width goes along: a narrow bar hides buttons that its menu has to offer instead (BAR-01). */
    onOpenMenu?: (event: MouseEvent, barWidth: number) => void;
    /** `sidebar` is the vertical footer of the lateral panel: same actions and state, other geometry. */
    variant?: 'bar' | 'sidebar';
    /** Rendered above the progress (lateral Lyrics/Queue show the track metadata there). */
    sidebarLead?: Snippet;
    /** Low panel: smaller Play button. Position and height are the same in the three tabs (LAT-04). */
    sidebarCompact?: boolean;
  }

  let { playback, onTogglePlayback, onRetryPlayback, onPrevious, onNext, onSeek, onVolumeChange, onVolumeSurfaceChange, onSetMuted, onSetShuffle, onSetRepeat, fullscreenOpen, onToggleFullscreen, loggedIn = false, liked = false, likePending = false, onToggleLike, likeError = null, selectedPanel, lyricsMode = 'synced', onSelectPanel, onOpenArtist, onOpenAlbum, onOpenMenu, variant = 'bar', sidebarLead, sidebarCompact = false }: Props = $props();
  let seekDraft = $state<{ generation: number; value: number } | null>(null);
  let failedArtworkUrl = $state<string | null>(null);
  let volumeOpen = $state(false);
  let volumeDragging = $state(false);
  let volumeHovered = false;
  let lastAudibleVolume = 100;
  let volumeRoot = $state<HTMLDivElement>();
  let volumeButton = $state<HTMLButtonElement>();
  let volumeSlider = $state<HTMLInputElement>();
  let bar = $state<HTMLElement>();
  /** Guests that left the title for the artist line because it did not fit (LAT-06). */
  let guests = $state<Credit[] | null>(null);
  let shufflePending = $state(false);
  let repeatPending = $state(false);

  async function setShuffle() {
    if (shufflePending) return;
    shufflePending = true;
    try { await onSetShuffle(!playback.isShuffle); } catch { /* PlaybackController exposes the action error in its snapshot. */ }
    finally { shufflePending = false; }
  }
  async function setRepeat() {
    if (repeatPending) return;
    repeatPending = true;
    try { await onSetRepeat(!playback.isRepeat); } catch { /* PlaybackController exposes the action error in its snapshot. */ }
    finally { repeatPending = false; }
  }

  async function toggleVolume() {
    onVolumeSurfaceChange?.();
    volumeOpen = !volumeOpen;
    if (volumeOpen) { await tick(); volumeSlider?.focus(); }
  }
  function closeVolume(restoreFocus = false) {
    if(volumeOpen)onVolumeSurfaceChange?.();
    volumeOpen = false;
    if (restoreFocus) volumeButton?.focus({ preventScroll: true });
  }
  function leaveVolume() {
    volumeHovered = false;
    if (!volumeDragging) closeVolume(volumeRoot?.contains(document.activeElement));
  }
  function finishVolumeDrag() {
    if (!volumeDragging) return;
    volumeDragging = false;
    if (!volumeHovered) closeVolume(volumeRoot?.contains(document.activeElement));
  }
  function handleVolumeFocusOut(event: FocusEvent) {
    if (!volumeDragging && !(event.relatedTarget instanceof Node && volumeRoot?.contains(event.relatedTarget))) closeVolume();
  }
  function openMenu(event: MouseEvent) { onOpenMenu?.(event, bar?.offsetWidth ?? Infinity); }
  function toggleMute() {
    if (onSetMuted) { onSetMuted(volume > 0); return; }
    if (volume > 0) { lastAudibleVolume = volume; onVolumeChange(0); }
    else onVolumeChange(lastAudibleVolume);
  }
  function dismissVolume(event: PointerEvent) {
    if (volumeOpen && !volumeDragging && event.target instanceof Node && !volumeRoot?.contains(event.target)) closeVolume();
  }
  function handleVolumeKeydown(event: KeyboardEvent) {
    if (event.key === "Escape" && volumeOpen) {
      event.preventDefault();
      volumeDragging = false;
      closeVolume(true);
    }
  }

  /** Loaded audio, or the queue entry while nothing is loaded yet (paused at launch): the length is already known, and
   * moving the progress loads the song paused at that point (BAR-04). */
  const duration = $derived(finitePositive(playback.duration) || finitePositive(playback.queue.items[playback.queue.currentIndex ?? -1]?.duration ?? 0) || finitePositive(playback.currentTrack?.duration ?? 0));
  /** While dragging, the finger; then the point asked to the engine until it arrives, so the knob never jumps back. */
  const position = $derived(clamp(seekDraft?.generation === playback.generation ? seekDraft.value : playback.seekPending ?? playback.position, 0, duration));
  const volume = $derived(clamp(playback.volume, 0, 100));
  const hasTrack = $derived(playback.currentTrack !== null);
  const canNext = $derived(playback.canNext ?? (playback.queue.currentIndex !== null && (playback.isRepeat || playback.sourceLoad?.hasMore === true || playback.queue.currentIndex + 1 < playback.queue.items.length)));
  const playLabel = $derived(
    playback.error
      ? $t('player.retryPlayback')
      : playback.isEnded
        ? $t('windows.ui.restartSong')
        : playback.isLoading || playback.isPlaying
          ? $t('player.pause')
          : $t('player.play')
  );
  /** Apple Music style: remaining time as "-0:38" (follows the scrub draft); nothing while the length is unknown. */
  const remainingText = $derived(hasTrack && duration > 0 ? `-${formatTime(duration - position)}` : '');
  const remainingLabel = $derived(remainingText ? $t('windows.player.remaining', [formatTime(duration - position)]) : undefined);

  function finitePositive(value: number): number {
    return Number.isFinite(value) ? Math.max(0, value) : 0;
  }

  function clamp(value: number, min: number, max: number): number {
    return Number.isFinite(value) ? Math.min(max, Math.max(min, value)) : min;
  }

  function formatTime(value: number): string {
    const total = Math.floor(finitePositive(value));
    return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, "0")}`;
  }

  function handleSeekInput(event: Event) {
    seekDraft = { generation: playback.generation, value: clamp(Number((event.currentTarget as HTMLInputElement).value), 0, duration) };
  }

  function handleSeekChange(event: Event) {
    const seconds = clamp(Number((event.currentTarget as HTMLInputElement).value), 0, duration);
    const draft = seekDraft;
    seekDraft = null;
    if (draft && draft.generation !== playback.generation) return;
    onSeek(seconds);
  }

  function handleVolumeInput(event: Event) {
    onVolumeChange(clamp(Number((event.currentTarget as HTMLInputElement).value), 0, 100));
  }
</script>

<svelte:window onpointerdown={dismissVolume} onpointerup={finishVolumeDrag} onpointercancel={finishVolumeDrag} onkeydown={handleVolumeKeydown} onblur={() => { volumeDragging = false; closeVolume(); }} />

{#snippet seekSlider()}
  <input
    class="seek"
    type="range"
    min="0"
    max={duration || 1}
    step="0.25"
    value={position}
    style={`--fill:${duration ? (position / duration) * 100 : 0}%`}
    disabled={!hasTrack || playback.isLoading || duration === 0}
    oninput={handleSeekInput}
    onchange={handleSeekChange}
    aria-label={$t('windows.ui.playbackPosition')}
  />
{/snippet}

{#snippet volumeGlyph()}
  <svg viewBox="0 0 24 24" aria-hidden="true" fill="currentColor"><path d="M3 9v6h4l5 5V4L7 9" />
    {#if volume === 0}<path d="m16 9 5 6m0-6-5 6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" />
    {:else}<path d="M15.5 12a4 4 0 0 0-2-3.46v6.92a4 4 0 0 0 2-3.46" />{/if}
  </svg>
{/snippet}

{#snippet transportButtons(sidebar: boolean)}
  <button type="button" class="mode-toggle" class:mode-active={playback.isShuffle} disabled={shufflePending} aria-pressed={playback.isShuffle} aria-label={playback.isShuffle ? $t('windows.ui.disableShuffle') : $t('windows.ui.enableShuffle')} title={playback.isShuffle ? $t('windows.ui.disableShuffle') : $t('windows.ui.enableShuffle')} onclick={setShuffle}><PlayerIcon name="shuffle" size={18} /></button>
  <button type="button" class="skip" onclick={onPrevious} disabled={!hasTrack} aria-label={$t('menu.previous_track')} title={$t('menu.previous_track')}>
    <PlayerIcon name="backward" size={sidebar ? 32 : 20} />
  </button>
  <button
    type="button"
    class="play-toggle"
    class:errored={!!playback.error}
    disabled={!hasTrack}
    onclick={playback.error ? onRetryPlayback : onTogglePlayback}
    aria-label={playLabel}
    title={playLabel}
  >
    {#if playback.isLoading}
      <span class="spinner" aria-hidden="true"></span>
    {:else if playback.error}
      <svg viewBox="0 0 24 24" aria-hidden="true" fill="none"><path d="M20 11a8 8 0 1 1-2.36-5.66M20 4v5h-5" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" /></svg>
    {:else if playback.isPlaying}
      <svg viewBox="0 0 24 24" aria-hidden="true" fill="currentColor"><rect x="5" y="3" width="5" height="18" rx="1" /><rect x="14" y="3" width="5" height="18" rx="1" /></svg>
    {:else}
      <svg viewBox="0 0 24 24" aria-hidden="true" fill="currentColor"><path d="M6 3.5a1 1 0 0 1 1.51-.86l13 8.5a1 1 0 0 1 0 1.72l-13 8.5A1 1 0 0 1 6 20.5z" /></svg>
    {/if}
  </button>
  <button type="button" class="skip" onclick={onNext} disabled={!hasTrack || !canNext} aria-label={$t('windows.ui.nextTrack')} title={$t('windows.ui.nextTrack')}>
    <PlayerIcon name="forward" size={sidebar ? 32 : 20} />
  </button>
  <button type="button" class="mode-toggle" class:mode-active={playback.isRepeat} disabled={repeatPending} aria-pressed={playback.isRepeat} aria-label={playback.isRepeat ? $t('player.repeat.disable') : $t('player.repeat.enable')} title={playback.isRepeat ? $t('player.repeat.disable') : $t('player.repeat.enable')} onclick={setRepeat}><PlayerIcon name={sidebar && playback.isRepeat ? 'repeat-one' : 'repeat'} size={18} /></button>
{/snippet}

{#if variant === 'sidebar'}
<div class="sidebar-controls" class:compact={sidebarCompact} role="group" aria-label={$t('windows.ui.audioPlayer')}>
  {#if sidebarLead}{@render sidebarLead()}{/if}
  <div class="side-progress">
    {@render seekSlider()}
    <div class="side-times">
      <span class="time" aria-label={$t('windows.player.elapsed', [formatTime(position)])}>{formatTime(position)}</span>
      <span class="time time-end" aria-label={remainingLabel}>{remainingText}</span>
    </div>
  </div>
  <div class="transport side-transport">{@render transportButtons(true)}</div>
  <div class="side-volume" role="group" aria-label={$t('windows.ui.volumeControl')} data-volume-scroll="bar" data-volume-dragging={volumeDragging ? '' : undefined}>
    <button type="button" class="volume-mute side-mute" aria-label={volume > 0 ? $t('player.mute') : $t('player.unmute')} title={`${volume > 0 ? $t('player.mute') : $t('player.unmute')} · ${Math.round(volume)}%`} onclick={toggleMute}>{@render volumeGlyph()}</button>
    <input class="volume-slider side-volume-slider" type="range" min="0" max="100" step="1" value={volume} style={`--fill:${volume}%`}
      oninput={handleVolumeInput} onpointerdown={() => volumeDragging = true}
      aria-label={$t('windows.ui.volume')} aria-valuetext={$t('windows.player.volumeValue', [Math.round(volume)])} />
    <ConnectionsButton />
  </div>
</div>
{:else}
<footer bind:this={bar} use:liquidGlass={'capsule'} data-glass-under data-floating class="player-bar" aria-label={$t('windows.ui.audioPlayer')}>
  <div class="progress">
    <span class="time" aria-label={$t('windows.player.elapsed', [formatTime(position)])}>
      {formatTime(position)}
    </span>
    {@render seekSlider()}
    <span class="time time-end" aria-label={remainingLabel}>
      {remainingText}
    </span>
  </div>

  <div class="main-row">
    <div class="transport">
      {@render transportButtons(false)}
    </div>

    <div class="track" role="group" aria-label={$t('windows.ui.currentSong')} oncontextmenu={(event) => { if (onOpenMenu && hasTrack) { event.preventDefault(); openMenu(event); } }}>
      <div class="artwork">
        {#if playback.currentTrack?.thumbnail && failedArtworkUrl !== playback.currentTrack.thumbnail}
          <img src={playback.currentTrack.thumbnail} alt="" onerror={() => failedArtworkUrl = playback.currentTrack?.thumbnail ?? null} />
        {:else}
          <svg viewBox="0 0 24 24" aria-hidden="true" fill="currentColor"><path d="M10 5v12.1a4 4 0 1 1-2-3.46V3l12-2v14.1a4 4 0 1 1-2-3.46V4.4z" /></svg>
        {/if}
      </div>
      <div class="metadata">
        <div class="title-line" data-title-room="23">
        <span class="title" title={playback.currentTrack?.title ?? $t('player.noPlayback')}>
          {#if playback.currentTrack}<FeaturedTrackTitle track={playback.currentTrack} {onOpenArtist} prefetch scrollTitle playing={playback.isPlaying} onGuests={value => guests = value} />{:else}{$t('player.noPlayback')}{/if}
        </span>
        <button class="like-toggle" type="button" class:liked class:absent={!hasTrack} disabled={!loggedIn || !hasTrack || !onToggleLike || likePending || playback.isLoading} onclick={onToggleLike} aria-busy={likePending || undefined} aria-pressed={liked} aria-label={liked ? $t('windows.ui.removeLike') : $t('windows.ui.like')} title={!loggedIn ? $t('windows.ui.signInToUseLike') : likeError ?? (likePending ? $t('windows.ui.updatingLike') : liked ? $t('windows.ui.removeLike') : $t('windows.ui.like'))}>
          <LikeIcon filled={liked} size={13} />
        </button>
        </div>
        {#if playback.error}
          <span class="status error" role="status" title={resolveMessage(playback.error, $language)}>{resolveMessage(playback.error, $language)}</span>
        {:else if playback.isLoading}
          <span class="status" role="status">{$t('windows.ui.loadingAudio')}</span>
        {:else}
          <div class="artist-line">
            {#if playback.currentTrack}
              <ArtistCredits track={playback.currentTrack} {guests} artistRuns={playback.currentTrack.artistRuns} artists={playback.currentTrack.artists} artistId={playback.currentTrack.artistId} {onOpenArtist} album={playback.currentTrack.album} albumId={playback.currentTrack.albumId} {onOpenAlbum} />
            {:else}<span class="artist">{$t('player.selectTrack')}</span>{/if}
          </div>
        {/if}
        {#if likeError}
          <span class="status like-error" role="alert" title={resolveMessage(likeError, $language)}>{resolveMessage(likeError, $language)}</span>
        {/if}
      </div>
    </div>

    <div class="end-controls">
      <button class="more-toggle" type="button" disabled={!onOpenMenu || !hasTrack} aria-label={$t('detail.track.moreOptionsForSong')} title={$t('menu.more_options')} onclick={openMenu}>
        <MoreIcon />
      </button>
      {#if onSelectPanel}
        <button type="button" class="panel-shortcut lyrics-shortcut" class:panel-active={fullscreenOpen && selectedPanel === "lyrics" && lyricsMode === 'synced'} aria-label={$t('windows.ui.openLyrics')} title={$t('menu.lyrics')} aria-pressed={fullscreenOpen && selectedPanel === "lyrics" && lyricsMode === 'synced'} onclick={() => onSelectPanel?.("lyrics")}>
          <PlayerIcon name="lyrics" size={18} />
        </button>
        <button type="button" class="panel-shortcut genius-shortcut" class:panel-active={fullscreenOpen && selectedPanel === 'lyrics' && lyricsMode === 'genius'} disabled={!hasTrack} aria-label={$t('genius.lyricsAndAnnotations')} title={$t('genius.lyricsAndAnnotations')} aria-pressed={fullscreenOpen && selectedPanel === 'lyrics' && lyricsMode === 'genius'} onclick={() => onSelectPanel?.('genius')}><PlayerIcon name="annotations" size={18} /></button>
      {/if}
      <ConnectionsButton />
      <div class="volume" data-volume-dragging={volumeDragging ? '' : undefined} class:open={volumeOpen} bind:this={volumeRoot} role="group" aria-label={$t('windows.ui.volume')} onpointerenter={() => volumeHovered = true} onpointerleave={leaveVolume} onfocusout={handleVolumeFocusOut}>
        <button bind:this={volumeButton} type="button" class="volume-toggle" aria-label={volumeOpen ? $t('windows.ui.hideVolume') : $t('windows.ui.showVolume')} title={volumeOpen ? undefined : $t('windows.player.volumeValue', [Math.round(volume)])} aria-expanded={volumeOpen} aria-controls="player-volume" onclick={toggleVolume}>{@render volumeGlyph()}</button>
        <div use:liquidGlass={'capsule'} id="player-volume" class="volume-popover" data-volume-scroll={volumeOpen ? 'bar' : undefined} title={$t('windows.player.volumeScrollHint')} data-volume-popover={volumeOpen ? '' : undefined} inert={!volumeOpen} aria-hidden={!volumeOpen} role="group" aria-label={$t('windows.ui.volumeControl')}>
        <span id="player-volume-scroll-hint" class="volume-hint">{$t('windows.player.volumeScrollHint')}</span>
        <button type="button" class="volume-mute" aria-label={volume > 0 ? $t('player.mute') : $t('player.unmute')} title={volume > 0 ? $t('player.mute') : $t('player.unmute')} onclick={toggleMute}>{@render volumeGlyph()}</button>
        <input bind:this={volumeSlider} class="volume-slider"
          type="range"
          min="0"
          max="100"
          step="1"
          value={volume}
          style={`--fill:${volume}%`}
          oninput={handleVolumeInput}
          onpointerdown={() => volumeDragging = true}
          aria-label={$t('windows.ui.volume')}
          aria-valuetext={$t('windows.player.volumeValue', [Math.round(volume)])}
          aria-describedby="player-volume-scroll-hint"
        />
        <output class="volume-value" aria-hidden="true">{$t('windows.player.volumePercent', [Math.round(volume)])}</output>
        </div>
      </div>
      <button
        type="button"
        class="fullscreen-toggle"
        aria-label={fullscreenOpen ? $t('player.closeFullscreen') : $t('player.openFullscreen')}
        title={fullscreenOpen ? $t('player.closeFullscreen') : $t('player.openFullscreen')}
        aria-expanded={fullscreenOpen}
        aria-controls="fullscreen-now-playing"
        onclick={onToggleFullscreen}
      >
        <svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" class:flipped={fullscreenOpen}>
          <path d="m6 14 6-6 6 6" />
        </svg>
      </button>
    </div>
  </div>
</footer>
{/if}

<style>
  .player-bar {
    container-type: inline-size;
    position: relative;
    box-sizing: border-box;
    width: min(100%, 820px);
    min-width: 0;
    height: 74px;
    min-height: 74px;
    max-height: 74px;
    padding: 0;
    color: #f5f5f6;
    background: var(--sideb-acrylic-fallback, #353538);
    border: 1px solid var(--sideb-acrylic-border, rgb(255 255 255 / 20%));
    border-radius: 38px;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.34);
  }

  @supports (backdrop-filter: blur(1px)) {
    .player-bar {
      background: var(--sideb-bar-surface);
      backdrop-filter: var(--sideb-acrylic-blur);
    }
  }

  .progress {
    position: absolute;
    top: 7px;
    left: 32px;
    right: 32px;
    display: grid;
    grid-template-columns: 40px minmax(0, 1fr) 40px;
    align-items: center;
    gap: 8px;
    height: 14px;
  }

  .time {
    color: rgba(255, 255, 255, 0.62);
    font-size: 10.5px;
    font-variant-numeric: tabular-nums;
    text-align: left;
  }

  .time-end { text-align: right; }

  input[type="range"] {
    appearance: none;
    -webkit-appearance: none;
    width: 100%;
    min-width: 0;
    margin: 0;
    border: 0;
    cursor: pointer;
    background: linear-gradient(to right, #d06c70 0 var(--fill), rgba(255, 255, 255, 0.18) var(--fill) 100%);
  }

  input[type="range"]:disabled { cursor: default; opacity: 0.45; }

  /* Apple Music style track: 5 px (7 px on hover/drag), rounded ends, no visible thumb, elapsed in the accent. */
  .seek { height: 5px; border-radius: 999px; background: linear-gradient(to right, #d06c70 0 var(--fill), rgba(255, 255, 255, 0.22) var(--fill) 100%); transition: height 120ms ease; }
  .seek:hover:not(:disabled), .seek:active:not(:disabled) { height: 7px; }

  input[type="range"]::-webkit-slider-thumb {
    appearance: none;
    -webkit-appearance: none;
    width: 2.5px;
    height: 9px;
    border: 0;
    border-radius: 3px;
    background: #fff;
    box-shadow: 0 1px 3px rgba(0, 0, 0, 0.5);
  }

  input[type="range"]::-moz-range-thumb {
    width: 2.5px;
    height: 9px;
    border: 0;
    border-radius: 3px;
    background: #fff;
  }

  input.seek::-webkit-slider-thumb { width: 1px; height: 1px; border-radius: 0; background: transparent; box-shadow: none; }
  input.seek::-moz-range-thumb { width: 1px; height: 1px; border-radius: 0; background: transparent; }

  .main-row {
    position: absolute;
    left: 20px;
    right: 20px;
    bottom: 4px;
    display: grid;
    grid-template-columns: 208px minmax(0, 1fr) max-content;
    align-items: center;
    column-gap: 0;
    height: 46px;
  }

  .transport { display: flex; align-items: center; justify-content: center; gap: 10px; }
  /* Secondary buttons share one box, glyph size, tone and gap; only previous, play and next are larger (BAR-05). */
  .skip, .mode-toggle, .panel-shortcut, .more-toggle, .volume-toggle, .fullscreen-toggle { display: grid; flex: 0 0 32px; place-items: center; box-sizing: border-box; width: 32px; height: 32px; padding: 0; border: 0; color: rgb(255 255 255 / 78%); background: transparent; cursor: pointer; }
  .skip { color: #f2f2f4; }
  .mode-toggle:disabled, .panel-shortcut:disabled, .more-toggle:disabled { color: rgb(255 255 255 / 40%); cursor: default; }
  .mode-toggle.mode-active, .panel-shortcut.panel-active { color: var(--sideb-highlight, #d06c70); }
  .mode-toggle:not(.mode-active):hover:not(:disabled), .panel-shortcut:not(.panel-active):hover:not(:disabled), .more-toggle:hover:not(:disabled), .volume-toggle:hover, .volume-toggle[aria-expanded="true"], .fullscreen-toggle:hover { color: #fff; }
  .mode-toggle:hover:not(:disabled), .panel-shortcut:hover:not(:disabled), .more-toggle:hover:not(:disabled), .volume-toggle:hover, .volume-toggle[aria-expanded="true"], .fullscreen-toggle:hover { background: rgb(255 255 255 / 10%); }
  .skip:hover:not(:disabled) { color: #fff; background: rgb(255 255 255 / 10%); }
  .skip:disabled { opacity: .38; cursor: default; }

  .play-toggle {
    display: grid;
    place-items: center;
    box-sizing: border-box;
    width: 40px;
    flex: 0 0 40px;
    height: 40px;
    padding: 9px;
    border: 1px solid var(--control-prominent-border);
    border-radius: 50%;
    color: #fff;
    background-color: var(--control-prominent);
    background-image: var(--control-sheen);
    background-clip: padding-box;
    box-shadow: var(--control-prominent-shadow);
    cursor: pointer;
  }

  .play-toggle:hover:not(:disabled) { background-color: var(--control-prominent-hover); }
  .play-toggle:active:not(:disabled) { background-color: var(--control-prominent-pressed); box-shadow: inset 0 1px 3px rgb(0 0 0 / 16%); }
  .play-toggle:disabled { opacity: 0.48; cursor: default; }
  .play-toggle.errored { color: #ffd37a; }
  .play-toggle svg { width: 20px; height: 20px; }

  .spinner {
    box-sizing: border-box;
    width: 18px;
    height: 18px;
    border: 2px solid rgba(255, 255, 255, 0.35);
    border-top-color: #fff;
    border-radius: 50%;
    animation: spin 0.8s linear infinite;
  }

  @keyframes spin { to { transform: rotate(360deg); } }

  .track {
    position: relative;
    display: flex;
    align-items: center;
    gap: 0;
    min-width: 0;
    padding-left: 14px;
    margin-left: 14px;
  }

  .artwork {
    display: grid;
    flex: 0 0 46px;
    place-items: center;
    width: 46px;
    height: 46px;
    overflow: hidden;
    color: #aaaab2;
    background: rgba(255, 255, 255, 0.08);
    border-radius: var(--sideb-track-artwork-radius, 4px);
    margin-right: 12px;
  }

  .artwork img { width: 100%; height: 100%; object-fit: cover; }
  .artwork svg { width: 18px; height: 18px; }
  /* Takes the room left between the buttons; those give way first (container steps below), so it never drops under 120 px (BAR-01). */
  .metadata { display: flex; flex: 1 1 0; flex-direction: column; gap: 2px; min-width: 120px; margin-right: 8px; }
  .title-line { display: flex; min-width: 0; align-items: center; gap: 5px; }
  .title, .artist, .status { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  /* The moving title fades out over the gap next to the cover. */
  .title:has(> :global(.scroll-title)) { overflow: visible; --title-lead: 10px; }
  .title { flex: 0 1 auto; min-width: 0; font-size: 13px; font-weight: 650; line-height: 16px; }
  .artist, .status { color: #a4a4a8; font-size: 11.5px; font-weight: 500; line-height: 14px; }
  .artist-line { display: flex; min-width: 0; align-items: center; overflow: hidden; color: #a4a4a8; font-size: 11.5px; font-weight: 500; line-height: 14px; }
  /* Glass lets the covers through, so the quieter text goes lighter. */
  .player-bar:global([data-liquid-glass]) :is(.time, .artist, .artist-line) { color: rgb(255 255 255 / 92%); }
  .status.error { color: #ffd37a; }
  .status.like-error { color: #ff9ba1; }
  /* Small heart next to the title (Apple Music). Hidden until the bar is hovered or the heart has keyboard focus;
     a liked song keeps it always visible, filled, in the accent. The slot is reserved, so nothing shifts. */
  /* 28 px target around a small drawing: the negative margins keep the 18 px slot (BAR-05). */
  .like-toggle { display: grid; box-sizing: border-box; flex: 0 0 28px; place-items: center; width: 28px; height: 28px; margin: -6px -5px; padding: 0; border: 0; border-radius: 50%; color: rgb(255 255 255 / 78%); background: transparent; cursor: pointer; opacity: 0; pointer-events: none; transition: opacity 120ms ease, color var(--control-transition); }
  .player-bar:hover .like-toggle, .like-toggle.liked, .like-toggle:focus-visible { opacity: 1; pointer-events: auto; }
  .like-toggle:hover:not(:disabled) { color: #fff; }
  .player-bar:hover .like-toggle:disabled, .like-toggle.liked:disabled { opacity: .55; cursor: wait; }
  .player-bar:hover .like-toggle[aria-busy="true"], .like-toggle.liked[aria-busy="true"] { opacity: 1; cursor: progress; }
  .like-toggle.absent { visibility: hidden; }

  .end-controls { display: flex; align-items: center; justify-content: flex-end; gap: 4px; min-width: 0; }
  .volume { position: relative; flex: 0 0 32px; width: 32px; height: 32px; }
  .volume svg { width: 18px; height: 18px; }
  /* Opens upwards, centered on its button and 10 px over the bar (whose top edge is 30 px over the button): it covers
     neither the bar nor its buttons (BAR-02). Opaque: a blur nested in the acrylic bar cannot see the page behind; with Liquid Glass the bar
     paints its lens on ::before (`data-glass-under`), so this one can have its own. */
  .volume-popover { position: absolute; bottom: calc(100% + 40px); left: 50%; z-index: 2; box-sizing: border-box; display: flex; align-items: center; gap: 8px; width: 196px; height: 40px; margin-left: -98px; padding: 0 14px 0 8px; border: 1px solid rgb(255 255 255 / 14%); border-radius: 999px; background: #29292f; box-shadow: 0 8px 24px rgb(0 0 0 / 40%); opacity: 0; transform: translateY(6px); visibility: hidden; pointer-events: none; transition: opacity 160ms ease, transform 160ms ease, visibility 0s linear 160ms; }
  .volume.open .volume-popover { opacity: 1; transform: none; visibility: visible; pointer-events: auto; transition-delay: 0s; }
  /* Keeps the pointer inside while it travels from the button to the capsule. */
  .volume.open .volume-popover::after { content: ''; position: absolute; top: 100%; left: 50%; width: 48px; height: 44px; margin-left: -24px; }
  .volume-hint { position:absolute; width:1px; height:1px; overflow:hidden; clip-path:inset(50%); white-space:nowrap; }
  .volume-value { flex: 0 0 34px; color: rgb(255 255 255 / 86%); font-size: 12px; font-variant-numeric: tabular-nums; text-align: right; white-space: nowrap; }
  .volume-mute { display: grid; flex: 0 0 28px; place-items: center; width: 28px; height: 28px; padding: 0; border: 0; color: rgb(255 255 255 / 86%); background: transparent; cursor: pointer; }
  .volume-mute:hover { color: #fff; background: rgb(255 255 255 / 8%); }
  .fullscreen-toggle svg { width: 20px; height: 20px; transition: transform 180ms ease; }
  .fullscreen-toggle svg.flipped { transform: rotate(180deg); }

  .skip, .mode-toggle, .panel-shortcut, .more-toggle, .volume-toggle, .volume-mute, .fullscreen-toggle { border-radius: 50%; }
  .skip, .mode-toggle, .play-toggle, .panel-shortcut, .more-toggle, .volume-mute, .fullscreen-toggle {
    transition: background-color var(--control-transition), color var(--control-transition), box-shadow var(--control-transition);
  }
  .skip:active:not(:disabled), .mode-toggle:active:not(:disabled), .panel-shortcut:active:not(:disabled), .more-toggle:active:not(:disabled), .volume-toggle:active:not(:disabled), .volume-mute:active:not(:disabled), .fullscreen-toggle:active:not(:disabled) { background-color: rgb(255 255 255 / 6%); }


  /* Lateral panel footer: same state and actions as the bar, vertical geometry. One set of measures for the three tabs,
     pinned to the bottom of the panel; `sidebarControls` holds the same total (12+27+7+Play+8+32+12) (LAT-04). */
  .sidebar-controls { box-sizing: border-box; display: flex; flex-direction: column; justify-content: flex-end; width: 100%; height: 100%; min-height: 0; padding: 0 var(--panel-inset, 20px) 12px; color: #f5f5f6; }
  .side-progress { display: flex; flex: none; flex-direction: column; justify-content: space-between; height: 27px; margin: 12px 0 7px; }
  .side-progress .seek { flex: none; }
  .side-times { display: flex; justify-content: space-between; height: 13px; }
  .side-times .time { font-size: 11px; line-height: 13px; }
  .side-transport { flex: none; justify-content: center; gap: min(17px, 5%); width: 100%; }
  .side-transport .skip, .side-transport .mode-toggle { flex-basis: 40px; width: 40px; height: 48px; border-radius: 12px; }
  .side-transport .play-toggle { width: 78px; height: 78px; flex: 0 0 78px; padding: 20px; }
  .side-transport .play-toggle svg { width: 34px; height: 34px; }
  .side-transport .spinner { width: 28px; height: 28px; border-width: 3px; }
  .side-volume { display: flex; flex: none; align-items: center; gap: 12px; height: 32px; margin-top: 8px; }
  /* The glyphs, not their boxes, line up with the ends of the progress bar. */
  .side-mute { margin-left: -5px; }
  .side-volume :global(.connections-button) { margin-right: -7px; }
  .side-mute svg { width: 18px; height: 18px; }
  .sidebar-controls.compact { padding-bottom: 8px; }
  .compact .side-transport .play-toggle { width: 64px; height: 64px; flex-basis: 64px; padding: 16px; }
  .compact .side-transport .play-toggle svg { width: 30px; height: 30px; }
  .compact .side-volume { margin-top: 6px; }
  /* Volume is white in the bar and in the panel; red is only for the song's position. */
  input[type="range"].volume-slider { flex: 1; height: 5px; border-radius: 999px; background: linear-gradient(to right, #fff 0 var(--fill), rgb(255 255 255 / 22%) var(--fill) 100%); }
  input[type="range"].volume-slider::-webkit-slider-thumb { width: 12px; height: 12px; border-radius: 50%; background: #fff; box-shadow: 0 1px 3px rgb(0 0 0 / 50%); }
  input[type="range"].volume-slider::-moz-range-thumb { width: 12px; height: 12px; border: 0; border-radius: 50%; background: #fff; }

  button:focus-visible, input:focus-visible {
    outline: 2px solid #d06c70;
    outline-offset: 3px;
  }

  @media (prefers-reduced-motion: reduce) {
    .spinner { animation-duration: 2s; }
    .skip, .mode-toggle, .play-toggle, .like-toggle, .panel-shortcut, .more-toggle, .volume-toggle, .volume-mute, .fullscreen-toggle, .volume-popover, .fullscreen-toggle svg { transition: none; }
  }

  @media (forced-colors: active) {
    .player-bar, .volume-popover { background: Canvas; border-color: CanvasText; color: CanvasText; backdrop-filter: none; }
    .play-toggle { color: ButtonText; background: ButtonFace; border-color: ButtonText; box-shadow: none; }
    .play-toggle:hover:not(:disabled), .play-toggle:active:not(:disabled) { color: HighlightText; background: Highlight; box-shadow: none; }
    .mode-toggle.mode-active, .panel-shortcut.panel-active, .like-toggle.liked { color: Highlight; }
  }

  /* Steps by the width of the bar: the buttons give way, never the song (BAR-01). What disappears is in the «…» menu. */
  @container (max-width: 760px) {
    .main-row { grid-template-columns: 184px minmax(0,1fr) max-content; }
    .transport { gap: 4px; }
    .track { padding-left: 8px; margin-left: 8px; }
    .artwork { width: 42px; height: 42px; flex-basis: 42px; margin-right: 10px; }
  }
  @container (max-width: 640px) {
    .main-row { grid-template-columns: 112px minmax(0,1fr) max-content; }
    .mode-toggle, .genius-shortcut { display: none; }
    .artist-line :global(.album-separator), .artist-line :global(.album-name) { display: none; }
  }
  @container (max-width: 500px) {
    .artwork, .lyrics-shortcut { display: none; }
  }
</style>
