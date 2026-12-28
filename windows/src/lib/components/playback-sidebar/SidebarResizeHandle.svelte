<script lang="ts">
  /** Left edge of the playback panel (LAT-10): drag, ← → by 16 px, double click or Enter back to the default width. */
  import { t } from '$lib/i18n';
  import { interfaceZoom } from '$lib/appearance/zoom';
  import { SIDEBAR } from '$lib/player/playbackPresentation';

  interface Props { width: number; /** `commit` stores the width (null = default); without it, the width of the drag (null = no drag). */ onResize: (width: number | null, commit: boolean) => void }
  let { width, onResize }: Props = $props();
  let drag = $state<{ pointer: number; x: number; width: number; last: number } | null>(null);
  const clamp = (value: number) => Math.round(Math.min(SIDEBAR.maxWidth, Math.max(SIDEBAR.minWidth, value)));

  function start(event: PointerEvent) {
    if (event.button !== 0) return;
    drag = { pointer: event.pointerId, x: event.clientX, width, last: width };
    (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
  }
  function move(event: PointerEvent) {
    if (!drag || event.pointerId !== drag.pointer) return;
    // The pointer moves in window pixels; the width is in the ones of the scaled interface.
    const zoom = interfaceZoom(event.currentTarget as HTMLElement);
    const next = clamp(drag.width + (drag.x - event.clientX) / zoom);
    if (next === drag.last) return;
    drag.last = next; onResize(next, false);
  }
  function finish(event: PointerEvent) {
    if (!drag || event.pointerId !== drag.pointer) return;
    const { last, width: initial } = drag; drag = null;
    if (last !== initial) onResize(last, true);
    else onResize(null, false); // Back where it started: nothing to store, and the drag width is released.
  }
  function key(event: KeyboardEvent) {
    const step = event.key === 'ArrowLeft' ? 16 : event.key === 'ArrowRight' ? -16 : 0;
    if (!step && event.key !== 'Enter') return;
    event.preventDefault(); event.stopPropagation();
    onResize(step ? clamp(width + step) : null, true);
  }
</script>

<!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
<div class="resize-handle" class:dragging={drag !== null} role="separator" aria-orientation="vertical" tabindex="0" data-volume-excluded
  aria-label={$t('playbackSidebar.resize')} aria-valuemin={SIDEBAR.minWidth} aria-valuemax={SIDEBAR.maxWidth} aria-valuenow={width} aria-valuetext={`${width} px`}
  title={$t('windows.playbackSidebar.resizeHint')} onpointerdown={start} onpointermove={move} onpointerup={finish} onpointercancel={finish} onlostpointercapture={finish}
  ondblclick={() => onResize(null, true)} onkeydown={key}></div>

<style>
  .resize-handle { position: absolute; z-index: 5; inset: 0 auto 0 0; width: 8px; cursor: col-resize; touch-action: none; outline: none; }
  /* The panel's own hairline gets brighter; nothing else moves or appears. */
  .resize-handle::before { content: ''; position: absolute; inset: 0 auto 0 0; width: 2px; background: rgb(255 255 255 / 34%); opacity: 0; transition: opacity 140ms ease; }
  .resize-handle:hover::before, .resize-handle.dragging::before { opacity: 1; }
  .resize-handle:focus-visible::before { opacity: 1; background: var(--sideb-highlight, #d06c70); }
  @media (prefers-reduced-motion: reduce) { .resize-handle::before { transition: none; } }
</style>
