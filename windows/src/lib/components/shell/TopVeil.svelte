<script lang="ts">
  import { onMount, tick } from 'svelte';

  /**
   * Soft shade under the window buttons and the floating top navigation (GEN-03, NAV-01). Pages keep passing behind the
   * title bar (FIX-361); this only appears once the page has moved, so a page at rest looks exactly as before.
   */
  interface Props {
    /** Scroller of the page on screen; null when it does not pass behind the title bar. */
    scroller: () => HTMLElement | null | undefined;
    /** Changes whenever another page takes the screen. */
    page: string;
  }
  let { scroller, page }: Props = $props();
  /** Distance over which the shade fades in, so it never pops. */
  const RAMP = 72;
  let amount = $state(0);
  const read = () => { amount = Math.min(1, Math.max(0, (scroller()?.scrollTop ?? 0) / RAMP)); };
  onMount(() => {
    // Scroll events do not bubble; capture reaches every page scroller without wiring each one.
    const scrolled = (event: Event) => { if (event.target === scroller()) read(); };
    window.addEventListener('scroll', scrolled, { capture: true, passive: true });
    return () => window.removeEventListener('scroll', scrolled, { capture: true });
  });
  // The retained page restores its offset after the change; read it once that has happened.
  $effect(() => { page; void tick().then(() => requestAnimationFrame(read)); });
</script>

<div class="top-veil" style:opacity={amount} aria-hidden="true"></div>

<style>
  .top-veil { position:fixed; z-index:55; top:0; left:var(--sidebar-width, 0px); right:var(--playback-reserve, 0px); height:calc(var(--titlebar-height, 32px) + 44px); pointer-events:none;
    /* Eased stops: a straight two-colour gradient draws a visible edge half way down. */
    /* The first layer only darkens the corner of the buttons, so text never reads through them while the rest stays soft. */
    background:radial-gradient(ellipse 340px 68px at calc(100% - 90px) 8px, rgb(20 20 23 / 78%) 0, rgb(20 20 23 / 72%) 34%, rgb(20 20 23 / 46%) 58%, rgb(20 20 23 / 18%) 80%, transparent),
      linear-gradient(to bottom, rgb(20 20 23 / 62%) 0, rgb(20 20 23 / 55%) 18%, rgb(20 20 23 / 40%) 36%, rgb(20 20 23 / 23%) 55%, rgb(20 20 23 / 10%) 74%, rgb(20 20 23 / 3%) 89%, transparent); }
  @media (forced-colors:active) { .top-veil { display:none; } }
</style>
