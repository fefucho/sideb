<script lang="ts">
  import { onMount, type Snippet } from 'svelte';
  import { fromAction } from 'svelte/attachments';
  import { t } from '$lib/i18n';
  import { horizontalOffset, horizontalPageTarget } from '$lib/horizontal/scroll';
  import type { RailControls } from '$lib/horizontal/rail';
  import { appearance } from '$lib/appearance/preferences';
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import { interfaceZoom } from '$lib/appearance/zoom';
  import ControlButton from './ControlButton.svelte';

  interface Props {
    children: Snippet;
    label: string;
    active?: boolean;
    enabled?: boolean;
    /** Filters and tabs: the row fades out before the arrow, which stays visible while there is more to see. */
    small?: boolean;
    /** Title line of this row. With the «title» preference it draws the ‹ › and nothing covers the cards (GEN-06). */
    rail?: RailControls;
    fill?: boolean;
    center?: string;
    /** Page margin the scroller cancels on each side and puts back inside its content, so it reaches the edge (FIX-362). */
    bleed?: string;
    bleedEnd?: string;
    stride?: number;
    items?: string;
    revision?: unknown;
    previous?: () => void;
    next?: () => void;
    canPrevious?: boolean;
    canNext?: boolean;
    previousLabel?: string;
    nextLabel?: string;
  }
  let { children, label, active = true, enabled = true, small = false, rail, fill = false, center = '50%',
    bleed, bleedEnd = bleed, stride, items, revision, previous, next, canPrevious = false, canNext = false, previousLabel, nextLabel }: Props = $props();
  let host: HTMLDivElement;
  let mounted = $state(false), leading = $state(false), trailing = $state(false);
  let focused = $state<-1 | 1 | null>(null);
  let scroll: HTMLElement | null = null;
  let desired: number | null = null;
  let read = () => {};
  let rtl = false, extent = 0, maximum = 0, padding = 0;
  const paged = $derived(Boolean(previous || next));
  const hasPrevious = $derived(active && enabled && (paged ? canPrevious : leading));
  const hasNext = $derived(active && enabled && (paged ? canNext : trailing));
  /** Over the cards: only while the pointer is on the row, and never under the playback bar. */
  const hovering = $derived(!small && !paged);
  const overlay = $derived(enabled && !(rail && $appearance.railArrows === 'title'));
  let covered = $state(false);
  onMount(() => { mounted = true; });
  $effect(() => rail?.attach(direction => step(direction)));
  $effect(() => rail?.publish({ leading: hasPrevious, trailing: hasNext, label }));

  $effect(() => {
    if (!mounted || !active || !enabled || paged) return;
    let frame = 0, observed: Element | null = null;
    const resize = new ResizeObserver(() => schedule());
    const measure = () => {
      frame = 0;
      // A frame or a late read can land after the host was unbound while its section is being removed.
      if (!host) return;
      const element = host.querySelector<HTMLElement>('[data-horizontal-scroll]');
      if (scroll !== element) {
        detach(); scroll = element; desired = null;
        if (scroll) {
          resize.observe(scroll);
          scroll.addEventListener('scroll', schedule, { passive: true });
          scroll.addEventListener('scrollend', settled);
          for (const name of ['wheel', 'pointerdown', 'keydown', 'touchstart']) scroll.addEventListener(name, interrupted, { passive: true });
        }
      }
      if (!scroll) { leading = trailing = false; return; }
      const content = scroll.firstElementChild;
      if (observed !== content) {
        if (observed) resize.unobserve(observed);
        observed = content;
        if (observed) resize.observe(observed);
      }
      const style = getComputedStyle(scroll), nextMaximum = Math.max(0, scroll.scrollWidth - scroll.clientWidth);
      const nextExtent = scroll.clientWidth - (parseFloat(style.paddingLeft) || 0) - (parseFloat(style.paddingRight) || 0);
      const nextRTL = style.direction === 'rtl';
      if (maximum !== nextMaximum || extent !== nextExtent || rtl !== nextRTL) {
        if (desired !== null) scroll.scrollTo({ left: scroll.scrollLeft, behavior: 'instant' });
        desired = null;
      }
      rtl = nextRTL; maximum = nextMaximum; extent = nextExtent;
      padding = parseFloat(rtl ? style.paddingRight : style.paddingLeft) || 0;
      const offset = horizontalOffset(scroll.scrollLeft, maximum, rtl);
      leading = offset > 1; trailing = offset < maximum - 1;
    };
    function schedule() { if (!frame) frame = requestAnimationFrame(measure); }
    function interrupted() { desired = null; }
    function settled() { desired = null; schedule(); }
    function detach() {
      if (!scroll) return;
      resize.unobserve(scroll);
      scroll.removeEventListener('scroll', schedule);
      scroll.removeEventListener('scrollend', settled);
      for (const name of ['wheel', 'pointerdown', 'keydown', 'touchstart']) scroll.removeEventListener(name, interrupted);
    }
    read = measure;
    // Child recycling schedules an O(1) bounds read, never an all-items measurement.
    const mutation = new MutationObserver(schedule);
    mutation.observe(host, { childList: true, subtree: true });
    // Direction can change without a resize or a new list (e.g. an RTL host).
    for (let ancestor = host.parentElement; ancestor; ancestor = ancestor.parentElement) mutation.observe(ancestor, { attributes: true, attributeFilter: ['dir'] });
    measure();
    return () => {
      cancelAnimationFrame(frame); mutation.disconnect(); detach(); resize.disconnect();
      if (desired !== null && scroll) scroll.scrollTo({ left: scroll.scrollLeft, behavior: 'instant' });
      scroll = null; desired = null; read = () => {};
    };
  });
  $effect(() => {
    revision; stride; items;
    if (desired !== null && scroll) { scroll.scrollTo({ left: scroll.scrollLeft, behavior: 'instant' }); desired = null; }
    if (active && enabled) read();
  });

  /** The bar floats over the last 84px of the window: an arrow there would sit on top of its round button. */
  function entered() {
    if (!overlay || !hovering || !host) return;
    const arrow = host.querySelector<HTMLElement>('.horizontal-arrow');
    if (arrow) covered = arrow.getBoundingClientRect().bottom > window.innerHeight - 84 * interfaceZoom();
  }
  function move(event: MouseEvent, direction: -1 | 1) {
    event.stopPropagation();
    step(direction);
  }
  function step(direction: -1 | 1) {
    if (!paged) read();
    if (direction < 0 ? !hasPrevious : !hasNext) return;
    if (paged) { (direction < 0 ? previous : next)?.(); return; }
    if (!scroll) return;
    const element = scroll, rect = element.getBoundingClientRect();
    const children = items ? element.querySelectorAll<HTMLElement>(items) : element.children;
    const position = desired ?? horizontalOffset(element.scrollLeft, maximum, rtl);
    const observed = horizontalOffset(element.scrollLeft, maximum, rtl);
    desired = horizontalPageTarget({ position, extent, maximum, direction, stride, count: children.length,
      startAt: index => {
        const box = children[index].getBoundingClientRect();
        return (rtl ? rect.right - box.right : box.left - rect.left) + observed - padding;
      } });
    element.scrollTo({ left: rtl ? -desired : desired, behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' });
  }
  function keydown(event: KeyboardEvent) {
    if (event.key === ' ' || event.key === 'Enter') event.stopPropagation();
  }
  /** Only over covers: next to filters and tabs the row fades out first, so there is nothing behind to bend. */
  const glass = fromAction(liquidGlass, () => small ? null : 'capsule' as const);
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div class="horizontal-navigation" onpointerenter={entered} class:bypass={!enabled} class:fill class:small class:hovering class:covered class:leading={hasPrevious} class:trailing={hasNext}
  class:bleed={enabled && Boolean(bleed)} bind:this={host} style:--horizontal-center={center}
  style:--horizontal-bleed-start={enabled ? bleed : undefined} style:--horizontal-bleed-end={enabled ? bleedEnd ?? bleed : undefined}
  data-horizontal-navigation={label}>
  {@render children()}
  {#if overlay}
    <ControlButton iconOnly class={`horizontal-arrow previous ${!active || (!hasPrevious && focused !== -1) ? 'hidden' : ''}`} data-horizontal-arrow="previous" {@attach glass}
      aria-label={previousLabel ?? $t('windows.carousel.previous', [label])} aria-disabled={!hasPrevious}
      tabindex={hasPrevious || focused === -1 ? 0 : -1} onclick={event => move(event, -1)} onkeydown={keydown}
      onfocus={() => { focused = -1; read(); }} onblur={() => focused = null}>
      <svg viewBox="0 0 20 20" aria-hidden="true"><path d="m12 4-6 6 6 6" /></svg>
    </ControlButton>
    <ControlButton iconOnly class={`horizontal-arrow next ${!active || (!hasNext && focused !== 1) ? 'hidden' : ''}`} data-horizontal-arrow="next" {@attach glass}
      aria-label={nextLabel ?? $t('windows.carousel.next', [label])} aria-disabled={!hasNext}
      tabindex={hasNext || focused === 1 ? 0 : -1} onclick={event => move(event, 1)} onkeydown={keydown}
      onfocus={() => { focused = 1; read(); }} onblur={() => focused = null}>
      <svg viewBox="0 0 20 20" aria-hidden="true"><path d="m8 4 6 6-6 6" /></svg>
    </ControlButton>
  {/if}
</div>

<style>
  .horizontal-navigation { position:relative; width:100%; min-width:0; flex:1 1 auto; isolation:isolate; }
  .bypass { display:contents; }.fill { height:100%; min-height:0; }
  /* Bleed: the row cancels the page margin and its scroller puts it back as padding, so cards pass under the window edge
     instead of stopping at the margin. Callers leave the scroller's inline padding to this rule. */
  .bleed { width:calc(100% + var(--horizontal-bleed-start) + var(--horizontal-bleed-end)); margin-inline:calc(-1 * var(--horizontal-bleed-start)) calc(-1 * var(--horizontal-bleed-end)); }
  .bleed > :global([data-horizontal-scroll]) { box-sizing:border-box; padding-inline:var(--horizontal-bleed-start) var(--horizontal-bleed-end); scroll-padding-inline:var(--horizontal-bleed-start) var(--horizontal-bleed-end); }
  .horizontal-navigation > :global([data-horizontal-scroll]) { scrollbar-width:none; }
  /* Filters and tabs are fully gone before the arrow (6px + its circle) instead of showing through under it (LAT-12). */
  .small { --edge-start:0px; --edge-end:0px; }
  .small.leading { --edge-start:46px; } .small.trailing { --edge-end:46px; }
  .small.leading > :global([data-horizontal-scroll]), .small.trailing > :global([data-horizontal-scroll]) {
    mask-image:linear-gradient(to right, transparent var(--edge-start), #000 calc(var(--edge-start) * 1.6), #000 calc(100% - var(--edge-end) * 1.6), transparent calc(100% - var(--edge-end))); }
  .horizontal-navigation:dir(rtl).small.leading > :global([data-horizontal-scroll]), .horizontal-navigation:dir(rtl).small.trailing > :global([data-horizontal-scroll]) {
    mask-image:linear-gradient(to left, transparent var(--edge-start), #000 calc(var(--edge-start) * 1.6), #000 calc(100% - var(--edge-end) * 1.6), transparent calc(100% - var(--edge-end))); }
  .horizontal-navigation :global(.horizontal-arrow.sideb-control) { position:absolute; z-index:3; top:var(--horizontal-center); transform:translateY(-50%); width:40px; height:40px; padding:0; border:0; border-radius:50%; background:none; box-shadow:none; backdrop-filter:none; color:var(--control-foreground,#fff); }
  .horizontal-navigation :global(.horizontal-arrow::before) { content:''; position:absolute; inset:0; border:1px solid var(--control-border,#ffffff30); border-radius:50%; background:var(--sideb-surface-raised,#343438); box-shadow:0 3px 12px #0005; }
  .horizontal-navigation :global(.horizontal-arrow .sideb-control-content) { position:relative; }
  .horizontal-navigation :global(.horizontal-arrow svg) { width:20px; height:20px; fill:none; stroke:currentColor; stroke-width:1.8; stroke-linecap:round; stroke-linejoin:round; }
  .horizontal-navigation :global(.horizontal-arrow.previous) { left:6px; }.horizontal-navigation :global(.horizontal-arrow.next) { right:6px; }
  .horizontal-navigation:dir(rtl) :global(.horizontal-arrow.previous) { left:auto; right:6px; }
  .horizontal-navigation:dir(rtl) :global(.horizontal-arrow.next) { right:auto; left:6px; }
  .horizontal-navigation:dir(rtl) :global(.horizontal-arrow svg) { transform:rotate(180deg); }
  .horizontal-navigation :global(.horizontal-arrow:hover::before) { background:var(--control-hover,#45454b); }
  .horizontal-navigation :global(.horizontal-arrow[aria-disabled=true]) { opacity:.5; cursor:default; }
  .horizontal-navigation :global(.horizontal-arrow.sideb-control.hidden) { visibility:hidden; pointer-events:none; }
  .small :global(.horizontal-arrow::before) { inset:4px; }.small :global(.horizontal-arrow svg) { width:16px; height:16px; }
  .hovering :global(.horizontal-arrow.sideb-control) { opacity:0; pointer-events:none; transition:opacity .15s; }
  .hovering:hover :global(.horizontal-arrow.sideb-control), .hovering :global(.horizontal-arrow.sideb-control:focus-visible) { opacity:1; pointer-events:auto; }
  .hovering.covered:hover :global(.horizontal-arrow.sideb-control:not(:focus-visible)) { opacity:0; pointer-events:none; }
  .hovering :global(.horizontal-arrow::before) { background:rgb(30 30 34 / 72%); }
  .hovering :global(.horizontal-arrow:hover::before) { background:rgb(48 48 54 / 88%); }
  .horizontal-navigation :global(.horizontal-arrow.sideb-control[data-liquid-glass]) { backdrop-filter:var(--liquid-glass); }
  .horizontal-navigation :global(.horizontal-arrow[data-liquid-glass]::before) { border-color:transparent; background:none; box-shadow:none; }
  .horizontal-navigation :global(.horizontal-arrow[data-liquid-glass]:hover::before) { background:rgb(255 255 255 / 12%); }
  @media(prefers-reduced-motion:reduce) { .hovering :global(.horizontal-arrow.sideb-control) { transition:none; } }
  @media(pointer:coarse) { .horizontal-navigation :global(.horizontal-arrow.sideb-control) { width:44px; height:44px; } }
  @media(forced-colors:active) {
    .horizontal-navigation :global(.horizontal-arrow.sideb-control) { color:ButtonText; }
    .horizontal-navigation :global(.horizontal-arrow::before) { background:ButtonFace; border-color:ButtonText; box-shadow:none; }
    .horizontal-navigation :global(.horizontal-arrow[aria-disabled=true]) { color:GrayText; opacity:1; }
  }
</style>
