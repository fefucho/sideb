/**
 * Overlay scroll indicator for page scrollers (macOS-style), so content reaches the window edge.
 *
 * WebView2 draws the classic Windows scrollbar, which takes ~15 px of layout: rails, carousels and cards that bleed to
 * the page edge stopped short of the window and left a flat strip («reborde») beside it. The native bar is hidden
 * (`scrollbar-width: none`; wheel, touch, keys and focus scrolling are unchanged) and this thin thumb floats over the
 * content instead. It appears while scrolling or when the pointer nears the right edge, fades out after a pause and
 * can be dragged. It never takes layout space.
 *
 * The thumb is fixed-positioned inside `.app-frame` (an isolated stacking context) at z-index 60: above page content
 * and the search header (30/40), below the playback sidebar (70), fullscreen (80), dock (100) and title bar (200).
 * A scroller inside one of those layers raises its own thumb just above that layer.
 *
 * The thumb only appears when Configuración › Apariencia › «Barra de desplazamiento» is on (off by default); the
 * classic bar stays hidden regardless, so the content always reaches the edge.
 */
import { appearance } from '$lib/appearance/preferences';
import { interfaceZoom } from '$lib/appearance/zoom';

export interface ThumbInput { scrollTop: number; scrollHeight: number; clientHeight: number; trackHeight: number; minThumb?: number }
export interface ThumbGeometry { scrollable: boolean; size: number; offset: number }

/** Thumb size/offset inside a track of `trackHeight` px. Not scrollable when the content fits (1 px tolerance). */
export function thumbGeometry({ scrollTop, scrollHeight, clientHeight, trackHeight, minThumb = 32 }: ThumbInput): ThumbGeometry {
  const range = scrollHeight - clientHeight;
  if (range <= 1 || trackHeight <= 0 || clientHeight <= 0) return { scrollable: false, size: 0, offset: 0 };
  const size = Math.min(trackHeight, Math.max(Math.min(minThumb, trackHeight), (clientHeight / scrollHeight) * trackHeight));
  const progress = Math.min(1, Math.max(0, scrollTop / range));
  return { scrollable: true, size, offset: progress * (trackHeight - size) };
}

/** Scroll position reached by dragging the thumb `delta` px from a drag that started at `startScrollTop`. */
export function dragScrollTop(startScrollTop: number, delta: number, input: Omit<ThumbInput, 'scrollTop'>): number {
  const { size } = thumbGeometry({ ...input, scrollTop: 0 });
  const range = input.scrollHeight - input.clientHeight;
  const free = input.trackHeight - size;
  if (range <= 0 || free <= 0) return startScrollTop;
  return Math.min(range, Math.max(0, startScrollTop + delta * (range / free)));
}

const WIDTH = 6, HOVER_WIDTH = 9, EDGE = 3, BOTTOM = 8, REVEAL_ZONE = 18, HIDE_AFTER = 900;

export interface OverlayScrollbarOptions { enabled?: boolean }

export function overlayScrollbar(node: HTMLElement, options: OverlayScrollbarOptions = {}) {
  let enabled = options.enabled ?? true;
  const host = (node.closest('.app-frame') as HTMLElement | null) ?? document.body;
  const thumb = document.createElement('div');
  thumb.setAttribute('aria-hidden', 'true');
  thumb.dataset.overlayScrollbar = '';
  Object.assign(thumb.style, {
    position: 'fixed', zIndex: '60', left: '0', top: '0', width: `${WIDTH}px`, height: '0', borderRadius: '999px',
    background: 'rgb(255 255 255 / 34%)', opacity: '0', pointerEvents: 'none', boxSizing: 'border-box',
    transition: 'opacity 220ms ease-out, width 120ms ease-out', touchAction: 'none',
  } satisfies Partial<CSSStyleDeclaration>);
  host.append(thumb);

  let shown = false, hovering = false, indicator = false, dragging: { pointerId: number; startY: number; startScrollTop: number } | null = null;
  let hideTimer: ReturnType<typeof setTimeout> | null = null;
  let frame = 0;

  /** Panels with their own layer (fullscreen, playback sidebar, dialogs) draw above the page: the thumb goes on top of the outermost one. */
  function layer(): string {
    let top = 59;
    for (let element: HTMLElement | null = node; element && element !== host; element = element.parentElement) {
      const value = Number.parseInt(getComputedStyle(element).zIndex, 10);
      if (Number.isFinite(value)) top = value;
    }
    return String(Math.max(60, top + 1));
  }
  const applyNative = () => { node.style.scrollbarWidth = enabled ? 'none' : ''; };
  const topInset = () => parseFloat(getComputedStyle(node).scrollPaddingTop) || 0;
  const track = () => {
    const rect = node.getBoundingClientRect(), zoom = interfaceZoom(node);
    const top = rect.top / zoom + topInset() + EDGE;
    return { right: rect.right / zoom, width: rect.width, zoom, top, height: Math.max(0, rect.bottom / zoom - BOTTOM - top) };
  };
  const usable = () => enabled && indicator && node.isConnected && !node.closest('[inert],[hidden]') && node.getClientRects().length > 0;

  /** Places the thumb; false (and hidden) when there is nothing to scroll or the page is not displayed. */
  function layout(): boolean {
    frame = 0;
    if (!usable()) { setShown(false); return false; }
    const { right, width: trackWidth, top, height } = track();
    const geometry = thumbGeometry({ scrollTop: node.scrollTop, scrollHeight: node.scrollHeight, clientHeight: node.clientHeight, trackHeight: height });
    if (!geometry.scrollable || trackWidth === 0) { setShown(false); return false; }
    const width = hovering || dragging ? HOVER_WIDTH : WIDTH;
    thumb.style.width = `${width}px`;
    thumb.style.height = `${geometry.size}px`;
    thumb.style.transform = `translate(${right - EDGE - width}px, ${top + geometry.offset}px)`;
    return true;
  }
  const schedule = () => { if (!frame) frame = requestAnimationFrame(() => { layout(); }); };
  const onResize = () => { if (shown) schedule(); };
  function setShown(next: boolean) {
    if (next !== shown) {
      // Window resize only matters while the thumb is on screen; at rest the scroller holds no window listeners.
      // Reduced motion is read when shown (a MediaQueryList listener would also be a standing window listener).
      if (next) {
        thumb.style.zIndex = layer();
        window.addEventListener('resize', onResize, { passive: true });
        const reduced = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
        thumb.style.transition = reduced ? 'none' : 'opacity 220ms ease-out, width 120ms ease-out';
      } else window.removeEventListener('resize', onResize);
    }
    shown = next;
    thumb.style.opacity = next ? '1' : '0';
    thumb.style.pointerEvents = next ? 'auto' : 'none';
  }
  function reveal() {
    if (!layout()) return;
    setShown(true);
    if (hideTimer) clearTimeout(hideTimer);
    hideTimer = setTimeout(() => { hideTimer = null; if (!hovering && !dragging) setShown(false); }, HIDE_AFTER);
  }

  const onScroll = () => reveal();
  const onPointerMove = (event: PointerEvent) => {
    if (!enabled || event.pointerType === 'touch') return;
    const rect = node.getBoundingClientRect();
    if (event.clientX >= rect.right - REVEAL_ZONE && event.clientX <= rect.right) reveal();
  };
  const onThumbEnter = () => { hovering = true; schedule(); if (hideTimer) clearTimeout(hideTimer); };
  const onThumbLeave = () => { hovering = false; schedule(); if (!dragging) reveal(); };
  const onThumbDown = (event: PointerEvent) => {
    if (event.button !== 0) return;
    event.preventDefault();
    dragging = { pointerId: event.pointerId, startY: event.clientY, startScrollTop: node.scrollTop };
    thumb.setPointerCapture(event.pointerId);
    schedule();
  };
  const onThumbMove = (event: PointerEvent) => {
    if (!dragging || event.pointerId !== dragging.pointerId) return;
    const { height, zoom } = track();
    node.scrollTop = dragScrollTop(dragging.startScrollTop, (event.clientY - dragging.startY) / zoom,
      { scrollHeight: node.scrollHeight, clientHeight: node.clientHeight, trackHeight: height });
  };
  const onThumbUp = (event: PointerEvent) => {
    if (!dragging || event.pointerId !== dragging.pointerId) return;
    dragging = null;
    if (thumb.hasPointerCapture(event.pointerId)) thumb.releasePointerCapture(event.pointerId);
    reveal();
  };

  // No ResizeObserver: the thumb is only visible for a moment around a scroll, which re-measures. Hidden pages must
  // not keep observers or window listeners alive (retained-pages and artwork-retention tests count them).
  node.addEventListener('scroll', onScroll, { passive: true });
  node.addEventListener('pointermove', onPointerMove, { passive: true });
  thumb.addEventListener('pointerenter', onThumbEnter);
  thumb.addEventListener('pointerleave', onThumbLeave);
  thumb.addEventListener('pointerdown', onThumbDown);
  thumb.addEventListener('pointermove', onThumbMove);
  thumb.addEventListener('pointerup', onThumbUp);
  thumb.addEventListener('pointercancel', onThumbUp);
  applyNative();
  const unsubscribe = appearance.subscribe(preferences => {
    indicator = preferences.scrollIndicator;
    if (!indicator) { dragging = null; hovering = false; setShown(false); }
  });

  return {
    update(next: OverlayScrollbarOptions = {}) {
      enabled = next.enabled ?? true;
      applyNative();
      if (!enabled) setShown(false);
    },
    destroy() {
      unsubscribe();
      if (hideTimer) clearTimeout(hideTimer);
      if (frame) cancelAnimationFrame(frame);
      setShown(false);
      node.removeEventListener('scroll', onScroll);
      node.removeEventListener('pointermove', onPointerMove);
      node.style.scrollbarWidth = '';
      thumb.remove();
    },
  };
}
