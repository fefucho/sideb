<script lang="ts">
  import { onDestroy, onMount, type ComponentProps, type Snippet } from 'svelte';
  import ControlSegments from '$lib/components/common/ControlSegments.svelte';
  import PlayerIcon from '$lib/components/player/PlayerIcon.svelte';
  import { fluidMotionActive } from '$lib/motion/fluidMotion';
  import { t } from '$lib/i18n';
  import { readable } from 'svelte/store';
  import { emptyJamState } from '$lib/jam/types';
  import { useJamUi } from '$lib/components/jam/context';
  import { isJamLive } from '$lib/components/jam/view';
  import type { PlaybackStateDto } from '$lib/types';
  import type { LyricsState } from '$lib/player/lyrics';
  import { sidebarLyricsPreviewEnabled } from '$lib/player/sidebarPreferences';
  import { SidebarPaletteController, neutralSidebarPalette, sidebarPaletteCss, type SidebarPalette } from '$lib/player/sidebarPalette';
  import {
    SIDEBAR, footerHeight, nowPlayingLayout, panelReveal, panelSurface, sidebarControls, sidebarWidth, surfaceTransform,
    type SidebarPanel,
  } from '$lib/player/playbackPresentation';
  import { sidebarLayout } from '$lib/player/sidebarLayout';
  import { sidebarUpcomingPreview } from '$lib/player/sidebarUpcoming';
  import { currentSidebarData, prepareSidebarRecommendations, sidebarRecommendationsEmpty } from '$lib/player/sidebarRecommendations';
  import FullscreenBackdrop from '$lib/components/fullscreen/FullscreenBackdrop.svelte';
  import SidebarArtwork from './SidebarArtwork.svelte';
  import SidebarLyricsPreview from './SidebarLyricsPreview.svelte';
  import SidebarRecommendations from './SidebarRecommendations.svelte';
  import SidebarResizeHandle from './SidebarResizeHandle.svelte';
  import SidebarTrackMetadata from './SidebarTrackMetadata.svelte';
  import SidebarUpcomingQueue from './SidebarUpcomingQueue.svelte';

  type LyricsMode = 'synced' | 'genius';
  interface Props {
    session: number;
    playback: PlaybackStateDto;
    /** The shared player controls (same actions and state as the bottom bar) in their vertical footer form. */
    controls: Snippet<[Snippet | undefined, boolean]>;
    panel: SidebarPanel;
    onSelectPanel: (panel: SidebarPanel) => void;
    lyricsMode: LyricsMode;
    onLyricsMode: (mode: LyricsMode) => void;
    /** Shared transition progress: 0 = bar, 1 = this panel. */
    progress: number;
    reduced?: boolean;
    width?: number;
    /** Drag/keyboard/double click on the left edge: null returns to the default width. `commit` stores it. */
    onResize?: (width: number | null, commit: boolean) => void;
    /** False while the panel is retiring, covered by the search modal or otherwise not the active surface. */
    interactive?: boolean;
    onClose: () => void;
    onExpand: () => void;
    /** Existing queue / lyrics hosts of the fullscreen player; the shell never duplicates their engines. */
    queueBody: Snippet;
    lyricsBody: Snippet<[LyricsMode]>;
    /** Page state the contents need; callbacks are the page's own handlers (nothing is stored here). */
    lyricsState: LyricsState;
    onSelectQueue: (queueIndex: number) => void;
    metadataProps: Omit<ComponentProps<typeof SidebarTrackMetadata>, 'session' | 'playback'>;
    recommendationsProps: Omit<ComponentProps<typeof SidebarRecommendations>, 'session' | 'playback' | 'heroHeight' | 'initialOffset' | 'occurrenceId' | 'onScrollOffset'>;
  }
  let { session, playback, controls, panel, onSelectPanel, lyricsMode, onLyricsMode, progress, reduced = false, width = SIDEBAR.idealWidth, onResize, interactive = true, onClose, onExpand, queueBody, lyricsBody, lyricsState, onSelectQueue, metadataProps, recommendationsProps }: Props = $props();

  let closeButton = $state<HTMLButtonElement>();
  let outerHeight = $state(0);
  // The panel reaches the top of the window; its contents start below the caption strip of the window buttons.
  const height = $derived(Math.max(0, outerHeight - SIDEBAR.captionHeight));
  // Portrait artwork is reported by the artwork host (W4); the square layout is the default.
  let isPortrait = $state(false);

  const panelWidth = $derived(sidebarWidth(width));
  /** Fluid motion clips the panel to the button it grows from instead of sliding it in. */
  const surface = $derived($fluidMotionActive ? { opacity: Math.min(1, progress * 5), x: 0, y: 0, scale: 1 } : panelSurface(progress, reduced));
  const reveal = $derived($fluidMotionActive ? panelReveal(progress, panelWidth, outerHeight) : undefined);
  const footer = $derived(footerHeight(height, panel));
  const compactControls = $derived(sidebarControls(height).compact);
  // «A continuación» follows the Jam queue while one is live (same source as `SidebarUpcomingQueue`).
  const jamState = useJamUi()?.state ?? readable(emptyJamState());
  const upcomingCount = $derived(isJamLive($jamState) ? $jamState.queue.length : sidebarUpcomingPreview(playback.queue, sidebarLayout.upcomingLimit).length);
  const recommendationsAvailable = $derived.by(() => {
    const { data, loading, error } = recommendationsProps.snapshot;
    if (!playback.currentTrack) return false;
    const current = currentSidebarData(data, playback.currentTrack, new Set());
    return loading || !!error || !current || !sidebarRecommendationsEmpty(prepareSidebarRecommendations(current));
  });
  const layout = $derived(nowPlayingLayout({ width: panelWidth, height: Math.max(0, height - footer), portrait: isPortrait,
    content: $sidebarLyricsPreviewEnabled ? 'lyrics' : 'queue', upcoming: upcomingCount, recommendations: recommendationsAvailable }));
  // One palette for the whole panel (as the macOS scene): background, hero and header scrim follow the cover.
  let palette = $state(neutralSidebarPalette);
  let reduceTransparency = $state(false), increasedContrast = $state(false);
  const paletteController = new SidebarPaletteController(next => { palette = next; });
  $effect(() => { void paletteController.update(playback.currentTrack?.thumbnail ?? null); });
  // Ready portrait video (Ahora suena only): the surface takes the video's palette so it fades into the panel (FIX-352).
  let videoPalette = $state<SidebarPalette | null>(null);
  const immersive = $derived(panel === 'artwork' && isPortrait && videoPalette !== null);
  const displayPalette = $derived(immersive && videoPalette ? videoPalette : palette);
  const surfaceCss = $derived(sidebarPaletteCss(displayPalette, { reduceTransparency, increasedContrast }, immersive));
  // The hero and its recommendation feed share one scroll owner (the feed); the offset fades/suspends the hero.
  let feedOffset = $state(0);
  // The rising sheet covers the block from below: it stops taking clicks and focus as soon as it is overlapped.
  const blockCovered = $derived(feedOffset > 40);
  const occurrence = $derived(playback.queue.items[playback.queue.currentIndex ?? -1]?.entryId ?? null);

  const sections = $derived<{ id: SidebarPanel; label: string }[]>([
    { id: 'lyrics', label: $t('fullscreen.lyrics') },
    { id: 'artwork', label: $t('playbackSidebar.nowPlaying') },
    { id: 'queue', label: $t('queue.title') },
  ]);

  // Opening moves focus into the panel (its first control); closing returns it to the trigger in the shell.
  onMount(() => {
    if (interactive) closeButton?.focus({ preventScroll: true });
    const media = [matchMedia('(prefers-reduced-transparency: reduce)'), matchMedia('(prefers-contrast: more)')];
    const sync = () => { reduceTransparency = media[0].matches; increasedContrast = media[1].matches; };
    sync(); media.forEach(item => item.addEventListener('change', sync));
    return () => media.forEach(item => item.removeEventListener('change', sync));
  });
  onDestroy(() => paletteController.dispose());
</script>

<aside bind:clientHeight={outerHeight} id="playback-sidebar" class="playback-sidebar"
  aria-label={$t('windows.playbackSidebar.region')} inert={!interactive} aria-hidden={interactive ? undefined : 'true'}
  style:width={`${panelWidth}px`} style:padding-top={`${SIDEBAR.captionHeight}px`} style:opacity={surface.opacity} style:transform={surfaceTransform(surface)} style:clip-path={reveal}
  data-panel={panel} class:layered={surfaceCss.layered} style:--sidebar-surface={surfaceCss.background} style:--sidebar-top={surfaceCss.top}
  style:--sb-top={surfaceCss.top} style:--sb-bottom={surfaceCss.bottom} style:--sb-glow={surfaceCss.glow} style:--sb-glow2={surfaceCss.glow2}
  style:--sb-glow-a={surfaceCss.glowAlpha} style:--sb-glow-y={`${surfaceCss.glowY}%`} style:--sb-glow2-a={surfaceCss.glow2Alpha} style:--sb-shade-a={surfaceCss.shadeAlpha}>

  <!-- Same blurred-artwork backdrop as fullscreen. -->
  <div class="sidebar-backdrop"><FullscreenBackdrop contained thumbnail={playback.currentTrack?.thumbnail} trackKey={playback.currentTrack?.videoId ?? ''} /></div>

  <!-- The scrim also covers the caption strip so the window buttons stay readable over bright artwork. -->
  <header class="header" style:height={`${SIDEBAR.captionHeight + SIDEBAR.headerHeight}px`} style:padding-top={`${SIDEBAR.captionHeight}px`} data-volume-excluded>
    <button bind:this={closeButton} type="button" class="icon-button" onclick={onClose}
      aria-label={$t('playbackSidebar.close')} title={$t('playbackSidebar.close')}>
      <svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4.5" width="18" height="15" rx="3.5" /><path d="M3.5 14.5h17" /></svg>
    </button>
    <div class="segments">
      <ControlSegments appearance="toolbar" id="playback-sidebar-tab" panelId="playback-sidebar-body" label={$t('windows.playbackSidebar.sections')}
        options={sections} value={panel} onChange={onSelectPanel} iconOnly>
        {#snippet icon(id)}
          {#if id === 'artwork'}
            <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M10 5v12.1a4 4 0 1 1-2-3.46V3l12-2v14.1a4 4 0 1 1-2-3.46V4.4z" /></svg>
          {:else}
            <PlayerIcon name={id} size={14} />
          {/if}
        {/snippet}
      </ControlSegments>
    </div>
    <button type="button" class="icon-button" onclick={onExpand}
      aria-label={$t('player.openFullscreen')} title={$t('player.openFullscreen')}>
      <svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4h6v6M10 20H4v-6M20 4l-7 7M4 20l7-7" /></svg>
    </button>
  </header>

  <div id="playback-sidebar-body" class="body" role="tabpanel" aria-labelledby={`playback-sidebar-tab-${panel}`}
    style:padding-top={panel === 'artwork' ? '0' : `${sidebarLayout.contentTop}px`}>
    {#if panel === 'lyrics'}
      <div class="lyrics-body">
        <div class="lyrics-source" role="group" aria-label={$t('windows.playbackSidebar.lyricsSource')}>
          {#each [['synced', $t('playbackSidebar.synced')], ['genius', 'Genius']] as [mode, label] (mode)}
            <button type="button" class="pill" class:selected={lyricsMode === mode} aria-pressed={lyricsMode === mode}
              onclick={() => onLyricsMode(mode as LyricsMode)}>{label}</button>
          {/each}
        </div>
        <div class="lyrics-host">{@render lyricsBody(lyricsMode)}</div>
      </div>
    {:else if panel === 'queue'}
      <div class="queue-host">{@render queueBody()}</div>
    {:else}
      <div class="artwork-area">
        <SidebarArtwork {session} {playback} scrollOffset={feedOffset} presented={interactive} active={panel === 'artwork'} palette={displayPalette} reserve={layout.reserve} sheetTop={layout.sheetTop}
          onPortraitChange={portrait => isPortrait = portrait} onVideoPalette={next => videoPalette = next}>
          {#snippet metadata()}<SidebarTrackMetadata {session} {playback} {...metadataProps} />{/snippet}
        </SidebarArtwork>
        {#if layout.blockHeight}
          <div class="next-block" class:line={layout.upcomingLine} inert={blockCovered} style:top={`${layout.blockTop}px`} style:height={`${layout.blockHeight}px`}>
            {#if $sidebarLyricsPreviewEnabled}
              <SidebarLyricsPreview {session} {playback} {lyricsState} active={interactive} onOpen={() => onSelectPanel('lyrics')} />
            {:else}
              <SidebarUpcomingQueue {session} {playback} {onSelectQueue} limit={layout.upcomingRows} rowHeight={layout.upcomingRowHeight} line={layout.upcomingLine} onOpenQueue={() => onSelectPanel('queue')} />
            {/if}
          </div>
        {/if}
        <SidebarRecommendations {session} {playback} heroHeight={layout.sheetTop} preview={layout.recommendedRows > 0} initialOffset={feedOffset} occurrenceId={occurrence}
          onScrollOffset={offset => feedOffset = offset} {...recommendationsProps} />
      </div>
    {/if}
  </div>

  {#snippet lead()}
  {#if panel !== 'artwork'}<div class="lead"><SidebarTrackMetadata {session} {playback} {...metadataProps} /></div>{/if}
{/snippet}
<footer class="footer" style:height={`${footer}px`}>
    {@render controls(panel !== 'artwork' ? lead : undefined, compactControls)}
  </footer>
  {#if onResize}<SidebarResizeHandle width={panelWidth} {onResize} />{/if}
</aside>

<style>
  /* Registered so the cover/video palette change fades like the Mac surface (0.6 s) instead of snapping. */
  @property --sb-top { syntax: '<color>'; inherits: true; initial-value: #121214; }
  @property --sb-bottom { syntax: '<color>'; inherits: true; initial-value: #121214; }
  @property --sb-glow { syntax: '<color>'; inherits: true; initial-value: #121214; }
  @property --sb-glow2 { syntax: '<color>'; inherits: true; initial-value: #121214; }
  @property --sb-glow-a { syntax: '<number>'; inherits: true; initial-value: 0.7; }
  @property --sb-glow-y { syntax: '<percentage>'; inherits: true; initial-value: 30%; }
  @property --sb-glow2-a { syntax: '<number>'; inherits: true; initial-value: 0.45; }
  @property --sb-shade-a { syntax: '<number>'; inherits: true; initial-value: 0.26; }
  /* Docked to the right edge from the top of the window to the bottom (FIX-369): the artwork surface runs under the
     native window buttons, which keep the 32 px caption strip (padding-top) and stay above the panel in the titlebar,
     also when the top navigation makes the strip taller. Square edges: the window frame rounds the outer corners. */
  .playback-sidebar {
    position: fixed;
    z-index: 70;
    top: 0;
    right: 0;
    bottom: 0;
    box-sizing: border-box;
    display: flex;
    flex-direction: column;
    overflow: hidden;
    color: #fff;
    background: var(--sidebar-surface, #1b1b1e);
    box-shadow: -10px 0 24px -14px rgb(0 0 0 / 55%);
    isolation: isolate;
    user-select: none;
    /* The one side margin of the panel: cover, title, lists, lyrics, Genius, progress and volume read it (LAT-11). */
    --panel-inset: 20px;
  }
  /* Hairline against the page; above the backdrop, which would cover an inset shadow of the panel itself. */
  .playback-sidebar::after { content: ''; position: absolute; z-index: 4; inset: 0 auto 0 0; width: 1px; background: rgb(255 255 255 / 8%); pointer-events: none; }
  /* The surface is the fullscreen blurred-artwork backdrop (z-index -1 inside the isolated panel). */
  .sidebar-backdrop { position: absolute; inset: 0; z-index: -1; pointer-events: none; }
  .playback-sidebar.layered { background: rgb(18 18 20); }
  .header { position: absolute; z-index: 3; top: 0; left: 0; right: 0; box-sizing: border-box; display: flex; align-items: center; gap: 6px; padding: 0 calc(var(--panel-inset) - 4px); background: linear-gradient(to bottom, rgb(0 0 0 / 22%), transparent); }
  .playback-sidebar[data-panel='artwork'] .header { background: linear-gradient(to bottom, rgb(0 0 0 / 34%), transparent); }
  /* Icons at every width: labels never fit next to the two header buttons in 340-520 px (name and tooltip stay). */
  .segments { display: flex; flex: 1; justify-content: center; min-width: 0; container-type: inline-size; }
  .icon-button { display: grid; flex: none; place-items: center; width: 28px; height: 34px; padding: 0; border: 0; border-radius: 8px; color: rgb(255 255 255 / 92%); background: transparent; cursor: pointer; }
  .icon-button:hover { background: rgb(255 255 255 / 12%); }
  .icon-button svg { width: 20px; height: 20px; }
  .icon-button:focus-visible, .pill:focus-visible { outline: 2px solid #d06c70; outline-offset: 2px; }
  .artwork-area { position: absolute; inset: 0; }
  .body { position: relative; z-index: 1; box-sizing: border-box; flex: 1 1 0; min-height: 0; overflow: hidden; }
  .lyrics-body { display: flex; flex-direction: column; gap: 8px; height: 100%; min-height: 0; }
  .lyrics-source { display: flex; flex: none; gap: 4px; padding: 0 var(--panel-inset); }
  .pill { flex: 1; padding: 6px 0; border: 0; border-radius: 999px; color: inherit; background: transparent; font: inherit; font-size: 12px; font-weight: 500; cursor: pointer; }
  .pill.selected { background: rgb(255 255 255 / 15%); }
  .lyrics-host, .queue-host { display: flex; flex: 1; min-width: 0; min-height: 0; }
  /* The body is not a flex container: without its height the queue grows to its full length and is clipped instead of scrolling. */
  .queue-host { box-sizing: border-box; height: 100%; }
  .footer { position: relative; z-index: 2; flex: none; min-height: 0; overflow: hidden; }
  .lead { flex: none; margin-bottom: -4px; }
  .next-block { position: absolute; right: var(--panel-inset); left: var(--panel-inset); box-sizing: border-box; padding: 4px 0 10px; }
  .next-block.line { padding: 0 0 6px; }

  /* Reduced transparency / high contrast (palette surfaces are already opaque): readable header instead of a scrim. */
  @media (prefers-reduced-transparency: reduce), (prefers-contrast: more) {
    .header, .playback-sidebar[data-panel='artwork'] .header { background: var(--sidebar-top, #1b1b1e); }
  }
  @media (forced-colors: active) {
    .sidebar-backdrop { display: none; }
    .playback-sidebar, .playback-sidebar.layered { color: CanvasText; background: Canvas; border-left: 1px solid CanvasText; box-shadow: none; }
    .playback-sidebar::after { display: none; }
  }
</style>
