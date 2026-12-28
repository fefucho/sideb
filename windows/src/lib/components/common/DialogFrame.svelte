<script lang="ts">
  import { liquidGlass } from '$lib/glass/liquidGlass';
  import { onMount, type Snippet } from 'svelte';

  /** One modal frame for every dialog: same dim, corners, title and 40px buttons (PLA-18, GEN-14). Mount it at the root. */
  interface Props {
    title: string;
    /** `aria-describedby` target for confirmations. */
    describedBy?: string;
    role?: 'dialog' | 'alertdialog';
    width?: number;
    /** While something is being saved, Escape and the backdrop do nothing. */
    busy?: boolean;
    /** Hides the drawn title when the content already carries it. */
    titleHidden?: boolean;
    onClose: () => void;
    children: Snippet;
    footer?: Snippet;
  }
  let { title, describedBy, role = 'dialog', width = 440, busy = false, titleHidden = false, onClose, children, footer }: Props = $props();
  let panel = $state<HTMLDivElement>();
  const titleId = $props.id();
  const focusable = 'button:not(:disabled), input:not(:disabled), textarea:not(:disabled), select:not(:disabled), [tabindex="0"]';
  onMount(() => {
    const previous = document.activeElement as HTMLElement | null;
    (panel?.querySelector<HTMLElement>('[data-autofocus]') ?? panel?.querySelector<HTMLElement>(focusable) ?? panel)?.focus();
    return () => { if (previous?.isConnected) previous.focus(); };
  });
  function keydown(event: KeyboardEvent) {
    if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); if (!busy) onClose(); return; }
    if (event.key !== 'Tab' || !panel) return;
    const items = [...panel.querySelectorAll<HTMLElement>(focusable)].filter(item => item.getClientRects().length > 0 || item === document.activeElement);
    if (!items.length) return;
    const first = items[0], last = items[items.length - 1];
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  }
</script>

<!-- svelte-ignore a11y_no_static_element_interactions, a11y_click_events_have_key_events -->
<div class="scrim" onclick={event => { if (event.target === event.currentTarget && !busy) onClose(); }}>
  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
  <div use:liquidGlass={'sheet'} data-glass-under bind:this={panel} class="dialog" {role} aria-modal="true" aria-labelledby={titleId} aria-describedby={describedBy} aria-busy={busy || undefined} tabindex="-1" style:--dialog-width={`${width}px`} onkeydown={keydown}>
    <h2 id={titleId} class:sr-only={titleHidden}>{title}</h2>
    <div class="body">{@render children()}</div>
    {#if footer}<footer>{@render footer()}</footer>{/if}
  </div>
</div>

<style>
  .scrim { position:fixed; inset:0; z-index:500; display:grid; place-items:center; padding:24px; background:rgb(0 0 0 / 65%); }
  .dialog { box-sizing:border-box; display:flex; flex-direction:column; gap:18px; width:min(var(--dialog-width), 100%); max-height:calc(100dvh - 48px); padding:24px; border:1px solid rgb(255 255 255 / 12%); border-radius:16px; color:#f3f3f6; background:#26262b; box-shadow:0 24px 64px rgb(0 0 0 / 55%); outline:0; }
  .scrim:has(> .dialog:global([data-liquid-glass])) { background:rgb(0 0 0 / 42%); }
  h2 { flex:none; margin:0; font-size:20px; line-height:26px; font-weight:700; overflow-wrap:anywhere; }
  .body { min-height:0; overflow:auto; margin:0 -24px; padding:0 24px; }
  footer { display:flex; flex:none; justify-content:flex-end; align-items:center; gap:10px; }
  .sr-only { position:absolute; width:1px; height:1px; margin:-1px; padding:0; overflow:hidden; clip-path:inset(50%); white-space:nowrap; }
  @media (forced-colors:active) { .dialog { border-color:CanvasText; } }
</style>
